import Foundation

// 3.0.5: rules and data of the event games. No screen and no network here, so they can be tested (ci/V305Tests.swift).
// Same rules as data/Games305.kt on Android. The server picks every winner and checks every claim.

enum GameRules305 {
    struct Prize: Identifiable { let id: String, title: String, hint: String }
    static let prizes = [
        Prize(id: "e", title: "Early five", hint: "Any 5 numbers on your ticket"), Prize(id: "r0", title: "Top line", hint: "All 5 in the first line"),
        Prize(id: "r1", title: "Middle line", hint: "All 5 in the second line"), Prize(id: "r2", title: "Bottom line", hint: "All 5 in the third line"),
        Prize(id: "f", title: "Full house", hint: "All 15 numbers"),
    ]
    static let teams = ["Yellow team", "Blue team", "Pink team", "Purple team"]
    static let teamGames = ["Tug of war", "Kids' race", "Lemon and spoon", "Musical chairs"]
    static func teamName(_ k: Int) -> String { teams.indices.contains(k) ? teams[k] : "Team \(k + 1)" }

    /// How many numbers are still missing for a prize. ticket = 27 places, 0 is empty.
    static func need(_ ticket: [Int], _ key: String, _ has: (Int) -> Bool) -> Int {
        if key == "e" { return max(0, 5 - ticket.filter { $0 > 0 && has($0) }.count) }
        if key == "f" { return ticket.filter { $0 > 0 && !has($0) }.count }
        let r = Int(key.dropFirst()) ?? 0
        return ticket.dropFirst(r * 9).prefix(9).filter { $0 > 0 && !has($0) }.count
    }
    /// The prize name offered to the host. The host can type another one.
    static func title(_ game: String) -> String {
        switch game {
        case "lucky": return "Lucky draw"
        case "tambola": return "Tambola"
        case "quiz": return "Live quiz"
        case "teams": return "Team maker"
        case "score": return "Scoreboard"
        default: return "Event games"
        }
    }
    static func nextPrize(_ done: Int) -> String { done < 3 ? ["3rd prize", "2nd prize", "1st prize"][done] : "Extra prize" }
    /// Time already gone in a question. A question that appears while the page is open always starts with the full time, so a phone with a wrong clock is not unfair.
    static func gone(startedAt: Int64, total: Int64, now: Int64, justOpened: Bool) -> Int64 {
        let x = now - startedAt
        return justOpened && x >= 0 && x <= total ? x : 0
    }
    static func questionError(_ q: String, _ o: [String]) -> String? {
        let t = o.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        if q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter the question" }
        if t.contains("") { return "Enter all 4 answers" }
        return Set(t).count < t.count ? "Two answers are the same. Change one." : nil
    }
    static func spoken(_ n: Int) -> String { n > 9 ? String(n).map { String($0) }.joined(separator: " ") + ". \(n)" : "Number \(n)" }
}

struct Lucky305 { struct Win { var no: Int, prize: String }; var won: [Win], at: Int64, can: Int, all: Int }
struct Tambola305 { var g: String, on: Bool, nums: [Int], wins: [String: Int] }
struct Quiz305 {
    var g: String, step: String, i: Int, of: Int, q: String, o: [String], startedAt: Int64, total: Int64, right: Int, counts: [Int], points: [Points305]
    var key: String { "\(g)_\(i)" }
}
struct Points305 { var no: Int, p: Int }
struct Team305: Identifiable { var k: Int, people: Int, ids: [Int]; var id: Int { k } }
struct Score305 {
    struct Row: Identifiable { var k: Int, s: Int; var id: Int { k } }
    struct Log { var game: String, k: Int, d: Int }
    var teams: [Row], log: [Log], end: Bool
}
struct Question305 { var q: String, o: [String], a: Int }

/// 3.0.9: the host called the members to a game.
struct Call305 { var game: String, at: Int64 }

struct Games305 {
    var lucky: Lucky305? = nil
    var tambola: Tambola305? = nil
    var quiz: Quiz305? = nil
    var teams: [Team305] = []
    var score: Score305? = nil; var ladiesOnly: Bool = false

    var call: Call305? = nil

    /// 3.0.9: the game that is going on now, or nil. A call counts for one hour, a question and a draw too.
    func playing(_ now: Int64) -> String? {
        func fresh(_ at: Int64) -> Bool { (-600_000...3_600_000).contains(now - at) }
        if let c = call, !c.game.isEmpty, fresh(c.at) {
            let over = c.game == "quiz" && quiz?.step == "end" && (quiz?.startedAt ?? 0) > c.at
            if !over { return c.game }
        }
        if let q = quiz, q.step != "end", fresh(q.startedAt) { return "quiz" }
        if let l = lucky, !l.won.isEmpty, fresh(l.at) { return "lucky" }
        return nil
    }

    private typealias M = [String: Any]
    private static func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
    private static func long(_ v: Any?) -> Int64 { (v as? NSNumber)?.int64Value ?? 0 }
    private static func ints(_ v: Any?) -> [Int] { (v as? [Any] ?? []).map { int($0) } }
    private static func str(_ v: Any?) -> String { v as? String ?? "" }

    static func from(_ m: [String: Any]?) -> Games305 {
        var g = Games305()
        if let l = m?["lucky"] as? M {
            g.lucky = Lucky305(won: (l["won"] as? [M] ?? []).map { Lucky305.Win(no: int($0["no"]), prize: str($0["p"])) }, at: long(l["at"]), can: int(l["n"]), all: int(l["of"]))
        }
        if let t = m?["tam"] as? M {
            g.tambola = Tambola305(g: str(t["g"]), on: str(t["st"]) == "on", nums: ints(t["nums"]), wins: (t["w"] as? M ?? [:]).mapValues { int($0) })
        }
        if let q = m?["quiz"] as? M {
            g.quiz = Quiz305(g: str(q["g"]), step: str(q["st"]), i: int(q["i"]), of: int(q["of"]), q: str(q["q"]), o: q["o"] as? [String] ?? [], startedAt: long(q["t0"]), total: max(long(q["ms"]), 1000),
                             right: (q["ok"] as? NSNumber)?.intValue ?? -1, counts: ints(q["cnt"]), points: (q["pts"] as? [M] ?? []).map { Points305(no: int($0["no"]), p: int($0["p"])) })
        }
        g.teams = (m?["teams"] as? [M] ?? []).map { Team305(k: int($0["k"]), people: int($0["p"]), ids: ints($0["ids"])) }
        if let s = m?["score"] as? M {
            g.score = Score305(teams: (s["t"] as? [M] ?? []).map { Score305.Row(k: int($0["k"]), s: int($0["s"])) },
                               log: (s["log"] as? [M] ?? []).map { Score305.Log(game: str($0["g"]), k: int($0["k"]), d: int($0["d"])) }, end: (s["end"] as? Bool) == true)
        }
        g.ladiesOnly = (m?["ladiesOnly"] as? Bool) == true
        if let c = m?["call"] as? M { g.call = Call305(game: str(c["g"]), at: long(c["at"])) }
        return g
    }
}
