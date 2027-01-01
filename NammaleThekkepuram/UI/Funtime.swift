import SwiftUI
import Combine

// =====================================================================================
// 2.0.7 Funtime (port of Android ui/Funtime.kt). Built only from the existing components (Screen, NtCard,
// GradientCard, Pill, ChipRow, PrimaryButton, SecondaryButton, TagChip, Heading, Note, Empty, Field) and the palette.
// =====================================================================================

private let correctBg = Color(argb: 0xFFDFF3E4)
private let correctFg = Color(argb: 0xFF1E6B34)
private func nf(_ v: Int) -> String {
    let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: v)) ?? "\(v)"
}
private func blockedUids() -> Set<String> { Set(Graph.local205.blockedNames().keys) }

/// Open Daily Quiz challenges (Home tile count + Funtime "Waiting for you")
@MainActor
final class FunInbox: ObservableObject {
    @Published var incoming = LiveList<Challenge>(FunRepo.shared.incomingQuery, map: FunRepo.mapChallenges)
    @Published var outgoing = LiveList<Challenge>(FunRepo.shared.outgoingQuery, map: FunRepo.mapChallenges)
    private var bag: [Any] = []
    init() {
        bag.append(incoming.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() })
        bag.append(outgoing.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() })
    }
    var me: String { Graph.uid ?? "" }
    // 2.4.2 #88: games removed, only Daily Quiz challenges remain
    var waiting: [Challenge] { let b = blockedUids(); return incoming.items.filter { $0.status == "open" && $0.game == Fun.quiz && !b.contains($0.from) } }
    var count: Int { waiting.count }
}

private struct EmojiCircle: View {
    let emoji: String, tint: Tint
    var size: CGFloat = 54
    var body: some View { Text(emoji).font(.nt(size: size * 0.44)).frame(width: size, height: size).background(Circle().fill(tint.color)) }
}

private struct RankRow: View {
    let i: Int, r: BoardRow, text: String, me: Bool
    var body: some View {
        HStack {
            Text("\(i + 1)").font(.nt(size: 13, weight: .bold)).foregroundColor(i < 3 ? .white : .brandText)
                .frame(width: fit(30), height: fit(30)).background(Circle().fill(i < 3 ? Color.indigo : Color.lavenderChip))
            Text(r.name.ifBlank("Member") + (me ? " (you)" : "")).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink).padding(.leading, fit(10))
            Spacer()
            Text(text).font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
        }
    }
}

private func playRoute(_ game: String, seed: Int, level: Int, ch: String) -> Route { .funQuiz(seed: seed, ch: ch) }   // 2.4.2: games removed

// ---------------------------------------------------------------------------------------------
// Funtime home
// ---------------------------------------------------------------------------------------------
struct FuntimeScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var ml = KnowledgeBank306.isMalayalam
    @State private var lb: KnowledgeLeaderboard306? = nil
    @State private var loading = true

    var body: some View {
        Screen("Funtime", onBack: { nav.back() }, subtitle: sectionSubtitle("funtime")) {
            GradientCard {
                Text(ml ? "ക്വിസ് ചാമ്പ്യൻ · എക്കാലത്തെയും" : "Quiz Champion · All Time")
                    .font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                let top = lb?.individual.first
                Text(lb == nil ? "…" : (top == nil ? (ml ? "ആദ്യത്തെയാളാകൂ!" : "Be the first!") : "🏆 " + top!.name))
                    .font(.nt(size: 24, weight: .bold)).foregroundColor(.white)
                Text(top != nil
                     ? (ml ? "\(nf(top!.score)) പോയിന്റുകൾ · ആജീവനാന്ത സ്കോർ" : "\(nf(top!.score)) pts · Lifelong total, never resets")
                     : (ml ? "വിജ്ഞാന ചലഞ്ച് കളിച്ച് പോയിന്റുകൾ നേടൂ." : "Play the Knowledge Challenge to earn lifelong points."))
                    .font(.nt(size: 12)).foregroundColor(.white.opacity(0.9))
            }

            NtCard {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ml ? "വിജ്ഞാന ചലഞ്ച്" : "Knowledge Challenge")
                            .font(.head(18)).foregroundColor(.brandText)
                        Text(ml ? "പരിധിയില്ലാത്ത ചോദ്യങ്ങൾ · 5 ജീവൻ · ടൈമറില്ല" : "Unlimited questions · 5 lives · No timer")
                            .font(.nt(size: 12.5)).foregroundColor(.muted)
                    }
                    Spacer(minLength: 4)
                    LangToggle306(ml: $ml)
                }

                FlowLayout {
                    ForEach(KnowledgeBank306.topics) { t in
                        TagChip("\(t.emoji) \(ml ? t.ml : t.en)")
                    }
                }

                HStack {
                    Text(ml ? "നിങ്ങളുടെ ആകെ പോയിന്റുകൾ" : "Your lifelong total")
                        .font(.nt(size: 13)).foregroundColor(.muted)
                    Spacer()
                    Text("\(nf(lb?.myTotal ?? 0)) pts")
                        .font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                }
                .padding(.top, fit(2))

                PrimaryButton(ml ? "വിജ്ഞാന ചലഞ്ച് കളിക്കുക" : "Play Knowledge Challenge") {
                    nav.go(.dailyQuiz)
                }
            }

            Heading(ml ? "ലീഡർബോർഡ്" : "Leaderboards")
            NtCard {
                KnowledgeLeaderboardView306(lb: lb, loading: loading, ml: ml, limit: 15)
            }
        }
        .task {
            loading = true
            lb = await KnowledgeApi306.leaderboard()
            loading = false
        }
    }
}

struct MemberPickerSheet: View {
    let title: String
    let onPick: (BoardRow) -> Void
    @Environment(\.dismiss) private var dismiss
    @State var all: [BoardRow]? = nil
    @State var q = ""
    var body: some View {
        let me = Graph.uid ?? ""
        let b = blockedUids()
        let list = (all ?? []).filter { $0.uid != me && !b.contains($0.uid) && (q.trimmed.isEmpty || $0.name.localizedCaseInsensitiveContains(q.trimmed)) }
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading(title)
                Field("Search by name", $q)
                if all == nil { ProgressView().tint(.accentText) }
                else if list.isEmpty { Note("No members found. Members appear here after they open Funtime.") }
                ForEach(list) { r in
                    Button { onPick(r); dismiss() } label: {
                        Text(r.name.ifBlank("Member")).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, fit(12)).padding(.horizontal, fit(6)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                SecondaryButton("Close") { dismiss() }
            }.padding(fit(16))
        }
        .background(Color.lavender.ignoresSafeArea())
        .task { all = await FunRepo.shared.players() }
    }
}

/// Result card shared by the quiz and the games: score, challenge a member or answer a challenge.
private struct ResultCard: View {
    let game: String, score: Int, scoreText: String, seed: Int, level: Int, ch: String
    var note: String? = nil
    var onAgain: (() -> Void)? = nil
    @State var picking = false
    @State var msg: String? = nil
    @State var answered = false
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            GradientCard {
                Text(ch.isEmpty ? "Well done!" : "Challenge finished").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                Text(scoreText).font(.nt(size: 30, weight: .bold)).foregroundColor(.white)
                if let n = note { Text(n).font(.nt(size: 12)).foregroundColor(.white.opacity(0.9)) }
            }
            if let m = msg { Note(m) }
            if ch.isEmpty { PrimaryButton("Challenge a member") { picking = true } }
            if let again = onAgain { SecondaryButton("Play again") { again() } }
        }
        .task(id: "\(ch)-\(score)") {
            if !ch.isEmpty && !answered {
                answered = await FunRepo.shared.answer(ch, score)
                msg = answered ? "Your score was sent to the challenger." : "Could not send your score."
            }
        }
        .sheet(isPresented: $picking) {
            MemberPickerSheet(title: "Challenge a member") { r in
                launch { msg = await FunRepo.shared.challenge(r, game: game, seed: seed, level: level, score: score) ?? "Challenge sent to \(r.name.ifBlank("the member"))." }
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Daily Quiz
// ---------------------------------------------------------------------------------------------
struct QuizScreen: View {
    @EnvironmentObject var nav: Nav
    let seedArg: Int, ch: String
    @State var qs: [QuizQ]? = nil
    @State var i = 0
    @State var picked = -1
    @State var score = 0
    @State var finished = false
    @State var saved: Bool? = nil
    private var day: Int64 { !ch.isEmpty && seedArg > 0 ? Int64(seedArg) : Fun.dayNum() }

    var body: some View {
        let local = FunRepo.shared.local
        let already = ch.isEmpty && local.quizDoneOn(day)
        Screen("Funtime · Daily Quiz", onBack: { nav.back() }) {
            if qs == nil { ProgressView().tint(.accentText) }
            else if qs!.isEmpty { Empty("The quiz could not be loaded. Please try again later.") }
            else if already && !finished {
                Note("Today's quiz is done. A new quiz comes at midnight (UAE time).")
                let s = local.quizScoreToday(day)
                ResultCard(game: Fun.quiz, score: s, scoreText: "\(s)/5", seed: Int(day), level: 0, ch: "", note: "🔥 \(local.streak)-day streak")
                SecondaryButton("Leaderboards") { nav.go(.funBoards) }
            } else if finished {
                ResultCard(game: Fun.quiz, score: score, scoreText: "\(score)/5", seed: Int(day), level: 0, ch: ch,
                           note: ch.isEmpty ? "🔥 \(local.streak)-day streak" + (saved == false ? " · score not saved (offline?)" : "") : nil)
            } else {
                let q = qs![i]
                HStack(spacing: fit(6)) {
                    TagChip("Question \(i + 1) of \(qs!.count)")
                    TagChip(QuizBank.catLabel(q.cat), bg: Tint.yellow.color.opacity(0.5))
                }
                NtCard { Text(q.q).font(.nt(size: 17, weight: .bold)).foregroundColor(.ink) }
                ForEach(q.o.indices, id: \.self) { k in
                    let bg: Color = picked < 0 ? .white : (k == q.a ? correctBg : (k == picked ? Color.urgentRed.opacity(0.12) : .white))
                    Button { if picked < 0 { picked = k; if k == q.a { score += 1 } } } label: {
                        Text(q.o[k]).font(.nt(size: 15, weight: .semibold)).foregroundColor(picked >= 0 && k == q.a ? correctFg : .brandText)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, fit(18)).padding(.vertical, fit(14))
                            .background(Capsule().fill(bg))
                    }.buttonStyle(.plain)
                }
                if picked >= 0 {
                    Text(picked == q.a ? "Correct! ✓" : "The answer is: \(q.o[q.a])").font(.nt(size: 15, weight: .semibold))
                        .foregroundColor(picked == q.a ? correctFg : .urgentRed)
                    PrimaryButton(i == qs!.count - 1 ? "See my score" : "Next") {
                        if i == qs!.count - 1 {
                            finished = true
                            if ch.isEmpty {
                                if !local.quizDoneOn(day) { local.recordQuiz(day, score) }
                                launch { saved = await FunRepo.shared.submitQuiz(score) }
                            }
                        } else { i += 1; picked = -1 }
                    }
                }
            }
        }
        .task { if qs == nil { qs = QuizBank.daily(await FunRepo.shared.loadQuestions(), day: day) } }
    }
}

// ---------------------------------------------------------------------------------------------
// Leaderboards (2.4.2 #88: "All time" Weekly Quiz board, never resets, + Daily Quiz this week)
// ---------------------------------------------------------------------------------------------
struct FunBoardsScreen: View {
    @EnvironmentObject var nav: Nav
    @State var tab = "All time"
    @State var life: [BoardRow]? = nil
    @State var lifeMine: (Int, Int) = (0, 0)
    @State var rows: [BoardRow]? = nil
    @State var mine: (Int, Int) = (0, 0)

    var body: some View {
        let me = Graph.uid ?? ""
        Screen("Funtime · Leaderboards", onBack: { nav.back() }) {
            ChipRow(options: ["All time", Fun.label(Fun.quiz)], selected: tab) { tab = $0 }
            if tab == "All time" {
                Note("Lifelong points from every Weekly Quiz (10 for each correct answer). Never resets.")
                NtCard {
                    if life == nil { ProgressView().tint(.accentText) }
                    else if life!.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                    ForEach(Array((life ?? []).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: nf(r.score) + " pts", me: r.uid == me) }
                    if lifeMine.1 > 0 && !(life ?? []).contains(where: { $0.uid == me }) {
                        RankRow(i: lifeMine.1 - 1, r: BoardRow(uid: me, name: Graph.me.fullName, score: lifeMine.0), text: nf(lifeMine.0) + " pts", me: true)
                    }
                }
            } else {
                NtCard {
                    if rows == nil { ProgressView().tint(.accentText) }
                    else if rows!.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                    ForEach(Array((rows ?? []).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: Fun.scoreText(Fun.quiz, r.score), me: r.uid == me) }
                    if mine.1 > 0 && !(rows ?? []).contains(where: { $0.uid == me }) {
                        RankRow(i: mine.1 - 1, r: BoardRow(uid: me, name: Graph.me.fullName, score: mine.0), text: Fun.scoreText(Fun.quiz, mine.0), me: true)
                    }
                }
                Note("Points = correct answers in the Daily Quiz this week.")
            }
        }
        .task(id: tab) {
            if tab == "All time" {
                if life == nil { life = await WeeklyQuiz.top(50) ?? []; lifeMine = await WeeklyQuiz.mine() }
            } else {
                rows = nil
                rows = await FunRepo.shared.topOnce(Fun.quiz, Fun.weekId(), 20)
                mine = await FunRepo.shared.mine(Fun.quiz, Fun.weekId())
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// 2.4.2 #88 Weekly Quiz: same look as the Daily Quiz. Each answer is checked by the Worker (no answers in the app).
// ---------------------------------------------------------------------------------------------
struct WeeklyQuizScreen: View {
    @EnvironmentObject var nav: Nav
    let topic: String
    @State var reload = 0
    @State var loaded = false
    @State var set: WqSet? = nil
    @State var i = 0
    @State var score = 0
    @State var total = 0
    @State var done = false
    @State var picked = -1
    @State var res: WqResult? = nil
    @State var busy = false
    @State var err: String? = nil

    var body: some View {
        let title = WeeklyQuiz.title(topic)
        Screen("Funtime · " + title + " Quiz", onBack: { nav.back() }) {
            if !loaded { ProgressView().tint(.accentText) }
            else if set == nil || set!.qs.isEmpty { Empty("This week's " + title + " quiz is not ready yet. Please check again soon.") }
            else if done {
                GradientCard {
                    Text("This week's " + title + " quiz").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                    Text("\(score) pts").font(.nt(size: 30, weight: .bold)).foregroundColor(.white)
                    Text("Lifelong total: " + nf(total) + " pts · new questions every Friday (UAE time)").font(.nt(size: 12)).foregroundColor(.white.opacity(0.9))
                }
                SecondaryButton("Leaderboards") { nav.go(.funBoards) }
            } else {
                let s = set!
                let q = s.qs[min(i, s.qs.count - 1)]
                HStack(spacing: fit(6)) {
                    TagChip("Question \(i + 1) of \(s.qs.count)")
                    TagChip(title, bg: Tint.yellow.color.opacity(0.5))
                }
                NtCard { Text(q.q).font(.nt(size: 17, weight: .bold)).foregroundColor(.ink) }
                ForEach(q.o.indices, id: \.self) { k in
                    let bg: Color = res == nil ? (k == picked ? .lavenderChip : .cardBg)
                        : (k == res!.correct ? correctBg : (k == picked ? Color.urgentRed.opacity(0.12) : .white))
                    Button { tap(k, s) } label: {
                        Text(q.o[k]).font(.nt(size: 15, weight: .semibold)).foregroundColor(res != nil && k == res!.correct ? correctFg : .brandText)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, fit(18)).padding(.vertical, fit(14))
                            .background(Capsule().fill(bg))
                    }.buttonStyle(.plain).disabled(picked >= 0 || busy)
                }
                if busy { ProgressView().tint(.accentText) }
                if let e = err { Note(e) }
                if let r = res {
                    Text(r.right ? "Correct! ✓" : "The answer is: " + (r.correct >= 0 && r.correct < q.o.count ? q.o[r.correct] : ""))
                        .font(.nt(size: 15, weight: .semibold)).foregroundColor(r.right ? correctFg : .urgentRed)
                    if !r.ref.isEmpty { Note("Reference: " + r.ref) }
                    if !r.note.isEmpty { Note("\u{201C}" + r.note + "\u{201D}") }
                    PrimaryButton(r.done ? "See my score" : "Next") {
                        if r.done { done = true } else { i += 1; picked = -1; res = nil }
                    }
                }
            }
        }
        .task(id: reload) {
            let s = await WeeklyQuiz.set(topic)
            let a = s == nil ? nil : await WeeklyQuiz.attempt(s!.weekId, topic)
            set = s; i = a?.picks.count ?? 0; score = a?.score ?? 0
            done = s != nil && (a?.done == true || i >= s!.qs.count)
            total = await WeeklyQuiz.mine().0
            picked = -1; res = nil; loaded = true
        }
    }

    private func tap(_ k: Int, _ s: WqSet) {
        guard picked < 0, !busy else { return }
        picked = k; busy = true; err = nil
        let idx = i
        launch {
            let x = await WeeklyQuiz.answer(topic, s.weekId, idx, k)
            busy = false
            if x == nil { picked = -1; err = "Could not send your answer. Please check your connection and try again." }
            else if !x!.ok && x!.stale { err = x!.error; reload += 1 }
            else if !x!.ok { picked = -1; if x!.next >= 0 { i = x!.next }; err = x!.error.isEmpty ? "Please try again." : x!.error }
            else { res = x; score = x!.score; total = x!.total }
        }
    }
}
