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
    var body: some View { Text(emoji).font(.system(size: size * 0.44)).frame(width: size, height: size).background(Circle().fill(tint.color)) }
}

private struct RankRow: View {
    let i: Int, r: BoardRow, text: String, me: Bool
    var body: some View {
        HStack {
            Text("\(i + 1)").font(.system(size: 13, weight: .bold)).foregroundColor(i < 3 ? .white : .indigo)
                .frame(width: 30, height: 30).background(Circle().fill(i < 3 ? Color.indigo : Color.lavenderChip))
            Text(r.name.ifBlank("Member") + (me ? " (you)" : "")).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink).padding(.leading, 10)
            Spacer()
            Text(text).font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
        }
    }
}

private func playRoute(_ game: String, seed: Int, level: Int, ch: String) -> Route { .funQuiz(seed: seed, ch: ch) }   // 2.4.2: games removed

// ---------------------------------------------------------------------------------------------
// Funtime home
// ---------------------------------------------------------------------------------------------
struct FuntimeScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var inbox = FunInbox()
    @State var champ: [BoardRow]? = nil
    @State var wq: [String: (WqSet?, Int)] = [:]
    private let repo = FunRepo.shared

    var body: some View {
        let me = Graph.uid ?? ""
        let local = repo.local
        let day = Fun.dayNum()
        let todayScore = local.quizScoreToday(day)
        Screen("Funtime", onBack: { nav.back() }, subtitle: sectionSubtitle("funtime")) {
            GradientCard {
                Text("Quiz champion (all time)").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                let top = champ?.first
                Text(champ == nil ? "…" : (top == nil ? "Be the first!" : "🏆 " + top!.name.ifBlank("Member")))
                    .font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                Text(top != nil ? "\(nf(top!.score)) points from the Weekly Quizzes · lifelong total, never resets"
                     : "Answer the Weekly Quizzes to earn points. Your lifelong total never resets.")
                    .font(.system(size: 12)).foregroundColor(.white.opacity(0.9))
            }

            if !inbox.waiting.isEmpty {
                Heading("Waiting for you")
                ForEach(inbox.waiting) { c in
                    NtCard {
                        HStack {
                            EmojiCircle(emoji: Fun.emoji(c.game), tint: .sky, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(c.fromName.ifBlank("A member")) challenged you").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                                Text("\(Fun.label(c.game)): beat " + (Fun.lowerWins(c.game) ? Fun.secs(c.fromScore) : nf(c.fromScore)))
                                    .font(.system(size: 13)).foregroundColor(.muted)
                            }.padding(.leading, 10)
                        }
                        HStack(spacing: 10) {
                            Pill(text: "Not now", filled: false, expand: true) { launch { await repo.decline(c.id) } }
                            Pill(text: "Play", filled: true, expand: true) { nav.go(playRoute(c.game, seed: c.seed, level: c.level, ch: c.id)) }
                        }
                    }
                }
            }

            Heading("Daily Quiz")
            NtCard(onClick: { nav.go(.funQuiz(seed: 0, ch: "")) }) {
                HStack {
                    EmojiCircle(emoji: "🧠", tint: .yellow)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("5 questions a day").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                        Text("UAE · Islamic · Kerala · General knowledge").font(.system(size: 12)).foregroundColor(.muted)
                    }.padding(.leading, 12)
                }
                HStack(spacing: 6) {
                    if todayScore >= 0 { TagChip("Today: \(todayScore)/5", bg: correctBg, fg: correctFg) } else { TagChip("New quiz today") }
                    if local.streak > 0 { TagChip("🔥 \(local.streak)-day streak") }
                }
            }

            // 2.4.2 #88 Weekly Quiz (replaces the games): same 2-column cards as the old games grid
            Heading("Weekly Quiz")
            let topics = WeeklyQuiz.topics
            let tints: [Tint] = [.pink, .sky, .yellow]
            ForEach([0, 2, 4], id: \.self) { k in
                HStack(spacing: 10) {
                    ForEach(k..<min(k + 2, topics.count), id: \.self) { j in
                        let t = topics[j]
                        NtCard(onClick: { nav.go(.funWq(t)) }) {
                            VStack(spacing: 2) {
                                EmojiCircle(emoji: WeeklyQuiz.emoji(t), tint: tints[j % 3])
                                Text(WeeklyQuiz.title(t)).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).padding(.top, 4)
                                let st = wq[t]
                                Text(st == nil ? "…" : st!.0 == nil ? "Coming Friday" : st!.1 >= 0 ? "Done · \(st!.1) pts" : "\(st!.0!.qs.count) questions")
                                    .font(.system(size: 12)).foregroundColor((st?.1 ?? -1) >= 0 ? correctFg : .muted).lineLimit(1)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    if k + 1 >= topics.count { Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
            Note("New questions every Friday (UAE time). 10 points for each correct answer, added to your lifelong total.")

            Heading("Leaderboards")
            NtCard(onClick: { nav.go(.funBoards) }) {
                if let c = champ, c.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                ForEach(Array((champ ?? []).prefix(3).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: "\(nf(r.score)) pts", me: r.uid == me) }
                Text("See all leaderboards").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
            }

            let sent = inbox.outgoing.items.filter { $0.status == "open" && $0.game == Fun.quiz }
            let results = Array(inbox.outgoing.items.filter { $0.status != "open" && $0.game == Fun.quiz }.sorted { $0.createdAt > $1.createdAt }.prefix(10))
                + Array(inbox.incoming.items.filter { $0.status == "done" && $0.game == Fun.quiz }.sorted { $0.createdAt > $1.createdAt }.prefix(10))
            if !results.isEmpty || !sent.isEmpty {
                Heading("Challenges")
                ForEach(sent) { c in NtCard { Text("\(Fun.label(c.game)) · waiting for \(c.toName.ifBlank("member"))").foregroundColor(.muted) } }
                ForEach(results) { c in
                    NtCard {
                        Text("\(Fun.label(c.game)) with \((c.from == me ? c.toName : c.fromName).ifBlank("a member"))")
                            .font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                        HStack(spacing: 6) {
                            if let w = c.winner {
                                if w.isEmpty { TagChip("Draw") }
                                else if w == me { TagChip("You won 🎉", bg: correctBg, fg: correctFg) }
                                else { TagChip("\((w == c.from ? c.fromName : c.toName).ifBlank("They")) won") }
                            } else { TagChip("Declined") }
                            Spacer()
                            Button("Remove") { launch { await repo.deleteChallenge(c.id) } }.font(.system(size: 12)).foregroundColor(.muted).padding(4)
                        }
                    }
                }
            }
        }
        .task {
            await repo.touchPlayer()
            champ = await WeeklyQuiz.top(3) ?? []
            var m: [String: (WqSet?, Int)] = [:]
            for t in WeeklyQuiz.topics {
                let set = await WeeklyQuiz.set(t)
                let a = set == nil ? nil : await WeeklyQuiz.attempt(set!.weekId, t)
                m[t] = (set, (set != nil && a != nil && (a!.done || a!.picks.count >= set!.qs.count)) ? a!.score : -1)
            }
            wq = m
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Pick a member (challenge / invite). Blocked members never show.
// ---------------------------------------------------------------------------------------------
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
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Heading(title)
                Field("Search by name", $q)
                if all == nil { ProgressView().tint(.violet) }
                else if list.isEmpty { Note("No members found. Members appear here after they open Funtime.") }
                ForEach(list) { r in
                    Button { onPick(r); dismiss() } label: {
                        Text(r.name.ifBlank("Member")).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12).padding(.horizontal, 6).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider().background(Color.line)
                }
                SecondaryButton("Close") { dismiss() }
            }.padding(20)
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
        VStack(alignment: .leading, spacing: 12) {
            GradientCard {
                Text(ch.isEmpty ? "Well done!" : "Challenge finished").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                Text(scoreText).font(.system(size: 30, weight: .bold)).foregroundColor(.white)
                if let n = note { Text(n).font(.system(size: 12)).foregroundColor(.white.opacity(0.9)) }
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
            if qs == nil { ProgressView().tint(.violet) }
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
                HStack(spacing: 6) {
                    TagChip("Question \(i + 1) of \(qs!.count)")
                    TagChip(QuizBank.catLabel(q.cat), bg: Tint.yellow.color.opacity(0.5))
                }
                NtCard { Text(q.q).font(.system(size: 17, weight: .bold)).foregroundColor(.ink) }
                ForEach(q.o.indices, id: \.self) { k in
                    let bg: Color = picked < 0 ? .white : (k == q.a ? correctBg : (k == picked ? Color.urgentRed.opacity(0.12) : .white))
                    Button { if picked < 0 { picked = k; if k == q.a { score += 1 } } } label: {
                        Text(q.o[k]).font(.system(size: 15, weight: .semibold)).foregroundColor(picked >= 0 && k == q.a ? correctFg : .indigo)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 14)
                            .background(Capsule().fill(bg))
                    }.buttonStyle(.plain)
                }
                if picked >= 0 {
                    Text(picked == q.a ? "Correct! ✓" : "The answer is: \(q.o[q.a])").font(.system(size: 15, weight: .semibold))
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
                    if life == nil { ProgressView().tint(.violet) }
                    else if life!.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                    ForEach(Array((life ?? []).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: nf(r.score) + " pts", me: r.uid == me) }
                    if lifeMine.1 > 0 && !(life ?? []).contains(where: { $0.uid == me }) {
                        Divider().background(Color.line)
                        RankRow(i: lifeMine.1 - 1, r: BoardRow(uid: me, name: Graph.me.fullName, score: lifeMine.0), text: nf(lifeMine.0) + " pts", me: true)
                    }
                }
            } else {
                NtCard {
                    if rows == nil { ProgressView().tint(.violet) }
                    else if rows!.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                    ForEach(Array((rows ?? []).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: Fun.scoreText(Fun.quiz, r.score), me: r.uid == me) }
                    if mine.1 > 0 && !(rows ?? []).contains(where: { $0.uid == me }) {
                        Divider().background(Color.line)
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
            if !loaded { ProgressView().tint(.violet) }
            else if set == nil || set!.qs.isEmpty { Empty("This week's " + title + " quiz is not ready yet. Please check again soon.") }
            else if done {
                GradientCard {
                    Text("This week's " + title + " quiz").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                    Text("\(score) pts").font(.system(size: 30, weight: .bold)).foregroundColor(.white)
                    Text("Lifelong total: " + nf(total) + " pts · new questions every Friday (UAE time)").font(.system(size: 12)).foregroundColor(.white.opacity(0.9))
                }
                SecondaryButton("Leaderboards") { nav.go(.funBoards) }
            } else {
                let s = set!
                let q = s.qs[min(i, s.qs.count - 1)]
                HStack(spacing: 6) {
                    TagChip("Question \(i + 1) of \(s.qs.count)")
                    TagChip(title, bg: Tint.yellow.color.opacity(0.5))
                }
                NtCard { Text(q.q).font(.system(size: 17, weight: .bold)).foregroundColor(.ink) }
                ForEach(q.o.indices, id: \.self) { k in
                    let bg: Color = res == nil ? (k == picked ? .lavenderChip : .white)
                        : (k == res!.correct ? correctBg : (k == picked ? Color.urgentRed.opacity(0.12) : .white))
                    Button { tap(k, s) } label: {
                        Text(q.o[k]).font(.system(size: 15, weight: .semibold)).foregroundColor(res != nil && k == res!.correct ? correctFg : .indigo)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 14)
                            .background(Capsule().fill(bg))
                    }.buttonStyle(.plain).disabled(picked >= 0 || busy)
                }
                if busy { ProgressView().tint(.violet) }
                if let e = err { Note(e) }
                if let r = res {
                    Text(r.right ? "Correct! ✓" : "The answer is: " + (r.correct >= 0 && r.correct < q.o.count ? q.o[r.correct] : ""))
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(r.right ? correctFg : .urgentRed)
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
