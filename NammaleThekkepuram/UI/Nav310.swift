import SwiftUI

// =====================================================================================
// 3.1.0 navigation (port of Android ui/Nav310.kt + MoveRule):
// Floating glass pill with 4 tabs (Home, Categories, Prayer, Emergency), search button,
// long-press shortcuts, "+ Post" expanding menu on Home, and push-over drawer holding
// everything from More in the exact same order. Nothing here reads from Firebase.
// =====================================================================================

enum NavConst310 {
    /// the pill and the phone's own bar below it. 3.0.9: pages end with PageEnd309, which adds the Post button and the advert only where they are
    static var pill: CGFloat { 34 + fit(76) }
    static var drawerWidth: CGFloat { fit(296) }
    static let tabs: [Route] = [.home, .categories, .prayer, .emergency]
}

private struct DrawerOpenKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var openDrawer310: () -> Void {
        get { self[DrawerOpenKey.self] }
        set { self[DrawerOpenKey.self] = newValue }
    }
}

struct NavShortcut310: Identifiable {
    let icon: String
    let label: String
    let route: String
    var id: String { route + "_" + label }
}

enum NavMenus310 {
    static let postMenu: [NavShortcut310] = [
        NavShortcut310(icon: "bulk", label: "Any post", route: "create"),
        NavShortcut310(icon: "help", label: "Ask for help", route: "create?cat=help"),
        NavShortcut310(icon: "blood", label: "Request blood", route: "create?cat=blood"),
        NavShortcut310(icon: "rooms", label: "Room for rent", route: "create?cat=rooms"),
        NavShortcut310(icon: "classifieds", label: "Sell an item", route: "create?cat=classifieds"),
        NavShortcut310(icon: "cars", label: "Sell a car", route: "cars/sell"),
        NavShortcut310(icon: "jobs", label: "Post a job", route: "create?cat=jobs"),
    ]

    static func shortcuts(for tab: String) -> [NavShortcut310] {
        func p(_ k: String) -> NavShortcut310 {
            let page = V3.page(k)
            return NavShortcut310(icon: page.icon, label: page.label, route: page.route)
        }
        switch tab {
        case "home":
            return [
                NavShortcut310(icon: "bulk", label: "All posts", route: "cat/all"),
                NavShortcut310(icon: "bell", label: "Notifications", route: "notifications"),
                NavShortcut310(icon: "medal", label: "Knowledge Challenge", route: "daily_quiz"),
            ]
        case "categories":
            let top = Use300.most(3).map { NavShortcut310(icon: $0.icon, label: $0.label, route: $0.route) }
            let base = top.isEmpty ? [p("rooms"), p("jobs"), p("market")] : top
            return base + [NavShortcut310(icon: "settings", label: "Edit Home", route: "categories/edit")]
        case "prayer":
            return [p("quran"), p("dua"), p("qibla")]
        default:
            return [
                NavShortcut310(icon: "blood", label: "Request blood", route: "create?cat=blood"),
                NavShortcut310(icon: "demise", label: "Post Demise News", route: "create?cat=demise"),
                p("help"),
            ]
        }
    }
}

/// Floating glass bottom pill (Home, Categories, Prayer, Emergency) with long-press shortcuts & quick search.
struct FloatingNav310: View {
    let current: Route
    let compact: Bool
    let onTab: (Route) -> Void
    let onHold: (String) -> Void
    let onSearch: () -> Void
    @Namespace private var markerNs

    private struct TabItem: Identifiable {
        let route: Route
        let id: String
        let label: String
        let icon: String
        let red: Bool
    }

    private let items: [TabItem] = [
        TabItem(route: .home, id: "home", label: "Home", icon: "home", red: false),
        TabItem(route: .categories, id: "categories", label: "Categories", icon: "explore", red: false),
        TabItem(route: .prayer, id: "prayer", label: "Prayer", icon: "prayer", red: false),
        TabItem(route: .emergency, id: "emergency", label: "Emergency", icon: "siren", red: true),
    ]

    var body: some View {
        let lit = V3.tabOf(current.text300)
        HStack(spacing: compact ? 8 : 0) {
            HStack(spacing: 0) {
                ForEach(items) { t in
                    let on = lit == t.id
                    let tint: Color = t.red ? .emergencyTint : (on ? .brandText : .tabInactive)
                    VStack(spacing: compact ? 0 : 4) {
                        Image((on ? "ntf_" : "ntu_") + t.icon)
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: fit(24), height: fit(24))
                            .foregroundColor(tint)
                            .scaleEffect(on ? 1.12 : 1.0)
                            
                        if !compact {
                            Text(t.label)
                                .font(.nt(size: Ts.caption, weight: on ? .bold : .medium))
                                .foregroundColor(tint)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if on {
                            Capsule()
                                .fill(Color.lavenderChip)
                                .padding(fit(6))
                                .matchedGeometryEffect(id: "navMarker", in: markerNs)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if current != t.route { onTab(t.route) }
                    }
                    .onLongPressGesture(minimumDuration: 0.42) {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        onHold(t.id)
                    }
                    .accessibilityLabel(t.label)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .frame(height: compact ? 56 : 64)
            .glassCapsule(level: .float)

            if compact {
                Button(action: onSearch) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: fit(20), weight: .semibold))
                        .foregroundColor(.brandText)
                        .frame(width: fit(56), height: fit(56))
                        .glassCircle(level: .float)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Search the app")
                
            }
        }
        .padding(.horizontal, fit(16))
        .padding(.bottom, fit(8))
        
    }
}

/// Card of shortcuts above the tab that was long-pressed.
struct ShortcutCard310: View {
    let tab: String
    let onClose: () -> Void
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(NavMenus310.shortcuts(for: tab)) { s in
                Button {
                    onClose()
                    onPick(s.route)
                } label: {
                    HStack(spacing: fit(16)) {
                        NtIcon(s.icon, 24)
                        Text(s.label)
                            .font(.nt(size: Ts.card, weight: .semibold))
                            .foregroundColor(.brandText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, fit(16))
                    .frame(minHeight: fit(48))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, fit(8))
        .frame(width: fit(232))
        .glass(cornerRadius: Corner.card, level: .float)
    }
}

/// "+ Post" pill. On Home it grows into the quick-post menu; on other pages it opens that page's form directly.
struct PostButton310: View {
    let label: String
    let open: Bool
    let onOpen: () -> Void
    let onPick: (String) -> Void

    var body: some View {
        Group {
            if !open {
                Button(action: onOpen) {
                    HStack(spacing: fit(8)) {
                        Image(systemName: "plus")
                            .font(.system(size: fit(16), weight: .semibold))
                        Text(label)
                            .font(.nt(size: Ts.body, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, fit(16))
                    .frame(height: fit(48))
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(NavMenus310.postMenu) { s in
                        Button { onPick(s.route) } label: {
                            HStack(spacing: fit(16)) {
                                ZStack {
                                    Circle().fill(Color.white).frame(width: fit(32), height: fit(32))
                                    NtIcon(s.icon, 16, white: true)
                                }
                                Text(s.label)
                                    .font(.nt(size: Ts.card, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, fit(16))
                            .frame(minHeight: fit(48))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, fit(8))
                .frame(width: fit(232))
            }
        }
        .background(RoundedRectangle(cornerRadius: Corner.card, style: .continuous).fill(Color.primaryFill))
        .shadow(color: Color.black.opacity(0.24), radius: 10, y: 4)
        
    }
}

/// Push-over menu drawer behind the page. Holds everything that was on More in the exact same order.
struct NavDrawer310: View {
    let user: UserProfile?
    let isAdmin: Bool
    let onPick: (String) -> Void

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "3.0.8"
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Image("LogoWhite")
                    .resizable()
                    .scaledToFit()
                    .frame(height: fit(32))
                    .padding(.horizontal, fit(16))
                    .padding(.top, fit(16))

                Button { onPick("profile") } label: {
                    HStack(spacing: fit(16)) {
                        ProfileRing(pct: user?.profilePercent ?? 0) { onPick("profile") }
                        VStack(alignment: .leading, spacing: 2) {
                            Text((user?.fullName ?? "").ifBlank("Your profile"))
                                .font(.head(Ts.section))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text([user?.houseName ?? "", "Profile \(user?.profilePercent ?? 0)% done"].filter { !$0.isBlank }.joined(separator: " · "))
                                .font(.nt(size: Ts.body))
                                .foregroundColor(.onDark)
                                .lineLimit(1)
                            if user?.hasCompleteProfileBadge == true {
                                CompleteProfileBadge306(onDark: true).padding(.top, fit(4))
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(fit(16))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                SlimAchievementsCard()
                    .padding(.horizontal, fit(16))

                drawerGroup("My account", [
                    NavShortcut310(icon: "card", label: "Member Card", route: "card"),
                    NavShortcut310(icon: "myposts", label: "My posts", route: "myposts"),
                    NavShortcut310(icon: "saved", label: "Saved", route: "saved"),
                    NavShortcut310(icon: "card", label: "My documents", route: "documents"),
                ])

                drawerGroup("Community", [
                    NavShortcut310(icon: "medal", label: "Daily Challenge", route: "daily_quiz"),
                    NavShortcut310(icon: "support", label: "Support Thekkepuram", route: "support"),
                    NavShortcut310(icon: "invite", label: "Invite", route: "invite"),
                    NavShortcut310(icon: "feedback", label: "Feedback", route: "feedback"),
                    NavShortcut310(icon: "rules", label: "House rules", route: "rules"),
                ])

                if isAdmin {
                    drawerGroup("Admin", [
                        NavShortcut310(icon: "committee", label: "Committee", route: "committee"),
                        NavShortcut310(icon: "members", label: "Members", route: "admin/members"),
                        NavShortcut310(icon: "admin", label: "Admin panel", route: "admin"),
                    ])
                }

                drawerGroup("App", [
                    NavShortcut310(icon: "bell", label: "Notifications", route: "notifications"),
                    NavShortcut310(icon: "blocked", label: "Blocked members", route: "blocked"),   // 3.2.0: every member can undo a block
                    NavShortcut310(icon: "settings", label: "Settings", route: "settings"),
                ])

                Rectangle()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 1)
                    .padding(.vertical, fit(6))
                Image("FcbDubaiLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(height: fit(48), alignment: .leading)
                    .padding(.leading, fit(20))
                    .padding(.top, fit(4))
                    .padding(.bottom, fit(2))
                Text("An initiative by FCB Dubai · v" + version)
                    .font(.nt(size: Ts.caption))
                    .foregroundColor(.onDark)
                    .padding(.leading, fit(20))
                    .padding(.trailing, fit(16))
                    .padding(.vertical, fit(10))
            }
            .padding(.bottom, fit(32))
        }
        .frame(width: NavConst310.drawerWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func drawerGroup(_ title: String, _ items: [NavShortcut310]) -> some View {
        Text(title)
            .font(.nt(size: Ts.body, weight: .semibold))
            .foregroundColor(.onDark)
            .padding(.leading, fit(16))
            .padding(.top, fit(24))
            .padding(.bottom, fit(4))
            .accessibilityAddTraits(.isHeader)
        ForEach(items) { s in
            Button { onPick(s.route) } label: {
                HStack(spacing: fit(16)) {
                    ZStack {
                        Circle().fill(Color.white).frame(width: fit(32), height: fit(32))
                        NtIcon(s.icon, 16, white: true)
                    }
                    Text(s.label)
                        .font(.nt(size: Ts.card, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, fit(16))
                .frame(minHeight: fit(48))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
