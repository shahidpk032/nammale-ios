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

/// Open challenges, Tic-Tac-Toe invitations and "your move" games (Home tile count + Funtime "Waiting for you")
@MainActor
final class FunInbox: ObservableObject {
    @Published var incoming = LiveList<Challenge>(FunRepo.shared.incomingQuery, map: FunRepo.mapChallenges)
    @Published var outgoing = LiveList<Challenge>(FunRepo.shared.outgoingQuery, map: FunRepo.mapChallenges)
    @Published var games = LiveList<TttGame>(FunRepo.shared.gamesQuery, map: FunRepo.mapGames)
    private var bag: [Any] = []
    init() {
        bag.append(incoming.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() })
        bag.append(outgoing.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() })
        bag.append(games.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() })
    }
    var me: String { Graph.uid ?? "" }
    var waiting: [Challenge] { let b = blockedUids(); return incoming.items.filter { $0.status == "open" && !b.contains($0.from) } }
    var myTurn: [TttGame] {
        let b = blockedUids(), me = self.me
        return games.items.filter { g in !b.contains(g.other(me)) &&
            ((g.status == "invite" && g.players.count > 1 && g.players[1] == me) || (g.status == "active" && g.turn == me)) }
    }
    var count: Int { waiting.count + myTurn.count }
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

private func playRoute(_ game: String, seed: Int, level: Int, ch: String) -> Route {
    switch game {
    case Fun.quiz: return .funQuiz(seed: seed, ch: ch)
    case Fun.g2048: return .fun2048(seed: seed, ch: ch)
    case Fun.snake: return .funSnake(seed: seed, ch: ch)
    default: return .funSudoku(seed: seed, level: level, ch: ch)
    }
}

// ---------------------------------------------------------------------------------------------
// Funtime home
// ---------------------------------------------------------------------------------------------
struct FuntimeScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var inbox = FunInbox()
    @State var champ: [BoardRow]? = nil
    private let repo = FunRepo.shared

    var body: some View {
        let me = Graph.uid ?? ""
        let local = repo.local
        let day = Fun.dayNum()
        let todayScore = local.quizScoreToday(day)
        Screen("Funtime", onBack: { nav.back() }) {
            GradientCard {
                Text("Champion of the week").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                let top = champ?.first
                Text(champ == nil ? "…" : (top == nil ? "Be the first!" : "🏆 " + top!.name.ifBlank("Member")))
                    .font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                Text(top != nil ? "\(nf(top!.score)) points from the quiz and games · resets Monday (UAE time)"
                     : "Play the quiz and games this week to earn points. Resets Monday (UAE time).")
                    .font(.system(size: 12)).foregroundColor(.white.opacity(0.9))
            }

            if !inbox.waiting.isEmpty || !inbox.myTurn.isEmpty {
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
                ForEach(inbox.myTurn) { g in
                    NtCard(onClick: { nav.go(.funTttGame(g.id)) }) {
                        HStack {
                            EmojiCircle(emoji: "⭕", tint: .pink, size: 40)
                            Text(g.status == "invite" ? "\((g.names[g.other(me)] ?? "").ifBlank("A member")) invited you to Tic-Tac-Toe"
                                 : "Your move against \((g.names[g.other(me)] ?? "").ifBlank("a member"))")
                                .font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).padding(.leading, 10)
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

            Heading("Games")
            let games: [(String, Tint)] = [(Fun.g2048, .pink), (Fun.snake, .sky), (Fun.sudoku, .yellow), (Fun.ttt, .pink)]
            ForEach([0, 2], id: \.self) { k in
                HStack(spacing: 10) {
                    ForEach(games[k..<k + 2], id: \.0) { g, tint in
                        NtCard(onClick: { nav.go(g == Fun.ttt ? .funTtt : playRoute(g, seed: 0, level: 0, ch: "")) }) {
                            VStack(spacing: 2) {
                                EmojiCircle(emoji: Fun.emoji(g), tint: tint)
                                Text(Fun.label(g)).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).padding(.top, 4)
                                Text(g == Fun.ttt ? "vs a member or the phone" : g == Fun.sudoku ? "Daily puzzle"
                                     : (local.best(g) > 0 ? "Best \(nf(local.best(g)))" : "Swipe to play"))
                                    .font(.system(size: 12)).foregroundColor(.muted).lineLimit(1)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            Heading("Leaderboards")
            NtCard(onClick: { nav.go(.funBoards) }) {
                if let c = champ, c.isEmpty { Text("No scores yet this week.").foregroundColor(.muted) }
                ForEach(Array((champ ?? []).prefix(3).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: "\(nf(r.score)) pts", me: r.uid == me) }
                Text("See all leaderboards").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
            }

            let sent = inbox.outgoing.items.filter { $0.status == "open" }
            let results = Array(inbox.outgoing.items.filter { $0.status != "open" }.sorted { $0.createdAt > $1.createdAt }.prefix(10))
                + Array(inbox.incoming.items.filter { $0.status == "done" }.sorted { $0.createdAt > $1.createdAt }.prefix(10))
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
            champ = await repo.champion()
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
// Swipe + arrows: 0 left, 1 right, 2 up, 3 down
// ---------------------------------------------------------------------------------------------
private func swipeDir(_ v: DragGesture.Value) -> Int? {
    let dx = v.translation.width, dy = v.translation.height
    if max(abs(dx), abs(dy)) < 30 { return nil }
    return abs(dx) > abs(dy) ? (dx < 0 ? 0 : 1) : (dy < 0 ? 2 : 3)
}

private struct ArrowPad: View {
    let onDir: (Int) -> Void
    var body: some View {
        HStack(spacing: 8) {
            ForEach([("◀", 0), ("▲", 2), ("▼", 3), ("▶", 1)], id: \.1) { t, d in Pill(text: t, filled: false, expand: true) { onDir(d) } }
        }
    }
}

private struct ScoreChips: View {
    let items: [String]
    var body: some View { HStack(spacing: 6) { ForEach(items, id: \.self) { TagChip($0) } } }
}

private func randomSeed() -> Int { Int.random(in: 1..<Int(Int32.max)) }

// ---------------------------------------------------------------------------------------------
// 2048 Tiles
// ---------------------------------------------------------------------------------------------
private func tileColors(_ v: Int) -> (Color, Color) {
    switch v {
    case 0: return (.lavenderChip, .indigo)
    case 2: return (.white, .indigo)
    case 4: return (.lavender, .indigo)
    case 8: return (Tint.sky.color.opacity(0.5), .indigo)
    case 16: return (Tint.sky.color, .indigo)
    case 32: return (Tint.yellow.color.opacity(0.6), .indigo)
    case 64: return (Tint.yellow.color, .indigo)
    case 128: return (Tint.pink.color.opacity(0.6), .indigo)
    case 256: return (Tint.pink.color, .indigo)
    case 512: return (Color.violet.opacity(0.6), .white)
    case 1024: return (.violet, .white)
    default: return (.indigo, .white)
    }
}

struct Game2048Screen: View {
    @EnvironmentObject var nav: Nav
    let seedArg: Int, ch: String
    @State var seed = 0
    @State var g = G2048(seed: 1)
    @State var over = false
    @State var started = false

    private func reset(_ s: Int) { seed = s; g = G2048(seed: s); over = false }
    private func doMove(_ d: Int) {
        guard !over else { return }
        if g.move(d) && g.over { finish() }
    }
    private func finish() {
        over = true
        if ch.isEmpty { let s = g.score; launch { await FunRepo.shared.submitGame(Fun.g2048, s) } }
    }

    var body: some View {
        let best = max(FunRepo.shared.local.best(Fun.g2048), g.score)
        Screen("Funtime · 2048 Tiles", onBack: { nav.back() }) {
            ScoreChips(items: ["Score \(nf(g.score))", "Best \(nf(best))"])
            if !over {
                Note("Swipe to slide the tiles. Equal tiles merge. Reach 2048!")
                VStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 6) {
                            ForEach(0..<4, id: \.self) { c in
                                let v = g.b[r * 4 + c]
                                let tc = tileColors(v)
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12).fill(tc.0)
                                    if v > 0 { Text("\(v)").font(.system(size: v < 100 ? 26 : (v < 1000 ? 22 : 18), weight: .bold)).foregroundColor(tc.1) }
                                }.aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
                .padding(6).background(RoundedRectangle(cornerRadius: 20).fill(Color.line))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 20).onEnded { v in if let d = swipeDir(v) { doMove(d) } })
                ArrowPad { doMove($0) }
                SecondaryButton("End game") { finish() }
            } else {
                ResultCard(game: Fun.g2048, score: g.score, scoreText: nf(g.score), seed: seed, level: 0, ch: ch,
                           note: "Highest tile \(g.b.max() ?? 0)", onAgain: ch.isEmpty ? { reset(randomSeed()) } : nil)
            }
        }
        .onAppear { if !started { started = true; reset(seedArg != 0 ? seedArg : randomSeed()) } }
    }
}

// ---------------------------------------------------------------------------------------------
// Snake
// ---------------------------------------------------------------------------------------------
private let SN = 16

struct SnakeScreen: View {
    @EnvironmentObject var nav: Nav
    let seedArg: Int, ch: String
    @State var seed = 0
    @State var rng = FunRng(1)
    @State var snake: [Int] = []
    @State var dir = 1
    @State var pending = 1
    @State var food = 0
    @State var score = 0
    @State var running = false
    @State var over = false
    @State var startedOnce = false

    private func reset(_ s: Int) {
        seed = s; rng = FunRng(s); snake = [8 * SN + 6, 8 * SN + 5, 8 * SN + 4]; dir = 1; pending = 1; score = 0
        running = false; over = false; food = newFood()
    }
    private func newFood() -> Int { let e = (0..<SN * SN).filter { !snake.contains($0) }; return e[rng.nextInt(e.count)] }
    private func turn(_ d: Int) {
        running = true
        let opposite = (dir == 0 && d == 1) || (dir == 1 && d == 0) || (dir == 2 && d == 3) || (dir == 3 && d == 2)
        if !opposite { pending = d }
    }
    private func step() {
        dir = pending
        let h = snake[0], r = h / SN, c = h % SN
        let (nr, nc): (Int, Int) = dir == 0 ? (r, c - 1) : dir == 1 ? (r, c + 1) : dir == 2 ? (r - 1, c) : (r + 1, c)
        let nh = nr * SN + nc
        let grow = nh == food
        let body = grow ? snake : Array(snake.dropLast())
        if nr < 0 || nr >= SN || nc < 0 || nc >= SN || body.contains(nh) {
            over = true; running = false
            if ch.isEmpty { let s = score; launch { await FunRepo.shared.submitGame(Fun.snake, s) } }
            return
        }
        snake = [nh] + body
        if grow { score += 1; if snake.count < SN * SN { food = newFood() } }
    }

    var body: some View {
        Screen("Funtime · Snake", onBack: { nav.back() }) {
            ScoreChips(items: ["🍎 \(score)", "Best \(max(FunRepo.shared.local.best(Fun.snake), score))"])
            if !over {
                Note(running ? "Swipe or use the arrows. Don't hit the wall or yourself." : "Swipe or tap an arrow to start.")
                Canvas { ctx, size in
                    let cell = size.width / CGFloat(SN)
                    for k in 0..<SN * SN where (k / SN + k % SN) % 2 == 0 {
                        ctx.fill(Path(CGRect(x: CGFloat(k % SN) * cell, y: CGFloat(k / SN) * cell, width: cell, height: cell)), with: .color(.lavender))
                    }
                    ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(food % SN) * cell + 2, y: CGFloat(food / SN) * cell + 2, width: cell - 4, height: cell - 4)),
                             with: .color(Tint.pink.color))
                    for (i, p) in snake.enumerated() {
                        ctx.fill(Path(roundedRect: CGRect(x: CGFloat(p % SN) * cell + 1, y: CGFloat(p / SN) * cell + 1, width: cell - 2, height: cell - 2),
                                      cornerRadius: cell / 4), with: .color(i == 0 ? .indigo : .violet))
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 20))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 20).onEnded { v in if let d = swipeDir(v) { turn(d) } })
                ArrowPad { turn($0) }
            } else {
                ResultCard(game: Fun.snake, score: score, scoreText: "🍎 \(score)", seed: seed, level: 0, ch: ch,
                           note: "Length \(snake.count)", onAgain: ch.isEmpty ? { reset(randomSeed()) } : nil)
            }
        }
        .onAppear { if !startedOnce { startedOnce = true; reset(seedArg != 0 ? seedArg : randomSeed()) } }
        .task(id: "\(seed)-\(running)-\(over)") {
            while running && !over {
                try? await Task.sleep(nanoseconds: UInt64(170 - min(score * 3, 90)) * 1_000_000)
                if Task.isCancelled { break }
                step()
            }
        }
        .onDisappear { running = false }
    }
}

// ---------------------------------------------------------------------------------------------
// Sudoku: one daily puzzle per level, the same for everyone
// ---------------------------------------------------------------------------------------------
struct SudokuScreen: View {
    @EnvironmentObject var nav: Nav
    let seedArg: Int, levelArg: Int, ch: String
    @State var level = 0
    @State var puz: [Int] = []
    @State var grid: [Int] = []
    @State var sel = -1
    @State var secs = 0
    @State var solved = false
    @State var doneBefore = false
    @State var loaded = false
    private var day: Int64 { Fun.dayNum() }
    private var seed: Int { !ch.isEmpty && seedArg != 0 ? seedArg : Sudoku.seed(day: day, level: level) }

    private func load() {
        let p = Sudoku.make(seed: seed, level: level).0
        puz = p; grid = p; sel = -1; secs = 0; solved = false
        doneBefore = ch.isEmpty && FunRepo.shared.local.sudokuDone(day, level)
    }
    private func clash(_ i: Int) -> Bool {
        let v = grid[i]; if v == 0 || puz[i] != 0 { return false }
        let r = i / 9, c = i % 9
        return (0..<81).contains { j in j != i && grid[j] == v && (j / 9 == r || j % 9 == c || (j / 27 == r / 3 && (j % 9) / 3 == c / 3)) }
    }
    private func put(_ n: Int) {
        guard sel >= 0, puz[sel] == 0 else { return }
        grid[sel] = n
        if Sudoku.solved(grid) {
            solved = true
            let local = FunRepo.shared.local
            if ch.isEmpty && !local.sudokuDone(day, level) {
                local.setSudokuDone(day, level)
                let pts = Sudoku.points[level]
                launch { await FunRepo.shared.submitGame(Fun.sudoku, pts) }
            }
        }
    }

    var body: some View {
        Screen("Funtime · Sudoku", onBack: { nav.back() }) {
            if ch.isEmpty { ChipRow(options: Sudoku.levels, selected: Sudoku.levels[level]) { level = Sudoku.levels.firstIndex(of: $0) ?? 0; load() } }
            ScoreChips(items: ["⏱ \(Fun.secs(secs))", ch.isEmpty ? "\(Sudoku.points[level]) pts" : "Challenge", Sudoku.levels[level]])
            if solved {
                ResultCard(game: Fun.sudoku, score: secs, scoreText: Fun.secs(secs), seed: seed, level: level, ch: ch,
                           note: ch.isEmpty ? (doneBefore ? "Solved again. Points count once a day." : "+\(Sudoku.points[level]) points this week") : nil)
            } else if grid.count == 81 {
                Note("Fill every row, column and 3×3 box with 1 to 9. A new puzzle comes every day (UAE time).")
                VStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { r in
                        HStack(spacing: 0) {
                            ForEach(0..<9, id: \.self) { c in
                                let i = r * 9 + c
                                let v = grid[i]
                                let given = puz[i] != 0
                                let same = sel >= 0 && (sel / 9 == r || sel % 9 == c || (sel / 27 == r / 3 && (sel % 9) / 3 == c / 3))
                                ZStack {
                                    Rectangle().fill(i == sel ? Tint.yellow.color : (same ? Color.lavenderChip : Color.white))
                                    if v != 0 {
                                        Text("\(v)").font(.system(size: 17, weight: given ? .bold : .medium))
                                            .foregroundColor(clash(i) ? .urgentRed : (given ? .indigo : .violet))
                                    }
                                }
                                .aspectRatio(1, contentMode: .fit)
                                .padding(.leading, c % 3 == 0 && c > 0 ? 1.5 : 0.5).padding(.top, r % 3 == 0 && r > 0 ? 1.5 : 0.5)
                                .onTapGesture { if !given { sel = i } }
                            }
                        }
                    }
                }
                .padding(2).background(Color.indigo).clipShape(RoundedRectangle(cornerRadius: 14))
                HStack(spacing: 4) {
                    ForEach(1...9, id: \.self) { n in
                        Button { put(n) } label: {
                            Text("\(n)").font(.system(size: 17, weight: .semibold)).foregroundColor(.indigo)
                                .frame(maxWidth: .infinity).padding(.vertical, 10).background(Capsule().fill(Color.lavenderChip))
                        }.buttonStyle(.plain)
                    }
                }
                Pill(text: "Erase", filled: false, expand: true) { if sel >= 0 && puz[sel] == 0 { grid[sel] = 0 } }
            }
        }
        .onAppear { if !loaded { loaded = true; level = max(0, min(2, levelArg)); load() } }
        .task(id: "\(seed)-\(solved)") {
            while !solved {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                secs += 1
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Tic-Tac-Toe
// ---------------------------------------------------------------------------------------------
private struct TttBoard: View {
    let board: [Character]
    let enabled: Bool
    let onTap: (Int) -> Void
    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { r in
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { c in
                        let i = r * 3 + c
                        let v = board[i]
                        ZStack {
                            RoundedRectangle(cornerRadius: 14).fill(Color.white)
                            if v != "." { Text(v == "X" ? "✕" : "◯").font(.system(size: 44, weight: .bold)).foregroundColor(v == "X" ? .indigo : .violet) }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .onTapGesture { if enabled && v == "." { onTap(i) } }
                    }
                }
            }
        }.padding(6).background(RoundedRectangle(cornerRadius: 20).fill(Color.line))
    }
}

struct TttLobbyScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var inbox = FunInbox()
    @State var picking = false
    @State var msg: String? = nil
    var body: some View {
        let me = Graph.uid ?? ""
        let b = blockedUids()
        let list = inbox.games.items.filter { !b.contains($0.other(me)) && $0.status != "declined" }
        Screen("Funtime · Tic-Tac-Toe", onBack: { nav.back() }) {
            PrimaryButton("Play with a member") { picking = true }
            SecondaryButton("Play against the phone") { nav.go(.funTttPhone) }
            Note("A win against a member gives 10 points, a draw 4 and a win against the phone 2.")
            if let m = msg { Note(m) }
            if !list.isEmpty { Heading("Your games") }
            ForEach(list) { g in
                let other = (g.names[g.other(me)] ?? "").ifBlank("Member")
                NtCard(onClick: { nav.go(.funTttGame(g.id)) }) {
                    HStack {
                        Text("You vs \(other)").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                        Spacer()
                        TagChip(g.status == "invite" && g.players.count > 1 && g.players[1] == me ? "Invitation"
                                : g.status == "invite" ? "Waiting" : g.status == "active" && g.turn == me ? "Your move"
                                : g.status == "active" ? "Their move" : g.winner == me ? "You won" : g.winner == "draw" ? "Draw" : "\(other) won")
                    }
                }
            }
        }
        .onChange(of: inbox.games.items.count) { _ in
            let old = Fun.nowMs() - 2 * Fun.dayMs
            for g in inbox.games.items where (g.status == "done" || g.status == "declined") && g.updatedAt > 0 && g.updatedAt < old {
                launch { await FunRepo.shared.deleteGame(g.id) }
            }
        }
        .sheet(isPresented: $picking) {
            MemberPickerSheet(title: "Play with a member") { r in
                launch { if let id = await FunRepo.shared.invite(r) { nav.go(.funTttGame(id)) } else { msg = "Could not invite this member." } }
            }
        }
    }
}

struct TttPhoneScreen: View {
    @EnvironmentObject var nav: Nav
    @State var board: [Character] = Array(".........")
    var body: some View {
        let res = Ttt.result(board)
        let myTurn = board.filter { $0 != "." }.count % 2 == 0
        Screen("Funtime · Tic-Tac-Toe", onBack: { nav.back() }) {
            ScoreChips(items: ["You ✕", "Phone ◯"])
            Text(res == "X" ? "You won! 🎉" : res == "O" ? "The phone won" : res == "D" ? "Draw" : (myTurn ? "Your move" : "Phone is thinking…"))
                .font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
            TttBoard(board: board, enabled: res == nil && myTurn) { i in
                board[i] = "X"
                if Ttt.result(board) == "X" { launch { await FunRepo.shared.submitGame(Fun.ttt, 2) } }
            }
            if res != nil { PrimaryButton("Play again") { board = Array(".........") } }
        }
        .task(id: String(board)) {
            guard Ttt.result(board) == nil, board.filter({ $0 != "." }).count % 2 == 1 else { return }
            try? await Task.sleep(nanoseconds: 400_000_000)
            let m = Ttt.phoneMove(board, me: "O")
            if m >= 0 { board[m] = "O" }
        }
    }
}

struct TttGameScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var model: TttGameModel
    init(id: String) { _model = StateObject(wrappedValue: TttGameModel(id: id)) }
    var body: some View {
        let me = Graph.uid ?? ""
        Screen("Funtime · Tic-Tac-Toe", onBack: { nav.back() }) {
            if let x = model.game {
                let other = (x.names[x.other(me)] ?? "").ifBlank("Member")
                let mine = x.mark(me)
                ScoreChips(items: ["You \(mine == "X" ? "✕" : "◯")", "\(other) \(mine == "X" ? "◯" : "✕")"])
                Text(x.status == "invite" && x.players.count > 1 && x.players[1] == me ? "\(other) invited you to play"
                     : x.status == "invite" ? "Waiting for \(other) to accept"
                     : x.status == "declined" ? "\(other) declined"
                     : x.status == "active" && x.turn == me ? "Your move"
                     : x.status == "active" ? "\(other)'s move"
                     : x.winner == me ? "You won! 🎉 +10 points" : x.winner == "draw" ? "Draw · +4 points" : "\(other) won")
                    .font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
                if x.status == "invite" && x.players.count > 1 && x.players[1] == me {
                    HStack(spacing: 10) {
                        Pill(text: "Not now", filled: false, expand: true) { launch { await FunRepo.shared.respond(x, accept: false); nav.back() } }
                        Pill(text: "Accept", filled: true, expand: true) { launch { await FunRepo.shared.respond(x, accept: true) } }
                    }
                }
                TttBoard(board: Array(x.board), enabled: x.status == "active" && x.turn == me) { i in launch { await FunRepo.shared.move(x, i) } }
                if x.status == "done" || x.status == "declined" { SecondaryButton("Back to games") { nav.back() } }
            } else {
                ProgressView().tint(.violet)
            }
        }
        .onChange(of: model.game?.status ?? "") { _ in
            guard let x = model.game, x.status == "done", FunRepo.shared.local.once("ttt_\(x.id)") else { return }
            if x.winner == me { launch { await FunRepo.shared.submitGame(Fun.ttt, 10) } }
            else if x.winner == "draw" { launch { await FunRepo.shared.submitGame(Fun.ttt, 4) } }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Leaderboards
// ---------------------------------------------------------------------------------------------
struct FunBoardsScreen: View {
    @EnvironmentObject var nav: Nav
    @State var tab = "Champion"
    @State var allTime = false
    @State var champ: [BoardRow]? = nil
    @State var rows: [BoardRow]? = nil
    @State var mine: (Int, Int) = (0, 0)
    private let all = [Fun.quiz] + Fun.games
    private var game: String? { all.first { Fun.label($0) == tab } }
    private var period: String { allTime && game != Fun.quiz ? "allTime" : Fun.weekId() }

    var body: some View {
        let me = Graph.uid ?? ""
        Screen("Funtime · Leaderboards", onBack: { nav.back() }) {
            ChipRow(options: ["Champion"] + all.map { Fun.label($0) }, selected: tab) { tab = $0 }
            if let g = game {
                if g != Fun.quiz { ChipRow(options: ["This week", "All time"], selected: allTime ? "All time" : "This week") { allTime = $0 == "All time" } }
                NtCard {
                    if rows == nil { ProgressView().tint(.violet) }
                    else if rows!.isEmpty { Text("No scores yet. Be the first!").foregroundColor(.muted) }
                    ForEach(Array((rows ?? []).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: Fun.scoreText(g, r.score), me: r.uid == me) }
                    if mine.1 > 0 && !(rows ?? []).contains(where: { $0.uid == me }) {
                        Divider().background(Color.line)
                        RankRow(i: mine.1 - 1, r: BoardRow(uid: me, name: Graph.me.fullName, score: mine.0), text: Fun.scoreText(g, mine.0), me: true)
                    }
                }
                Note(g == Fun.quiz ? "Points = correct answers in the Daily Quiz this week."
                     : g == Fun.sudoku ? "Easy 10, Medium 20, Hard 30 points for each daily puzzle solved."
                     : g == Fun.ttt ? "Win vs a member 10, draw 4, win vs the phone 2." : "Your best score counts.")
            } else {
                Note("Community Champion: points from the Daily Quiz and every game this week. Resets Monday (UAE time).")
                NtCard {
                    if champ == nil { ProgressView().tint(.violet) }
                    else if champ!.isEmpty { Text("No scores yet this week.").foregroundColor(.muted) }
                    ForEach(Array((champ ?? []).prefix(20).enumerated()), id: \.offset) { i, r in RankRow(i: i, r: r, text: "\(nf(r.score)) pts", me: r.uid == me) }
                    if let c = champ, let i = c.firstIndex(where: { $0.uid == me }), i >= 20 {
                        Divider().background(Color.line)
                        RankRow(i: i, r: c[i], text: "\(nf(c[i].score)) pts", me: true)
                    }
                }
            }
        }
        .task(id: "\(tab)-\(allTime)") {
            if let g = game {
                rows = nil
                rows = await FunRepo.shared.topOnce(g, period, 20)
                mine = await FunRepo.shared.mine(g, period)
            } else if champ == nil {
                champ = await FunRepo.shared.champion()
            }
        }
    }
}
