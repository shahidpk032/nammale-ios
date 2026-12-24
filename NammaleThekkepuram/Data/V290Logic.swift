import Foundation

/// 2.9.0 pure business logic (unit tested in ci/V290Tests.swift via standalone swiftc).
public enum HomeAllowlistLogic290 {
    /// 8 Post-collection categories allowed on Home & "View all" (plus Volunteer and Podcast collections = 10 total).
    public static let allowedPostCats: Set<String> = [
        "news", "demise", "jobs", "events", "rooms", "help", "blood"
    ]

    public static func allowed(
        category: String,
        hideFromHome: Bool,
        isAuto: Bool,
        isRuleAlert: Bool,
        isLocalNews: Bool,
        isExternalJob: Bool,
        isMemberMade: Bool,
        isLadiesOnly: Bool = false
    ) -> Bool {
        // 2.9.6: all public member posts appear on Home newest-first; Ladies Only stays strictly private
        if hideFromHome { return false }
        if category == "committee" { return false }   // 3.0.0: committee notes are private; rule alerts show in UAE Govt
        if isLadiesOnly || category == "ladies" || category == "ladiesDiscount" { return false }
        if isRuleAlert { return false }
        if category == "news" && (isAuto || isLocalNews) { return false }
        if category == "jobs" && (isAuto || isExternalJob) { return false }
        return isMemberMade
    }
}

public enum PostLimitLogic290 {
    public static let maxPerDay = 5
    public static let limitMessage = "You did good today — let's start tomorrow!"

    public static func dubaiDayKey(nowMs: Int64) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: Date(timeIntervalSince1970: Double(nowMs) / 1000.0))
    }

    public static func canPost(todayCount: Int, isAdmin: Bool) -> Bool {
        isAdmin || todayCount < maxPerDay
    }
}

public struct MalabarDish290: Equatable {
    public let emoji: String
    public let name: String
    public let note: String
    public init(emoji: String, name: String, note: String) {
        self.emoji = emoji; self.name = name; self.note = note
    }
}

public enum SurprisesLogic290 {
    public static let malabarDishes: [MalabarDish290] = [
        MalabarDish290(emoji: "🍛", name: "Kozhikode Dum Biryani", note: "Best paired with a warm cup of Sulaimani"),
        MalabarDish290(emoji: "🦪", name: "Kallummakkaya (Stuffed Mussels)", note: "Crispy, spiced Kozhikode coastal favourite"),
        MalabarDish290(emoji: "🥘", name: "Pathiri & Kozhikode Chicken Curry", note: "Soft rice pathiri with rich Malabar gravy"),
        MalabarDish290(emoji: "🍌", name: "Unnakkaya & Sulaimani", note: "Sweet banana spindles for a relaxed evening"),
        MalabarDish290(emoji: "🥧", name: "Chattipathiri", note: "Layered Malabar classic for the whole family"),
        MalabarDish290(emoji: "🍖", name: "Beef Dry Fry & Flaky Porotta", note: "Peppery, slow-roasted hometown comfort"),
        MalabarDish290(emoji: "🐟", name: "Malabar Fish Curry & Choru", note: "Tangy kudampuli curry that tastes like home"),
        MalabarDish290(emoji: "🍮", name: "Mutta Mala & Pinjanathappam", note: "Traditional Thekkepuram sweet treat"),
    ]

    public static let heritageFacts: [String] = [
        "Mishkal Mosque in Kuttichira dates back to the 14th century — built in traditional Kerala timber architecture without minarets, standing for over 650 years.",
        "Kuttichira's iconic Chirakulam pond has been the peaceful gathering heart of Thekkepuram families for generations.",
        "Thekkepuram's historic tharavad homes around Kuttichira were built with hand-carved teakwood and spacious nadumuttam courtyards for extended families.",
        "For centuries, Kozhikode's Beypore and Kuttichira mariners sailed wooden urus across the Arabian Sea straight to the ports of the Gulf.",
    ]

    public static func matchesHeritageQuery(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return q.contains("thekkepuram") || q.contains("kuttichira")
    }

    public static func heritageFact(for query: String, seed: Int = 0) -> String {
        let h = abs(query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hashValue &+ seed)
        return heritageFacts[h % heritageFacts.count]
    }

    public static func pullWhisper(nowMs: Int64, fajrHour: Double = 5.5) -> String? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!
        let d = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
        let comps = cal.dateComponents([.hour, .minute], from: d)
        let hour = Double(comps.hour ?? 12) + Double(comps.minute ?? 0) / 60.0
        if hour >= 1.0 && hour < 4.0 { return "Still awake? Get some rest" }
        if hour >= (fajrHour - 0.5) && hour <= (fajrHour + 0.75) { return "Early riser — barakah in the morning." }
        return nil
    }
}

public struct AdaptiveTip290: Equatable {
    public let tag: String
    public let title: String
    public let body: String
    public init(tag: String, title: String, body: String) {
        self.tag = tag; self.title = title; self.body = body
    }
}

public enum SmartCapLogic290 {
    public static let maxPerDay = 1
    public static let maxPerWeek = 3
    public static let minGapMs: Int64 = 18 * 3600 * 1000

    public static func canDeliverAlert(
        sentTimestamps: [Int64],
        nowMs: Int64,
        inQuietHours: Bool,
        ignoredStreak: Int
    ) -> Bool {
        if inQuietHours { return false }
        if ignoredStreak >= 2 { return false }
        let dayAgo = nowMs - 24 * 3600 * 1000
        let weekAgo = nowMs - 7 * 24 * 3600 * 1000
        let lastDay = sentTimestamps.filter { $0 >= dayAgo && $0 <= nowMs }.count
        if lastDay >= maxPerDay { return false }
        let lastWeek = sentTimestamps.filter { $0 >= weekAgo && $0 <= nowMs }.count
        if lastWeek >= maxPerWeek { return false }
        if let latest = sentTimestamps.max(), latest > 0 && (nowMs - latest) < minGapMs { return false }
        return true
    }
}
