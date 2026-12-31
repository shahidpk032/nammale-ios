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
struct KnowledgeLeaderboardView306: View {
    let lb: KnowledgeLeaderboard306?
    let loading: Bool
    let ml: Bool
    var limit: Int = 50
    @State private var boardTab = 0

    var body: some View {
        VStack(alignment: .leading, spacing: fit(10)) {
            HStack(spacing: fit(8)) {
                Pill(text: ml ? "വ്യക്തിഗതം" : "Individual", filled: boardTab == 0, expand: true) { boardTab = 0 }
                Pill(text: ml ? "തറവാട്" : "Tharavadu", filled: boardTab == 1, expand: true) { boardTab = 1 }
            }
            if loading && lb == nil {
                HStack { Spacer(); ProgressView().tint(.accentText); Spacer() }.padding(.vertical, fit(14))
            } else if boardTab == 0 {
                let rows = Array((lb?.individual ?? []).prefix(limit))
                if rows.isEmpty {
                    Note(ml ? "ആദ്യമായി കളിച്ചു പോയിന്റുകൾ നേടൂ!" : "Play the Knowledge Challenge to appear on the leaderboard.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, r in
                            let isMe = r.uid == Graph.uid
                            HStack(spacing: fit(10)) {
                                Text(idx == 0 ? "🥇" : idx == 1 ? "🥈" : idx == 2 ? "🥉" : "#\(idx + 1)")
                                    .font(.nt(size: idx < 3 ? 16 : 13, weight: .bold))
                                    .foregroundColor(.brandText)
                                    .frame(width: fit(32), alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.name + (isMe ? (ml ? " (നിങ്ങൾ)" : " (You)") : ""))
                                        .font(.nt(size: 14, weight: isMe ? .bold : .semibold))
                                        .foregroundColor(isMe ? .accentText : .ink)
                                        .lineLimit(1)
                                    if !r.tharavad.isEmpty {
                                        Text(r.tharavad).font(.nt(size: 11.5)).foregroundColor(.muted).lineLimit(1)
                                    }
                                }
                                Spacer(minLength: 4)
                                Text("\(nf(r.score)) pts")
                                    .font(.nt(size: 13.5, weight: .bold))
                                    .foregroundColor(.brandText)
                            }
                            .padding(.vertical, fit(8))
                            if idx < rows.count - 1 { Divider() }
                        }
                    }
                }
            } else {
                let rows = Array((lb?.tharavadu ?? []).prefix(limit))
                if rows.isEmpty {
                    Note(ml ? "തറവാട് റാങ്കിംഗ് ഉടൻ ലഭ്യമാകും." : "Add your Tharavadu in Profile and play to lift your family rank.")
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, t in
                            HStack(spacing: fit(10)) {
                                Text(idx == 0 ? "🥇" : idx == 1 ? "🥈" : idx == 2 ? "🥉" : "#\(idx + 1)")
                                    .font(.nt(size: idx < 3 ? 16 : 13, weight: .bold))
                                    .foregroundColor(.brandText)
                                    .frame(width: fit(32), alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t.name)
                                        .font(.nt(size: 14, weight: .semibold))
                                        .foregroundColor(.ink)
                                        .lineLimit(1)
                                    Text(ml ? "\(t.membersCount) അംഗങ്ങൾ" : "\(t.membersCount) \(t.membersCount == 1 ? "member" : "members")")
                                        .font(.nt(size: 11.5))
                                        .foregroundColor(.muted)
                                }
                                Spacer(minLength: 4)
                                Text("\(nf(t.totalScore)) pts")
                                    .font(.nt(size: 13.5, weight: .bold))
                                    .foregroundColor(.brandText)
                            }
                            .padding(.vertical, fit(8))
                            if idx < rows.count - 1 { Divider() }
                        }
                    }
                }
            }
        }
    }
}

/// Full Knowledge Challenge Screen (Play + Leaderboards, EN / മലയാളം, 5 lives, endless).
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
                    KnowledgeLeaderboardView306(lb: lb, loading: lbLoading, ml: ml, limit: 50)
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
            await loadBoard()
        }
    }
}
