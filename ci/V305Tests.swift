import Foundation

// 3.0.5: event games. Same cases as Android V305Test.kt. Run on a Mac:
// cd ios/NammaleThekkepuram && cp ../ci/V305Tests.swift /tmp/main.swift && swiftc Data/GameRules305.swift /tmp/main.swift -o /tmp/v305 && /tmp/v305
var failed = 0
func ok(_ c: Bool, _ m: String = "", line: Int = #line) { if !c { failed += 1; print("FAIL line \(line) \(m)") } }

let ticket = [0, 18, 22, 0, 0, 58, 60, 71, 0,
              6, 0, 27, 34, 0, 0, 63, 0, 85,
              8, 0, 28, 0, 48, 59, 69, 0, 0]
func needs(_ has: Set<Int>) -> [Int] { GameRules305.prizes.map { p in GameRules305.need(ticket, p.id) { has.contains($0) } } }
let all = Set(ticket.filter { $0 > 0 })
ok(needs([]) == [5, 5, 5, 5, 15])
ok(needs([18, 22, 58, 60, 71]) == [0, 0, 5, 5, 10])
ok(needs(all) == [0, 0, 0, 0, 0])
ok(GameRules305.need(ticket, "r2") { all.subtracting([48]).contains($0) } == 1)

ok(GameRules305.gone(startedAt: 100_000, total: 15_000, now: 104_000, justOpened: true) == 4_000)
ok(GameRules305.gone(startedAt: 100_000, total: 15_000, now: 104_000, justOpened: false) == 0)
ok(GameRules305.gone(startedAt: 100_000, total: 15_000, now: 90_000, justOpened: true) == 0)
ok(GameRules305.gone(startedAt: 100_000, total: 15_000, now: 900_000, justOpened: true) == 0)

ok(GameRules305.questionError("", ["a", "b", "c", "d"]) != nil)
ok(GameRules305.questionError("Q", ["a", "", "c", "d"]) != nil)
ok(GameRules305.questionError("Q", ["a", "A ", "c", "d"]) != nil)
ok(GameRules305.questionError("Q", ["a", "b", "c", "d"]) == nil)
ok((0...4).map { GameRules305.nextPrize($0) } == ["3rd prize", "2nd prize", "1st prize", "Extra prize", "Extra prize"])
ok(GameRules305.spoken(72) == "7 2. 72"); ok(GameRules305.spoken(5) == "Number 5")

let g = Games305.from([
    "lucky": ["won": [["no": 1004, "p": "TV"]], "at": 5, "n": 18, "of": 24],
    "tam": ["g": "x", "st": "on", "nums": [7, 90], "w": ["e": 1002]],
    "quiz": ["g": "y", "st": "ask", "i": 0, "of": 5, "q": "Q", "o": ["a", "b", "c", "d"], "t0": 9, "ms": 15000, "pts": [Any]()] as [String: Any],
    "teams": [["k": 1, "p": 14, "ids": [1000, 1003]] as [String: Any]],
    "score": ["t": [["k": 0, "s": 20]], "log": [["g": "Tug of war", "k": 0, "d": 10] as [String: Any]], "end": false] as [String: Any],
])
ok(g.lucky?.won.first?.no == 1004); ok(g.tambola?.nums == [7, 90]); ok(g.tambola?.wins["e"] == 1002)
ok(g.quiz?.right == -1); ok(g.teams.first?.ids == [1000, 1003]); ok(g.score?.teams.first?.s == 20); ok(g.score?.end == false)
ok(Games305.from(nil).lucky == nil)
// 3.0.9: which game is going on
let t0: Int64 = 10_000_000
func playing(_ m: [String: Any]) -> String? { Games305.from(m).playing(t0) }
ok(playing([:]) == nil)
ok(playing(["call": ["g": "lucky", "at": 9_940_000] as [String: Any]]) == "lucky")
ok(playing(["call": ["g": "lucky", "at": 6_300_000] as [String: Any]]) == nil)
ok(playing(["quiz": ["st": "ask", "t0": 9_995_000] as [String: Any]]) == "quiz")
ok(playing(["call": ["g": "quiz", "at": 9_910_000] as [String: Any], "quiz": ["st": "end", "t0": 9_970_000] as [String: Any]]) == nil)
ok(playing(["lucky": ["won": [["no": 1004, "p": "TV"] as [String: Any]], "at": 9_940_000] as [String: Any]]) == "lucky")
print(failed == 0 ? "V305Tests: all passed" : "V305Tests: \(failed) failed"); exit(failed == 0 ? 0 : 1)
