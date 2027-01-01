import Foundation

/// 2.8.2 build 24: opens New Post ("Review AI draft") for a share kept by the iPhone share extension (NammaleShare).
/// Called when the extension opens mythekkepuram://share, when the main screen appears and every time the app comes
/// to the front. The share waits until the member is signed in and approved (same as Android).
@MainActor
enum ShareInbox {
    private static var lastRoute: Double = 0

    static func route() {
        guard Session.shared.state.gate == .approved, ShareStore.hasPending else { return }
        let now = Date().timeIntervalSince1970
        if now - lastRoute < 4 { return }      // the link and coming to the front arrive together
        lastRoute = now
        NavBus.shared.go("create?share=1")
    }
}
