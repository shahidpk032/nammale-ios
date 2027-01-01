import Foundation

/// 2.9.6 pure logic (parity with Android data/V296Logic.kt):
/// - Compact 8-tile Home (7 pinned categories + More) with Swap-to-Pin
/// - Upcoming Events 2-card Home strip selection (zero extra reads)
/// - Event Day detection (Asia/Dubai date) for Home logo celebration
public enum HomeTilesLogic296 {
    public static let defaultHomeRoutes: [String] = [
        "cat/jobs",
        "cat/demise",
        "cat/news",
        "cat/classifieds",
        "cat/events",
        "group/ourthekkepuram",
        "ladies",
    ]
    public static let homeCatCount = 7
    public static let moreRoute = "more_tiles"

    public static func resolveRoutes(allRoutes: [String], saved: [String]?) -> [String] {
        let valid = Set(allRoutes)
        var picked: [String] = []
        var seen = Set<String>()
        for r in saved ?? [] {
            if valid.contains(r) && seen.insert(r).inserted && picked.count < homeCatCount { picked.append(r) }
        }
        for r in defaultHomeRoutes {
            if valid.contains(r) && seen.insert(r).inserted && picked.count < homeCatCount { picked.append(r) }
        }
        for r in allRoutes {
            if seen.insert(r).inserted && picked.count < homeCatCount { picked.append(r) }
        }
        return Array(picked.prefix(homeCatCount))
    }

    public static func swapRoute(currentHome: [String], incomingRoute: String, replaceSlot: Int) -> [String] {
        guard replaceSlot >= 0 && replaceSlot < currentHome.count else { return currentHome }
        guard !currentHome.contains(incomingRoute) else { return currentHome }
        var next = currentHome
        next[replaceSlot] = incomingRoute
        return next
    }
}

enum UpcomingEventsLogic296 {
    static func dubaiTodayYmd(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: Date(timeIntervalSince1970: Double(nowMs) / 1000.0))
    }

    static func selectPinned(posts: [Post]?, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> [Post] {
        guard let posts = posts, !posts.isEmpty else { return [] }
        return posts.filter { p in
            p.category == Cat.events.id
                && p.status == "approved"
                && !p.closed
                && p.pinnedHomeEvent
                && (p.noExpiry || p.expiresAt <= 0 || p.expiresAt > nowMs)
        }.sorted { a, b in
            if a.pinnedHomeEventAt != b.pinnedHomeEventAt { return a.pinnedHomeEventAt > b.pinnedHomeEventAt }
            return a.createdAt > b.createdAt
        }.prefix(2).map { $0 }
    }

    static func isEventDayToday(posts: [Post]?, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        guard let posts = posts, !posts.isEmpty else { return false }
        let today = dubaiTodayYmd(nowMs: nowMs)
        return posts.contains { p in
            guard p.category == Cat.events.id, p.status == "approved", !p.closed,
                  (p.noExpiry || p.expiresAt <= 0 || p.expiresAt > nowMs) else { return false }
            let d = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return String(d.prefix(10)) == today
        }
    }
}
