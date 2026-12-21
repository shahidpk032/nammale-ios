import SwiftUI
import UIKit

// Port of ui/AppRoot.kt: gates, bottom navigation (Home, Prayer, Emergency, More), banner slot, "+ Post" button, routes.

/// Every screen of the app. 2.0.4: add new screens here and in `Route.parse` / `RouteView`.
enum Route: Hashable {
    case home, prayer, emergency, more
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
    case memberCard, payments, receipt(String), adminPayments, adminRecordPayment, adminDuplicates   // 2.4.0 #29 #80 #82
    case eventCollect(String), eventRecord(String)   // 2.4.0 #83 event fee collection by QR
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

    var isTab: Bool { [.home, .prayer, .emergency, .more].contains(self) }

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
        case "cat":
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
        case "biz": return .biz
        case "support": return .support
        case "invite": return .invite
        case "feedback": return .feedback
        case "askai": return .askai
        case "history": return .history
        case "relatives": return .relatives   // 2.9.5
        case "zakat": return .zakat   // 2.9.5
        case "tools": return seg.count > 1 ? .tool(seg[1]) : .tools   // 2.4.2 #89
        case "diaries": return .diaries   // 2.3.0 #43
        case "dua": return .dua   // 2.5.0 #92
        case "podcast": return seg.count > 1 ? .podcastEp(seg[1]) : .podcast   // 2.5.0 #93
        case "ramadan": return .ramadan   // 2.5.0 #96
        case "supermarket":   // 2.7.0 #109
            if seg.count > 2 && seg[1] == "item" { return .supermarketItem(seg[2]) }
            if seg.count > 1 && seg[1] == "post" { return .supermarketPost(q["item"]) }
            return .supermarket
        case "match": return .match   // 2.3.1 #70 #71 #72
        case "group": return seg.count > 1 ? .group(seg[1]) : nil   // 2.8.0
        case "flyer": return (q["url"]?.removingPercentEncoding).flatMap { $0.hasPrefix("https://") ? .flyer($0) : nil } ?? .supermarket
        case "sports": return seg.count > 1 && seg[1] == "new" ? .sportsPost : .sports
        case "card": return .memberCard   // 2.4.0 #29
        case "knowledge":   // 2.8.5
            if seg.count > 2 && seg[1] == "surah" { return .knowledgeSurah(min(max(Int(seg[2]) ?? 1, 1), 114), Int(q["a"] ?? "") ?? 0) }
            if seg.count > 3 && seg[1] == "hadith" { let n = seg[3].filter { $0.isNumber }; return .knowledgeHadith(seg[2], n.isEmpty ? "1" : n) }
            return .cat("innovation")
        case "jobs" where seg.count > 1 && seg[1] == "cv": return .cvMaker   // 2.8.5
        case "payments": return .payments   // 2.4.0 #80 (payment push opens it)
        case "receipt": return seg.count > 1 ? .receipt(seg[1]) : .payments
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
        case "saved": return .saved
        case "blocked": return .blocked
        case "weather": return .weather
        case "rules", "welcome": return .rules
        case "event":
            if seg.count > 2 && seg[2] == "collect" { return .eventCollect(seg[1]) }   // 2.4.0 #83
            if seg.count > 2 && seg[2] == "record" { return .eventRecord(seg[1]) }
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
            case "payments": return seg.count > 2 && seg[2] == "record" ? .adminRecordPayment : .adminPayments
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

    func go(_ r: Route) {
        if r.isTab { tab(r); return }
        if path.last == r { return }          // launchSingleTop
        // 2.8.0: a moved screen opened from Home, a push or a link gets its group page underneath (Back goes to the group)
        if path.isEmpty, let g = V280Groups.parent(r) { path.append(.group(g)) }
        path.append(r)
    }
    func go(_ s: String) { if let r = Route.parse(s) { s.hasPrefix("tab:") ? tab(r) : go(r) } }
    func back() { if path.isEmpty { return }; path.removeLast() }
    func tab(_ r: Route) { path = r == .home ? [] : [r] }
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
    @State private var agreed = false
    var body: some View {
        ZStack {
            Color.lavender.ignoresSafeArea()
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
        }
        .environmentObject(session)
        .environmentObject(auth)
        .preferredColorScheme(.light)
        .tint(.indigo)
    }
}

struct Splash: View {
    var body: some View {
        VStack(spacing: 0) {
            Image("LogoFull").resizable().scaledToFit().frame(width: 220).accessibilityLabel(S.appName)
            Spacer().frame(height: 8)
            Text(S.initiatedBy).font(.system(size: 13)).foregroundColor(.muted)
            Spacer().frame(height: 24)
            ProgressView().tint(.violet)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MainShell: View {
    @StateObject private var nav = Nav()
    @ObservedObject private var bus = NavBus.shared
    @ObservedObject private var adState = V270AdState.shared   // 2.7.0 #111
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: $nav.path) {
                RouteView(route: .home)
                    .navigationDestination(for: Route.self) { r in RouteView(route: r) }
            }
            .overlay(alignment: .bottomTrailing) {
                if let target = nav.fabs[nav.current] {
                    // 2.8.2: about 18% smaller than the old 56 pt button (same colour, shape, shadow, font)
                    VStack(alignment: .trailing, spacing: 10) {
                        // 2.8.2: admin-only Announce button directly above "+ Post" on Home (admins only)
                        if nav.current == .home { AdminAnnounceFab() }
                        Button { nav.go(target) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus").font(.system(size: 15, weight: .semibold))
                                Text(jobsFabLabel(target) ?? "Post").font(.system(size: 12, weight: .semibold))   // 2.8.4 Jobs page labels
                            }
                            .foregroundColor(.white).padding(.horizontal, 16).frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 13).fill(Color.indigo))
                            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                        }
                    }
                    .padding(.trailing, 16).padding(.bottom, 16)
                }
            }
            // Reserved empty banner slot on every screen except Home (the app is ad-free)
            // 2.3.0 (5) #64: AdMob banner only on Gold, Fuel Price, Exchange, Flights, Jobs, UAE Govt; reserved row so nothing is overlapped
            // 2.7.0 #111: never an ad on Demise News (the reserved row stays, so nothing moves)
            if AdPages.shows(nav.current) && !adState.noAds && !adState.quiet && !AdPages.isDemiseForm(nav.current, editCat: adState.editCat) { AdBannerRow(route: nav.current) } else if nav.current != .home && nav.current != .prayer && nav.current != .dua && nav.current != .zakat { BannerSlot() }   // 2.8.0: no ad row on Prayer / Dua
            BottomBar(current: nav.current) { nav.tab($0) }
        }
        // 2.7.1: the Demise "no ads" flag is cleared by the demise text's onDisappear; if that is ever missed,
        // leaving the post detail clears it so the banner comes back on the other pages.
        .onChange(of: nav.current) { r in
            if case .post = r { return }
            if adState.noAds { adState.noAds = false }
        }
        .background(Color.lavender.ignoresSafeArea())
        .overlay {
            #if SCREENSHOTS
            // 2.8.6 store screenshots only (-ntRoute onboarding): the real sign-up screen, to preview the tharavad suggestions
            if UserDefaults.standard.string(forKey: "ntRoute") == "onboarding" { OnboardingScreen(edit: false, onDone: {}) }
            #endif
        }
        .overlay { LogoEasterEggOverlay() }   // #91 hidden logo easter egg (covers the whole screen, no ad)
        // 2.1.1: profile reminders (10th open, then every 5) and the one-time "Your profile finished."
        .modifier(ProfileNudges { nav.go(.profile) })
        .modifier(EventAttendanceLoop())   // 2.7.0 #103: only while the app is open on screen
        .environmentObject(nav)
        .onAppear { ShareInbox.route() }   // 2.8.2 build 24: share kept while signed out / before the app was open
        .task {
            #if SCREENSHOTS
            // store screenshots: no permission prompts, no network jobs; open the screen named by the -ntRoute launch argument
            try? await Task.sleep(nanoseconds: 800_000_000)
            if let r = UserDefaults.standard.string(forKey: "ntRoute"), !r.isEmpty { nav.go(r) }
            return
            #endif
            _ = await Notifier.requestPermission()      // iOS shows the system prompt only once
            await V280Jumuah.sync()   // 2.8.0 Friday 12:00 Jumu'ah reminder (on by default)
            await DykAlarm.sync()   // 2.8.5 daily fact (only if the member turned it on)
            // 2.0.5: server push (FCM via APNs), saved posts, badges, presence, Walkers steps
            Push.start()
            V205State.shared.start()
            await Graph.community.ping(force: true)
            await Visits.shared.record()      // 2.3.0 (5) #60
            await Steps.shared.refresh()
            // 2.0.4: current location, asked once after notifications; the fix stays on this device (Data/Loc.swift)
            await Loc.shared.maybeAsk()
            // content kept while the member was signing in / waiting for approval
            if bus.request == nil {
                let postId = Graph.local.pendingPostId
                if !postId.isBlank { Graph.local.pendingPostId = ""; nav.go(.post(postId)) }
            }
        }
        .onChange(of: phase) { p in
            if p == .active { V280Flyers.purgeExpired(); launch { await DykAlarm.sync() }; launch { await Visits.shared.record(); await Graph.community.ping(); await Steps.shared.refresh(); V205State.shared.start() } }
        }
        .onReceive(bus.$request) { r in
            guard let r = r else { return }
            bus.request = nil
            if r.hasPrefix("post/") { Graph.local.pendingPostId = "" }
            nav.go(r)
        }
    }
}

struct BottomBar: View {
    let current: Route
    let onTab: (Route) -> Void
    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home") { Image(systemName: "house.fill").font(.system(size: 20)) }
            item(.prayer, "Prayer") { Text("🕌").font(.system(size: 20)) }
            item(.emergency, "Emergency") { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 20)) }
            item(.more, "More") { Image(systemName: "line.3.horizontal").font(.system(size: 20)) }
        }
        .padding(.top, 10).padding(.bottom, 6)
        .background(Color.white.ignoresSafeArea(edges: .bottom))
    }

    @ViewBuilder
    private func item<I: View>(_ r: Route, _ label: String, @ViewBuilder icon: () -> I) -> some View {
        let on = current == r
        Button { if !on { onTab(r) } } label: {
            VStack(spacing: 4) {
                icon().foregroundColor(on ? .indigo : .muted)
                    .frame(width: 64, height: 32)
                    .background(Capsule().fill(on ? Color.lavenderChip : Color.clear))
                Text(label).font(.system(size: 12, weight: on ? .semibold : .regular)).foregroundColor(on ? .indigo : .muted)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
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
            .background(Color.lavender.ignoresSafeArea())
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home: HomeScreen()
        case .prayer: PrayerScreen()
        case .emergency: EmergencyScreen()
        case .more: MoreScreen()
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
        case .support: SupportScreen()
        case .invite: InviteScreen()
        case .feedback: FeedbackScreen()
        case .askai: AskAiScreen()
        case .history: HistoryScreen()
        case .relatives: MyRelativesScreen()   // 2.9.5
        case .zakat: ZakatScreen295()   // 2.9.5
        case .diaries: DiariesScreen()
        case .dua: DuaScreen()   // 2.5.0 #92
        case .podcast: PodcastScreen()   // 2.5.0 #93
        case .podcastEp(let id): PodcastPlayerScreen(id: id)
        case .podcastUpload: PodcastUploadScreen()
        case .ramadan: RamadanScreen()   // 2.5.0 #96
        case .supermarket: SupermarketScreen()   // 2.7.0 #109
        case .group(let k): GroupScreen(key: k)   // 2.8.0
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
        case .payments: MyPaymentsScreen()
        case .receipt(let id): ReceiptScreen(id: id)
        case .adminPayments: AdminPaymentsScreen()
        case .adminRecordPayment: RecordPaymentScreen()
        case .eventCollect(let id): EventCashCollectionScreen296(postId: id)   // 2.9.6
        case .eventRecord(let id): RecordPaymentScreen(eventId: id)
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
        case .funWq(let t): WeeklyQuizScreen(topic: t)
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
