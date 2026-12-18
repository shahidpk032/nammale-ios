import Foundation

/// 2.8.8: Planned local reminder for an approved upcoming Event.
struct EventReminderPlan: Equatable {
    let postId: String
    let kind: String
    let title: String
    let body: String
    let fireDate: Date
}

/// 2.8.8: Pure scheduling logic for Event reminders ("Are you ready?" / "Are you still interested?")
/// and optional "Last date to register" validation. Evaluated in Asia/Dubai (UTC+4).
enum EventReminderLogic {
    static let kindOptedIn = "opted_in"
    static let kindNonOptedDeadline = "non_opted_deadline"
    static let kindNonOptedEvent = "non_opted_event"

    static var dubaiCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!
        return cal
    }

    static func parseDubaiDate(_ ymd: String) -> (Int, Int, Int)? {
        let raw = ymd.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = raw.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return nil }
        let cal = dubaiCalendar
        var comps = DateComponents()
        comps.calendar = cal
        comps.timeZone = cal.timeZone
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 9
        guard let date = cal.date(from: comps) else { return nil }
        let back = cal.dateComponents([.year, .month, .day], from: date)
        guard back.year == y && back.month == m && back.day == d else { return nil }
        return (y, m, d)
    }

    static func dubai9am(_ y: Int, _ m: Int, _ d: Int, offsetDays: Int = 0) -> Date {
        let cal = dubaiCalendar
        var comps = DateComponents()
        comps.timeZone = cal.timeZone
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 9; comps.minute = 0; comps.second = 0
        let base = cal.date(from: comps)!
        if offsetDays == 0 { return base }
        return cal.date(byAdding: .day, value: offsetDays, to: base)!
    }

    static func validateRegistrationLastDate(_ regLastDate: String, eventDate: String) -> String? {
        let raw = regLastDate.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty { return nil }
        guard let reg = parseDubaiDate(raw) else {
            return "Enter the last date to register as YYYY-MM-DD, or leave blank"
        }
        if let ev = parseDubaiDate(eventDate),
           dubai9am(reg.0, reg.1, reg.2) > dubai9am(ev.0, ev.1, ev.2) {
            return "Last date to register cannot be after the event date"
        }
        return nil
    }

    static func plan(
        postId: String,
        title: String,
        eventDate: String,
        registrationLastDate: String,
        approved: Bool,
        optedIn: Bool,
        now: Date
    ) -> EventReminderPlan? {
        let pid = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard approved, !pid.isEmpty, let ev = parseDubaiDate(eventDate) else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = trimmed.isEmpty ? "Community event" : trimmed
        let dayBefore = dubai9am(ev.0, ev.1, ev.2, offsetDays: -1)

        if optedIn {
            guard dayBefore > now else { return nil }
            return EventReminderPlan(
                postId: pid,
                kind: kindOptedIn,
                title: "Are you ready?",
                body: "Tomorrow: \(cleanTitle) — see you there!",
                fireDate: dayBefore
            )
        }

        if let reg = parseDubaiDate(registrationLastDate) {
            let regDay = dubai9am(reg.0, reg.1, reg.2)
            let evDay = dubai9am(ev.0, ev.1, ev.2)
            let fire = regDay > evDay ? dayBefore : regDay
            guard fire > now else { return nil }
            return EventReminderPlan(
                postId: pid,
                kind: kindNonOptedDeadline,
                title: "Are you still interested?",
                body: "Last day to register for \(cleanTitle). Tap to join!",
                fireDate: fire
            )
        }

        guard dayBefore > now else { return nil }
        return EventReminderPlan(
            postId: pid,
            kind: kindNonOptedEvent,
            title: "Are you still interested?",
            body: "\(cleanTitle) is tomorrow. Still interested? Tap to see details.",
            fireDate: dayBefore
        )
    }
}
