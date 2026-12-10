import Foundation
import FirebaseFirestore

// 2.0.7 Funtime: Firestore + on-device state. Same collections, fields and rules as Android data/Funtime.kt.

/// On-device Funtime state (streak, today's attempts, all-time bests)
final class FunLocal {
    private let d = UserDefaults(suiteName: "nt_fun") ?? .standard
    private func i64(_ k: String, _ def: Int64) -> Int64 { d.object(forKey: k) == nil ? def : Int64(d.integer(forKey: k)) }
    func quizDoneOn(_ day: Int64) -> Bool { i64("quizDay", -1) == day }
    func quizScoreToday(_ day: Int64) -> Int { quizDoneOn(day) ? d.integer(forKey: "quizScore") : -1 }
    var streak: Int { i64("quizDay", -9) >= Fun.dayNum() - 1 ? d.integer(forKey: "streak") : 0 }
    func recordQuiz(_ day: Int64, _ score: Int) {
        let last = i64("quizDay", -9)
        let s = last == day - 1 ? d.integer(forKey: "streak") + 1 : (last == day ? max(1, d.integer(forKey: "streak")) : 1)
        d.set(Int(day), forKey: "quizDay"); d.set(score, forKey: "quizScore"); d.set(s, forKey: "streak")
    }
    func best(_ g: String) -> Int { d.integer(forKey: "best_\(g)") }
    func setBest(_ g: String, _ s: Int) { if s > best(g) { d.set(s, forKey: "best_\(g)") } }
    func sudokuDone(_ day: Int64, _ level: Int) -> Bool { d.bool(forKey: "sdk_\(day)_\(level)") }
    func setSudokuDone(_ day: Int64, _ level: Int) { d.set(true, forKey: "sdk_\(day)_\(level)") }
    /// true only the first time for this key
    func once(_ key: String) -> Bool {
        if d.bool(forKey: "once_\(key)") { return false }
        d.set(true, forKey: "once_\(key)"); return true
    }
}

final class FunRepo {
    static let shared = FunRepo()
    let local = FunLocal()
    private var db: Firestore { Graph.db }
    private var remote: [QuizQ]?
    @MainActor private func myName() -> String { String(Graph.me.fullName.ifBlank("Member").prefix(60)) }

    // ---- funPlayers/{uid} ----
    @MainActor func touchPlayer() async {
        guard let uid = Graph.uid else { return }
        try? await db.collection("funPlayers").document(uid).setData(["name": myName(), "updatedAt": FieldValue.serverTimestamp()])
    }
    func players() async -> [BoardRow] {
        guard let s = try? await db.collection("funPlayers").order(by: "updatedAt", descending: true).limit(to: 300).getDocuments() else { return [] }
        return s.documents.map { BoardRow(uid: $0.documentID, name: $0.data().str("name"), score: 0) }
    }

    // ---- quiz questions (Firestore quizQuestions, bundled fallback) ----
    func loadQuestions() async -> [QuizQ] {
        if let r = remote { return r }
        if let s = try? await db.collection("quizQuestions").getDocuments() {
            let l: [QuizQ] = s.documents.compactMap { doc in
                let m = doc.data()
                if (m["active"] as? Bool) == false { return nil }
                let o = m.strList("o"); let a = Int(m.num("a") ?? -1)
                return o.count >= 2 && a >= 0 && a < o.count ? QuizQ(id: doc.documentID, cat: m.str("cat"), q: m.str("q"), o: o, a: a) : nil
            }
            if l.count >= 20 { remote = l; return l }
        }
        return QuizBank.bundled()
    }

    // ---- Daily Quiz: quizScores/{week}/users/{uid} ----
    @MainActor func submitQuiz(_ score: Int) async -> Bool {
        guard let uid = Graph.uid else { return false }
        let ref = db.collection("quizScores").document(Fun.weekId()).collection("users").document(uid)
        let name = myName(), day = Fun.dayInt()
        do {
            _ = try await db.runTransaction { tx, _ in
                let s = try? tx.getDocument(ref)
                let pts = Int(s?.data()?.num("points") ?? 0)
                tx.setData(["name": name, "points": pts + score, "lastDay": day, "lastScore": score,
                            "updatedAt": FieldValue.serverTimestamp()], forDocument: ref)
                return nil
            }
            return true
        } catch { return false }
    }

    private func board(_ game: String, _ period: String) -> CollectionReference {
        game == Fun.quiz ? db.collection("quizScores").document(period).collection("users")
            : db.collection("gameScores").document(game).collection(period)
    }
    private func field(_ game: String) -> String { game == Fun.quiz ? "points" : "score" }

    func topQuery(_ game: String, _ period: String, _ n: Int = 20) -> Query {
        board(game, period).order(by: field(game), descending: true).limit(to: n)
    }
    func mapRows(_ game: String) -> (QuerySnapshot) -> [BoardRow] {
        let f = field(game)
        return { s in s.documents.map { BoardRow(uid: $0.documentID, name: $0.data().str("name"), score: Int($0.data().num(f) ?? 0)) } }
    }
    func topOnce(_ game: String, _ period: String = Fun.weekId(), _ n: Int = 50) async -> [BoardRow] {
        guard let s = try? await topQuery(game, period, n).getDocuments() else { return [] }
        return mapRows(game)(s)
    }
    /// (my score, my rank); rank 0 = not on the board yet
    func mine(_ game: String, _ period: String) async -> (Int, Int) {
        guard let uid = Graph.uid, let s = try? await board(game, period).document(uid).getDocument(), s.exists else { return (0, 0) }
        let mine = Int(s.data()?.num(field(game)) ?? 0)
        guard let c = try? await board(game, period).whereField(field(game), isGreaterThan: mine).count.getAggregation(source: .server) else { return (mine, 0) }
        return (mine, c.count.intValue + 1)
    }

    /// 2048 and Snake keep the best score; Sudoku and Tic-Tac-Toe add points (at most 30 at a time).
    @MainActor @discardableResult func submitGame(_ game: String, _ score: Int) async -> Bool {
        guard let uid = Graph.uid, score > 0 else { return true }
        if Fun.isBest(game) { local.setBest(game, score) }
        let name = myName()
        var ok = true
        for period in [Fun.weekId(), "allTime"] {
            let ref = board(game, period).document(uid)
            do {
                _ = try await db.runTransaction { tx, _ in
                    let s = try? tx.getDocument(ref)
                    let old = Int(s?.data()?.num("score") ?? 0)
                    let next = Fun.isBest(game) ? max(old, score) : old + min(score, 30)
                    if !(s?.exists ?? false) || next != old {
                        tx.setData(["name": name, "score": next, "updatedAt": FieldValue.serverTimestamp()], forDocument: ref)
                    }
                    return nil
                }
            } catch { ok = false }
        }
        return ok
    }

    /// Community Champion: the quiz and every game added up for this week (top 50 of each board).
    func champion() async -> [BoardRow] {
        var tot: [String: (String, Int)] = [:]
        for g in [Fun.quiz] + Fun.games {
            for r in await topOnce(g) {
                let p = tot[r.uid]
                tot[r.uid] = ((p?.0).flatMap { $0.isBlank ? nil : $0 } ?? r.name, (p?.1 ?? 0) + Fun.champ(g, r.score))
            }
        }
        return tot.map { BoardRow(uid: $0.key, name: $0.value.0, score: $0.value.1) }.filter { $0.score > 0 }.sorted { $0.score > $1.score }
    }

    // ---- challenges/{id} ----
    @MainActor func challenge(_ to: BoardRow, game: String, seed: Int, level: Int, score: Int) async -> String? {
        guard let uid = Graph.uid else { return "Please sign in again." }
        do {
            _ = try await db.collection("challenges").addDocument(data: [
                "from": uid, "fromName": myName(), "to": to.uid, "toName": String(to.name.prefix(60)), "game": game,
                "seed": seed, "level": level, "fromScore": score, "status": "open",
                "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
            ])
            return nil
        } catch { return "Could not send the challenge. This member may not be available." }
    }
    var incomingQuery: Query? { Graph.uid.map { db.collection("challenges").whereField("to", isEqualTo: $0).limit(to: 50) } }
    var outgoingQuery: Query? { Graph.uid.map { db.collection("challenges").whereField("from", isEqualTo: $0).limit(to: 50) } }
    static func mapChallenges(_ s: QuerySnapshot) -> [Challenge] {
        s.documents.map { doc in
            let d = doc.data()
            return Challenge(id: doc.documentID, from: d.str("from"), fromName: d.str("fromName"), to: d.str("to"), toName: d.str("toName"),
                             game: d.str("game"), seed: Int(d.num("seed") ?? 0), level: Int(d.num("level") ?? 0),
                             fromScore: Int(d.num("fromScore") ?? 0), toScore: d.num("toScore").map { Int($0) },
                             status: d.str("status"), createdAt: d.ms("createdAt"))
        }
    }
    func answer(_ id: String, _ score: Int) async -> Bool {
        (try? await db.collection("challenges").document(id).updateData(["toScore": score, "status": "done", "updatedAt": FieldValue.serverTimestamp()])) != nil
    }
    func decline(_ id: String) async { try? await db.collection("challenges").document(id).updateData(["status": "declined", "updatedAt": FieldValue.serverTimestamp()]) }
    func deleteChallenge(_ id: String) async { try? await db.collection("challenges").document(id).delete() }

    // ---- tttGames/{id} ----
    @MainActor func invite(_ to: BoardRow) async -> String? {
        guard let uid = Graph.uid else { return nil }
        let ref = db.collection("tttGames").document()
        do {
            try await ref.setData([
                "players": [uid, to.uid], "names": [uid: myName(), to.uid: String(to.name.prefix(60))],
                "board": ".........", "turn": uid, "status": "invite", "winner": "",
                "createdAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp(),
            ])
            return ref.documentID
        } catch { return nil }
    }
    var gamesQuery: Query? { Graph.uid.map { db.collection("tttGames").whereField("players", arrayContains: $0).limit(to: 50) } }
    static func mapGame(id: String, _ d: Doc) -> TttGame {
        TttGame(id: id, players: d.strList("players"), names: (d["names"] as? [String: Any])?.compactMapValues { $0 as? String } ?? [:],
                board: d.str("board").ifBlank("........."), turn: d.str("turn"), status: d.str("status"), winner: d.str("winner"), updatedAt: d.ms("updatedAt"))
    }
    static func mapGames(_ s: QuerySnapshot) -> [TttGame] {
        s.documents.map { mapGame(id: $0.documentID, $0.data()) }.sorted { $0.updatedAt > $1.updatedAt }
    }
    func gameRef(_ id: String) -> DocumentReference { db.collection("tttGames").document(id) }
    func respond(_ g: TttGame, accept: Bool) async {
        try? await gameRef(g.id).updateData(["status": accept ? "active" : "declined", "updatedAt": FieldValue.serverTimestamp()])
    }
    func move(_ g: TttGame, _ cell: Int) async {
        guard let uid = Graph.uid, g.status == "active", g.turn == uid else { return }
        var b = Array(g.board)
        guard cell < b.count, b[cell] == "." else { return }
        b[cell] = g.mark(uid)
        var upd: [String: Any] = ["board": String(b), "turn": g.other(uid), "updatedAt": FieldValue.serverTimestamp()]
        if let r = Ttt.result(b) { upd["status"] = "done"; upd["winner"] = r == "D" ? "draw" : uid }
        try? await gameRef(g.id).updateData(upd)
    }
    func deleteGame(_ id: String) async { try? await gameRef(id).delete() }
}

/// Live single Tic-Tac-Toe game
@MainActor
final class TttGameModel: ObservableObject {
    @Published var game: TttGame?
    private var reg: ListenerRegistration?
    init(id: String) {
        reg = FunRepo.shared.gameRef(id).addSnapshotListener { [weak self] s, _ in
            guard let s = s, let d = s.data() else { return }
            Task { @MainActor in self?.game = FunRepo.mapGame(id: s.documentID, d) }
        }
    }
    deinit { reg?.remove() }
}
