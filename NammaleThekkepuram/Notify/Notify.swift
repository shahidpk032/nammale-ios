import Foundation
import UIKit
import UserNotifications
import BackgroundTasks

// Port of notify/Notify.kt + work/Workers.kt + notify/PrayerAlerts.kt.
// Spark plan = no Cloud Functions and (phase 1) no APNs, so delivery is on-device: the app checks Firestore with
// one small query when it opens and whenever iOS grants a background refresh, then raises local notifications.

/// Taps on notifications land here; AppRoot routes them ("post/<id>", "prayer", "school?tab=2", "rate/<type>", "home").
@MainActor
final class NavBus: ObservableObject {
    static let shared = NavBus()
    @Published var request: String? = nil
    func go(_ route: String) { request = route }
}

enum Channel: String { case important, events, category, rates, digest, prayer, flights }

enum Notifier {
    static func requestPermission() async -> Bool {
        #if SCREENSHOTS
        return true
        #endif
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func show(_ channel: Channel, title: String, body: String, postId: String? = nil, route: String? = nil, tag: String? = nil, customSound: String? = nil, category: String? = nil) {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        // 2.0.5 quiet hours: member-set night window, delivered silently (no sound, no banner)
        let quiet = Graph.local205.inQuietHours()
        // 2.3.0 #48: custom sound ("" = the member chose Silent)
        c.sound = quiet ? nil : (customSound == nil ? .default : (customSound!.isEmpty ? nil : UNNotificationSound(named: UNNotificationSoundName(customSound!))))
        c.threadIdentifier = channel.rawValue
        if #available(iOS 15.0, *) { c.interruptionLevel = quiet ? .passive : channel == .important ? .timeSensitive : .active }
        var info: [String: String] = [:]
        if let p = postId { info["postId"] = p }
        if let r = route { info["route"] = r }
        if let c = category, !c.isEmpty { info["category"] = c }   // next build: category fallback for the tap
        c.userInfo = info
        let id = tag ?? postId ?? route ?? UUID().uuidString
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// 2.4.0 #81: post ids of alerts still in Notification Center (server pushes carry postId; their id is the post id via apns-collapse-id).
    static func deliveredPostIds() async -> Set<String> {
        let list = await UNUserNotificationCenter.current().deliveredNotifications()
        var out = Set<String>()
        for n in list {
            out.insert(n.request.identifier)
            if let pid = n.request.content.userInfo["postId"] as? String, !pid.isEmpty { out.insert(pid) }
        }
        return out
    }

    static func showPost(_ channel: Channel, _ p: Post, prefix: String = "") {
        if !p.posterUid.isBlank && Graph.local205.blockedUids().contains(p.posterUid) { return }     // 2.0.6: blocked member
        // 2.0.5: the title names the tab; tapping opens the post
        let tab = Tabs.forCat(p.cat)
        let title: String
        if p.cat == .demise { title = "\(tab.label) · Janaza: \(p.xs("deceasedName").ifBlank(p.title))" }
        else if p.isUrgent { title = "URGENT · \(tab.label)" }
        else { title = prefix.ifBlank(tab.label) }
        let body = p.cat == .demise
            ? [p.xs("masjid"), p.xs("prayerTime")].filter { !$0.isBlank }.joined(separator: " · ").ifBlank(p.title)
            : p.title
        show(channel, title: title, body: body, postId: p.id, tag: p.id,
             customSound: p.cat == .demise ? (V230Prefs.demiseAudio ? "inna_lillahi.caf" : "") : nil, category: p.category)   // 2.3.0 #48
    }

    /// Notification tap -> route. 2.8.2: one mapping for every notification (see NotifRoute).
    /// Next build: reads top-level and nested payload keys, key variants and category (NotifRoute.route(from:)).
    static func route(from info: [AnyHashable: Any]) -> String? {
        NotifRoute.route(from: info)
    }
}

/// The notification rule from spec 3.11. Returns the channel to notify on, or nil for "do not notify this member".
enum NotifyRules {
    static func channelFor(_ p: Post, _ l: Local) -> Channel? {
        if p.posterUid == l.uid { return nil }
        // 1. Important: urgent posts, janaza, and anything an admin marked important. Cannot be switched off.
        if p.isImportant { return .important }
        // 2.8.0: low-priority categories wait for the morning digest when bundling is on (urgent stays instant)
        if V280Quiet.bundle && V280Quiet.isLow(p.cat) { return nil }
        // 2. Events go to everybody; a member may turn them off unless EVENTS_LOCKED.
        if p.cat == .events { return (EVENTS_LOCKED || l.notif(NotifKeys.events)) ? .events : nil }
        // 3. Everything else: the member's own choice, then smart matching on the member's profile.
        guard let key = NotifKeys.forCategory(p.cat), l.notif(key) else { return nil }
        if p.cat.ladiesOnly && l.gender != "female" { return nil }
        return matches(p, l) ? .category : nil
    }

    /// Deterministic, free matching rules.
    static func matches(_ p: Post, _ l: Local) -> Bool {
        let audEmirate = p.audience.str("emirate").ifBlank(p.emirate)
        let sameEmirate = audEmirate.isBlank || audEmirate == l.emirate
        switch p.cat {
        case .blood:
            let groups = p.audience.strList("bloodGroups")
            if l.blood.isBlank || groups.isEmpty { return sameEmirate }      // unknown group: fall back to area
            return groups.contains(l.blood)
        case .jobs:
            let want = p.audience.strList("skills").map { $0.lowercased() }
            let have = l.skills.map { $0.lowercased() }
            if want.isEmpty || have.isEmpty { return true }
            return want.contains { w in have.contains { h in w.contains(h) || h.contains(w) } }
        case .rooms: return sameEmirate
        default: return true
        }
    }

    /// Audience stored on the post when it is created (computed on the poster's device).
    static func audienceFor(_ cat: Cat, emirate: String, area: String, x: Doc) -> Doc {
        var m: Doc = ["emirate": emirate, "area": area.lowercased().trimmed]
        switch cat {
        case .blood: m["bloodGroups"] = BLOOD_DONORS_FOR[x.str("bloodGroup")] ?? [String]()
        case .jobs: m["skills"] = x.strList("skills")
        default: break
        }
        return m
    }
}

/// Replaces Android's WorkManager jobs (post alerts every 15 min, rate alerts every 3 h, morning digest).
/// iOS decides when background refresh runs, so alerts can arrive later than on Android; every app open polls at once.
enum Poller {
    static let taskId = "com.mythekkepuram.app.refresh"

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskId, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            schedule()
            let work = Task { await runAll(); task.setTaskCompleted(success: true) }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func schedule() {
        let r = BGAppRefreshTaskRequest(identifier: taskId)
        r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    static func cancelAll() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskId) }

    /// Run the post poll right away (called when the app is opened).
    static func pollNow() async { await runAll() }

    static func runAll() async {
        await postAlerts()
        await PrayerAlerts.reschedule()   // keep the next days of prayer alerts scheduled even if the app is not opened
        let l = Graph.local
        let now = nowMs()
        if now - (UserDefaults.standard.object(forKey: "lastRateCheck") as? NSNumber ?? 0).int64Value > 3 * 3_600_000 {
            UserDefaults.standard.set(NSNumber(value: now), forKey: "lastRateCheck")
            await rateAlerts()
        }
        // 2.0.4: flight price alerts, about every 3 hours
        if now - (UserDefaults.standard.object(forKey: "lastFlightCheck") as? NSNumber ?? 0).int64Value > 3 * 3_600_000 {
            UserDefaults.standard.set(NSNumber(value: now), forKey: "lastFlightCheck")
            await Graph.flights.checkAlerts()
        }
        // morning digest: once a day, after 07:30 local time
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        if (c.hour ?? 0) * 60 + (c.minute ?? 0) >= 7 * 60 + 30 && now - l.lastDigestMs > 20 * 3_600_000 { await digest() }
    }

    /// New approved posts -> notification rule (3.11) + smart matching against this member's own profile.
    static func postAlerts() async {
        let l = Graph.local
        guard Graph.uid != nil, l.approved else { return }
        do {
            let since = l.lastSeenPostMs
            var fresh = try await Graph.posts.approvedSince(since, ladies: false)
            if l.gender == "female" { fresh += (try? await Graph.posts.approvedSince(since, ladies: true)) ?? [] }
            var newest = since
            var myRides: [Post]? = nil
            // 2.4.0 #81: the server already sends iPhones a visible alert for every post (topics follow the same switches).
            // Posts still in Notification Center, and every post while this phone has a push token, are only marked as shown.
            let delivered = await Notifier.deliveredPostIds()
            let pushActive = Push.hasToken
            for p in fresh.sorted(by: { $0.approvedAt < $1.approvedAt }) {
                if p.approvedAt > newest { newest = p.approvedAt }
                if !p.isLive || p.posterUid == l.uid { continue }
                if p.isSeeker { continue }   // 2.8.4: Job Seeker posts send no "new Jobs post" alert
                if p.cat.isRide && !p.isImportant {
                    // School pick-up & drop: only matched parents are notified
                    if !l.notif(NotifKeys.school) { continue }
                    if myRides == nil { myRides = ((try? await Graph.posts.mineOnce()) ?? []).filter { $0.cat.isRide && $0.isLive } }
                    let hit = myRides!.contains { RideMatch.distanceKm($0, p) != nil }
                    if hit && l.markNotified(p.id) {
                        Notifier.show(.category, title: "School pick-up & drop match", body: "\(p.posterName): \(p.title)",
                                      route: "school?tab=2", tag: p.id)
                    }
                    continue
                }
                guard let ch = NotifyRules.channelFor(p, l) else { continue }
                if delivered.contains(p.id) || pushActive { _ = l.markNotified(p.id); continue }
                if l.markNotified(p.id) { Notifier.showPost(ch, p) }
            }
            l.lastSeenPostMs = newest
            if l.admin { await Graph.admin.cleanupExpired() }
        } catch { print("NT postAlerts: \(error.localizedDescription)") }
    }

    /// Personal price alerts: fire once per crossing, re-arm after the rate crosses back.
    static func rateAlerts() async {
        let l = Graph.local
        guard Graph.uid != nil, l.approved else { return }
        await Graph.rates.refreshInrIfDue()
        if !l.notif(NotifKeys.rates) { return }
        guard let rates = try? await Graph.rates.allOnce() else { return }
        for a in await Graph.rates.alertsOnce() where a.on {
            guard let v = rates[a.type]?.value, v > 0 else { continue }
            let crossed = a.condition == "above" ? v >= a.target : v <= a.target
            let fired = l.alertFired(a.id)
            if crossed && !fired {
                l.setAlertFired(a.id, true)
                let name = a.type == "gold" ? "Gold (22K, AED/g)" : a.type == "petrol" ? "Petrol (Special 95, AED/L)" : "1 AED in INR"
                Notifier.show(.rates, title: "Rate alert: \(name)",
                              body: "Now \(fmt2(v)), \(a.condition) your target \(fmt2(a.target))", route: "rate/\(a.type)", tag: "rate_\(a.id)")
            } else if !crossed && fired {
                l.setAlertFired(a.id, false)       // re-arm
            }
        }
    }

    /// One morning notification, built locally (never an AI call per member).
    static func digest() async {
        let l = Graph.local
        guard Graph.uid != nil, l.approved, l.notif(NotifKeys.digest) || V280Quiet.bundle else { return }
        do {
            let since = l.lastDigestMs
            var posts = try await Graph.posts.approvedSince(since, ladies: false)
            if l.gender == "female" { posts += (try? await Graph.posts.approvedSince(since, ladies: true)) ?? [] }
            l.lastDigestMs = nowMs()
            let live = posts.filter { $0.isLive && $0.posterUid != l.uid }
            if live.isEmpty { return }
            Notifier.show(.digest, title: "Good morning from Nammale Thekkepuram", body: summary(live), route: "home", tag: "digest")
        } catch { print("NT digest: \(error.localizedDescription)") }
    }

    private static let NAMES: [(Cat, String, String)] = [
        (.blood, "blood request", "blood requests"), (.demise, "janaza", "janaza notices"),
        (.jobs, "job", "jobs"), (.events, "event", "events"), (.rooms, "room", "rooms"),
        (.help, "help request", "help requests"), (.classifieds, "classified", "classifieds"),
        (.news, "news item", "news items"),
    ]

    /// e.g. "2 blood requests, 1 janaza, 3 jobs, 1 event"
    static func summary(_ posts: [Post]) -> String {
        var parts: [String] = []
        let groups = Dictionary(grouping: posts, by: { $0.cat })
        for (cat, one, many) in NAMES {
            let n = groups[cat]?.count ?? 0
            if n > 0 { parts.append("\(n) \(n == 1 ? one : many)") }
        }
        let named = Set(NAMES.map { $0.0 })
        let other = groups.filter { !named.contains($0.key) }.reduce(0) { $0 + $1.value.count }
        if other > 0 { parts.append("\(other) other \(other == 1 ? "post" : "posts")") }
        return parts.joined(separator: ", ")
    }
}

/// Prayer time alerts (2.0.3): master switch + one switch per prayer, all default ON.
/// iOS: calendar notifications for the next 7 days, rebuilt whenever the app opens or a switch changes.
enum PrayerAlerts {
    static let PRAYERS = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]
    private static let DAYS = 7
    private static let dubai = TimeZone(identifier: "Asia/Dubai")!

    static func enabled(_ name: String) -> Bool { Graph.local.prayerAlertsOn && Graph.local.prayerAlert(name) }

    /// 2.0.4: same place as the Prayer screen (auto location fix or the manual choice), read from on-device storage.
    static func place() -> Emirate { Loc.current() }

    static func cancelAll() {
        let ids = (0..<DAYS).flatMap { d in PRAYERS.map { "prayer_\($0)_\(d)" } }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// (Re)schedules every enabled prayer alert and cancels the disabled ones. Safe to call often.
    static func reschedule() async {
        cancelAll()
        guard Graph.local.prayerAlertsOn, Graph.auth.currentUser != nil else { return }
        let p = place()
        var cal = Calendar(identifier: .gregorian); cal.timeZone = dubai
        let now = Date()
        let center = UNUserNotificationCenter.current()
        for d in 0..<DAYS {
            guard let day = cal.date(byAdding: .day, value: d, to: cal.startOfDay(for: now)) else { continue }
            let times = Prayer.times(day, lat: p.lat, lng: p.lng, calendar: cal)
            for (name, h) in times.list() where PRAYERS.contains(name) && enabled(name) {
                let mins = Int((h * 60).rounded())
                guard let at = cal.date(byAdding: .minute, value: mins, to: day), at > now.addingTimeInterval(5) else { continue }
                let c = UNMutableNotificationContent()
                c.title = "It's time for \(name) (\(Prayer.hm(h)))"
                c.sound = V230Prefs.adhanAudio ? UNNotificationSound(named: UNNotificationSoundName("adhan_short.caf")) : nil   // 2.3.0 #44
                c.threadIdentifier = "prayer"
                c.userInfo = ["route": "prayer"]
                var comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                comps.timeZone = dubai
                let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: "prayer_\(name)_\(d)", content: c, trigger: trig))
            }
        }
    }
}
