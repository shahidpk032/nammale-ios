import Foundation

// =====================================================================================
// 2.8.3 Admin polls on Home (owner: "add poll build in annocument tab, by admin..until poll finish it will auto pin to top", "in home").
// polls/{id}: question, options (2-6), endsAt, createdAt, createdBy (admin uid), active. Votes: polls/{id}/votes/{uid} {option, at}.
// Pure rules (Foundation only, tested in CI by ci/PollMedalTests.swift). Same rules as Android data/Polls.kt.
// =====================================================================================
struct Poll: Identifiable, Equatable {
    let id: String
    var question: String
    var options: [String]
    var endsAt: Int64
    var createdAt: Int64
    var createdBy: String
    var active: Bool
}

enum PollLogic {
    static let questionMax = 200
    static let optionMax = 80
    static let minOptions = 2
    static let maxOptions = 6
    static let day: Int64 = 86_400_000
    /// An ended poll stays on Home (not pinned, final results) for this long.
    static let endedShowMs: Int64 = 3 * day
    static let maxDurationMs: Int64 = 60 * day

    static func isOpen(_ p: Poll, now: Int64) -> Bool { p.active && p.endsAt > now }
    static func valid(_ p: Poll) -> Bool {
        !p.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (minOptions...maxOptions).contains(p.options.count)
    }

    /// Open polls, pinned at the top of Home: the one ending soonest first.
    static func pinned(_ list: [Poll], now: Int64) -> [Poll] {
        list.filter { valid($0) && isOpen($0, now: now) }.sorted { $0.endsAt < $1.endsAt }
    }

    /// Polls that ended in the last 3 days (not deactivated): shown unpinned with final results.
    static func recentlyEnded(_ list: [Poll], now: Int64) -> [Poll] {
        list.filter { valid($0) && $0.active && $0.endsAt > 0 && $0.endsAt <= now && now - $0.endsAt <= endedShowMs }
            .sorted { $0.endsAt > $1.endsAt }
    }

    static func counts(optionCount: Int, votes: [Int]) -> [Int] {
        var c = [Int](repeating: 0, count: max(optionCount, 0))
        for v in votes where v >= 0 && v < c.count { c[v] += 1 }
        return c
    }

    /// Whole-number percentages that add up to 100 (largest remainder), all 0 when there are no votes.
    static func percents(_ counts: [Int]) -> [Int] {
        let total = counts.reduce(0, +)
        if total == 0 { return [Int](repeating: 0, count: counts.count) }
        let raw = counts.map { Double($0) * 100.0 / Double(total) }
        var out = raw.map { Int($0) }
        var left = 100 - out.reduce(0, +)
        let order = raw.enumerated().sorted { ($0.element - Double(Int($0.element))) > ($1.element - Double(Int($1.element))) }
        for e in order where left > 0 { out[e.offset] += 1; left -= 1 }
        return out
    }

    /// Results are shown after the member voted or once the poll has ended.
    static func showResults(_ p: Poll, myVote: Int?, now: Int64) -> Bool { myVote != nil || !isOpen(p, now: now) }

    static func cleanOptions(_ raw: [String]) -> [String] {
        raw.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(optionMax)) }.filter { !$0.isEmpty }
    }

    /// nil when the form is valid, otherwise the message to show (same texts as Android).
    static func validate(question: String, options: [String], endsAt: Int64, now: Int64) -> String? {
        let o = cleanOptions(options)
        if question.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 { return "Enter the poll question" }
        if o.count < minOptions { return "Enter at least 2 options" }
        if o.count > maxOptions { return "Up to 6 options" }
        if Set(o.map { $0.lowercased() }).count != o.count { return "Options must be different" }
        if endsAt <= now + 5 * 60_000 { return "Pick an end date and time in the future" }
        if endsAt > now + maxDurationMs { return "A poll can run for up to 60 days" }
        return nil
    }

    static func endsText(_ p: Poll, now: Int64) -> String {
        if !isOpen(p, now: now) { return "Poll ended" }
        let ms = p.endsAt - now
        let d = ms / day, h = ms / 3_600_000, m = ms / 60_000
        if d >= 2 { return "Ends in \(d) days" }
        if h >= 2 { return "Ends in \(h) hours" }
        if m >= 2 { return "Ends in \(m) minutes" }
        return "Ends soon"
    }
}
