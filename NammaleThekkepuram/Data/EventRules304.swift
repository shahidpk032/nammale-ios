import Foundation

// 3.0.4: rules for event registration, the delete lock, document reminders and auto scroll. Same rules as Android data/V304.kt.
// No app code is used here, so ci/V304Tests.swift can test this file alone.

enum EventRules304 {
    static let maxPeople = 10
    static let dayMs: Int64 = 86_400_000
    private static let gst = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!

    private static func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func hiddenApple(_ email: String) -> Bool { clean(email).lowercased().hasSuffix("@privaterelay.appleid.com") }
    static func emailError(_ email: String) -> String? {
        let e = clean(email)
        if e.count > 120 || e.range(of: "^[^\\s@<>,;\"]+@[^\\s@<>,;\"]+\\.[^\\s@<>,;\"]{2,}$", options: .regularExpression) == nil { return "Enter your email, like name@example.com" }
        return hiddenApple(e) ? "This is a hidden Apple email. Enter another email." : nil
    }
    static func phoneError(_ phone: String) -> String? {
        (9...15).contains(phone.filter { $0.isNumber }.count) ? nil : "Enter your WhatsApp number with the country code"
    }
    static func people(_ adults: Int, _ kids: Int) -> String {
        "\(adults) \(adults == 1 ? "adult" : "adults")" + (kids > 0 ? ", \(kids) \(kids == 1 ? "kid" : "kids")" : "")
    }

    /// Start of the event day in Dubai (ms).
    static func dayStart(_ ymd: String) -> Int64? {
        let p = clean(ymd).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = gst
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])).map { Int64($0.timeIntervalSince1970 * 1000) }
    }
    private static func words(_ ms: Int64) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = gst; f.dateFormat = "EEE, d MMM yyyy"
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    static func niceDate(_ ymd: String) -> String { dayStart(ymd).map(words) ?? clean(ymd) }
    /// Last full day a registration can still be changed: 8 days before the event.
    static func lastChange(_ ymd: String) -> String { dayStart(ymd).map { words($0 - 8 * dayMs) } ?? "" }

    /// A live event cannot be deleted or closed until its date has passed (Dubai time). Same rule as the server.
    static func deleteLocked(category: String, status: String, eventDate: String, now: Int64) -> Bool {
        guard category == "events", status == "approved", let s = dayStart(eventDate) else { return false }
        return now < s + dayMs
    }

    /// The message a member sends to the own WhatsApp.
    static func whatsAppText(number: Int, title: String, eventDate: String, venue: String, adults: Int, kids: Int, locked: Bool) -> String {
        var l = ["*Your number: #\(number)*", clean(title)]
        if !clean(eventDate).isEmpty { l.append(niceDate(eventDate)) }
        if !clean(venue).isEmpty { l.append(clean(venue)) }
        l += [people(adults, kids), "", "Show this number to the organiser at the event."]
        if !locked && !lastChange(eventDate).isEmpty { l.append("You can change your registration in the app until \(lastChange(eventDate)).") }
        l += ["", "Nammale Thekkepuram"]
        return l.joined(separator: "\n")
    }
}

/// Document expiry reminders: names and dates only, kept on this iPhone.
struct Doc304: Codable, Equatable, Identifiable {
    var id: String, name: String, date: String
}

enum DocRules304 {
    static let standard = [("eid", "Emirates ID"), ("visa", "Visa"), ("passport", "Passport"), ("car", "Car registration")]
    static let before = [60, 30, 7]

    static func merged(_ saved: [Doc304]) -> [Doc304] {
        standard.map { s in saved.first { $0.id == s.0 } ?? Doc304(id: s.0, name: s.1, date: "") } + saved.filter { d in !standard.contains { $0.0 == d.id } }
    }
    static func day(_ ymd: String, hour: Int, cal: Calendar = .current) -> Date? {
        let p = ymd.trimmingCharacters(in: .whitespaces).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour))
    }
    static func daysLeft(_ ymd: String, now: Date = Date(), cal: Calendar = .current) -> Int? {
        guard let d = day(ymd, hour: 12, cal: cal), let n = cal.date(bySettingHour: 12, minute: 0, second: 0, of: now) else { return nil }
        return cal.dateComponents([.day], from: n, to: d).day
    }
    /// Reminders still to come (9 AM, 60, 30 and 7 days before): time and days left, the nearest first.
    static func coming(_ ymd: String, now: Date = Date(), cal: Calendar = .current) -> [(Date, Int)] {
        before.compactMap { n -> (Date, Int)? in
            guard let d = day(ymd, hour: 9, cal: cal), let at = cal.date(byAdding: .day, value: -n, to: d), at > now else { return nil }
            return (at, n)
        }.sorted { $0.0 < $1.0 }
    }
    static func leftText(_ days: Int?) -> String {
        guard let d = days else { return "Add the expiry date" }
        if d < 0 { return "Expired \(-d) \(d == -1 ? "day" : "days") ago" }
        return d == 0 ? "Expires today" : "\(d) \(d == 1 ? "day" : "days") left"
    }
}
