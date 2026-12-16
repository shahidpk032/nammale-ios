import Foundation

// 2.8.3: unit tests for admin polls and medal rules (swiftc Data/PollLogic.swift Data/MedalLogic.swift main.swift)
var failures = 0
var count = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}
let now: Int64 = 1_800_000_000_000
func p(_ id: String, _ ends: Int64, active: Bool = true, opts: Int = 2) -> Poll {
    Poll(id: id, question: "Q" + id, options: (1...opts).map { "o\($0)" }, endsAt: ends, createdAt: now - 1000, createdBy: "a", active: active)
}
expect(PollLogic.pinned([p("a", now + 5000), p("b", now - 1), p("c", now + 1000), p("d", now + 9000, active: false), p("e", now + 9000, opts: 1)], now: now).map { $0.id }, ["c", "a"], "pinned only while open, soonest first")
expect(PollLogic.pinned([p("x", now)], now: now - 1).count, 1, "pinned just before end")
expect(PollLogic.pinned([p("x", now)], now: now).count, 0, "unpinned at end")
expect(PollLogic.recentlyEnded([p("x", now)], now: now).map { $0.id }, ["x"], "ended shows")
expect(PollLogic.recentlyEnded([p("x", now - PollLogic.endedShowMs - 1), p("y", now - PollLogic.day), p("z", now - PollLogic.day, active: false)], now: now).map { $0.id }, ["y"], "ended 3 days only, not deactivated")
let c = PollLogic.counts(optionCount: 3, votes: [0, 1, 2, 0, 5, -1])
expect(c, [2, 1, 1], "counts ignore out of range")
expect(PollLogic.percents(c), [50, 25, 25], "percents")
expect(PollLogic.percents([1, 1, 1]).reduce(0, +), 100, "percents add to 100")
expect(PollLogic.percents([0, 0]), [0, 0], "no votes")
expect(PollLogic.showResults(p("o", now + 10_000), myVote: nil, now: now), false, "no results before vote")
expect(PollLogic.showResults(p("o", now + 10_000), myVote: 1, now: now), true, "results after vote")
expect(PollLogic.showResults(p("e", now - 1), myVote: nil, now: now), true, "results after end")
let ok = now + PollLogic.day
expect(PollLogic.validate(question: "Picnic day?", options: ["Friday", "Saturday", " "], endsAt: ok, now: now), nil as String?, "valid form")
expect(PollLogic.validate(question: "", options: ["a", "b"], endsAt: ok, now: now), "Enter the poll question" as String?, "question")
expect(PollLogic.validate(question: "Picnic?", options: ["a", " "], endsAt: ok, now: now), "Enter at least 2 options" as String?, "2 options")
expect(PollLogic.validate(question: "Picnic?", options: (1...7).map { "o\($0)" }, endsAt: ok, now: now), "Up to 6 options" as String?, "6 options")
expect(PollLogic.validate(question: "Picnic?", options: ["Yes", "yes"], endsAt: ok, now: now), "Options must be different" as String?, "distinct")
expect(PollLogic.validate(question: "Picnic?", options: ["a", "b"], endsAt: now + 1000, now: now), "Pick an end date and time in the future" as String?, "future")
expect(PollLogic.validate(question: "Picnic?", options: ["a", "b"], endsAt: now + 61 * PollLogic.day, now: now), "A poll can run for up to 60 days" as String?, "60 days")
expect(PollLogic.endsText(p("a", now + 3 * PollLogic.day + 5), now: now), "Ends in 3 days", "ends text days")
expect(PollLogic.endsText(p("a", now - 5), now: now), "Poll ended", "ends text ended")
// medals
expect(MedalLogic.tierOf(badgeKey: "top_member"), .gold, "top member gold")
expect(MedalLogic.tierOf(badgeKey: "carpool"), .silver, "carpool silver")
expect(MedalLogic.tierOf(badgeKey: "first_post"), .bronze, "first post bronze")
let tiers: [(name: String, emoji: String, days: Int)] = [("Bronze", "🥉", 7), ("Silver", "🥈", 30), ("Gold", "🥇", 100)]
expect(MedalLogic.visitMedals(days: 30, tiers: tiers).map { $0.key }, ["visit_bronze", "visit_silver"], "visit tiers")
let e1 = [MedalLogic.fromBadge(key: "first_post", emoji: "✍️", label: "First Post", how: ""), MedalLogic.fromBadge(key: "top_member", emoji: "🏆", label: "Top Member", how: "")]
let r1 = MedalLogic.toCelebrate(earned: e1, seen: [], firstRun: false)
expect(r1.play.map { $0.key }, ["badge_top_member", "badge_first_post"], "best first")
expect(MedalLogic.toCelebrate(earned: e1, seen: r1.seen, firstRun: false).play.count, 0, "plays once")
let e2 = ["first_post", "verified", "helper", "founder", "carpool"].map { MedalLogic.fromBadge(key: $0, emoji: "", label: $0, how: "") }
let r2 = MedalLogic.toCelebrate(earned: e2, seen: [], firstRun: true)
expect(r2.play.count, 3, "first run capped at 3")
expect(r2.play.first?.tier, .gold, "first run best first")
expect(r2.seen.count, 5, "first run marks all seen")

print("\(count - failures)/\(count) passed")
if failures > 0 { exit(1) }
