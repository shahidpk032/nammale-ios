import Foundation

/// 2.8.2: where a tapped notification opens (same rules as Android NotifRoute).
/// - Sports game alerts (Worker: type smart, kind sports, route "walkers") open Sports. The Worker adds "kind" to the
///   iOS APNs payload from 2.8.2; older pushes without it keep the old behaviour.
/// - A real post id opens the post (post/<id>).
/// - Marker post ids used only to avoid duplicate alerts (podnew_, pod_, fog_, wx_, dg_, ann_, bm_, missed_) are not posts:
///   the payload route is used instead (podcast/<id>, rate/gold, home ...).
/// - Otherwise the payload route, or nil (stay where the app is).
///
/// Next build (notification tap fix): tolerant mapping, same as Android.
/// - The payload is read from the top level and from nested dictionaries ("data", "gcm.notification.*", "fcm_options").
/// - Other key names are accepted (post_id, ntype, cat ...), and a bare category ("jobs", "job") opens that category.
/// - A category with no post / route opens its category page.
/// - The category of a tapped post is remembered so the post screen can fall back to it when the post is gone.
enum NotifRoute {
    static let markers = ["podnew_", "pod_", "fog_", "wx_", "dg_", "ann_", "bm_", "missed_"]

    static func isMarker(_ postId: String) -> Bool { markers.contains { postId.hasPrefix($0) } }

    /// category page to open when the tapped post no longer exists
    static var fallbackRoute: String? = nil
    static var fallbackPostId: String? = nil

    static func categoryRoute(_ category: String?) -> String? {
        let c = (category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if c.isEmpty { return nil }
        let k = c.lowercased().replacingOccurrences(of: "-", with: "_").replacingOccurrences(of: " ", with: "_")
        switch k {
        case "help": return "cat/help"
        case "blood": return "cat/blood"
        case "rooms", "room": return "cat/rooms"
        case "jobs", "job", "jobseekers", "job_seekers", "jobseeker", "job_seeker", "seeker", "seekers", "vacancy": return "cat/jobs"
        case "businesses", "business", "ourbusinesses", "our_businesses", "offers": return "cat/businesses"
        case "events", "event": return "cat/events"
        case "demise", "demise_news", "janaza": return "cat/demise"
        case "classifieds", "classified": return "cat/classifieds"
        case "news": return "cat/news"
        case "innovation", "knowledge", "tips": return "cat/innovation"
        case "hajj", "umrah", "hajj_umrah": return "cat/hajj"   // 2.8.5
        case "carry", "carry_for_me": return "cat/carry"   // 2.8.5
        case "gems", "hidden_gems": return "cat/gems"   // 2.8.7
        case "committee": return "govt"   // 3.0.0: rule alerts are shown in UAE Govt; committee notes are private between admins
        case "support": return "support"
        case "announcement", "announcements": return "home"
        case "freebies": return "cat/freebies"
        case "member_picks": return "cat/member_picks"
        case "senior_travel": return "cat/senior_travel"
        case "ladies", "ladiesdiscount", "ladies_discount", "ladies_only": return "ladies"
        case "school", "school_book", "school_uniform", "school_ride_request", "school_ride_offer",
             "school_tuition", "school_madrasa": return "school"
        case "carpool", "carpool_offer", "carpool_request": return "carpool"
        case "volunteer": return "volunteer"
        case "govt": return "govt"
        case "walkers": return "walkers"
        case "sports": return "sports"
        case "podcast": return "podcast"
        case "supermarket": return "supermarket"
        default: return nil
        }
    }

    static let known: Set<String> = [
        "home", "prayer", "emergency", "more", "cat", "post", "create", "myposts", "rate", "school", "ladies", "biz",
        "support", "invite", "feedback", "askai", "history", "tools", "diaries", "album", "documents", "dua", "podcast", "ramadan",
        "supermarket", "match", "group", "flyer", "sports", "card", "settings", "notifications",
        "profile", "flights", "carpool", "volunteer", "govt", "walkers", "funtime", "fun", "saved", "blocked", "weather",
        "update",   // next update: update reminder opens the App Store
        "rules", "welcome", "event", "admin", "topmember", "aimod", "where2live",
        "uaeguide", "zakat", "relatives", "jobs", "knowledge",
        "cars", "committee", "categories", "find", "paste", "daily_quiz", "offers", "games",   // 3.0.0..3.0.6
    ]

    static func normalizeRoute(_ route: String?) -> String? {
        var r = (route ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if r.isEmpty { return nil }
        if r.hasPrefix("tab:") { r = String(r.dropFirst(4)) }
        if r == "welcome" { return "rules" }
        let low = r.lowercased()
        if low == "petrol" || low == "fuel" { return "rate/petrol" }
        if low == "gold" || low == "rates" { return "rate/gold" }
        if low == "inr" || low == "exchange" { return "rate/inr" }
        if low == "azan" || low == "adhan" { return "prayer" }
        if low == "quiz" || low == "knowledge_challenge" { return "daily_quiz" }
        if low == "approvals" || low == "pending" { return "admin/approvals" }
        let path = r.split(separator: "?", maxSplits: 1).map(String.init).first ?? ""
        let seg = path.split(separator: "/").map(String.init)
        let head = seg.first ?? ""
        if known.contains(head) {
            if head == "cat" {
                guard seg.count > 1 else { return nil }
                guard let mapped = categoryRoute(seg[1]) else { return r }
                let q = r.contains("?") ? "?" + r.split(separator: "?", maxSplits: 1).map(String.init)[1] : ""
                return mapped.hasPrefix("cat/") ? mapped + q : mapped
            }
            // 3.0.0 fix: a bare "jobs" notification route still opens the Jobs category ("jobs/cv" keeps the CV Maker)
            if head == "jobs" && seg.count == 1 { return "cat/jobs" }
            return r
        }
        return categoryRoute(r)
    }

    static let typeRoute: [String: String] = [
        "volunteer": "volunteer", "govt": "govt", "newmember": "admin/approvals", "welcome": "rules",
        "prayer": "prayer", "azan": "prayer", "adhan": "prayer",
        "sports": "sports", "podcast": "podcast",
        "petrol": "rate/petrol", "fuel": "rate/petrol", "gold": "rate/gold", "rates": "rate/gold", "inr": "rate/inr",
        "quiz": "daily_quiz", "daily_quiz": "daily_quiz", "knowledge": "daily_quiz", "knowledge_challenge": "daily_quiz",
        "admin": "admin/approvals", "approvals": "admin/approvals", "pending": "admin/approvals",
        "settings": "settings", "notifications": "settings",
    ]

    static func resolve(postId: String?, route: String?, kind: String? = nil, type: String? = nil, category: String? = nil) -> String? {
        let pid = (postId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let k = (kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let t = (type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cat = categoryRoute(category)
        if k == "sports" || t == "sports" { return "sports" }
        if !pid.isEmpty && !isMarker(pid) {
            fallbackPostId = pid
            fallbackRoute = cat
            return "post/\(pid)"
        }
        if let r = normalizeRoute(route) {
            if !(r.hasPrefix("post/") && isMarker(String(r.dropFirst(5)))) { return r }
        }
        if pid.hasPrefix("podnew_") || pid.hasPrefix("pod_") {
            let id = String(pid.drop(while: { $0 != "_" }).dropFirst())
            return id.isEmpty ? "podcast" : "podcast/\(id)"
        }
        if pid.hasPrefix("dg_") { return "rate/gold" }
        if let c = cat { return c }
        if let r = typeRoute[t] { return r }
        return nil
    }

    /// Flattens the notification userInfo: top-level keys first, then nested "data" / "payload" dictionaries and
    /// "gcm.notification.<key>" keys. Values become strings.
    static func flatten(_ info: [AnyHashable: Any]) -> [String: String] {
        var out: [String: String] = [:]
        func str(_ v: Any) -> String? {
            if let s = v as? String { return s }
            if let n = v as? NSNumber { return n.stringValue }
            return nil
        }
        func put(_ k: String, _ v: Any, override: Bool) {
            guard let s = str(v), !s.trimmingCharacters(in: .whitespaces).isEmpty else { return }
            if override || out[k] == nil { out[k] = s }
        }
        for (k, v) in info { if let k = k as? String { put(k, v, override: true) } }
        for nested in ["data", "payload", "custom", "gcm.notification.data"] {
            if let d = info[nested] as? [AnyHashable: Any] {
                for (k, v) in d { if let k = k as? String { put(k, v, override: false) } }
            } else if let s = info[nested] as? String, let data = s.data(using: .utf8),
                      let d = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                for (k, v) in d { put(k, v, override: false) }
            }
        }
        for (k, v) in info {
            if let k = k as? String, k.hasPrefix("gcm.notification.") {
                put(String(k.dropFirst("gcm.notification.".count)), v, override: false)
            }
        }
        return out
    }

    static func route(from info: [AnyHashable: Any]) -> String? {
        let d = flatten(info)
        func first(_ keys: [String]) -> String? { keys.compactMap { d[$0] }.first }
        if let surahStr = first(["surah", "surahNumber"]), let surah = Int(surahStr), surah >= 1, surah <= 114 {
            if let ayahStr = first(["ayah", "ayahNumber"]), let ayah = Int(ayahStr), ayah >= 1 {
                return "knowledge/surah/\(surah)?a=\(ayah)"
            }
            return "knowledge/surah/\(surah)"
        }
        return resolve(postId: first(["postId", "post_id", "postID", "eventId", "event_id"]),
                       route: first(["route", "click_route", "deeplink"]),
                       kind: first(["kind"]),
                       type: first(["ntype", "type"]),
                       category: first(["category", "cat"]))
    }
}
