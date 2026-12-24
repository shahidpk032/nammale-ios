import Foundation

/// Port of data/Local205.kt: 2.0.5 on-device state (never written to Firestore unless noted).
final class Local205 {
    private let sp = UserDefaults(suiteName: "nt_v205") ?? .standard
    private func l(_ k: String) -> Int64 { (sp.object(forKey: k) as? NSNumber)?.int64Value ?? 0 }
    private func i(_ k: String, _ d: Int) -> Int { sp.object(forKey: k) == nil ? d : sp.integer(forKey: k) }

    private var firstRun: Int64 {
        let v = l("firstRun"); if v != 0 { return v }
        let n = nowMs(); sp.set(NSNumber(value: n), forKey: "firstRun"); return n
    }

    // ---- unread badges + "New since your last visit" ----
    func lastOpened(_ tab: String) -> Int64 { let v = l("open_\(tab)"); return v == 0 ? firstRun : v }
    func markOpened(_ tab: String) {
        sp.set(NSNumber(value: nowMs()), forKey: "open_\(tab)")
        Task { @MainActor in Feed300.shared.recount() }   // 3.0.0: the red dots and counts follow at once
    }

    // ---- quiet hours (minutes after midnight, device time) ----
    var quietOn: Bool { get { sp.bool(forKey: "quietOn") } set { sp.set(newValue, forKey: "quietOn") } }
    var quietStart: Int { get { i("quietStart", 22 * 60) } set { sp.set(newValue, forKey: "quietStart") } }
    var quietEnd: Int { get { i("quietEnd", 7 * 60) } set { sp.set(newValue, forKey: "quietEnd") } }

    func inQuietHours(_ date: Date = Date()) -> Bool {
        if !quietOn { return false }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let s = quietStart, e = quietEnd
        if s == e { return false }
        return s < e ? (m >= s && m < e) : (m >= s || m < e)
    }

    // ---- small id sets ----
    private func set(_ key: String) -> [String] { sp.stringArray(forKey: key) ?? [] }
    @discardableResult private func addTo(_ key: String, _ id: String, cap: Int = 500) -> Bool {
        var s = set(key)
        if s.contains(id) { return false }
        s.append(id)
        if s.count > cap { s.removeFirst(s.count - cap) }
        sp.set(s, forKey: key); return true
    }
    func has(_ key: String, _ id: String) -> Bool { set(key).contains(id) }

    /// posts this member already counted in "Seen by"
    @discardableResult func markViewed(_ id: String) -> Bool { addTo("viewed", id, cap: 1000) }
    func viewed(_ id: String) -> Bool { has("viewed", id) }
    /// posts this member said Ameen on
    @discardableResult func markAmeen(_ id: String) -> Bool { addTo("ameen", id, cap: 1000) }
    func ameened(_ id: String) -> Bool { has("ameen", id) }
    /// generic "done once" keys: expiry reminders, welcome notification ...
    func once(_ key: String) -> Bool { addTo("once", key, cap: 800) }

    // ---- presence: write lastActive at most every few minutes ----
    var lastPresenceMs: Int64 { get { l("presence") } set { sp.set(NSNumber(value: newValue), forKey: "presence") } }

    // ---- worker cursors (volunteer needs, govt items) ----
    func cursor(_ name: String) -> Int64 {
        let v = l("cur_\(name)"); if v != 0 { return v }
        let n = nowMs(); setCursor(name, n); return n
    }
    func setCursor(_ name: String, _ v: Int64) { sp.set(NSNumber(value: v), forKey: "cur_\(name)") }

    // ---- Walkers ----
    var stepGoal: Int { get { i("stepGoal", 6000) } set { sp.set(newValue, forKey: "stepGoal") } }
    var leaderboardOptIn: Bool { get { sp.bool(forKey: "lbOptIn") } set { sp.set(newValue, forKey: "lbOptIn") } }
    /// "yyyy-MM-dd" -> steps, last 60 days
    func stepDays() -> [String: Int] { (sp.dictionary(forKey: "stepDays") as? [String: Int]) ?? [:] }
    func saveStepDays(_ m: [String: Int]) {
        let keep = m.keys.sorted().suffix(60)
        var o: [String: Int] = [:]; for k in keep { o[k] = m[k] }
        sp.set(o, forKey: "stepDays")
    }
    var lastStepUploadMs: Int64 { get { l("stepUp") } set { sp.set(NSNumber(value: newValue), forKey: "stepUp") } }

    // ---- saved posts mirror (source of truth: users/{uid}/settings/saved) ----
    func savedIds() -> [String] { sp.stringArray(forKey: "saved") ?? [] }
    func setSavedIds(_ ids: [String]) { sp.set(ids, forKey: "saved") }

    // ---- 2.0.6 blocked members mirror (source of truth: users/{uid}/settings/blocked { uids, names }) ----
    func blockedNames() -> [String: String] { (sp.dictionary(forKey: "blocked") as? [String: String]) ?? [:] }
    func blockedUids() -> Set<String> { Set(blockedNames().keys) }
    func setBlocked(_ m: [String: String]) {
        sp.set(m, forKey: "blocked")
        NotificationCenter.default.post(name: .ntBlockedChanged, object: nil)
    }

    // ---- server push: topics this phone is subscribed to ----
    var topics: [String] { get { sp.stringArray(forKey: "topics") ?? [] } set { sp.set(newValue, forKey: "topics") } }
}

extension Notification.Name { static let ntBlockedChanged = Notification.Name("ntBlockedChanged") }

extension Local205 {
    // ---- 2.8.5 Thanos snap (port of Local205.kt): posts this member has seen, with what is needed to draw them once more as they crumble ----
    private static let day30: Int64 = 30 * 86_400_000
    private func shownMap() -> [String: [String: Any]] { (sp.dictionary(forKey: "shown") as? [String: [String: Any]]) ?? [:] }
    private func num(_ j: [String: Any], _ k: String) -> Int64 { (j[k] as? NSNumber)?.int64Value ?? 0 }

    func rememberShown(_ posts: [Post]) {
        if posts.isEmpty { return }
        let now = nowMs()
        var o = shownMap()
        var changed = false
        for p in posts {
            if p.noExpiry || p.expiresAt <= now || o[p.id] != nil { continue }
            var j: [String: Any] = ["e": NSNumber(value: p.expiresAt), "c": p.category, "t": String(p.title.prefix(140)),
                       "a": p.area, "m": p.emirate, "n": p.posterName, "ap": NSNumber(value: p.approvedAt)]
            // iPhone: the Home feed only shows member-made posts, so keep what that check needs
            j["u"] = p.posterUid
            for k in ["auto", "localNews", "jobPortal", "externalJob", "adminAdded", "hideFromHome", "pinnedHomeEvent"] { if let b = p.x[k] as? Bool { j[k] = b } }
        if p.pinnedHomeEventAt > 0 { j["pinnedHomeEventAt"] = p.pinnedHomeEventAt }
            if let src = p.x["source"] as? String { j["source"] = src }
            if let ab = p.x["addedBy"] as? String { j["addedBy"] = ab }
            o[p.id] = j
            changed = true
        }
        // keep the record small: drop entries that expired more than 30 days ago
        for (k, j) in o where num(j, "e") < now - Self.day30 { o.removeValue(forKey: k); changed = true }
        if changed { sp.set(o, forKey: "shown") }
    }

    /// Posts this member saw before they expired and has not yet watched crumble. Removed once snapped.
    func dueToSnap(_ cats: Set<String>?, now: Int64 = nowMs()) -> [Post] {
        var out: [Post] = []
        for (id, j) in shownMap() {
            let e = num(j, "e")
            if e > now || e < now - Self.day30 { continue }
            let c = j["c"] as? String ?? ""
            if let cats = cats, !cats.contains(c) { continue }
            var p = Post()
            p.id = id; p.category = c; p.title = j["t"] as? String ?? ""; p.area = j["a"] as? String ?? ""
            p.emirate = j["m"] as? String ?? ""; p.posterName = j["n"] as? String ?? ""; p.status = "approved"
            p.approvedAt = num(j, "ap")
            p.expiresAt = e
            p.posterUid = j["u"] as? String ?? ""
            for k in ["auto", "localNews", "jobPortal", "externalJob", "adminAdded", "hideFromHome", "pinnedHomeEvent", "pinnedHomeEventAt", "source", "addedBy"] { if let v = j[k] { p.x[k] = v } }
            out.append(p)
        }
        return out.sorted { $0.expiresAt > $1.expiresAt }
    }

    func snapped(_ id: String) {
        var o = shownMap()
        o.removeValue(forKey: id)
        sp.set(o, forKey: "shown")
    }

    /// a post that is still live again (extended) is not snapped
    func forgetShown(_ ids: [String]) {
        if ids.isEmpty { return }
        var o = shownMap()
        ids.forEach { o.removeValue(forKey: $0) }
        sp.set(o, forKey: "shown")
    }
}
