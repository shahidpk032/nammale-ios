import Foundation

/// Port of data/Local.kt. Small on-device store (UserDefaults). Background refresh reads the member's profile and
/// notification choices from here so it never needs the private users/{uid} document while the app is closed.
final class Local {
    private let sp = UserDefaults.standard
    private func s(_ k: String, _ d: String = "") -> String { sp.string(forKey: k) ?? d }
    private func b(_ k: String, _ d: Bool) -> Bool { sp.object(forKey: k) == nil ? d : sp.bool(forKey: k) }
    private func l(_ k: String) -> Int64 { (sp.object(forKey: k) as? NSNumber)?.int64Value ?? 0 }

    // ---- cached profile for background work ----
    func saveProfile(_ u: UserProfile, isAdmin: Bool) {
        sp.set(u.uid, forKey: "uid"); sp.set(u.fullName, forKey: "name"); sp.set(u.gender, forKey: "gender")
        sp.set(u.bloodGroup, forKey: "blood"); sp.set(u.donor, forKey: "donor"); sp.set(u.emirate, forKey: "emirate")
        sp.set(u.area, forKey: "area"); sp.set(u.skills, forKey: "skills")
        sp.set(u.isApproved, forKey: "approved"); sp.set(isAdmin, forKey: "admin")
    }

    func clearProfile() {
        for k in ["uid", "name", "gender", "blood", "donor", "skills"] { sp.removeObject(forKey: k) }
        sp.set(false, forKey: "approved"); sp.set(false, forKey: "admin")
    }

    var uid: String { s("uid") }
    var name: String { s("name") }
    var gender: String { s("gender") }
    var blood: String { s("blood") }
    var donor: Bool { b("donor", false) }
    var emirate: String { s("emirate", "DXB") }
    var area: String { s("area") }
    var approved: Bool { b("approved", false) }
    var admin: Bool { b("admin", false) }
    var skills: [String] { sp.stringArray(forKey: "skills") ?? [] }

    // ---- notification choices (mirrored to users/{uid}/settings/notifications) ----
    func notif(_ key: String) -> Bool { b("n_\(key)", true) }
    func setNotif(_ key: String, _ on: Bool) { sp.set(on, forKey: "n_\(key)") }
    func allNotif() -> [String: Bool] {
        var m: [String: Bool] = [:]
        for k in NotifKeys.choices.map({ $0.1 }) + [NotifKeys.events, NotifKeys.ladies, NotifKeys.rates, NotifKeys.digest, NotifKeys.bigmove] { m[k] = notif(k) }
        return m
    }

    // ---- poll cursors ----
    var lastSeenPostMs: Int64 {
        get { let v = l("lastSeen"); if v == 0 { let n = nowMs(); sp.set(NSNumber(value: n), forKey: "lastSeen"); return n }; return v }
        set { sp.set(NSNumber(value: newValue), forKey: "lastSeen") }
    }
    var lastDigestMs: Int64 {
        get { let v = l("lastDigest"); return v == 0 ? nowMs() - 86_400_000 : v }
        set { sp.set(NSNumber(value: newValue), forKey: "lastDigest") }
    }
    var lastInrFetchMs: Int64 {
        get { l("lastInr") }
        set { sp.set(NSNumber(value: newValue), forKey: "lastInr") }
    }

    /// ids already shown as a notification. Returns false when already shown.
    func markNotified(_ id: String) -> Bool {
        var list = sp.stringArray(forKey: "notified") ?? []
        if list.contains(id) { return false }
        list.append(id)
        if list.count > 300 { list = Array(list.suffix(300)) }
        sp.set(list, forKey: "notified")
        return true
    }

    // ---- rate alerts: fire once per crossing, re-arm when the rate crosses back ----
    func alertFired(_ id: String) -> Bool { b("ra_\(id)", false) }
    func setAlertFired(_ id: String, _ fired: Bool) { sp.set(fired, forKey: "ra_\(id)") }

    // ---- prayer place, pending deep link / invite email ----
    var prayerPlace: String { get { s("prayerPlace") } set { sp.set(newValue, forKey: "prayerPlace") } }
    var pendingPostId: String { get { s("pendingPost") } set { sp.set(newValue, forKey: "pendingPost") } }
    /// 3.0.8 Build 77: queues ANY tapped notification route (rate/petrol, prayer, events, quran, admin, post/..., etc.) across cold start until MainShell is ready.
    var pendingRoute: String { get { s("pendingRoute") } set { sp.set(newValue, forKey: "pendingRoute") } }
    var pendingInviteEmail: String { get { s("pendingInviteEmail") } set { sp.set(newValue, forKey: "pendingInviteEmail") } }
    var prayerAlertsOn: Bool { get { b("prayerAlertsOn", true) } set { sp.set(newValue, forKey: "prayerAlertsOn") } }
    func prayerAlert(_ name: String) -> Bool { b("prayerAlert_\(name)", true) }
    func setPrayerAlert(_ name: String, _ on: Bool) { sp.set(on, forKey: "prayerAlert_\(name)") }
    var prayerNotifAsked: Bool { get { b("prayerNotifAsked", false) } set { sp.set(newValue, forKey: "prayerNotifAsked") } }
    /// place actually shown on the Prayer screen (chosen place, else the member's emirate), for alerts
    var prayerPlaceResolved: String { get { s("prayerPlaceResolved") } set { sp.set(newValue, forKey: "prayerPlaceResolved") } }
    /// the last email this device sent an invite link to (used if the link is opened on the same device)
    var lastInviteSentEmail: String { get { s("lastInviteSent") } set { sp.set(newValue, forKey: "lastInviteSent") } }
    var pendingInviteBy: String { get { s("pendingInviteBy") } set { sp.set(newValue, forKey: "pendingInviteBy") } }
    var pendingInviteByUid: String { get { s("pendingInviteByUid") } set { sp.set(newValue, forKey: "pendingInviteByUid") } }

    // ---- 2.0.4: current-location finder. Stays on this device only (never written to Firestore). ----
    /// "auto" = follow the device location (default); "manual" = the place in `prayerPlace`.
    var locMode: String { get { s("locMode", "auto") } set { sp.set(newValue, forKey: "locMode") } }
    private func dbl(_ k: String) -> Double { Double(s(k)) ?? .nan }
    /// last coarse fix inside the UAE, and the nearest place code (PRAYER_PLACES)
    var autoLat: Double { get { dbl("autoLat") } set { sp.set(String(newValue), forKey: "autoLat") } }
    var autoLng: Double { get { dbl("autoLng") } set { sp.set(String(newValue), forKey: "autoLng") } }
    var autoPlace: String { get { s("autoPlace") } set { sp.set(newValue, forKey: "autoPlace") } }
    var autoAtMs: Int64 { get { l("autoAt") } set { sp.set(NSNumber(value: newValue), forKey: "autoAt") } }
    var locAsked: Bool { get { b("locAsked", false) } set { sp.set(newValue, forKey: "locAsked") } }
    func clearAutoFix() { for k in ["autoLat", "autoLng", "autoPlace", "autoAt"] { sp.removeObject(forKey: k) } }

    // ---- 2.0.4: flights ----
    var flightOrigin: String { get { s("flightOrigin") } set { sp.set(newValue, forKey: "flightOrigin") } }
    /// per flight alert: whether a "below target" alert has fired (re-arms when the fare goes back up)
    func flightAlertFired(_ id: String) -> Bool { b("fa_fired_\(id)", false) }
    func setFlightAlertFired(_ id: String, _ fired: Bool) { sp.set(fired, forKey: "fa_fired_\(id)") }
    /// per flight alert: reference fare for "any price drop" alerts
    func flightAlertBase(_ id: String) -> Double { dbl("fa_base_\(id)") }
    func setFlightAlertBase(_ id: String, _ v: Double) { sp.set(String(v), forKey: "fa_base_\(id)") }

    // ---- AI client-side daily cap ----
    private func dayKey() -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"
        return f.string(from: Date())
    }
    func aiCountToday() -> Int { s("ai_day") == dayKey() ? sp.integer(forKey: "ai_count") : 0 }
    func aiIncrement() {
        let day = dayKey()
        let c = (s("ai_day") == day ? sp.integer(forKey: "ai_count") : 0) + 1
        sp.set(day, forKey: "ai_day"); sp.set(c, forKey: "ai_count")
    }
}
