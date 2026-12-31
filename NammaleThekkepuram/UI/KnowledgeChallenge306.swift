import SwiftUI

private func nf(_ v: Int) -> String { NumberFormatter.localizedString(from: NSNumber(value: v), number: .decimal) }
import FirebaseAuth

// 3.0.6: Single endless Knowledge Challenge (no 60s timer, no 10-question cap, 5 lives, EN | മലയാളം toggle,
// strictly authentic explanations, Individual + Tharavadu leaderboards preserving all existing quizBoard points).

struct KnowledgeIndRow306: Identifiable, Hashable {
    let uid: String
    let name: String
    let tharavad: String
    let score: Int
    var id: String { uid }
}

struct KnowledgeTharRow306: Identifiable, Hashable {
    let name: String
    let totalScore: Int
    let membersCount: Int
    var id: String { name }
}

struct KnowledgeLeaderboard306 {
    let individual: [KnowledgeIndRow306]
    let tharavadu: [KnowledgeTharRow306]
    let myTotal: Int
    let myRank: Int
}

enum KnowledgeApi306 {
    private static let base = "https://nammale-live-rates.mshahid.workers.dev"

    private static func token() async -> String? {
        try? await Auth.auth().currentUser?.getIDToken()
    }

    static func leaderboard() async -> KnowledgeLeaderboard306 {
        if let tok = await token(), let url = URL(string: base + "/v306/quiz-leaderboard") {
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 10
            req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
            if let (data, resp) = try? await URLSession.shared.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               (obj["ok"] as? Bool) == true {
                let ind = (obj["individual"] as? [[String: Any]] ?? []).map { m in
                    KnowledgeIndRow306(
                        uid: (m["uid"] as? String) ?? "",
                        name: ((m["name"] as? String) ?? "").ifBlank("Member"),
                        tharavad: (m["tharavad"] as? String) ?? "",
                        score: (m["score"] as? NSNumber)?.intValue ?? 0
                    )
                }.filter { $0.score > 0 }
                let th = (obj["tharavadu"] as? [[String: Any]] ?? []).map { m in
                    KnowledgeTharRow306(
                        name: (m["name"] as? String) ?? "",
                        totalScore: (m["totalScore"] as? NSNumber)?.intValue ?? 0,
                        membersCount: (m["membersCount"] as? NSNumber)?.intValue ?? 0
                    )
                }.filter { !$0.name.isEmpty && $0.totalScore > 0 }
                return KnowledgeLeaderboard306(
                    individual: ind,
                    tharavadu: th,
                    myTotal: (obj["myTotal"] as? NSNumber)?.intValue ?? 0,
                    myRank: (obj["myRank"] as? NSNumber)?.intValue ?? 0
                )
            }
        }
        // Fallback to existing lifelong quizBoard so existing points are always visible
        let rows = (await WeeklyQuiz.top(50)) ?? []
        let mine = await WeeklyQuiz.mine()
        let ind = rows.map { KnowledgeIndRow306(uid: $0.uid, name: $0.name.ifBlank("Member"), tharavad: "", score: $0.score) }
        return KnowledgeLeaderboard306(individual: ind, tharavadu: [], myTotal: mine.0, myRank: mine.1)
    }

    static func recordCorrect(questionId: String) async -> Int? {
        guard let tok = await token(), let url = URL(string: base + "/v306/quiz-score") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["questionId": questionId, "delta": 10])
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (obj["ok"] as? Bool) == true else { return nil }
        return (obj["total"] as? NSNumber)?.intValue
    }
}

/// Sleek EN | മലയാളം toggle pill used on Funtime and Knowledge Challenge.
struct LangToggle306: View {
    @Binding var ml: Bool

    var body: some View {
        HStack(spacing: 2) {
            pill("EN", active: !ml) { ml = false; KnowledgeBank306.isMalayalam = false }
            pill("മലയാളം", active: ml) { ml = true; KnowledgeBank306.isMalayalam = true }
        }
        .padding(3)
        .background(Capsule().fill(Color.lavenderChip))
    }

    private func pill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.nt(size: 11.5, weight: .bold))
                .foregroundColor(active ? .white : .brandText)
                .padding(.horizontal, fit(10))
                .padding(.vertical, fit(5))
                .background(Capsule().fill(active ? Color.indigo : Color.clear))
        }
        .buttonStyle(.plain)
    }
}

/// Home banner replacing Daily 60-Second Challenge.
struct KnowledgeChallengeHomeCard306: View {
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: fit(10)) {
                ZStack {
                    Circle().fill(Color.white.opacity(0.16)).frame(width: fit(36), height: fit(36))
                    Image(systemName: "trophy.fill")
                        .font(.system(size: fit(17)))
                        .foregroundColor(Color(argb: 0xFFFDD95E))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Knowledge Challenge")
                        .font(.head(14))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("Unlimited questions · 5 lives · Authentic Islamic, Thekkepuram & World")
                        .font(.nt(size: 11))
                        .foregroundColor(.white.opacity(0.86))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("Play")
                    .font(.nt(size: 12, weight: .bold))
                    .foregroundColor(Color(argb: 0xFF3E187C))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(.horizontal, fit(14))
                    .padding(.vertical, fit(6))
                    .background(Capsule().fill(Color(argb: 0xFFFDD95E)))
                    .layoutPriority(2)
            }
            .padding(.horizontal, fit(12))
            .padding(.vertical, fit(10))
            .background(BrandGloss(light: Color(argb: 0xFFFDD95E)))
        }
        .buttonStyle(PressStyle320())
    }
}

/// Reusable Individual / Tharavadu Leaderboard card for both Funtime and Knowledge Challenge.
private func kcInitials307(_ name: String) -> String {
    let parts = name.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    if parts.isEmpty { return "M" }
    if parts.count == 1 { return String(parts[0].prefix(2)).uppercased() }
    return (String(parts[0].prefix(1)) + String(parts[1].prefix(1))).uppercased()
}

private struct PodiumCard307: View {
    let rank: Int
    let name: String
    let subtitle: String
    let scoreText: String
    let elevated: Bool

    private var topBg: Color {
        rank == 1 ? Color(red: 1.0, green: 222/255, blue: 89/255) :
        rank == 2 ? Color(red: 217/255, green: 222/255, blue: 232/255) :
                    Color(red: 231/255, green: 194/255, blue: 158/255)
    }
    private var cardBg: Color {
        rank == 1 ? Color(red: 1.0, green: 251/255, blue: 234/255) :
        rank == 2 ? Color(red: 246/255, green: 247/255, blue: 251/255) :
                    Color(red: 1.0, green: 246/255, blue: 238/255)
    }
    private var borderCol: Color {
        rank == 1 ? Color(red: 245/255, green: 197/255, blue: 24/255) :
        rank == 2 ? Color(red: 203/255, green: 210/255, blue: 225/255) :
                    Color(red: 223/255, green: 176/255, blue: 134/255)
    }
    private var ringCol: Color {
        rank == 1 ? Color(red: 230/255, green: 168/255, blue: 0) :
        rank == 2 ? Color(red: 140/255, green: 150/255, blue: 170/255) :
                    Color(red: 184/255, green: 115/255, blue: 51/255)
    }
    private var pillBg: Color {
        rank == 1 ? Color(red: 62/255, green: 16/255, blue: 140/255) :
        rank == 2 ? Color(red: 232/255, green: 236/255, blue: 244/255) :
                    Color(red: 245/255, green: 227/255, blue: 211/255)
    }
    private var pillText: Color {
        rank == 1 ? Color(red: 1.0, green: 222/255, blue: 89/255) :
        rank == 2 ? Color(red: 32/255, green: 2/255, blue: 90/255) :
                    Color(red: 122/255, green: 68/255, blue: 25/255)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(rank == 1 ? "👑 CHAMPION" : "#\(rank)")
                .font(.nt(size: rank == 1 ? 10 : 11, weight: .heavy))
                .foregroundColor(Color(red: 32/255, green: 2/255, blue: 90/255))
                .frame(maxWidth: .infinity)
                .padding(.vertical, elevated ? 6 : 5)
                .background(topBg)

            VStack(spacing: 5) {
                ZStack(alignment: .bottom) {
                    Circle()
                        .fill(Color.white)
                        .frame(width: elevated ? 54 : 46, height: elevated ? 54 : 46)
                        .overlay(
                            Circle()
                                .fill(topBg.opacity(0.45))
                                .padding(3)
                                .overlay(
                                    Text(kcInitials307(name))
                                        .font(.nt(size: elevated ? 16 : 14, weight: .heavy))
                                        .foregroundColor(Color(red: 32/255, green: 2/255, blue: 90/255))
                                )
                        )
                    Text("#\(rank)")
                        .font(.nt(size: 10, weight: .bold))
                        .foregroundColor(rank == 1 ? Color(red: 1.0, green: 222/255, blue: 89/255) : .white)
                        .padding(.horizontal, 7).padding(.vertical, 1)
                        .background(rank == 1 ? Color(red: 32/255, green: 2/255, blue: 90/255) : ringCol)
                        .clipShape(Capsule())
                        .offset(y: 4)
                }
                .padding(.bottom, 4)

                Text(name)
                    .font(.nt(size: 12, weight: .bold))
                    .foregroundColor(Color(red: 28/255, green: 21/255, blue: 48/255))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.nt(size: 10))
                        .foregroundColor(.muted)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }

                Text(scoreText)
                    .font(.nt(size: 12, weight: .heavy))
                    .foregroundColor(pillText)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 6).padding(.vertical, 5)
                    .background(pillBg)
                    .clipShape(Capsule())
            }
            .padding(.horizontal, 8).padding(.vertical, 10)
        }
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(borderCol, lineWidth: elevated ? 2 : 1.2))
        .shadow(color: .black.opacity(elevated ? 0.10 : 0.04), radius: elevated ? 8 : 3, y: 3)
        .padding(.top, elevated ? 0 : 18)
        .frame(maxWidth: .infinity)
    }
}

struct KnowledgeLeaderboardView306: View {
    let lb: KnowledgeLeaderboard306?
    let loading: Bool
    let ml: Bool
    var limit: Int = 50
    var onPlayClick: (() -> Void)? = nil
    @State private var boardTab = 0

    var body: some View {
        let meUid = Graph.uid ?? ""
        let myTharavadu = (Graph.me?.houseName ?? "").trimmed
        let myScore = lb?.myTotal ?? 0
        let myRank = lb?.myRank ?? 0
        let thList = lb?.tharavadu ?? []
        let myThIdx = myTharavadu.isEmpty ? nil : thList.firstIndex(where: { $0.name.caseInsensitiveCompare(myTharavadu) == .orderedSame })
        let myThEntry = myThIdx.map { thList[$0] }

        VStack(alignment: .leading, spacing: fit(14)) {
            // Bold Royal-Purple Personal Scoreboard Hero Card
            VStack(alignment: .leading, spacing: fit(12)) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ml ? "നിങ്ങളുടെ സ്കോർബോർഡ്" : "YOUR SCOREBOARD")
                            .font(.nt(size: 11, weight: .heavy))
                            .foregroundColor(Color(red: 247/255, green: 202/255, blue: 85/255))
                            .tracking(0.8)
                        HStack(alignment: .lastTextBaseline, spacing: 6) {
                            Text("\(myScore)").font(.nt(size: 36, weight: .heavy)).foregroundColor(.white)
                            Text("pts").font(.nt(size: 16, weight: .bold)).foregroundColor(.white.opacity(0.9))
                        }
                        Text(ml ? "ആകെ സ്കോർ" : "Lifelong Score")
                            .font(.nt(size: 12)).foregroundColor(.white.opacity(0.8))
                    }
                    Spacer()
                    Text("🏆").font(.system(size: 38))
                    Spacer()
                    if let onPlay = onPlayClick {
                        Button(action: onPlay) {
                            Text(ml ? "കളിക്കാം →" : "Play now →")
                                .font(.nt(size: 13, weight: .heavy))
                                .foregroundColor(Color(red: 32/255, green: 2/255, blue: 90/255))
                                .padding(.horizontal, 16).padding(.vertical, 10)
                                .background(Color(red: 247/255, green: 202/255, blue: 85/255))
                                .clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ml ? "റാങ്ക്" : "Rank").font(.nt(size: 11)).foregroundColor(.white.opacity(0.72))
                        Text(myRank > 0 ? "#\(myRank)" : "—").font(.nt(size: 14, weight: .bold)).foregroundColor(.white)
                    }
                    Rectangle().fill(Color.white.opacity(0.22)).frame(width: 1, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ml ? "തറവാട്" : "Tharavadu").font(.nt(size: 11)).foregroundColor(.white.opacity(0.72))
                        Text(myTharavadu.isEmpty ? (ml ? "പ്രൊഫൈലിൽ ചേർക്കുക" : "Add in Profile") : myTharavadu)
                            .font(.nt(size: 13, weight: .bold)).foregroundColor(.white).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if let idx = myThIdx, let entry = myThEntry {
                        Text("#\(idx + 1) · \(entry.totalScore) pts")
                            .font(.nt(size: 11, weight: .heavy))
                            .foregroundColor(Color(red: 247/255, green: 202/255, blue: 85/255))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Color(red: 247/255, green: 202/255, blue: 85/255).opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.black.opacity(0.22))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(fit(18))
            .background(LinearGradient(colors: [Color(red: 32/255, green: 2/255, blue: 90/255), Color(red: 80/255, green: 19/255, blue: 158/255)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius: 22))

            // Individual | Tharavadu Pill Switcher
            HStack(spacing: 4) {
                ForEach([(0, ml ? "👤 വ്യക്തിഗതം" : "👤 Individual"), (1, ml ? "👥 തറവാട്" : "👥 Tharavadu")], id: \.0) { idx, lbl in
                    let active = boardTab == idx
                    Button { boardTab = idx } label: {
                        Text(lbl)
                            .font(.nt(size: 13, weight: .bold))
                            .foregroundColor(active ? .white : Color(red: 32/255, green: 2/255, blue: 90/255))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(
                                Group {
                                    if active {
                                        LinearGradient(colors: [Color(red: 32/255, green: 2/255, blue: 90/255), Color(red: 80/255, green: 19/255, blue: 158/255)], startPoint: .leading, endPoint: .trailing)
                                    } else {
                                        Color.clear
                                    }
                                }
                            )
                            .clipShape(Capsule())
                    }.buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Color.white)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color(red: 230/255, green: 222/255, blue: 247/255), lineWidth: 1))

            if loading && lb == nil {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(.vertical, 24)
            } else if boardTab == 0 {
                let rows = Array((lb?.individual ?? []).prefix(limit))
                if rows.isEmpty {
                    Note(ml ? "ആദ്യമായി കളിച്ചു പോയിന്റുകൾ നേടൂ!" : "Play the Knowledge Challenge to appear on the leaderboard.")
                } else {
                    if let r1 = rows.first {
                        HStack(alignment: .bottom, spacing: 8) {
                            if rows.count > 1 {
                                PodiumCard307(rank: 2, name: rows[1].name, subtitle: rows[1].tharavad, scoreText: "\(rows[1].score) pts", elevated: false)
                            } else { Spacer().frame(maxWidth: .infinity) }
                            PodiumCard307(rank: 1, name: r1.name, subtitle: r1.tharavad, scoreText: "\(r1.score) pts", elevated: true)
                            if rows.count > 2 {
                                PodiumCard307(rank: 3, name: rows[2].name, subtitle: rows[2].tharavad, scoreText: "\(rows[2].score) pts", elevated: false)
                            } else { Spacer().frame(maxWidth: .infinity) }
                        }
                    }
                    ForEach(Array(rows.dropFirst(3).enumerated()), id: \.element.id) { offset, r in
                        let rank = offset + 4
                        let isMe = r.uid == meUid
                        HStack(spacing: 12) {
                            Text("#\(rank)")
                                .font(.nt(size: 12, weight: .heavy)).foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(Color(red: 32/255, green: 2/255, blue: 90/255))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name + (isMe ? (ml ? " (നിങ്ങൾ)" : " (You)") : ""))
                                    .font(.nt(size: 14, weight: .bold))
                                    .foregroundColor(Color(red: 28/255, green: 21/255, blue: 48/255))
                                    .lineLimit(1)
                                if !r.tharavad.isEmpty {
                                    Text(r.tharavad).font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1)
                                }
                            }
                            Spacer()
                            Text("\(r.score) pts")
                                .font(.nt(size: 13, weight: .heavy))
                                .foregroundColor(Color(red: 62/255, green: 16/255, blue: 140/255))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color(red: 241/255, green: 233/255, blue: 255/255))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 11)
                        .background(isMe ? Color(red: 243/255, green: 236/255, blue: 255/255) : Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(isMe ? Color(red: 80/255, green: 19/255, blue: 158/255) : Color(red: 234/255, green: 228/255, blue: 246/255), lineWidth: isMe ? 1.5 : 1))
                    }
                }
            } else {
                let rows = Array(thList.prefix(limit))
                if rows.isEmpty {
                    Note(ml ? "തറവാട് റാങ്കിംഗ് ഉടൻ ലഭ്യമാകും." : "Add your Tharavadu in Profile and play to lift your family rank.")
                } else {
                    let mLbl: (Int) -> String = { c in ml ? "\(c) അംഗങ്ങൾ" : "\(c) \(c == 1 ? "member" : "members")" }
                    if let t1 = rows.first {
                        HStack(alignment: .bottom, spacing: 8) {
                            if rows.count > 1 {
                                PodiumCard307(rank: 2, name: rows[1].name, subtitle: mLbl(rows[1].membersCount), scoreText: "\(rows[1].totalScore) pts", elevated: false)
                            } else { Spacer().frame(maxWidth: .infinity) }
                            PodiumCard307(rank: 1, name: t1.name, subtitle: mLbl(t1.membersCount), scoreText: "\(t1.totalScore) pts", elevated: true)
                            if rows.count > 2 {
                                PodiumCard307(rank: 3, name: rows[2].name, subtitle: mLbl(rows[2].membersCount), scoreText: "\(rows[2].totalScore) pts", elevated: false)
                            } else { Spacer().frame(maxWidth: .infinity) }
                        }
                    }
                    ForEach(Array(rows.dropFirst(3).enumerated()), id: \.element.id) { offset, t in
                        let rank = offset + 4
                        let isMine = !myTharavadu.isEmpty && t.name.caseInsensitiveCompare(myTharavadu) == .orderedSame
                        HStack(spacing: 12) {
                            Text("#\(rank)")
                                .font(.nt(size: 12, weight: .heavy)).foregroundColor(.white)
                                .frame(width: 36, height: 36)
                                .background(Color(red: 32/255, green: 2/255, blue: 90/255))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name)
                                    .font(.nt(size: 14, weight: .bold))
                                    .foregroundColor(Color(red: 28/255, green: 21/255, blue: 48/255))
                                    .lineLimit(1)
                                Text(mLbl(t.membersCount)).font(.nt(size: 12)).foregroundColor(.muted)
                            }
                            Spacer()
                            Text("\(t.totalScore) pts")
                                .font(.nt(size: 13, weight: .heavy))
                                .foregroundColor(Color(red: 62/255, green: 16/255, blue: 140/255))
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color(red: 241/255, green: 233/255, blue: 255/255))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 11)
                        .background(isMine ? Color(red: 243/255, green: 236/255, blue: 255/255) : Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(isMine ? Color(red: 80/255, green: 19/255, blue: 158/255) : Color(red: 234/255, green: 228/255, blue: 246/255), lineWidth: isMine ? 1.5 : 1))
                    }
                }
            }
            Spacer().frame(height: 112)
        }
    }
}

struct KnowledgeChallengeScreen306: View {
    @EnvironmentObject var nav: Nav
    @State private var ml = KnowledgeBank306.isMalayalam
    @State private var tab = 0   // 0 = Play, 1 = Leaderboards
    @State private var lb: KnowledgeLeaderboard306? = nil
    @State private var lbLoading = true

    @State private var deck: [KnowledgeQ306] = []
    @State private var sessionSeen: Set<String> = []
    @State private var qNum = 1
    @State private var lives = 5
    @State private var runScore = 0
    @State private var runCorrect = 0
    @State private var lifelongTotal = 0
    @State private var picked: Int? = nil
    @State private var gameOver = false

    private var current: KnowledgeQ306? { deck.first }

    private func startFreshRun() {
        sessionSeen.removeAll()
        deck = KnowledgeBank306.nextDeck(excluding: sessionSeen)
        qNum = 1
        lives = 5
        runScore = 0
        runCorrect = 0
        picked = nil
        gameOver = false
    }

    private func loadBoard() async {
        lbLoading = true
        let res = await KnowledgeApi306.leaderboard()
        lb = res
        if res.myTotal > lifelongTotal { lifelongTotal = res.myTotal }
        lbLoading = false
    }

    private func choose(_ idx: Int) {
        guard picked == nil, let q = current else { return }
        picked = idx
        sessionSeen.insert(q.id)
        KnowledgeBank306.markAnswered(q.id)
        if idx == q.correct {
            runScore += 10
            runCorrect += 1
            lifelongTotal += 10
            Task {
                if let updated = await KnowledgeApi306.recordCorrect(questionId: q.id) {
                    lifelongTotal = max(lifelongTotal, updated)
                }
            }
        } else {
            lives = max(0, lives - 1)
        }
    }

    private func advance() {
        if lives <= 0 {
            gameOver = true
            Task { await loadBoard() }
            return
        }
        picked = nil
        qNum += 1
        if !deck.isEmpty { deck.removeFirst() }
        if deck.isEmpty {
            deck = KnowledgeBank306.nextDeck(excluding: sessionSeen)
        }
    }

    var body: some View {
        Screen(ml ? "വിജ്ഞാന ചലഞ്ച്" : "Knowledge Challenge", onBack: { nav.back() }) {
            HStack {
                HStack(spacing: fit(6)) {
                    Pill(text: ml ? "കളിക്കുക" : "Play", filled: tab == 0) { tab = 0 }
                    Pill(text: ml ? "ലീഡർബോർഡ്" : "Leaderboards", filled: tab == 1) {
                        tab = 1
                        Task { await loadBoard() }
                    }
                }
                Spacer(minLength: 4)
                LangToggle306(ml: $ml)
            }

            if tab == 1 {
                NtCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ml ? "നിങ്ങളുടെ ആകെ പോയിന്റുകൾ" : "Your lifelong total")
                                .font(.nt(size: 12)).foregroundColor(.muted)
                            Text("\(nf(lifelongTotal)) pts")
                                .font(.head(22)).foregroundColor(.brandText)
                        }
                        Spacer()
                        if let r = lb?.myRank, r > 0 {
                            TagChip(ml ? "റാങ്ക് #\(r)" : "Rank #\(r)")
                        }
                    }
                }
                NtCard {
                    KnowledgeLeaderboardView306(lb: lb, loading: lbLoading, ml: ml, limit: 50) { tab = 0; if gameOver { startFreshRun() } }
                }
            } else if gameOver {
                GradientCard {
                    Text(ml ? "റൗണ്ട് പൂർത്തിയായി" : "Run Complete")
                        .font(.nt(size: 13, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                    Text("+\(nf(runScore)) pts")
                        .font(.head(32)).foregroundColor(.white)
                    Text(ml
                         ? "\(runCorrect) ശരിയുത്തരങ്ങൾ · ആകെ പോയിന്റുകൾ: \(nf(lifelongTotal))"
                         : "\(runCorrect) correct answers · Lifelong total: \(nf(lifelongTotal)) pts")
                        .font(.nt(size: 13)).foregroundColor(.white.opacity(0.92))
                }
                HStack(spacing: fit(10)) {
                    PrimaryButton(ml ? "വീണ്ടും കളിക്കുക" : "Play Again") { startFreshRun() }
                    SecondaryButton(ml ? "ലീഡർബോർഡ്" : "Leaderboards") {
                        tab = 1
                        Task { await loadBoard() }
                    }
                }
            } else if let q = current {
                // Status row: 5 hearts + score & question counter
                NtCard {
                    HStack(spacing: fit(8)) {
                        HStack(spacing: fit(3)) {
                            ForEach(0..<5, id: \.self) { i in
                                Image(systemName: i < lives ? "heart.fill" : "heart")
                                    .font(.system(size: fit(15)))
                                    .foregroundColor(i < lives ? Color(argb: 0xFFE53935) : Color.muted.opacity(0.35))
                            }
                        }
                        Text("\(lives)/5")
                            .font(.nt(size: 12, weight: .bold))
                            .foregroundColor(.ink)
                        Spacer()
                        Text("\(nf(lifelongTotal)) pts · Q\(qNum)")
                            .font(.nt(size: 12.5, weight: .bold))
                            .foregroundColor(.brandText)
                            .padding(.horizontal, fit(10))
                            .padding(.vertical, fit(4))
                            .background(Capsule().fill(Color.lavenderChip))
                    }
                }

                // Question card
                NtCard {
                    TagChip(KnowledgeBank306.topicTitle(q.topic, ml: ml))
                    Text(ml ? q.qMl : q.qEn)
                        .font(.head(17))
                        .foregroundColor(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, fit(4))

                    let opts = ml ? q.optsMl : q.optsEn
                    VStack(spacing: fit(8)) {
                        ForEach(opts.indices, id: \.self) { i in
                            let answered = picked != nil
                            let isRight = answered && i == q.correct
                            let isWrong = answered && picked == i && i != q.correct
                            let bg: Color = isRight ? Color(argb: 0xFFE8F7EE) : isWrong ? Color(argb: 0xFFFBE3E3) : .soft
                            let border: Color = isRight ? Color(argb: 0xFF2A9458) : isWrong ? Color(argb: 0xFFD93025) : .line
                            let fg: Color = isRight ? Color(argb: 0xFF14532D) : isWrong ? Color(argb: 0xFF8E1919) : .ink

                            Button { choose(i) } label: {
                                HStack(spacing: fit(10)) {
                                    Text(["A", "B", "C", "D"][i])
                                        .font(.nt(size: 12.5, weight: .bold))
                                        .foregroundColor(isRight ? .white : isWrong ? .white : .brandText)
                                        .frame(width: fit(26), height: fit(26))
                                        .background(Circle().fill(isRight ? Color(argb: 0xFF2A9458) : isWrong ? Color(argb: 0xFFD93025) : Color.lavenderChip))
                                    Text(opts[i])
                                        .font(.nt(size: 14.5, weight: .semibold))
                                        .foregroundColor(fg)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 4)
                                    if isRight { Image(systemName: "checkmark.circle.fill").foregroundColor(Color(argb: 0xFF2A9458)) }
                                    if isWrong { Image(systemName: "xmark.circle.fill").foregroundColor(Color(argb: 0xFFD93025)) }
                                }
                                .padding(.horizontal, fit(12))
                                .padding(.vertical, fit(11))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: fit(12)).fill(bg))
                                .overlay(RoundedRectangle(cornerRadius: fit(12)).strokeBorder(border, lineWidth: (isRight || isWrong) ? 1.5 : 1))
                            }
                            .buttonStyle(.plain)
                            .disabled(answered)
                        }
                    }
                    .padding(.top, fit(4))
                }

                // Warm-cream "Did You Know?" explanation card after answering
                if let p = picked {
                    let right = p == q.correct
                    VStack(alignment: .leading, spacing: fit(6)) {
                        HStack {
                            Text(right
                                 ? (ml ? "✅ ശരിയുത്തരം! +10 പോയിന്റ്" : "✅ Correct! +10 pts")
                                 : (ml ? "❌ തെറ്റായ ഉത്തരം · \(lives) ജീവൻ ബാക്കി" : "❌ Not quite · \(lives) \(lives == 1 ? "life" : "lives") left"))
                                .font(.nt(size: 13.5, weight: .bold))
                                .foregroundColor(right ? Color(argb: 0xFF14532D) : Color(argb: 0xFF8E1919))
                            Spacer()
                        }
                        Text(ml ? "നിങ്ങൾക്കറിയാമോ?" : "Did You Know?")
                            .font(.head(14))
                            .foregroundColor(Color(argb: 0xFF5C3D00))
                        Text(ml ? q.expMl : q.expEn)
                            .font(.nt(size: 13.5))
                            .foregroundColor(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(q.source)
                            .font(.nt(size: 11.5, weight: .semibold))
                            .foregroundColor(.muted)
                    }
                    .padding(fit(14))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: Corner.card).fill(Color(argb: 0xFFFFF8E7)))
                    .overlay(RoundedRectangle(cornerRadius: Corner.card).strokeBorder(Color(argb: 0xFFE6C87A), lineWidth: 1))

                    PrimaryButton(lives <= 0
                                  ? (ml ? "ഫലം കാണുക" : "See Results")
                                  : (ml ? "അടുത്ത ചോദ്യം →" : "Next Question →")) {
                        advance()
                    }
                }
            }
        }
        .task {
            if deck.isEmpty { startFreshRun() }
            Task {
                let added = await KnowledgeBank306.refreshRemote()
                if added > 0 && picked == nil && !gameOver {
                    await MainActor.run { deck = KnowledgeBank306.nextDeck(excluding: sessionSeen) }
                }
            }
            await loadBoard()
        }
    }
}
