import SwiftUI
import UIKit

// Port of ui/AppRoot.kt: gates, bottom navigation (Home, Categories, Prayer, Emergency, More), "+ Post" button, routes.

/// Every screen of the app. 2.0.4: add new screens here and in `Route.parse` / `RouteView`.
enum Route: Hashable {
    case home, prayer, emergency, more
    // 3.0.0
    case categories, categoriesEdit, find, askaiQ(String), bizMap, cars, carSell(String?), paste, committee, eventCard(String)
    case cat(String)
    case catFocus(String, String)   // 2.4.0 (5) #86: category page scrolled to one post (opened from a compact Home card)
    case catSearch(String, String)   // 2.6.0: category page with a search filled in (job skill chips)
    case post(String)
    case create(cat: String?, share: Bool, edit: String?, urgent: Bool = false, jobType: String? = nil)   // 2.8.4 jt=seeker
    case myposts
    case rate(String)
    case school(Int)
    case ladies, biz, support, invite, feedback, askai, settings, notifications, profile
    // 2.0.4
    case flights(String?), carpool, eventAttendees(String)
    // 2.0.5
    case volunteer, govt, walkers, saved, rules, blocked, weather
    // 2.2.1
    case history, adminSpam, diaries, match, relatives, zakat   // 2.9.5
    case memberCard, adminDuplicates   // 2.4.0 #29 #82 (3.0.0: money collection removed)
    case tools, tool(String), adminTopMember   // 2.4.2 #89 phone tools, #90 weekly top member
    case dua, podcast, podcastEp(String), podcastUpload, ramadan   // 2.5.0 #92 #93 #96
    case supermarket, supermarketItem(String), supermarketPost(String?), adminAiMod   // 2.7.0 #109 #104
    case group(String), sports, sportsPost   // 2.8.0
    case flyer(String)   // 2.8.0: big-offer push opens the flyer reader (route "flyer?url=<percent-encoded flyer link>")
    // 2.0.7 Funtime
    case funtime, funQuiz(seed: Int, ch: String), fun2048(seed: Int, ch: String), funSnake(seed: Int, ch: String)
    case funSudoku(seed: Int, level: Int, ch: String), funTtt, funTttPhone, funTttGame(String), funBoards
    case funWq(String)   // 2.4.2 #88 Weekly Quiz (games removed; the old game routes open Funtime)
    // 2.8.5 Knowledge reader pages (no ad banner) and the Jobs CV maker
    case knowledgeSurah(Int, Int), knowledgeHadith(String, String), cvMaker
    case uaeGuide   // 2.8.6 New to the UAE starter guide (Help & Volunteer; keeps the bottom banner)
    case where2Live   // 2.9.4 Where to Live UAE in-app web (no bottom AdMob banner)
    case admin, adminApprovals, adminPosts, adminReports, adminAdmins, adminBulk, adminFeedback, adminRates, adminInvites, adminMembers
    case album(String), documents   // 3.0.4 event photo album, document expiry reminders
    case games(String, String)   // 3.0.5 event games: event, game ("" = the list)
    case tharavadu, khatam, adminProfileChanges, dailyQuiz   // 3.0.2 Private Tharavadu Corner, Ramadan Khatam, Name & Tharavadu requests

    var isTab: Bool { NavConst310.tabs.contains(self) }

    /// Android route strings ("post/<id>", "school?tab=2", "create?cat=blood", "tab:prayer" ...).
    static func parse(_ s: String) -> Route? {
        let r = s.hasPrefix("tab:") ? String(s.dropFirst(4)) : s
        let parts = r.split(separator: "?", maxSplits: 1).map(String.init)
        let path = parts.first ?? ""
        var q: [String: String] = [:]
        if parts.count > 1 {
            for kv in parts[1].split(separator: "&") {
                let p = kv.split(separator: "=", maxSplits: 1).map(String.init)
                if p.count == 2 { q[p[0]] = p[1] }
            }
        }
        let seg = path.split(separator: "/").map(String.init)
        switch seg.first ?? "" {
        case "home": return .home
        case "prayer": return .prayer
        case "emergency": return .emergency
        case "more": return .more
        case "categories": return seg.count > 1 && seg[1] == "edit" ? .categoriesEdit : .categories   // 3.0.0
        case "find": return .find
        case "cars": return seg.count > 1 && seg[1] == "sell" ? .carSell(q["edit"]) : .cars
        case "paste": return .paste
        case "committee": return .committee
        case "cat":
            if seg.count > 1, seg[1] == "committee" { return .committee }   // 3.0.0: private admin notes
            if seg.count > 1, let f = q["focus"], !f.isEmpty { return .catFocus(seg[1], f) }
            if seg.count > 1, let s = q["q"]?.removingPercentEncoding, !s.isEmpty { return .catSearch(seg[1], s) }
            return seg.count > 1 ? .cat(seg[1]) : nil
        case "post": return seg.count > 1 ? .post(seg[1]) : nil
        case "create" where seg.count > 1 && seg[1] == "podcast": return .podcastUpload   // 2.5.0 #93
        case "create": return .create(cat: q["cat"], share: q["share"] == "1", edit: q["edit"], urgent: q["urgent"] == "1", jobType: q["jt"])
        case "myposts": return .myposts
        case "rate": return .rate(seg.count > 1 ? seg[1] : "gold")
        case "school": return .school(Int(q["tab"] ?? "0") ?? 0)
        case "ladies": return .ladies
        case "biz": return q["map"] == "1" ? .bizMap : .biz
        case "support": return .support
        case "invite": return .invite
        case "feedback": return .feedback
        case "askai": return (q["q"]?.removingPercentEncoding).flatMap { $0.isEmpty ? nil : .askaiQ($0) } ?? .askai
        case "history": return .history
        case "relatives": return .relatives   // 2.9.5
        case "zakat": return .zakat   // 2.9.5
        case "tools": return seg.count > 1 ? .tool(seg[1]) : .tools   // 2.4.2 #89
        case "diaries": return .diaries   // 2.3.0 #43
        case "album": return seg.count > 1 ? .album(seg[1]) : .diaries   // 3.0.4
        case "documents": return .documents
        case "games": return seg.count > 1 ? .games(seg[1], seg.count > 2 ? seg[2] : "") : .home   // 3.0.5
        case "dua": return .dua   // 2.5.0 #92
        case "podcast": return seg.count > 1 ? .podcastEp(seg[1]) : .podcast   // 2.5.0 #93
        case "ramadan": return .ramadan   // 2.5.0 #96
        case "tharavadu": return .tharavadu   // 3.0.2
        case "khatam": return .khatam
        case "daily_quiz", "dailyQuiz": return .dailyQuiz   // 3.0.3
        case "adminProfileChanges": return .adminProfileChanges
        case "supermarket":   // 2.7.0 #109
            if seg.count > 2 && seg[1] == "item" { return .supermarketItem(seg[2]) }
            if seg.count > 1 && seg[1] == "post" { return .supermarketPost(q["item"]) }
            return .supermarket
        case "match": return .match   // 2.3.1 #70 #71 #72
        case "group":   // 3.0.0: old group names from earlier notifications open the category that holds their pages now
            let g = V3.page(V3.groupKey(seg.count > 1 ? seg[1] : "")).route
            return g.hasPrefix("group/") ? .group(String(g.dropFirst(6))) : Route.parse(g)
        case "flyer": return (q["url"]?.removingPercentEncoding).flatMap { $0.hasPrefix("https://") ? .flyer($0) : nil } ?? .supermarket
        case "sports": return seg.count > 1 && seg[1] == "new" ? .sportsPost : .sports
        case "card": return .memberCard   // 2.4.0 #29
        case "knowledge":   // 2.8.5
            if seg.count > 2 && seg[1] == "surah" { return .knowledgeSurah(min(max(Int(seg[2]) ?? 1, 1), 114), Int(q["a"] ?? "") ?? 0) }
            if seg.count > 3 && seg[1] == "hadith" { let n = seg[3].filter { $0.isNumber }; return .knowledgeHadith(seg[2], n.isEmpty ? "1" : n) }
            return .cat("innovation")
        case "jobs" where seg.count > 1 && seg[1] == "cv": return .cvMaker   // 2.8.5
        case "payments", "receipt": return .memberCard   // 3.0.0: money pages removed (an old link opens the Member Card)
        case "settings": return .settings
        case "notifications": return .notifications
        case "profile": return .profile
        case "flights": return .flights(q["from"])
        case "carpool": return .carpool
        case "volunteer": return .volunteer
        case "uaeguide": return .uaeGuide   // 2.8.6
        case "where2live": return .where2Live   // 2.9.4
        case "govt": return .govt
        case "walkers": return .walkers
        case "funtime": return .funtime
        case "fun":
            switch seg.count > 1 ? seg[1] : "" {
            case "quiz": return .funQuiz(seed: Int(q["seed"] ?? "") ?? 0, ch: q["ch"] ?? "")
            case "boards": return .funBoards
            case "wq": return .funWq(seg.count > 2 ? seg[2] : "")
            default: return .funtime
            }
        case "saved": return .saved
        case "blocked": return .blocked
        case "weather": return .weather
        case "rules", "welcome": return .rules
        case "event":
            if seg.count > 2 && seg[2] == "card" { return .eventCard(seg[1]) }   // 3.0.0
            return seg.count > 2 && seg[2] == "attendees" ? .eventAttendees(seg[1]) : (seg.count > 1 ? .post(seg[1]) : nil)
        case "admin":
            switch seg.count > 1 ? seg[1] : "" {
            case "approvals": return .adminApprovals
            case "posts": return .adminPosts
            case "reports": return .adminReports
            case "admins": return .adminAdmins
            case "bulk": return .adminBulk
            case "feedback": return .adminFeedback
            case "rates": return .adminRates
            case "invites": return .adminInvites
            case "members": return .adminMembers
            case "duplicates": return .adminDuplicates
            case "topmember": return .adminTopMember   // 2.4.2 #90
            case "aimod": return .adminAiMod   // 2.7.0 #104
            default: return .admin
            }
        default: return nil
        }
    }
}

/// Navigation like Android's Nav: go() pushes, back() pops (or returns Home), tab() resets to Home + tab.
@MainActor
final class Nav: ObservableObject {
    @Published var path: [Route] = []
    /// "+ Post" target per screen (nil = hidden), set by each screen with `.fab(...)`.
    @Published var fabs: [Route: Route] = [:]

    var current: Route { path.last ?? .home }

    private func noAnim(_ body: () -> Void) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx, body)
    }

    func go(_ r: Route) {
        if r.isTab { tab(r); return }
        if path.last == r { return }          // launchSingleTop
        noAnim {
            // 3.0.0: a page opened from a bottom tab, a notification or a link gets its category underneath, so Back leads there
            var next = path
            if next.last?.isTab ?? true, let g = V3.parentRoute(r.text300), let under = Route.parse(g), under.text300 != r.text300 { next.append(under) }
            next.append(r)
            path = next
        }
    }
    /// Neighbour page in the tab strip: takes the place of the current page, so Back still leads to the category.
    func swap(_ s: String) {
        guard let r = Route.parse(s) else { return }
        if path.isEmpty || r.isTab { go(r); return }
        if path.count > 1 && path[path.count - 2].text300 == r.text300 { back(); return }
        noAnim { path[path.count - 1] = r }
    }
    func go(_ s: String) { if let r = Route.parse(s) { s.hasPrefix("tab:") ? tab(r) : go(r) } }
    func back() { if path.isEmpty { return }; noAnim { path.removeLast() } }
    func tab(_ r: Route) { noAnim { path = r == .home ? [] : [r] } }
}

private struct ScreenRouteKey: EnvironmentKey { static let defaultValue: Route = .home }
extension EnvironmentValues {
    var screenRoute: Route {
        get { self[ScreenRouteKey.self] }
        set { self[ScreenRouteKey.self] = newValue }
    }
}

private struct FabModifier: ViewModifier {
    let target: Route?
    @EnvironmentObject var nav: Nav
    @Environment(\.screenRoute) var route
    func body(content: Content) -> some View {
        content
            .onAppear { nav.fabs[route] = target }
            .onChange(of: target) { nav.fabs[route] = $0 }
    }
}

extension View {
    /// Where the floating "+ Post" button leads on this screen (nil = hidden).
    func fab(_ target: Route?) -> some View { modifier(FabModifier(target: target)) }
    func fab(_ s: String?) -> some View { modifier(FabModifier(target: s.flatMap { Route.parse($0) })) }
}

struct AppRoot: View {
    @StateObject private var session = Session.shared
    @StateObject private var auth = AuthManager.shared
    @ObservedObject private var theme302 = ThemePref302.shared   // 3.0.2 Dark Mode (local preference)
    @State private var agreed = false
    var body: some View {
        ZStack {
            Color.pageBg.ignoresSafeArea()
            switch session.state.gate {
            case .loading: Splash()
            case .signedOut: WelcomeScreen()
            case .onboarding: OnboardingScreen(edit: false, onDone: {})
            case .pending: WaitingScreen(rejected: false)
            case .rejected: RejectedScreen()   // 2.8.5 Reject request: reason, chances left, "Send my request again"
            // 2.0.5: welcome & house rules, once, before the app (no skip)
            case .approved:
                if !agreed && (session.state.user?.rulesAgreedAt ?? 0) == 0 {
                    HouseRulesScreen(me: session.state.user, onAgreed: { agreed = true })
                } else { MainShell() }
            }
            ToastOverlay()
            OpeningOverlay320(ready: session.state.gate != .loading)   // 3.2.0: logo, name, waves; once per start
        }
        .environmentObject(session)
        .environmentObject(auth)
        .preferredColorScheme(theme302.dark ? .dark : .light)
        .tint(.brandText)
    }
}

struct Splash: View {
    var body: some View {
        VStack(spacing: 0) {
            Image("LogoFull").resizable().scaledToFit().frame(width: fit(220)).accessibilityLabel(S.appName)
            Spacer().frame(height: fit(8))
            Text(S.initiatedBy).font(.nt(size: 13)).foregroundColor(.muted)
            Spacer().frame(height: fit(24))
            ProgressView().tint(.accentText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MainShell: View {
    @StateObject private var nav = Nav()
    @EnvironmentObject var session: Session
    @ObservedObject private var bus = NavBus.shared
    @ObservedObject private var adState = V270AdState.shared   // 2.7.0 #111
    @Environment(\.scenePhase) private var phase
    @State private var drawerOpen = false
    @State private var drawerDrag: CGFloat = 0
    @State private var postMenuOpen = false
    @State private var shortcutTab: String? = nil
    @State private var adLoaded = false
    @State private var adHeight: CGFloat = 50   // Build 68: adaptive banner height, set by AdBannerRow
    @ObservedObject private var adsCfg = AdsConfig305.shared

    private var showsAd: Bool {
        adsCfg.enabled && AdPages.shows(nav.current) && !adState.noAds && !adState.quiet && !AdPages.isDemiseForm(nav.current, editCat: adState.editCat)
    }

    private func toggleDrawer(_ open: Bool) {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
            drawerOpen = open
            drawerDrag = 0
        }
        if open { postMenuOpen = false; shortcutTab = nil }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            // Base page background fills top & bottom safe areas cleanly when drawer is closed
            Color.pageBg.ignoresSafeArea()

            // 3.1.0: push-over menu drawer behind the page (only rendered while open, matching Android)
            if drawerOpen {
                LinearGradient(colors: [Color.heroTop, Color.heroBottom], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                NavDrawer310(user: session.state.user, isAdmin: session.state.isAdmin) { route in
                    var tx = Transaction(); tx.disablesAnimations = true
                    withTransaction(tx) {
                        drawerOpen = false
                        postMenuOpen = false
                        shortcutTab = nil
                    }
                    nav.go(route)
                }
            }

            // Main app surface pushed aside when the menu opens
            ZStack(alignment: .bottom) {
                // 3.0.8: NavigationStack stays full-height; AdBannerRow overlays at bottom with reserved scroll clearance so loading an ad NEVER squeezes any screen
                NavigationStack(path: $nav.path) {
                    RouteView(route: .home)
                        .navigationDestination(for: Route.self) { r in RouteView(route: r).id(r) }
                }
                .scrollIndicators(.hidden)   // 3.0.3: no visible scroll bars
                .ignoresSafeArea(edges: .bottom)

                // Scrim for expanded Post menu or tab Shortcut card
                if postMenuOpen || shortcutTab != nil {
                    Color(argb: 0xFF14003F).opacity(0.32)
                        .ignoresSafeArea()
                        .onTapGesture {
                            postMenuOpen = false; shortcutTab = nil
                        }
                }

                // Bottom floating chrome: "+ Post" / Announce above the floating pill
                VStack(spacing: fit(8)) {
                    if let tab = shortcutTab {
                        ShortcutCard310(tab: tab, onClose: { shortcutTab = nil }, onPick: { nav.go($0) })
                    }
                    if let target = nav.fabs[nav.current] {
                        HStack(alignment: .bottom, spacing: fit(8)) {
                            Spacer(minLength: 0)
                            if nav.current == .home && !postMenuOpen { AdminAnnounceFab() }
                            PostButton310(
                                label: fabLabel300(target) ?? "Post",
                                open: nav.current == .home && postMenuOpen,
                                onOpen: {
                                    if nav.current == .home {
                                        postMenuOpen = true
                                    } else {
                                        nav.go(target)
                                    }
                                },
                                onPick: { route in
                                    postMenuOpen = false
                                    nav.go(route)
                                }
                            )
                        }
                        .padding(.horizontal, fit(16))
                    }
                    FloatingNav310(
                        current: nav.current,
                        compact: false,
                        onTab: { r in
                            postMenuOpen = false; shortcutTab = nil
                            nav.tab(r)
                        },
                        onHold: { tabId in
                            postMenuOpen = false
                            shortcutTab = tabId
                        },
                        onSearch: { nav.go(.find) }
                    )
                }
                .padding(.bottom, (showsAd && adLoaded) ? adHeight + 6 : 0)

                if showsAd {
                    AdBannerRow(route: nav.current, isLoaded: $adLoaded, adHeight: $adHeight)
                        .frame(maxWidth: .infinity)
                        .ignoresSafeArea(edges: .bottom)
                }

                if drawerOpen {
                    Color(argb: 0xFF14003F).opacity(0.28 * Double(max(0, 1 + drawerDrag / max(NavConst310.drawerWidth, 1))))
                        .ignoresSafeArea()
                        .onTapGesture { toggleDrawer(false) }
                }
            }
            .offset(x: (drawerOpen ? NavConst310.drawerWidth : 0) + (drawerOpen ? drawerDrag : 0))
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { v in
                        guard drawerOpen else { return }
                        if v.translation.width < 0 && abs(v.translation.width) > abs(v.translation.height) * 0.8 {
                            drawerDrag = max(-NavConst310.drawerWidth, v.translation.width)
                        }
                    }
                    .onEnded { v in
                        guard drawerOpen else { return }
                        if drawerDrag < -NavConst310.drawerWidth * 0.25 || v.predictedEndTranslation.width < -140 {
                            toggleDrawer(false)
                        } else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) { drawerDrag = 0 }
                        }
                    }
            )
        }
        .environment(\.openDrawer310, { toggleDrawer(true) })
        // 2.7.1: the Demise "no ads" flag is cleared by the demise text's onDisappear; if that is ever missed,
        // leaving the post detail clears it so the banner comes back on the other pages.
        .onAppear { HomeStatusBar303.set(nav.current == .home) }
        .onDisappear { HomeStatusBar303.set(false) }
        .onChange(of: nav.current) { r in HomeStatusBar303.set(r == .home) }
        .onChange(of: nav.current) { r in
            if case .post = r { return }
            if adState.noAds { adState.noAds = false }
        }
        .background(Color.pageBg.ignoresSafeArea())
        .overlay {
            #if SCREENSHOTS
            // 2.8.6 store screenshots only (-ntRoute onboarding): the real sign-up screen, to preview the tharavad suggestions
            if UserDefaults.standard.string(forKey: "ntRoute") == "onboarding" { OnboardingScreen(edit: false, onDone: {}) }
            #endif
        }
        .overlay { LogoEasterEggOverlay() }   // #91 hidden logo easter egg (covers the whole screen, no ad)
        .overlay { AppUpdateOverlay303(onHome: nav.current == .home) }   // 3.0.3 Build 64: live App Store "Update Available" popup, only after the opening and only on Home
        // 2.1.1: profile reminders (10th open, then every 5) and the one-time "Your profile finished."
        .modifier(ProfileNudges { nav.go(.profile) })
        .modifier(EventAttendanceLoop())   // 2.7.0 #103: only while the app is open on screen
        .environmentObject(nav)
        .onAppear { ShareInbox.route() }   // 2.8.2 build 24: share kept while signed out / before the app was open
        .task {
            DailyTips302.shared.scheduleDaily()
            #if SCREENSHOTS
            // store screenshots: no permission prompts, no network jobs; open the screen named by the -ntRoute launch argument
            try? await Task.sleep(nanoseconds: 800_000_000)
            if let r = UserDefaults.standard.string(forKey: "ntRoute"), !r.isEmpty { nav.go(r) }
            return
            #endif
            _ = await Notifier.requestPermission()      // iOS shows the system prompt only once
            await V280Jumuah.sync()
            await SunnahFast301.sync()   // 2.8.0 Friday 12:00 Jumu'ah reminder (on by default)
            await DykAlarm.sync()   // 2.8.5 daily fact (only if the member turned it on)
            // 2.0.5: server push (FCM via APNs), saved posts, badges, presence, Walkers steps
            Push.start()
            V205State.shared.start()
            await Graph.community.ping(force: true)
            await Visits.shared.record()      // 2.3.0 (5) #60
            await Steps.shared.refresh()
            // 2.0.4: current location, asked once after notifications; the fix stays on this device (Data/Loc.swift)
            await Loc.shared.maybeAsk()
            // content kept while the member was signing in / waiting for approval or cold-starting from a notification tap
            if bus.request == nil {
                let pendingR = Graph.local.pendingRoute
                if !pendingR.isBlank {
                    Graph.local.pendingRoute = ""
                    if pendingR.hasPrefix("post/") { Graph.local.pendingPostId = "" }
                    nav.go(pendingR)
                } else {
                    let postId = Graph.local.pendingPostId
                    if !postId.isBlank { Graph.local.pendingPostId = ""; nav.go(.post(postId)) }
                }
            }
        }
        .onAppear {
            // Drain queued cold-start notification route right away once MainShell is mounted
            if bus.request == nil {
                let pendingR = Graph.local.pendingRoute
                if !pendingR.isBlank {
                    Graph.local.pendingRoute = ""
                    if pendingR.hasPrefix("post/") { Graph.local.pendingPostId = "" }
                    nav.go(pendingR)
                }
            }
        }
        .onChange(of: phase) { p in
            if p == .active { V280Flyers.purgeExpired(); launch { await DykAlarm.sync() }; launch { if Loc.isAuto && Loc.shared.hasPermission, await Loc.shared.refresh() { await PrayerAlerts.reschedule() } }; launch { await Visits.shared.record(); await Graph.community.ping(); await Steps.shared.refresh(); V205State.shared.start() } }
        }
        .onReceive(bus.$request) { r in
            guard let r = r else { return }
            bus.request = nil
            Graph.local.pendingRoute = ""
            if r.hasPrefix("post/") { Graph.local.pendingPostId = "" }
            nav.go(r)
        }
    }
}

/// Words on the round button at the bottom right.
func fabLabel300(_ r: Route) -> String? {
    if case .carSell = r { return "Sell a car" }
    if case .create(let cat, _, let edit, _, _) = r, cat == Cat.blood.rawValue, edit == nil { return "Request blood" }
    return jobsFabLabel(r)
}

/// Five tabs. Pages inside a category keep Categories lit; tapping the lit tab returns to its first page.
struct BottomBar: View {
    let current: Route
    let onTab: (Route) -> Void
    var body: some View {
        let lit = V3.tabOf(current.text300)
        VStack(spacing: 0) {
            Rectangle().fill(Color.barLine).frame(height: 1)
            HStack(spacing: 0) {
                item(.home, "home", lit, "Home", "home")
                item(.categories, "categories", lit, "Categories", "explore")
                item(.prayer, "prayer", lit, "Prayer", "prayer")
                item(.emergency, "emergency", lit, "Emergency", "siren", red: true)
                item(.more, "more", lit, "More", "more")
            }
            .padding(.top, fit(7)).padding(.bottom, fit(4))
        }
        .background(Color.barBg.ignoresSafeArea(edges: .bottom))
    }

    private func item(_ r: Route, _ id: String, _ lit: String, _ label: String, _ icon: String, red: Bool = false) -> some View {
        let on = lit == id
        let tint: Color = red ? .emergencyTint : on ? .brandText : .tabInactive
        return Button { if current != r { onTab(r) } } label: {
            VStack(spacing: fit(3)) {
                Image((on ? "ntf_" : "ntu_") + icon).renderingMode(.template).resizable().scaledToFit().frame(width: fit(25), height: fit(25)).foregroundColor(tint)
                    .frame(width: fit(58), height: fit(32)).background(Capsule().fill(on ? Color.lavenderChip : Color.clear))
                Text(label).font(.nt(size: 11.5, weight: on ? .bold : .medium)).foregroundColor(tint).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: fit(50)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label).accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

/// Route -> screen. Each screen gets its own route in the environment (used by `.fab`).
struct RouteView: View {
    let route: Route
    @EnvironmentObject var nav: Nav
    var body: some View {
        content
            .environment(\.screenRoute, route)
            .toolbar(.hidden, for: .navigationBar)
            .toolbarColorScheme(route == .home || ThemePref302.shared.dark ? .dark : .light, for: .navigationBar)
            // 3.0.3: no visible scroll bars anywhere (global safety net, iOS 16+)
            .scrollIndicators(.hidden)
            // 3.0.3: Home used to paint heroTop behind the whole screen, which leaked purple into the bottom
            // safe area under the floating tab bar. Base is pageBg; only the top strip (status bar + header) is heroTop.
            .background(routeBackground.ignoresSafeArea())
            // 3.0.3: white clock / signal / battery on Home's dark purple header (light mode kept on page content)
            .onAppear { HomeStatusBar303.set(route == .home) }
    }

    @ViewBuilder private var routeBackground: some View {
        if route == .home {
            VStack(spacing: 0) {
                Color.heroTop.frame(height: fit(160))
                Color.pageBg
            }
        } else {
            Color.pageBg
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home: HomeScreen()
        case .prayer: PrayerScreen()
        case .emergency: EmergencyScreen()
        case .more: MoreScreen()
        case .categories: CategoriesScreen300()
        case .categoriesEdit: CategoriesScreen300(editing: true)
        case .find: FindScreen300()
        case .cars: CarsScreen()
        case .carSell(let e): SellCarScreen(editId: e ?? "")
        case .paste: PasteScreen()
        case .committee: CommitteeScreen()
        case .eventCard(let id): EventCardScreen(id: id)
        case .cat(let id): CategoryScreen(id: id)
        case .catFocus(let id, let f): CategoryScreen(id: id, focus: f)
        case .catSearch(let id, let s): CategoryScreen(id: id, query: s)
        case .post(let id): PostDetailScreen(id: id)
        case let .create(cat, share, edit, urgent, jt): CreatePostScreen(catId: cat, share: share, editId: edit, urgent: urgent, jobType: jt)
        case .myposts: MyPostsScreen()
        case .rate(let t): RateDetailScreen(type: t)
        case .school(let tab): SchoolScreen(startTab: tab)
        case .ladies: LadiesScreen()
        case .biz: BusinessSearchScreen()
        case .bizMap: BusinessSearchScreen(map: true)
        case .support: SupportScreen()
        case .invite: InviteScreen()
        case .feedback: FeedbackScreen()
        case .askai: AskAiScreen()
        case .askaiQ(let s): AskAiScreen(start: s)
        case .history: HistoryScreen()
        case .relatives: MyRelativesScreen()   // 2.9.5
        case .zakat: ZakatScreen295()   // 2.9.5
        case .diaries: DiariesScreen()
        case .album(let id): AlbumScreen304(id: id)   // 3.0.4
        case .documents: DocumentsScreen304()
        case .games(let id, let game): GamesScreen305(id: id, game: game)   // 3.0.5
        case .dua: DuaScreen()   // 2.5.0 #92
        case .podcast: PodcastScreen()   // 2.5.0 #93
        case .podcastEp(let id): PodcastPlayerScreen(id: id)
        case .podcastUpload: PodcastUploadScreen()
        case .ramadan: RamadanScreen()
        case .tharavadu: TharavaduCornerScreen()
        case .dailyQuiz: DailyQuizScreen303()
        case .khatam: RamadanKhatamScreen302()
        case .adminProfileChanges: AdminProfileChangesScreen302()   // 2.5.0 #96
        case .supermarket: SupermarketScreen()   // 2.7.0 #109
        case .group(let k): GroupScreen300(routeKey: k)
        case .sports: SportsScreen()
        case .sportsPost: SportsPostScreen()
        case .flyer(let u): FlyerBookViewer(f: SmOffer(id: 0, store: "Flyer", item: "", was: 0, now: 0, until: "", url: u))
        case .supermarketItem(let key): SupermarketItemScreen(key: key)
        case .supermarketPost(let item): SupermarketPostScreen(startItem: item)
        case .adminAiMod: AdminAiModerationScreen()   // 2.7.0 #104
        case let .knowledgeSurah(n, a): SurahScreen(n: n, focusAyah: a)   // 2.8.5
        case let .knowledgeHadith(b, n): HadithDetailScreen(book: b, n: n)
        case .cvMaker: CvMakerScreen()
        case .memberCard: MemberCardScreen()
        case .adminDuplicates: AdminDuplicatesScreen()
        case .tools: ToolsScreen()   // 2.4.2 #89
        case .tool(let id): ToolScreen(id: id)
        case .adminTopMember: AdminTopMemberScreen()   // 2.4.2 #90
        case .match: MemberMatchScreen()
        case .adminSpam: AdminSpamScreen()
        case .settings: SettingsScreen()
        case .notifications: NotificationSettingsScreen()
        case .profile: OnboardingScreen(edit: true, onDone: { nav.back() })
        // FCB Dubai admin tools (each screen checks isAdmin again; the rules enforce it server-side)
        case .flights(let from): FlightsScreen(startFrom: from)
        case .carpool: CarpoolScreen()
        case .eventAttendees(let id): EventAttendeesScreen(postId: id)
        case .volunteer: VolunteerScreen()
        case .uaeGuide: UaeGuideScreen()   // 2.8.6
        case .where2Live: Where2LiveScreen()   // 2.9.4
        case .govt: GovtScreen()
        case .walkers: WalkersScreen()
        case .funtime: FuntimeScreen()
        case .funQuiz(let seed, let ch): QuizScreen(seedArg: seed, ch: ch)
        case .fun2048, .funSnake, .funSudoku, .funTtt, .funTttPhone, .funTttGame: FuntimeScreen()   // 2.4.2: games removed
        case .funWq: KnowledgeChallengeScreen306()
        case .funBoards: FunBoardsScreen()
        case .saved: SavedScreen()
        case .blocked: BlockedScreen()
        case .weather: WeatherScreen()
        case .rules: HouseRulesScreen(me: Graph.me, onAgreed: nil, onBack: { nav.back() })
        case .admin: AdminPanelScreen()
        case .adminApprovals: AdminApprovalsScreen()
        case .adminPosts: AdminPostsScreen()
        case .adminReports: AdminReportsScreen()
        case .adminAdmins: AdminAdminsScreen()
        case .adminBulk: AdminBulkScreen()
        case .adminFeedback: AdminFeedbackScreen()
        case .adminRates: AdminRatesScreen()
        case .adminInvites: AdminInvitesScreen()
        case .adminMembers: AdminMembersScreen()
        }
    }
}

/// Keeps the iOS swipe-back gesture working while the navigation bar is hidden (the app draws its own back row).
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

private struct DrawerCardClip310: ViewModifier {
    let open: Bool
    func body(content: Content) -> some View {
        if open {
            content.clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        } else {
            content
        }
    }
}

/// 3.0.3: status bar text colour on Home.
/// The navigation bar is hidden on every screen, so `.toolbarColorScheme(.dark)` never reaches the status bar and
/// iOS draws dark clock / signal / battery icons over Home's dark purple header in Light mode.
/// SwiftUI has no iOS 16 status-bar modifier, so the SwiftUI root hosting controller is wrapped once in a small
/// public `UIViewController` container (`HomeStatusBarContainer303`) that forwards `preferredStatusBarStyle` to the
/// hosting controller, except while Home is the current screen, when it answers `.lightContent`.
/// Public UIKit API only (no runtime swizzling). Page content keeps its own colour scheme (Light mode stays light);
/// in Dark mode the status bar is already light content.
enum HomeStatusBar303 {
    private(set) static var lightContent = false

    static func set(_ on: Bool) {
        if lightContent != on { lightContent = on }
        install()
        refresh()
    }

    private static func appWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .filter { $0.windowLevel == .normal }
    }

    private static func refresh() {
        for w in appWindows() { w.rootViewController?.setNeedsStatusBarAppearanceUpdate() }
    }

    private static func install() {
        for w in appWindows() {
            guard let root = w.rootViewController, !(root is HomeStatusBarContainer303) else { continue }
            let container = HomeStatusBarContainer303(hosted: root)
            w.rootViewController = container
            // Keep the window showing the same content straight away (no blank frame).
            container.view.setNeedsLayout()
            container.view.layoutIfNeeded()
        }
    }
}

/// Public container: owns the SwiftUI hosting controller as its only child and decides the status bar style.
final class HomeStatusBarContainer303: UIViewController {
    let hosted: UIViewController

    init(hosted: UIViewController) {
        self.hosted = hosted
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = hosted.view.backgroundColor
        addChild(hosted)
        hosted.view.frame = view.bounds
        hosted.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosted.view)
        hosted.didMove(toParent: self)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        if HomeStatusBar303.lightContent { return .lightContent }
        return hosted.preferredStatusBarStyle
    }

    override var childForStatusBarHidden: UIViewController? { hosted }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { hosted.supportedInterfaceOrientations }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { hosted.preferredInterfaceOrientationForPresentation }
}
