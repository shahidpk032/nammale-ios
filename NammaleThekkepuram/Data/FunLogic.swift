import Foundation

// =====================================================================================
// 2.0.7 Funtime logic, ported 1:1 from Android data/Funtime.kt so both apps give the same daily quiz,
// the same Sudoku puzzle and the same seeded games. Days and weeks follow UAE time (Asia/Dubai).
// =====================================================================================

enum Fun {
    static let uae = TimeZone(identifier: "Asia/Dubai")!
    static let dayMs: Int64 = 86_400_000
    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    /// days since 1970-01-01 in UAE time (UTC+4, no daylight saving)
    static func dayNum(_ ms: Int64 = nowMs()) -> Int64 { (ms + 4 * 3_600_000) / dayMs }
    /// yyyymmdd in UAE time (the Firestore rules compute the same from request.time)
    static func dayInt(_ ms: Int64 = nowMs()) -> Int {
        var c = Calendar(identifier: .gregorian); c.timeZone = uae
        let d = c.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return (d.year ?? 0) * 10000 + (d.month ?? 0) * 100 + (d.day ?? 0)
    }
    /// ISO week in UAE time, e.g. "2026-W50"; resets on Monday 00:00 UAE time
    static func weekId(_ ms: Int64 = nowMs()) -> String {
        var c = Calendar(identifier: .iso8601); c.timeZone = uae
        let d = c.dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return String(format: "%d-W%02d", d.yearForWeekOfYear ?? 0, d.weekOfYear ?? 0)
    }

    static let quiz = "quiz", g2048 = "g2048", snake = "snake", sudoku = "sudoku", ttt = "ttt"
    static let games = [g2048, snake, sudoku, ttt]
    static func label(_ g: String) -> String {
        switch g { case quiz: return "Daily Quiz"; case g2048: return "2048 Tiles"; case snake: return "Snake"
        case sudoku: return "Sudoku"; case ttt: return "Tic-Tac-Toe"; default: return g }
    }
    static func emoji(_ g: String) -> String {
        switch g { case quiz: return "🧠"; case g2048: return "🔢"; case snake: return "🐍"; case sudoku: return "🧩"
        case ttt: return "⭕"; default: return "🎯" }
    }
    /// best-score games keep the highest score; the others add points up over the week
    static func isBest(_ g: String) -> Bool { g == g2048 || g == snake }
    /// Sudoku challenges compare time (lower wins)
    static func lowerWins(_ g: String) -> Bool { g == sudoku }
    /// Community Champion points from a weekly score (same table on Android)
    static func champ(_ g: String, _ score: Int) -> Int {
        switch g {
        case quiz: return score * 4
        case g2048: return min(150, score / 100)
        case snake: return min(150, score * 3)
        case sudoku: return min(150, score / 2)
        case ttt: return min(150, score)
        default: return 0
        }
    }
    static func scoreText(_ g: String, _ s: Int) -> String {
        switch g { case quiz, sudoku, ttt: return "\(s) pts"; case snake: return "\(s) 🍎"; default: return "\(s)" }
    }
    static func secs(_ s: Int) -> String { String(format: "%d:%02d", s / 60, s % 60) }
}

/// mulberry32: a tiny seeded random generator, identical on Android and iOS.
struct FunRng {
    private var s: UInt32
    init(_ seed: Int) { s = UInt32(bitPattern: Int32(truncatingIfNeeded: seed)) }
    mutating func next() -> UInt32 {
        s = s &+ 0x6D2B79F5
        var t = s
        t = (t ^ (t >> 15)) &* (t | 1)
        t = t ^ (t &+ ((t ^ (t >> 7)) &* (t | 61)))
        return t ^ (t >> 14)
    }
    mutating func nextInt(_ n: Int) -> Int { Int(next() % UInt32(n)) }
    mutating func shuffle<T>(_ l: inout [T]) {
        var i = l.count - 1
        while i >= 1 { let j = nextInt(i + 1); l.swapAt(i, j); i -= 1 }
    }
}

// ---------- Daily Quiz ----------
struct QuizQ: Identifiable { let id: String, cat: String, q: String, o: [String], a: Int }

enum QuizBank {
    static let cats = ["uae", "islamic", "kerala", "general"]
    static func catLabel(_ c: String) -> String {
        switch c { case "uae": return "UAE"; case "islamic": return "Islamic"; case "kerala": return "Kerala & Malayali"; default: return "General knowledge" }
    }
    static func parse(_ data: Data) -> [QuizQ] {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let a = o["questions"] as? [[String: Any]] else { return [] }
        return a.compactMap { q in
            guard let id = q["id"] as? String, let opts = q["o"] as? [String], let ans = (q["a"] as? NSNumber)?.intValue else { return nil }
            return QuizQ(id: id, cat: q["cat"] as? String ?? "", q: q["q"] as? String ?? "", o: opts, a: ans)
        }
    }
    static func bundled() -> [QuizQ] {
        guard let u = Bundle.main.url(forResource: "funtime_questions", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return parse(d)
    }
    /// The same 5 questions for everyone on a UAE day: one from each category plus one more.
    static func daily(_ all: [QuizQ], day: Int64) -> [QuizQ] {
        var out: [QuizQ] = []
        for (i, c) in cats.enumerated() {
            let l = all.filter { $0.cat == c }.sorted { $0.id < $1.id }
            if !l.isEmpty { out.append(l[Int((day * 37 + Int64(i * 13)) % Int64(l.count))]) }
        }
        let ci = Int(day % 4)
        let l5 = all.filter { $0.cat == cats[ci] }.sorted { $0.id < $1.id }
        if l5.count > 1 {
            let n = Int64(l5.count)
            out.append(l5[Int(((day * 37 + Int64(ci * 13)) % n + n / 2) % n)])
        }
        return out
    }
}

// ---------- Sudoku: a valid grid shuffled from a seed (same on Android) ----------
enum Sudoku {
    static let levels = ["Easy", "Medium", "Hard"]
    static let holes = [38, 46, 52]
    static let points = [10, 20, 30]
    static func seed(day: Int64, level: Int) -> Int { Int(Int32(truncatingIfNeeded: day * 10 + Int64(level))) }
    /// (puzzle, solution) as 81 ints, 0 = empty
    static func make(seed: Int, level: Int) -> ([Int], [Int]) {
        var rng = FunRng(seed)
        var digits = Array(1...9); rng.shuffle(&digits)
        var bands = [0, 1, 2]; rng.shuffle(&bands)
        var rows: [Int] = []
        for b in bands { var r = [0, 1, 2]; rng.shuffle(&r); rows += r.map { b * 3 + $0 } }
        var stacks = [0, 1, 2]; rng.shuffle(&stacks)
        var cols: [Int] = []
        for b in stacks { var c = [0, 1, 2]; rng.shuffle(&c); cols += c.map { b * 3 + $0 } }
        let sol = (0..<81).map { i -> Int in let r = rows[i / 9], c = cols[i % 9]; return digits[(r * 3 + r / 3 + c) % 9] }
        var cells = Array(0..<81); rng.shuffle(&cells)
        var puz = sol
        for k in cells.prefix(holes[max(0, min(2, level))]) { puz[k] = 0 }
        return (puz, sol)
    }
    static func solved(_ g: [Int]) -> Bool {
        if g.contains(where: { $0 < 1 || $0 > 9 }) { return false }
        for k in 0..<9 {
            var r = Set<Int>(), c = Set<Int>(), b = Set<Int>()
            for j in 0..<9 {
                r.insert(g[k * 9 + j]); c.insert(g[j * 9 + k])
                b.insert(g[((k / 3) * 3 + j / 3) * 9 + (k % 3) * 3 + j % 3])
            }
            if r.count != 9 || c.count != 9 || b.count != 9 { return false }
        }
        return true
    }
}

// ---------- Tic-Tac-Toe ----------
enum Ttt {
    static let lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]
    /// "X" / "O" / "D" (draw) / nil (still playing)
    static func result(_ b: [Character]) -> Character? {
        for l in lines { let c = b[l[0]]; if c != "." && c == b[l[1]] && c == b[l[2]] { return c } }
        return b.contains(".") ? nil : "D"
    }
    /// The phone's move: win, block, centre, corner, side; a random move now and then so it can be beaten.
    static func phoneMove(_ b: [Character], me: Character) -> Int {
        let free = b.indices.filter { b[$0] == "." }
        if free.isEmpty { return -1 }
        if Int.random(in: 0..<100) < 20 { return free.randomElement()! }
        let them: Character = me == "X" ? "O" : "X"
        func wins(_ c: Character) -> Int? { free.first { i in var x = b; x[i] = c; return result(x) == c } }
        if let w = wins(me) { return w }
        if let w = wins(them) { return w }
        if free.contains(4) { return 4 }
        if let c = [0, 2, 6, 8].filter({ free.contains($0) }).randomElement() { return c }
        return free.randomElement()!
    }
}

// ---------- 2048 ----------
struct G2048 {
    var rng: FunRng
    var b = [Int](repeating: 0, count: 16)
    var score = 0
    init(seed: Int) { rng = FunRng(seed); spawn(); spawn() }
    mutating func spawn() {
        let e = (0..<16).filter { b[$0] == 0 }
        if e.isEmpty { return }
        let k = e[rng.nextInt(e.count)]
        b[k] = rng.nextInt(10) == 0 ? 4 : 2
    }
    private func idx(_ dir: Int, _ line: Int, _ i: Int) -> Int {
        switch dir { case 0: return line * 4 + i; case 1: return line * 4 + 3 - i; case 2: return i * 4 + line; default: return (3 - i) * 4 + line }
    }
    /// 0 left, 1 right, 2 up, 3 down
    mutating func move(_ dir: Int) -> Bool {
        var moved = false
        for line in 0..<4 {
            let v = (0..<4).map { b[idx(dir, line, $0)] }.filter { $0 != 0 }
            var out: [Int] = []
            var k = 0
            while k < v.count {
                if k + 1 < v.count && v[k] == v[k + 1] { out.append(v[k] * 2); score += v[k] * 2; k += 2 } else { out.append(v[k]); k += 1 }
            }
            while out.count < 4 { out.append(0) }
            for i in 0..<4 { let p = idx(dir, line, i); if b[p] != out[i] { moved = true; b[p] = out[i] } }
        }
        if moved { spawn() }
        return moved
    }
    var over: Bool {
        if b.contains(0) { return false }
        for r in 0..<4 { for c in 0..<4 {
            let v = b[r * 4 + c]
            if c < 3 && b[r * 4 + c + 1] == v { return false }
            if r < 3 && b[(r + 1) * 4 + c] == v { return false }
        } }
        return true
    }
}

// ---------- shared rows ----------
struct BoardRow: Identifiable, Hashable { let uid: String, name: String, score: Int; var id: String { uid } }

struct Challenge: Identifiable {
    let id: String, from: String, fromName: String, to: String, toName: String, game: String
    let seed: Int, level: Int, fromScore: Int, toScore: Int?, status: String, createdAt: Int64
    /// uid of the winner, "" for a draw, nil while open
    var winner: String? {
        guard let t = toScore else { return nil }
        if t == fromScore { return "" }
        let toWins = Fun.lowerWins(game) ? t < fromScore : t > fromScore
        return toWins ? to : from
    }
}

struct TttGame: Identifiable {
    let id: String, players: [String], names: [String: String], board: String, turn: String, status: String, winner: String, updatedAt: Int64
    func other(_ me: String) -> String { players.first { $0 != me } ?? "" }
    func mark(_ uid: String) -> Character { players.first == uid ? "X" : "O" }
}
