import Foundation
import UIKit
import UserNotifications
import FirebaseMessaging

/// 2.0.5 server push (port of notify/Notify.kt Topics + FcmService).
/// The workers send data-only FCM messages: one topic per tab ("tab_{key}"), "all" for urgent / janaza, a personal
/// topic "u_{uid}", and tokens in fcmTokens/{uid} for one-admin-at-a-time alerts. The phone applies the member's
/// switches and quiet hours here, exactly as Android does. On-device polling stays on as a safety net on iPhone
/// (iOS may hold back background pushes); the notification id is the post id, so nothing shows twice.
@MainActor
final class Push: NSObject, MessagingDelegate {
    static let shared = Push()
    /// 2.4.0 #81: this phone has an FCM token, so server alerts reach it (the poller then only marks posts as shown).
    nonisolated static var hasToken: Bool { Messaging.messaging().fcmToken != nil }

    nonisolated static func configure() {
        Task { @MainActor in Messaging.messaging().delegate = shared }
    }

    nonisolated static func setApnsToken(_ token: Data) {
        Task { @MainActor in Messaging.messaging().apnsToken = token }
    }

    /// 2.9.7: Request notification permission and save push token right at sign-up while pending approval
    static func registerForPending() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in
            DispatchQueue.main.async {
                UIApplication.shared.registerForRemoteNotifications()
                Messaging.messaging().token { tok, _ in
                    if let tok = tok, !tok.isEmpty { Task { await Graph.community.saveToken(tok) } }
                }
            }
        }
    }

    /// After the member is in the app: register with APNs, follow the tab switches, save the token.
    static func start() {
        UIApplication.shared.registerForRemoteNotifications()
        syncTopics()
        Messaging.messaging().token { tok, _ in
            if let tok = tok { Task { await Graph.community.saveToken(tok) } }
        }
    }

    static func syncTopics() {
        let u = Graph.me
        let l = Graph.local
        let m = Messaging.messaging()
        // 16 Dec 2026: without an FCM token the topic calls cannot run; never queue an unsubscribe before the token
        // exists, so topics added server-side for this phone are not removed. Subscribe failures are logged.
        let hasTok = m.fcmToken != nil
        func set(_ topic: String, _ on: Bool) {
            if on {
                m.subscribe(toTopic: topic) { err in
                    if let err = err { print("NT push: subscribe \(topic) failed: \(err.localizedDescription)") }
                }
            } else if hasTok && topic != "all" && topic != "important" {
                // 16 Dec 2026: "all" and "important" always stay subscribed, whatever the in-app switches say
                m.unsubscribe(fromTopic: topic)
            }
        }
        set("all", true)
        set("important", true)
        for t in Tabs.all where t != Tabs.members && t != Tabs.yourPosts {
            let on = (t.notifKey == nil || l.notif(t.notifKey!)) && (t != Tabs.ladies || u.isFemale)
                && !(V280Quiet.bundle && V280Quiet.lowTabs.contains(t.key))   // 2.8.0: low-priority tabs come in the morning digest
            set(t.topic, on)
        }
        // 2.2.1 smart teaser topics follow the profile switches (Worker sends the visible alert)
        set("alert_gold", u.alert("rates")); set("alert_inr", u.alert("rates")); set("alert_fuel", u.alert("fuel"))
        set("alert_flights", u.alert("flights")); set("alert_news", u.alert("news") && !V280Quiet.bundle); set("alert_occasions", u.alert("occasions"))
        set("daily_gold", u.alert("rates"))   // 2.7.0 #106 morning gold rate push (Worker sends, follows the rates switch)
        set("alert_bigmove", l.notif(NotifKeys.bigmove))   // 2.5.0 #94 big rate moves (Worker sends, >5% in a day)
        if !u.uid.isBlank { set("u_\(u.uid)", true) }
        V280Emirate.syncTopics(set)   // 2.8.0 em_<emirate> + em_set
    }

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let tok = fcmToken else { return }
        Task { @MainActor in
            guard Graph.uid != nil else { return }   // signed in
            await Graph.community.saveToken(tok)
            // 16 Dec 2026: follow the tab switches again once the FCM token exists (iPhone topic subscriptions
            // were never completed when syncTopics ran before the token was ready)
            Push.syncTopics()
        }
    }

    /// A data push from the workers.
    static func handle(_ info: [AnyHashable: Any]) {
        var d: [String: String] = [:]
        for (k, v) in info { if let k = k as? String, let s = v as? String { d[k] = s } }
        let l = Graph.local
        let l5 = Graph.local205
        if d["type"] != "welcome" && !l.approved { return }
        switch d["type"] ?? "" {
        case "welcome":
            let first = d["firstName"] ?? ""
            if l5.once("welcome_push") {
                Notifier.show(.important, title: "Welcome to Nammale Thekkepuram\(first.isBlank ? "" : ", \(first)")! 🤍",
                              body: "We're so happy to have you with us. Tap to say hello to the family.", route: "welcome", tag: "welcome")
            }
            return
        case "newMember":
            guard l.admin, l.notif(NotifKeys.members) else { return }
            let uid = d["uid"] ?? ""
            if l5.once("nm_\(uid)") {
                let sub = [d["houseName"] ?? "", emirateName(d["emirate"])].filter { !$0.isBlank }.joined(separator: " · ")
                Notifier.show(.important, title: "New member waiting: \(d["name"] ?? "")", body: sub + ". Tap to review.",
                              route: "admin/approvals", tag: "nm_\(uid)")
            }
            return
        case "expiry":
            let id = d["postId"] ?? ""
            if !id.isBlank && l5.once("exp_\(id)_\(d["expiresAt"] ?? "")") {
                Notifier.show(.category, title: "Your post disappears tomorrow", body: "Extend 10 more days? \"\(d["title"] ?? "")\"",
                              postId: id, tag: "exp_\(id)")
            }
            return
        case "smart":   // 2.2.1: the APNs alert is already shown by iOS; nothing to post locally
            return
        case "volunteer", "govt":
            guard let tab = Tabs.of(d["type"]) else { return }
            if let k = tab.notifKey, !l.notif(k) { return }
            if V280Quiet.bundle && V280Quiet.lowTabs.contains(tab.key) { return }   // 2.8.0 bundled into the digest
            let id = d["id"] ?? ""
            if l5.once("\(tab.key)_\(id)") {
                Notifier.show(.category, title: tab.label, body: d["title"] ?? "", route: tab.route, tag: "\(tab.key)_\(id)")
            }
            return
        default: break
        }
        guard let postId = d["postId"], !postId.isBlank else { return }
        let p = Post(id: postId, category: d["category"] ?? "", title: d["title"] ?? "", emirate: d["emirate"] ?? "",
                     priority: d["priority"] ?? "normal", posterUid: d["posterUid"] ?? "", important: d["important"] == "true",
                     ladiesOnly: d["ladiesOnly"] == "true",
                     x: ["deceasedName": d["deceasedName"] ?? "", "masjid": d["masjid"] ?? "", "prayerTime": d["prayerTime"] ?? ""],
                     audience: ["emirate": d["emirate"] ?? "",
                                "bloodGroups": (d["bloodGroups"] ?? "").split(separator: ",").map(String.init).filter { !$0.isBlank },
                                "skills": (d["skills"] ?? "").split(separator: ",").map(String.init).filter { !$0.isBlank }])
        guard let ch = NotifyRules.channelFor(p, l) else { return }
        if l.markNotified(p.id) { Notifier.showPost(ch, p) }
    }
}
