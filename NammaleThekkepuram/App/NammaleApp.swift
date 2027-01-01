import SwiftUI
import UIKit
import UserNotifications
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseAppCheck
import GoogleSignIn

/// App Check: App Attest on real devices in release builds, the debug provider in debug builds / the simulator.
/// (Firebase AI Logic is protected by App Check, same as Play Integrity on Android.)
final class NtAppCheckFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG || targetEnvironment(simulator)
        return AppCheckDebugProvider(app: app)
        #else
        return AppAttestProvider(app: app)
        #endif
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Fit320.start()   // 3.2.0: before the first page is drawn
        AppCheck.setAppCheckProviderFactory(NtAppCheckFactory())
        FirebaseApp.configure()
        let settings = FirestoreSettings()
        settings.cacheSettings = PersistentCacheSettings()      // offline cache, like Android's default persistence
        Firestore.firestore().settings = settings
        Poller.register()                                       // must be registered before launch finishes
        UNUserNotificationCenter.current().delegate = self
        Push.configure()                                        // 2.0.5 server push (FCM via APNs)
        // 2.8.0 battery + data: one shared HTTP/disk cache (flyer covers and pages, weather); URLSession honours ETag / Cache-Control
        URLCache.shared = URLCache(memoryCapacity: 24 * 1024 * 1024, diskCapacity: 150 * 1024 * 1024)
        if let remote = launchOptions?[.remoteNotification] as? [AnyHashable: Any],
           let r = NotifRoute.route(from: remote) {
            Task { @MainActor in
                Graph.local.pendingRoute = r
                if r.hasPrefix("post/") { Graph.local.pendingPostId = String(r.dropFirst(5)) }
                NavBus.shared.go(r)
            }
        }
        Task { @MainActor in AdPages.startOnce() }              // 2.3.3 (3): start Google Mobile Ads at launch (banners load after it completes)
        return true
    }

    // 2.0.5: APNs token -> FCM; data pushes from the workers
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Push.setApnsToken(deviceToken)
    }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("NT APNs: \(error.localizedDescription)")
    }
    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        Task { @MainActor in
            Push.handle(userInfo)
            completionHandler(.newData)
        }
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        if GIDSignIn.sharedInstance.handle(url) { return true }
        Task { @MainActor in AppLinks.handle(url) }
        return true
    }

    // Show notifications while the app is open, like Android heads-up notifications.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // 2.4.0 #81: a server alert for a post marks it as shown, so the poller never posts a second one
        if notification.request.trigger is UNPushNotificationTrigger, let pid = notification.request.content.userInfo["postId"] as? String, !pid.isEmpty {
            Task { @MainActor in _ = Graph.local.markNotified(pid) }
        }
        // 2.4.0 (4): a prayer alert (or Test Adhan) that arrives while the app is open plays the Adhan in the app (works on silent)
        let id = notification.request.identifier
        if id.hasPrefix("prayer_") || id == "adhan_test" {
            if notification.request.content.sound != nil { Task { @MainActor in AdhanPlayer.shared.play() } }
            completionHandler([.banner, .list])
            return
        }
        completionHandler([.banner, .list, .sound])
    }

    // Notification tap -> route (post/<id>, prayer, rate/<type>, home ...)
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        Task { @MainActor in
            if let pid = info["postId"] as? String, !pid.isEmpty { _ = Graph.local.markNotified(pid) }   // 2.4.0 #81
            if var r = Notifier.route(from: info) {
                // next update: an update reminder opens the App Store so the member can update in one tap
                if r == "update" || (info["route"] as? String) == "update" {
                    Outbound.openUrl(Links.appStore)
                    completionHandler()
                    return
                }
                if r == "welcome" { r = "rules" }
                Graph.local.pendingRoute = r
                if r.hasPrefix("post/") { Graph.local.pendingPostId = String(r.dropFirst(5)) }
                NavBus.shared.go(r)
            }
            completionHandler()
        }
    }
}

/// Deep links: old email invite links (invite email only), invite links, post links (https://my-thekkepuram.web.app/p/<id>, mythekkepuram://p/<id>).
@MainActor
enum AppLinks {
    static func handle(_ url: URL) {
        // 2.8.2 build 24: the share extension opens mythekkepuram://share after keeping the shared content
        if url.scheme == "mythekkepuram" && url.host == "share" { ShareInbox.route(); return }
        switch DeepLinks.parse(url) {
        case let .emailSignIn(link, email):
            // 2.0.4: email-link sign-in removed. An old Firebase invite link only records the invite email
            // (onboarding locks it); the member then taps "Continue with Google".
            if !email.isBlank && Graph.auth.currentUser == nil { Graph.local.pendingInviteEmail = email }
        // 3.0.0: an old event QR (checkin=1) simply opens the event
        case let .openPost(id), let .checkinPost(id):
            // kept until the member is signed in and approved; MainShell opens it
            Graph.local.pendingPostId = id
            if Session.shared.state.gate == .approved { NavBus.shared.go("post/\(id)") }
        case let .inviteInfo(email, by, refUid):
            if !email.isBlank { Graph.local.pendingInviteEmail = email }
            if !by.isBlank { Graph.local.pendingInviteBy = by }
            if !refUid.isBlank { Graph.local.pendingInviteByUid = refUid }
        case let .coupon(code):
            // 3.0.2: open the event and offer to claim the shared food coupon
            Task { @MainActor in
                if let sc = await SharedCoupons302.shared.load(code) {
                    SharedCoupons302.shared.pendingCode = code
                    Graph.local.pendingPostId = sc.postId
                    if Session.shared.state.gate == .approved { NavBus.shared.go("post/\(sc.postId)") }
                } else { Toast.show("This food coupon code was not found.") }
            }
        case .none:
            break
        }
    }
}

@main
struct NammaleApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            AppRoot()
                .dynamicTypeSize(...DynamicTypeSize.large)   // 2.3.0 #37
                .onAppear { Session.shared.start(); DriveNudge.shared.sync() }   // 2.5.1 #98
                .onOpenURL { url in
                    if GIDSignIn.sharedInstance.handle(url) { return }
                    AppLinks.handle(url)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { a in
                    if let url = a.webpageURL { AppLinks.handle(url) }
                }
        }
        .onChange(of: phase) { p in
            // 2.3.0 #38: never leave a stuck app icon badge
            if p == .active {
                DailyTips302.shared.scheduleDaily()   // next update: refresh the 14 dated 8:00 AM Daily Reflection notifications on resume
                DriveNudge.shared.onActive()   // 2.5.1 #98 long-drive podcast suggestion
                UNUserNotificationCenter.current().setBadgeCount(0)
                UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            }
            guard p == .active, Session.shared.state.gate == .approved else { return }
            ShareInbox.route()   // 2.8.2 build 24: a share kept by the share extension opens New Post
            Task {
                await Graph.community.ping(force: true)
                Graph.community.invalidateMembersCount()
                await Poller.pollNow()
                await PrayerAlerts.reschedule()
                await EventAlerts.syncAll()
                await Docs304.schedule()   // 3.0.4 document expiry reminders
            }
        }
    }
}
