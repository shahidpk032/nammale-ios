import SwiftUI
import Combine
import UIKit

// 3.0.3 Build 64: "Update Available" popup for members on an older version than the one live on the App Store.
// The live version comes from the cached Cloudflare check (zero Firebase reads). It never reacts to TestFlight builds.

@MainActor
final class AppUpdateCenter303: ObservableObject {
    static let shared = AppUpdateCenter303()

    @Published private(set) var info: AppUpdateInfo303? = nil
    @Published private(set) var visible = false

    private let d = UserDefaults.standard
    private let kLastCheck = "nt_upd303_last_check"
    private let kLive = "nt_upd303_live"
    private let kStore = "nt_upd303_store"
    private let kDismissedVersion = "nt_upd303_later_version"
    private let kDismissedAt = "nt_upd303_later_at"
    private var checking = false

    private init() {
        if let live = d.string(forKey: kLive) {
            info = AppUpdateInfo303(liveVersion: live, storeUrl: d.string(forKey: kStore) ?? AppUpdateLogic303.defaultStoreUrl)
        }
    }

    var installedVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? ""
    }

    /// Called on start and whenever the app comes back to the foreground. Non-blocking; asks at most once every 6 hours.
    func refreshIfDue() {
        let now = Date()
        let last = d.object(forKey: kLastCheck) as? Date
        guard !checking, AppUpdateLogic303.shouldCheck(lastCheck: last, now: now) else { reevaluate(); return }
        checking = true
        Task { await fetch(now: now) }
    }

    private func fetch(now: Date) async {
        defer { checking = false }
        guard let url = URL(string: AppUpdateLogic303.endpoint) else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let parsed = AppUpdateLogic303.parse(data) else { return }
            d.set(now, forKey: kLastCheck)
            d.set(parsed.liveVersion, forKey: kLive)
            d.set(parsed.storeUrl, forKey: kStore)
            info = parsed
            reevaluate()
        } catch {
            // Offline or busy: keep the last known answer and try again next time.
        }
    }

    /// Shows the popup only when the live App Store version is newer and "Later" is not holding it back.
    func reevaluate() {
        guard let info else { visible = false; return }
        let dismissedAt = d.object(forKey: kDismissedAt) as? Date
        visible = AppUpdateLogic303.shouldShow(installed: installedVersion, liveVersion: info.liveVersion,
                                               dismissedVersion: d.string(forKey: kDismissedVersion), dismissedAt: dismissedAt, now: Date())
    }

    func later() {
        if let info { d.set(info.liveVersion, forKey: kDismissedVersion) }
        d.set(Date(), forKey: kDismissedAt)
        visible = false
    }

    func updateNow() {
        let s = info?.storeUrl ?? AppUpdateLogic303.defaultStoreUrl
        if let url = URL(string: s) ?? URL(string: AppUpdateLogic303.defaultStoreUrl) {
            UIApplication.shared.open(url)
        }
        visible = false
    }
}

/// Placed over the main app. Appears only after the opening animation has finished and only while Home is showing.
struct AppUpdateOverlay303: View {
    let onHome: Bool
    @ObservedObject private var center = AppUpdateCenter303.shared
    @ObservedObject private var opening = Opening320.shared
    @ObservedObject private var theme = ThemePref302.shared
    @Environment(\.scenePhase) private var phase

    private var show: Bool { center.visible && opening.done && onHome }

    var body: some View {
        ZStack {
            if show, let info = center.info {
                AppUpdateCard303(liveVersion: info.liveVersion, dark: theme.dark,
                                 onUpdate: { center.updateNow() }, onLater: { center.later() })
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.22), value: show)
        .onAppear { center.refreshIfDue() }
        .onChange(of: phase) { p in if p == .active { center.refreshIfDue() } }
        .onChange(of: opening.done) { _ in center.reevaluate() }
        .allowsHitTesting(show)
    }
}

struct AppUpdateCard303: View {
    let liveVersion: String
    let dark: Bool
    let onUpdate: () -> Void
    let onLater: () -> Void

    private var cardBg: Color { dark ? Color(argb: 0xFF1C1A29) : .white }
    private var titleColor: Color { dark ? .white : Color(argb: 0xFF20025A) }
    private var bodyColor: Color { dark ? Color(argb: 0xFFC8C4DA) : Color(argb: 0xFF5E5872) }
    private var laterColor: Color { dark ? Color(argb: 0xFFA39EBA) : Color(argb: 0xFF7A7390) }
    private var pillBg: Color { dark ? Color(argb: 0xFF8B5CF6).opacity(0.20) : Color(argb: 0xFFF1E9FF) }
    private var pillText: Color { dark ? Color(argb: 0xFFC9B4FF) : Color(argb: 0xFF50139E) }

    var body: some View {
        ZStack {
            Color.black.opacity(dark ? 0.62 : 0.52).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { }   // taps outside do nothing; choose Update Now or Later
            VStack(spacing: 0) {
                LinearGradient(colors: dark ? [Color(argb: 0xFF4B1FA8), Color(argb: 0xFF7B4BE0), Color(argb: 0xFFA77BFF)]
                                            : [Color(argb: 0xFF20025A), Color(argb: 0xFF50139E), Color(argb: 0xFF7A3BD1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 8)
                ZStack {
                    if dark {
                        Circle().fill(Color(argb: 0xFF8B5CF6).opacity(0.45)).frame(width: 104, height: 104).blur(radius: 18)
                    }
                    Image("LogoMark").resizable().scaledToFill()
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(dark ? Color(argb: 0xFF7B4BE0).opacity(0.55) : Color(argb: 0xFFF1E9FF), lineWidth: 5))
                        .shadow(color: dark ? Color(argb: 0xFF8B5CF6).opacity(0.55) : Color(argb: 0xFF50139E).opacity(0.35), radius: dark ? 16 : 12, y: 6)
                }
                .padding(.top, 28)
                Text("VERSION \(liveVersion)")
                    .font(.nt(size: 12, weight: .bold))
                    .tracking(1.3)
                    .foregroundColor(pillText)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(Capsule().fill(pillBg))
                    .overlay(Capsule().stroke(dark ? Color(argb: 0xFFA77BFF).opacity(0.35) : Color.clear, lineWidth: 1))
                    .padding(.top, 18)
                Text("Update Available")
                    .font(.nt(size: 28, weight: .bold))
                    .foregroundColor(titleColor)
                    .padding(.top, 12)
                Text("A newer version of NAMMALE THEKKEPURAM is now available with new features and a smoother experience.")
                    .font(.nt(size: 16))
                    .foregroundColor(bodyColor)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.horizontal, 6)
                Button(action: onUpdate) {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold))
                        Text("Update Now").font(.nt(size: 18, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        LinearGradient(colors: dark ? [Color(argb: 0xFF5B2BC4), Color(argb: 0xFF7B4BE0), Color(argb: 0xFF9466F2)]
                                                    : [Color(argb: 0xFF2A0570), Color(argb: 0xFF50139E), Color(argb: 0xFF6B27C4)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .overlay(
                        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0)], startPoint: .top, endPoint: .center)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: (dark ? Color(argb: 0xFF7B4BE0) : Color(argb: 0xFF50139E)).opacity(0.4), radius: 12, y: 8)
                }
                .buttonStyle(.plain)
                .padding(.top, 24)
                .accessibilityLabel("Update Now")
                Button(action: onLater) {
                    Text("Later")
                        .font(.nt(size: 16, weight: .medium))
                        .foregroundColor(laterColor)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 24)
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 26)
            .background(cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(dark ? Color(argb: 0xFF322E4A) : Color.clear, lineWidth: 1.5))
            .shadow(color: Color.black.opacity(dark ? 0.7 : 0.38), radius: 30, y: 18)
            .padding(.horizontal, 30)
            .accessibilityElement(children: .contain)
        }
    }
}
