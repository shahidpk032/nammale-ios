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
    func markOpened(_ tab: String) { sp.set(NSNumber(value: nowMs()), forKey: "open_\(tab)") }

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
