import SwiftUI
import Foundation
import CoreMotion
import AVFoundation
import UserNotifications
import FirebaseFirestore

// 2.5.1 (15 Dec 2026)
//  #97 Read vs unread posts: once a member opens a post, its card (Home "Latest posts" summary cards and the list PostCards)
//      is dimmed but stays tappable; unread posts keep full colour with a small dot on the left of the card.
//      Read ids are kept on the iPhone only (UserDefaults, one list per member uid).
//  #98 Long-drive podcast suggestion (ON by default): Core Motion activity (automotive). After ~20 minutes of driving, at most one
//      quiet (passive) local notification per drive suggests the newest approved episode the member has not played; tapping it opens
//      that episode. Detection stays on the iPhone; no location is read, stored or uploaded. If Motion & Fitness is denied it stays off.

// ------------------------------------------------------------------ #97 read / unread
final class ReadPosts: ObservableObject {
    static let shared = ReadPosts()
    private static let max = 3000
    @Published private(set) var ids: Set<String> = []
    private var order: [String] = []
    private var loadedFor: String? = nil

    private var key: String { "read_" + (Graph.uid ?? Graph.local.uid) }

    private func ensure() {
        let k = key
        if loadedFor == k { return }
        order = (UserDefaults.standard.string(forKey: k) ?? "").split(separator: "\n").map(String.init)
        ids = Set(order)
        loadedFor = k
    }

    func isRead(_ id: String) -> Bool { ensure(); return ids.contains(id) }

    func mark(_ id: String) {
        guard !id.isEmpty else { return }
        ensure()
        if ids.contains(id) { return }
        order.append(id)
        if order.count > Self.max { order.removeFirst(order.count - Self.max) }
        ids = Set(order)
        UserDefaults.standard.set(order.joined(separator: "\n"), forKey: key)
    }
}

/// 3.0.8: Wraps a post card with gentle read-state dimming; floating dot removed in favour of subtle bottom-left Read/Unread text.
struct ReadStateCard<Content: View>: View {
    let postId: String
    @ViewBuilder var content: () -> Content
    @ObservedObject private var store = ReadPosts.shared
    var body: some View {
        let isRead = store.isRead(postId) && store.ids.contains(postId)
        content().opacity(isRead ? 0.72 : 1)
    }
}

/// 3.0.8: Subtle small bottom-left Read / Unread label for post cards.
struct ReadStatusLabel308: View {
    let postId: String
    @ObservedObject private var store = ReadPosts.shared
    var body: some View {
        let isRead = store.isRead(postId) && store.ids.contains(postId)
        Text(isRead ? "Read" : "Unread")
            .font(.nt(size: 11, weight: .medium))
            .foregroundColor(isRead ? Color.muted.opacity(0.72) : Color.accentText.opacity(0.72))
    }
}

// ------------------------------------------------------------------ #98 long-drive podcast suggestion
enum DrivePrefs {
    private static var sp: UserDefaults { UserDefaults.standard }
    /// ON by default (Mohamed, 15 Dec 2026).
    static var enabled: Bool {
        get { sp.object(forKey: "v251_drive_enabled") == nil ? true : sp.bool(forKey: "v251_drive_enabled") }
        set { sp.set(newValue, forKey: "v251_drive_enabled") }
    }
    static func markPlayed(_ id: String) { if !id.isEmpty { sp.set(true, forKey: "v251_played_" + id) } }
    static func played(_ id: String) -> Bool { sp.bool(forKey: "v251_played_" + id) || PodcastStore.resumeMs(id) > 0 }
    static var driveStart: Double {
        get { sp.double(forKey: "v251_drive_start") }
        set { sp.set(newValue, forKey: "v251_drive_start") }
    }
    static var nudged: Bool {
        get { sp.bool(forKey: "v251_drive_nudged") }
        set { sp.set(newValue, forKey: "v251_drive_nudged") }
    }
    static var exitAt: Double {
        get { sp.double(forKey: "v251_drive_exit") }
        set { sp.set(newValue, forKey: "v251_drive_exit") }
    }
}

@MainActor
final class DriveNudge {
    static let shared = DriveNudge()
    static let longDrive: TimeInterval = 20 * 60
    static let sameDriveGap: TimeInterval = 5 * 60      // a short stop (traffic light) stays the same drive
    static let noteId = "drive_podcast"

    private let mgr = CMMotionActivityManager()
    private var running = false
    private var automotive = false
    private var timer: Timer?

    static var motionDenied: Bool {
        let s = CMMotionActivityManager.authorizationStatus()
        return s == .denied || s == .restricted
    }

    /// Starts or stops detection to match the toggle, the permission and the member's approval. Safe to call often.
    func sync() {
        let approved = Session.shared.state.gate == .approved
        if DrivePrefs.enabled && approved && CMMotionActivityManager.isActivityAvailable() && !Self.motionDenied {
            start()
        } else {
            stop()
        }
    }

    private func start() {
        guard !running else { checkDue(); return }
        running = true
        // Starting updates shows the one-time Motion & Fitness prompt when it has not been answered yet.
        mgr.startActivityUpdates(to: .main) { [weak self] a in
            guard let a = a else { return }
            Task { @MainActor in self?.onActivity(a) }
        }
        checkDue()
        Task { if await approvedUnplayed() == nil { cancelPending() } }   // no episodes: drop a nudge scheduled earlier
    }

    private func stop() {
        if running { mgr.stopActivityUpdates() }
        running = false
        timer?.invalidate(); timer = nil
        automotive = false
        cancelPending()
        DrivePrefs.driveStart = 0; DrivePrefs.nudged = false; DrivePrefs.exitAt = 0
    }

    private func onActivity(_ a: CMMotionActivity) {
        guard DrivePrefs.enabled else { return }
        // low-confidence readings are ignored
        if a.confidence == .low { return }
        let now = Date().timeIntervalSince1970
        if a.automotive {
            if !automotive {
                let cont = DrivePrefs.exitAt > 0 && now - DrivePrefs.exitAt < Self.sameDriveGap && DrivePrefs.driveStart > 0
                if !cont { DrivePrefs.driveStart = now; DrivePrefs.nudged = false }
                DrivePrefs.exitAt = 0
            }
            automotive = true
            scheduleDue()
        } else if automotive || DrivePrefs.driveStart > 0 {
            if automotive { DrivePrefs.exitAt = now }
            automotive = false
            // end the drive after the gap unless driving resumes; a pending nudge is dropped once the drive ended
            if DrivePrefs.exitAt > 0 && now - DrivePrefs.exitAt >= Self.sameDriveGap {
                cancelPending()
                DrivePrefs.driveStart = 0; DrivePrefs.nudged = false; DrivePrefs.exitAt = 0
            }
        }
    }

    /// While the app runs (foreground, or background while audio plays) a timer fires at 20 minutes.
    /// While suspended, the pre-scheduled local notification fires instead (cancelled if driving stops while the app runs).
    private func scheduleDue() {
        guard automotive, !DrivePrefs.nudged, DrivePrefs.driveStart > 0 else { return }
        let due = DrivePrefs.driveStart + Self.longDrive
        let wait = due - Date().timeIntervalSince1970
        timer?.invalidate()
        if wait <= 0 { checkDue(); return }
        timer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.checkDue() }
        }
        schedulePending(after: wait)
    }

    private func checkDue() {
        let now = Date().timeIntervalSince1970
        guard DrivePrefs.enabled, automotive, !DrivePrefs.nudged, DrivePrefs.driveStart > 0,
              now - DrivePrefs.driveStart >= Self.longDrive - 5 else { return }
        DrivePrefs.nudged = true
        if PodcastPlayer.shared.playing { cancelPending(); return }   // already listening
        Task { await self.suggest(deliverNow: true) }
    }

    private func approvedUnplayed() async -> Episode? {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        guard let s = try? await Graph.db.collection("podcasts").whereField("status", isEqualTo: "approved").getDocuments() else { return nil }
        return s.documents.map { Episode.from($0) }
            .filter { $0.availableUntil > now && !DrivePrefs.played($0.id) }
            .max { $0.postedAt < $1.postedAt }
    }

    private func content(_ ep: Episode) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = "Thekkepuram Podcast"
        c.body = "Long drive? Listen to \"\(ep.title)\" on the Thekkepuram Podcast."
        c.sound = nil                                   // quiet, for driver safety
        c.threadIdentifier = "drive_podcast"
        if #available(iOS 15.0, *) { c.interruptionLevel = .passive }
        c.userInfo = ["route": "podcast/" + ep.id]
        return c
    }

    private func suggest(deliverNow: Bool) async {
        guard let ep = await approvedUnplayed() else { cancelPending(); return }
        guard deliverNow else { return }
        cancelPending()
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.noteId, content: content(ep), trigger: nil))
    }

    /// Pre-schedules the quiet notification for the 20-minute mark, so it can arrive while the app is suspended in the background.
    private func schedulePending(after wait: TimeInterval) {
        Task {
            guard let ep = await approvedUnplayed() else { cancelPending(); return }   // no episodes: stay silent, drop any earlier nudge
            guard automotive, !DrivePrefs.nudged else { return }
            let t = UNTimeIntervalNotificationTrigger(timeInterval: max(1, wait), repeats: false)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.noteId, content: content(ep), trigger: t))
        }
    }

    private func cancelPending() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.noteId])
    }

    /// Called when the app becomes active: if the scheduled nudge was delivered while suspended, count it as this drive's one nudge.
    func onActive() {
        Task {
            let delivered = await UNUserNotificationCenter.current().deliveredNotifications()
            if delivered.contains(where: { $0.request.identifier == Self.noteId }) { DrivePrefs.nudged = true }
            sync()
        }
    }

    /// Optional hint only: CarPlay / car audio route.
    static var carAudioConnected: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .carAudio }
    }
}

/// Settings > Notifications: same SwitchRow as the other notification switches.
struct DriveNudgeSwitch: View {
    @State private var on = DrivePrefs.enabled
    var body: some View {
        SwitchRow(label: "Long drive podcast", checked: on,
                  sub: "Suggest a Thekkepuram Podcast episode after about 20 minutes of driving. Uses the iPhone's motion detection only; no location is stored or sent.") { v in
            on = v
            DrivePrefs.enabled = v
            DriveNudge.shared.sync()
        }
    }
}
