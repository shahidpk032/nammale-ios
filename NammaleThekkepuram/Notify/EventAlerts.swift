import Foundation
import UserNotifications
import FirebaseFirestore

/// 2.8.8: Schedules/cancels local UNCalendarNotificationTrigger event reminders on iOS.
enum EventAlerts {
    static let prefix = "event_rem_"

    static func identifier(for postId: String) -> String { "\(prefix)\(postId)" }

    static func cancel(_ postId: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(for: postId)])
    }

    static func syncOne(_ p: Post, optedIn: Bool, now: Date = Date()) async {
        let id = identifier(for: p.id)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])

        guard let plan = EventReminderLogic.plan(
            postId: p.id,
            title: p.title,
            eventDate: p.xs("eventDate"),
            registrationLastDate: p.xs("registrationLastDate"),
            approved: p.cat == .events && p.status == "approved" && !p.closed,
            optedIn: optedIn,
            now: now
        ) else { return }

        let content = UNMutableNotificationContent()
        content.title = plan.title
        content.body = plan.body
        content.sound = .default
        content.userInfo = ["postId": plan.postId, "route": "post/\(plan.postId)"]

        let cal = EventReminderLogic.dubaiCalendar
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: plan.fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func syncAll() async {
        guard let uid = Graph.uid else { return }
        do {
            let snap = try await Graph.db.collection("posts")
                .whereField("status", isEqualTo: "approved")
                .whereField("category", isEqualTo: Cat.events.rawValue)
                .limit(to: 30)
                .getDocuments()
            let posts = snap.documents.compactMap { Post.from(id: $0.documentID, data: $0.data()) }
            let activeIds = Set(posts.map { identifier(for: $0.id) })
            let now = Date()
            for p in posts {
                let regDoc = try? await Graph.db.collection("posts").document(p.id)
                    .collection("registrations").document(uid).getDocument()
                let optedIn = (regDoc?.data()?["attending"] as? Bool) == true
                await syncOne(p, optedIn: optedIn, now: now)
            }
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            let stale = pending.map(\.identifier).filter { $0.hasPrefix(prefix) && !activeIds.contains($0) }
            if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
        } catch {
            // Best-effort local reminder sync
        }
    }
}
