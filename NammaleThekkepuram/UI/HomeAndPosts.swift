import SwiftUI
import Combine

// Port of ui/HomeAndPosts.kt: Home, rates strip, category lists, post detail, my posts.

/// A live list of approved posts. nil = still loading.
@MainActor
final class FeedModel: ObservableObject {
    @Published var posts: [Post]? = nil
    @Published var rates: [String: Rate] = [:]
    private var feed: LiveList<Post>?
    private var rateList: LiveList<Rate>?
    private var bag: [AnyCancellable] = []

    // 2.9.3: general (non-ladies) feeds read the shared copy first; the Firestore listener only as fallback or right after this phone changes a post
    private var cacheTask: Task<Void, Never>? = nil
    private var liveTask: Task<Void, Never>? = nil
    private var writeObs: NSObjectProtocol? = nil
    private var blockedObs: NSObjectProtocol? = nil
    private var cachedAll: [Post]? = nil
    private let cats: [String]
    private let limit: Int

    init(cats: [String], ladies: Bool = false, limit: Int = 200, withRates: Bool = false) {
        self.cats = cats
        self.limit = limit
        if ladies {
            attachLive(cats: cats, ladies: ladies, limit: limit)
        } else {
            cacheTask = Task { [weak self] in await self?.runCache(cats: cats, limit: limit) }
            writeObs = NotificationCenter.default.addObserver(forName: ReadCache.localPostWrite, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.switchToLive(cats: cats, ladies: ladies, limit: limit) }
            }
            blockedObs = NotificationCenter.default.addObserver(forName: .ntBlockedChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self, let all = self.cachedAll, self.feed == nil else { return }
                    self.posts = readCachePickPosts(all, cats: cats, ladies: false, limit: limit)
                }
            }
        }
        if withRates {
            let r = LiveList<Rate>(Graph.rates.query, map: RatesRepo.mapRates)
            rateList = r
            bag.append(r.$items.sink { [weak self] list in
                var m: [String: Rate] = [:]; for x in list { m[x.type] = x }; self?.rates = m
            })
        }
    }

    private func attachLive(cats: [String], ladies: Bool, limit: Int) {
        let f = LiveList<Post>(Graph.posts.feedQuery(cats, ladies: ladies, limit: limit), map: PostRepo.mapFeed)
        feed = f
        bag.append(f.$items.combineLatest(f.$loaded).sink { [weak self] items, loaded in self?.posts = loaded ? items : nil })
    }

    private func switchToLive(cats: [String], ladies: Bool, limit: Int) {
        guard feed == nil else { return }
        cacheTask?.cancel(); cacheTask = nil
        cachedAll = nil
        attachLive(cats: cats, ladies: ladies, limit: limit)
    }

    private func runCache(cats: [String], limit: Int) async {
        guard let first = await ReadCache.posts() else {
            if !Task.isCancelled && feed == nil { attachLive(cats: cats, ladies: false, limit: limit) }
            return
        }
        if Task.isCancelled || feed != nil { return }
        cachedAll = first
        posts = readCachePickPosts(first, cats: cats, ladies: false, limit: limit)
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: ReadCache.postsRefreshNs)
            if Task.isCancelled || feed != nil { return }
            if let next = await ReadCache.posts() {
                cachedAll = next
                posts = readCachePickPosts(next, cats: cats, ladies: false, limit: limit)
            }
        }
    }

    deinit {
        cacheTask?.cancel()
        if let o = writeObs { NotificationCenter.default.removeObserver(o) }
        if let o = blockedObs { NotificationCenter.default.removeObserver(o) }
    }
}

struct Tile: Identifiable {
    let label: String, emoji: String, tint: Tint, route: String
    var locked = false
    var id: String { label }
}

/// Home grid, 4 per row, in the exact Android 2.0.4 order. Ladies Only is open to women members and admins.
/// 2.3.0 #59: Home grid order follows use and posts: score = taps on this phone x 3 + live posts; ties keep the default order.
private enum TileUse {
    static func tap(_ route: String) { let k = "v230_tile_" + route; UserDefaults.standard.set(UserDefaults.standard.integer(forKey: k) + 1, forKey: k) }
    /// ISO week key, e.g. 2026-W50: the order is worked out once a week and stays steady all week (Mohamed, 13 Dec 2026)
    static func weekKey() -> String {
        let c = Calendar(identifier: .iso8601).dateComponents([.yearForWeekOfYear, .weekOfYear], from: Date())
        return String(c.yearForWeekOfYear ?? 0) + "-W" + String(format: "%02d", c.weekOfYear ?? 0)
    }
    static func arrange(_ tiles: [Tile], posts: [Post]) -> [Tile] {
        let key = "v230_tile_order_" + weekKey()
        if let saved = UserDefaults.standard.string(forKey: key) {
            var idx: [String: Int] = [:]
            for (i, r) in saved.components(separatedBy: "|").enumerated() { idx[r] = i }
            let ranked: [(Tile, Int)] = tiles.enumerated().map { (i, t) in (t, idx[t.route] ?? (1000 + i)) }
            return ranked.sorted { $0.1 < $1.1 }.map { $0.0 }
        }
        var active: [String: Int] = [:]
        for p in posts { active["cat/" + p.category, default: 0] += 1 }
        let scored = tiles.enumerated().map { (i, t) in (t, UserDefaults.standard.integer(forKey: "v230_tile_" + t.route) * 3 + (active[t.route] ?? 0), i) }
        let out: [Tile] = scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }.map { $0.0 }
        if !posts.isEmpty { UserDefaults.standard.set(out.map { $0.route }.joined(separator: "|"), forKey: key) }
        return out
    }
}

/// 2.8.0: 16 grouped tiles in a fixed order (usage-based reordering is off). Moved items live in group pages (UI/V280.swift).
private func homeTiles(canSeeLadies: Bool) -> [Tile] {
    func c(_ cat: Cat) -> Tile { Tile(label: cat.label, emoji: cat.emoji, tint: cat.tint, route: "cat/\(cat.rawValue)") }
    return [
        c(.news), c(.jobs), Tile(label: "Fun & Fitness", emoji: "🚶", tint: .yellow, route: "group/funfit"), c(.events),
        Tile(label: "Ladies Only", emoji: Cat.ladies.emoji, tint: .pink, route: "ladies", locked: !canSeeLadies),
        Tile(label: "UAE Govt Announcements", emoji: "🏛️", tint: .pink, route: "govt"), c(.innovation),
        Tile(label: "School", emoji: "🎒", tint: .sky, route: "school"),
        Tile(label: "Flights", emoji: "✈️", tint: .pink, route: "flights"),
        Tile(label: "Our Thekkepuram", emoji: "📜", tint: .sky, route: "group/ourthekkepuram"), c(.demise), c(.classifieds),
        Tile(label: "Market", emoji: "🛍️", tint: .yellow, route: "group/market"),
        Tile(label: "Help & Volunteer", emoji: Cat.help.emoji, tint: Cat.help.tint, route: "group/helpvol"),
        Tile(label: "Rooms & Rides", emoji: Cat.rooms.emoji, tint: Cat.rooms.tint, route: "group/roomsrides"),
        Tile(label: "Our Businesses", emoji: Cat.ourBusinesses.emoji, tint: .sky, route: "biz"),
    ]
}

// =====================================================================================
// Home: header, greeting, live rates strip, Ask AI, tiles, latest posts. No banner slot on Home.
// =====================================================================================
struct HomeScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm = FeedModel(cats: [], limit: 200, withRates: true)   // sorted by newest on the device
    @ObservedObject private var loc = Loc.shared
    @State private var choosePlace = false
    @State private var showPlane = false
    @State private var showDinner = false
    @State private var whisper: String? = nil
    @State private var homeRoutes296: [String] = HomeTilesPrefs296.load() ?? HomeTilesLogic296.defaultHomeRoutes
    @State private var showMoreTiles296 = false
    @ObservedObject private var announcements = AnnouncementFeed.shared   // 2.8.2
    @ObservedObject private var polls = PollFeed.shared   // 2.8.3 admin polls
    @StateObject private var snaps = SnapTracker()   // 2.8.5: iPhone port of the Android vanish animation for expired posts
    // 2.0.5 unread counts: new approved posts since each tab was last opened
    @StateObject private var needs = LiveList<VolunteerNeed>(Graph.volunteer.needsQuery, map: VolunteerRepo.map)
    @StateObject private var gov = GovCacheList()
    @State private var opened = 0
    @State private var welcome: String? = nil   // 2.6.0 #101 welcome-back line (nil = normal header text)
    @StateObject private var funInbox = FunInbox()   // 2.0.7: Funtime challenges / Tic-Tac-Toe turns waiting
    @StateObject private var extraFeed = HomeFeedSources()   // 2.8.1 "All post must come in home"

    private var unread: [String: Int] {
        _ = opened
        let l5 = Graph.local205
        var m: [String: Int] = [:]
        for p in vm.posts ?? [] {
            let t = Tabs.forCat(p.cat)
            let isAutomated = p.isAuto || (p.x["adminAdded"] as? Bool) == true || (p.x["source"] as? String) == "job_portal" || (p.x["jobPortal"] as? Bool) == true || (p.x["externalJob"] as? Bool) == true || (p.x["localNews"] as? Bool) == true
            if (p.approvedAt > 0 ? p.approvedAt : p.createdAt) > l5.lastOpened(t.key) && !l5.viewed(p.id) && (isAutomated || p.posterUid != Graph.uid) { m[t.key, default: 0] += 1 }
        }
        m["volunteer"] = needs.items.filter { $0.createdAt > l5.lastOpened("volunteer") }.count
        m["govt"] = gov.items.filter { $0.publishedAt > l5.lastOpened("govt") }.count
        return m
    }

    var body: some View {
        let me = session.state.user
        ScrollView {
            LazyVStack(spacing: 8) {
                LogoHeader(onBell: { nav.go(.notifications) }, showMembers: true,
                           profilePercent: me?.profilePercent ?? 0, onRing: { nav.go(.profile) },
                           easterEgg: true, eventDay: UpcomingEventsLogic296.isEventDayToday(posts: vm.posts))
                    .background(HomePopupsHost())   // 2.2.1 occasion wishes (no birthdays) + fuel popup
                GradientCard {
                    HStack(alignment: .center) {
                        Text("Assalamu Alaikum").font(.system(size: 24, weight: .bold)).foregroundColor(.white)
                        Spacer()
                        // 2.0.4: current location (auto) with a manual override on tap
                        Button { choosePlace = true } label: {
                            HStack(spacing: 2) {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: 11)).foregroundColor(.white)
                                Text(" " + loc.place.name.ifBlank(emirateName(me?.emirate).ifBlank("UAE"))).font(.system(size: 12)).foregroundColor(.white)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Color.white.opacity(0.18)))
                        }.buttonStyle(.plain)
                    }
                    // 2.6.0 #101: after 3+ days away, one warm Gemini line replaces this text (same style); else unchanged
                    Text(welcome ?? (((me?.fullName).map { $0.isBlank ? "" : "\($0), here are " } ?? "") +
                         "Thekkepuram community updates, support, and local connections across the Emirates."))
                        .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                }.padding(.horizontal, 16)
                if let w = whisper {
                        Text(w).font(.system(size: 12, weight: .semibold)).foregroundColor(.indigo)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(Color.lavenderChip))
                            .padding(.horizontal, 16)
                    }
                    RatesStrip(rates: vm.rates, onOpen: { nav.go(.rate($0)) }, onInrLongPress: { showPlane = true })
                    if showPlane { DxbToCcjPlaneBanner { showPlane = false } }
                HStack {
                    Button { nav.go(.askai) } label: {
                        HStack(spacing: 0) {
                            Text("✦").font(.system(size: 12)).foregroundColor(.white).frame(width: 22, height: 22).background(Circle().fill(Color.indigo))
                            Text(" Ask AI").font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8).background(Capsule().fill(Color.white))
                    }.buttonStyle(.plain)
                    // 2.0.8: small weather pill to the right of Ask AI (same pill style); tap opens the 7-day forecast
                    Spacer(minLength: 4)
                    HomeWeatherPill { nav.go(.weather) }.layoutPriority(1)   // 2.2.2: "14°C · Dubai" never truncates
                    Spacer(minLength: 4)
                    HomeBadgesPill(uid: me?.uid ?? "")
                }.padding(.horizontal, 12)
                RamadanHomeCard { nav.go(.ramadan) }   // 2.5.0 #96 shown only during Ramadan
                tiles(canSeeLadies: Access.canSeeLadies())
                UpcomingEventsStrip296(posts: vm.posts, onOpen: { ev in nav.go(.post(ev.id)) }, onSeeAll: { nav.go(.cat("events")) })
                TopMemberCard()   // 2.4.2 #90 weekly top member (hidden when there is none)
                // 2.8.2: newest active admin announcement, pinned at the top of Latest posts
                // 2.8.3: open admin polls, pinned at the very top of Latest posts until they end
                ForEach(polls.pinned) { pl in PollCard(p: pl, now: polls.now, pinned: true).padding(.horizontal, 16) }
                if let a = announcements.pinned { AnnouncementCard(a: a).padding(.horizontal, 16) }
                HStack {
                    Text("Latest posts").font(.system(size: 18, weight: .bold)).foregroundColor(.ink)
                    Spacer()
                    Button("View all") { nav.go(.cat("all")) }.font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).padding(6)
                }.padding(.horizontal, 16)
                // 2.8.3: ended polls are unpinned and show final results for 3 days
                ForEach(polls.ended) { pl in PollCard(p: pl, now: polls.now, pinned: false).padding(.horizontal, 16) }
                // 2.0.8: News posts (auto and member-written) are shown only inside the News section, never in the Home feed
                // 2.8.1: every kind of post (posts + podcasts + diaries + history + sports + walking groups + volunteer + member govt + member supermarket prices), newest first
                if let list = vm.posts?.filter({ !Moderation.hidden($0) && HomeAllowlist290.allowedOnHome($0) }) {   // 2.9.0 strict 10-category Home allowlist
                    let feed = HomeFeedLogic.merge([list.map { HomeFeedLogic.post($0) }, HomeFeedLogic.podcasts(extraFeed.pods),
                                                    HomeFeedLogic.volunteer(needs.items)])
                    // 2.8.5: posts that expired since this member last saw them vanish once (same compact Home card)
                    ForEach(homeSnaps) { p in
                        SnapItem(p: p, compact: true) { snaps.remove(p.id) }.padding(.horizontal, 16)
                    }
                    if feed.isEmpty && homeSnaps.isEmpty {
                        Empty("No posts yet. Tap + Post to share something with the community.").padding(.horizontal, 16)
                    } else {
                        ForEach(feed) { r in
                            // 2.4.0 (5) #86: compact summary card on Home; tap opens the item in its own page (posts: full post in its category page)
                            HomeFeedCard(r: r, onOpen: { nav.go(r.route) })
                                .padding(.horizontal, 16)
                        }
                    }
                } else {
                    ProgressView().tint(.violet).padding(24)
                }
            }.padding(.bottom, session.state.isAdmin ? 140 : 96)   // 2.8.2: admins also have the Announce button above Post
        }
        .clipped()
        .fab(Route.create(cat: nil, share: false, edit: nil))
        .placeChooser(isPresented: $choosePlace)
        .onAppear { opened += 1; let f = Prayer.times(Date(), lat: loc.place.lat, lng: loc.place.lng).fajr; whisper = SurprisesLogic290.pullWhisper(nowMs: PostLimit290.nowMs(), fajrHour: f) }
        .onDeviceShake { showDinner = true }
        .sheet(isPresented: $showDinner) { MalabarDinnerSheet { showDinner = false } }
        .sheet(isPresented: $showMoreTiles296) {
            let all16 = homeTiles(canSeeLadies: Access.canSeeLadies())
            let resolved = HomeTilesLogic296.resolveRoutes(allRoutes: all16.map { $0.route }, saved: homeRoutes296)
            let byRoute = Dictionary(uniqueKeysWithValues: all16.map { ($0.route, $0) })
            let home7 = resolved.compactMap { byRoute[$0] }
            let set = Set(resolved)
            let more9 = all16.filter { !set.contains($0.route) }
            let counts = unread
            MoreCategoriesSheet296(
                homeTilesList: home7,
                moreTilesList: more9,
                tileCount: { t in badgeCountForTile(t, counts: counts) },
                isCustomized: HomeTilesPrefs296.isCustomized(resolved),
                onOpenTile: { t in
                    showMoreTiles296 = false
                    openHomeTile(t)
                },
                onSwap: { incoming, slot in
                    let updated = HomeTilesLogic296.swapRoute(currentHome: resolved, incomingRoute: incoming, replaceSlot: slot)
                    homeRoutes296 = updated
                    HomeTilesPrefs296.save(updated)
                },
                onResetDefault: {
                    HomeTilesPrefs296.reset()
                    homeRoutes296 = HomeTilesLogic296.defaultHomeRoutes
                }
            )
        }
        .onAppear { extraFeed.startPodcasts() }
        .onAppear { announcements.start(); polls.start() }   // 2.8.2 announcements, 2.8.3 polls
        .onDisappear { extraFeed.stopPodcasts() }
        .task { await extraFeed.refresh(); Task { await OffHomeNudge294.maybeNotify() } }
        .task(id: vm.posts != nil) { if let ps = vm.posts, welcome == nil { welcome = await WelcomeBack.line(posts: ps) } }
        .onReceive(vm.$posts) { snaps.update($0, cats: nil) }
    }

    /// 2.8.5: expired posts to snap on Home, filtered like the Home feed (no News, hidden or automatic posts)
    private var homeSnaps: [Post] {
        snaps.snaps.filter { HomeAllowlist290.allowedOnHome($0) }
    }

    private func badgeCountForTile(_ t: Tile, counts: [String: Int]) -> Int {
        let tab = Tabs.all.first { $0.route == t.route && $0 != Tabs.members && $0 != Tabs.yourPosts }
        return tab == nil && !t.route.hasPrefix("group/") && t.route != "funtime" ? 0 : v280TileCount(t, counts: counts, fun: funInbox.count)
    }

    private func openHomeTile(_ t: Tile) {
        switch t.route {
        case "carpool": Graph.local205.markOpened("carpool")
        case "school": Graph.local205.markOpened("school")
        case "ladies": Graph.local205.markOpened("ladies")
        case "biz": Graph.local205.markOpened("businesses")
        default: break
        }
        opened += 1
        TileUse.tap(t.route)
        nav.go(t.route)
    }

    private func tiles(canSeeLadies: Bool) -> some View {
        let all16 = homeTiles(canSeeLadies: canSeeLadies)
        let resolved = HomeTilesLogic296.resolveRoutes(allRoutes: all16.map { $0.route }, saved: homeRoutes296)
        let byRoute = Dictionary(uniqueKeysWithValues: all16.map { ($0.route, $0) })
        let home7 = resolved.compactMap { byRoute[$0] }
        let set = Set(resolved)
        let more9 = all16.filter { !set.contains($0.route) }
        let counts = unread
        let moreBadge = more9.reduce(0) { $0 + badgeCountForTile($1, counts: counts) }
        let display8 = home7 + [moreTile296()]
        let rows = stride(from: 0, to: display8.count, by: 4).map { Array(display8[$0..<min($0 + 4, display8.count)]) }
        return VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(rows[i]) { t in
                        let isMore = t.route == HomeTilesLogic296.moreRoute
                        TileView(t: t, count: isMore ? moreBadge : badgeCountForTile(t, counts: counts)) {
                            if isMore { showMoreTiles296 = true } else { openHomeTile(t) }
                        }.frame(maxWidth: .infinity)
                    }
                    ForEach(0..<(4 - rows[i].count), id: \.self) { _ in Spacer().frame(maxWidth: .infinity) }
                }
            }
        }.padding(.horizontal, 12)
    }
}

struct TileView: View {
    let t: Tile
    var count: Int = 0
    let onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    // 2.2.1: Indigo vector icon in the same pastel circle
                    Image(systemName: tileSymbol(t.route)).font(.system(size: 22, weight: .semibold)).foregroundColor(.indigo)
                        .frame(width: 54, height: 54).background(Circle().fill(t.tint.color))
                    if t.locked {
                        Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.white)
                            .frame(width: 20, height: 20).background(Circle().fill(Color.indigo))
                            .accessibilityLabel("Women members only")
                    } else if count > 0 {
                        UnreadBadge(n: count).offset(x: 4, y: -2)
                    }
                }
                Text(t.label).font(.system(size: 12)).foregroundColor(.ink).multilineTextAlignment(.center).lineLimit(2)
                    .padding(.top, 4).padding(.horizontal, 2)
            }
            .padding(.vertical, 6).frame(maxWidth: .infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Live rates strip: gold, petrol, INR. All three cards fit the screen width (no sideways scroll).
struct RatesStrip: View {
    let rates: [String: Rate]
    let onOpen: (String) -> Void
    var onInrLongPress: (() -> Void)? = nil
    var body: some View {
        let gold = rates["gold"], petrol = rates["petrol"], inr = rates["inr"]
        let k22 = gold?.values["k22"] ?? gold.flatMap { $0.value > 0 ? $0.value : nil }
        let s95 = petrol?.values["special95"] ?? petrol.flatMap { $0.value > 0 ? $0.value : nil }
        HStack(spacing: 8) {
            RateChip(title: "Gold · AED/g", r: gold, value: k22.map { "22K \(fmt2($0))" } ?? "") { onOpen("gold") }
            RateChip(title: "Petrol · AED/L", r: petrol, value: s95.map { "Sp95 \(fmt2($0))" } ?? "") { onOpen("petrol") }
            RateChip(title: "1 AED in INR", r: inr, value: (inr?.value ?? 0) > 0 ? "₹\(fmt2(inr!.value))" : "") { onOpen("inr") }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onInrLongPress?() })
        }.padding(.horizontal, 12)
    }
}

private struct RateChip: View {
    let title: String
    let r: Rate?
    let value: String
    let onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 11)).foregroundColor(.muted).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 0) {
                    Text(value.ifBlank("Not set yet")).font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
                        .lineLimit(1).minimumScaleFactor(0.65)
                    let ch = r?.change ?? 0
                    if ch != 0 {
                        Text(ch > 0 ? " ▲" : " ▼").font(.system(size: 11)).foregroundColor(ch > 0 ? Color(argb: 0xFF2E7D32) : .urgentRed)
                    }
                }
                Text(r != nil && r!.updatedAt > 0 ? "Updated \(timeAgo(r!.updatedAt))" : "Tap for details")
                    .font(.system(size: 10)).foregroundColor(.muted).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
        }.buttonStyle(.plain)
    }
}

// =====================================================================================
// Category list (Help, Blood, Rooms, Jobs, Businesses, Events, Demise, Classifieds, News, Innovation, Committee, all)
// =====================================================================================
struct CategoryScreen: View {
    let id: String
    var focus: String? = nil
    var query: String = ""   // 2.6.0: opened from a job skill chip
    var body: some View {
        let cat: Cat? = id == "all" ? nil : Cat.of(id)
        if let c = cat, c.ladiesOnly { LadiesScreen() } else { CategoryList(id: id, cat: cat, focus: focus, initialQuery: query) }
    }
}

private struct CategoryList: View {
    let id: String
    let cat: Cat?
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm: FeedModel
    @State private var emirate = "All"
    @State private var group = "Any"
    @State private var pickTag = "All"   // 2.9.4 Member Picks tag filter
    @State private var travelDir = "All"   // 2.9.4 Senior Travel route filter
    @State private var jobTab = 0   // 2.8.4 Jobs page: 0 Jobs, 1 Job Seekers
    // 2.8.5 Knowledge (was Innovation): 0 Quran, 1 Hadith, 2 Tips (member posts), 3 Did you know
    @State private var knowTab = -1   // 2.8.7: -1 = Knowledge tiles
    private var knowledge: Bool { cat == .innovation }
    // 2.8.7 Hidden Gems: 0 Weekly Gems (config/hiddenGems), 1 Member Places (posts)
    @State private var gemsTab = 0
    private var gems: Bool { cat == .gems }
    private func setQuiet() { V270AdState.shared.quiet = knowledge && (0...1).contains(knowTab) }   // 2.8.7: the tile hub keeps the banner;   // no banner on Quran / Hadith
    @State private var query = ""
    /// 2.0.5: "New since your last visit" (read before this visit is recorded)
    @State private var since: Int64 = 0
    @StateObject private var snaps = SnapTracker()   // 2.8.5: iPhone port of the Android vanish animation for expired posts

    let focus: String?
    @State private var focusDone = false

    // 2.6.0 #101 smart search: a natural phrase with no direct hits is mapped (Gemini, cached) to category, emirate and keywords
    @State private var smart: AI.SmartQuery? = nil

    init(id: String, cat: Cat?, focus: String? = nil, initialQuery: String = "") {
        self.id = id; self.cat = cat; self.focus = focus
        _query = State(initialValue: initialQuery)
        if cat == .innovation && focus == "dyk" { _knowTab = State(initialValue: 3) }   // 2.8.5 daily-fact notification
        else if cat == .innovation, let f = focus, !f.isEmpty { _knowTab = State(initialValue: 2) }   // 2.8.7: a Home tip opens Tips
        _vm = StateObject(wrappedValue: FeedModel(cats: cat == nil ? [] : [cat!.rawValue]))
        if let c = cat { _since = State(initialValue: Graph.local205.lastOpened(Tabs.forCat(c).key)) }
    }

    private func hay(_ p: Post) -> [String] {
        [p.title, p.description, p.cleanedText, p.area, postFacts(p), p.extractedSkills.joined(separator: " ")]
    }
    private func base(_ p: Post) -> Bool {
        (cat != nil || HomeAllowlist290.allowedOnViewAll(p)) &&   // 2.9.0: "View all" uses exact 10-category allowlist & respects hideFromHome
        (emirate == "All" || emirateName(p.emirate) == emirate) &&
        (cat != .blood || group == "Any" || p.xs("bloodGroup") == group)
    }
    private func literal(_ p: Post) -> Bool {
        query.isBlank || hay(p).contains { $0.localizedCaseInsensitiveContains(query.trimmed) }
    }
    private func smartHit(_ p: Post) -> Bool {
        guard let s = smart else { return false }
        return (cat != nil || s.category.isEmpty || p.category == s.category) &&
            (s.emirate.isEmpty || p.emirate == s.emirate) &&
            (s.keywords.isEmpty || s.keywords.contains { k in hay(p).contains { $0.localizedCaseInsensitiveContains(k) } })
    }
    private func runSmartSearch() async {
        smart = nil
        let q = query.trimmed
        guard let posts = vm.posts, q.split(whereSeparator: { $0.isWhitespace }).count >= 3 else { return }
        try? await Task.sleep(nanoseconds: 900_000_000)   // typing pause
        if Task.isCancelled || posts.contains(where: { base($0) && literal($0) }) { return }
        smart = await AI.smartSearch(q)
    }

    private var shown: [Post]? {
        return vm.posts?.filter { p in base(p) && (literal(p) || smartHit(p))
            && (cat != .jobs || JobsLogic.inTab(category: p.category, jobType: p.jobType, tab: jobTab))   // 2.8.4 Jobs | Job Seekers
            && (cat != .memberPicks || pickTag == "All" || p.xs("pickCategory").caseInsensitiveCompare(pickTag) == .orderedSame)
            && (cat != .seniorTravel || travelDir == "All" || p.xs("direction").ifBlank(p.xs("travelRoute")) == travelDir)
        }.sorted { a, b in
            // 19 Dec 2026 (Mohamed): every new post comes to the top in every category and "View all":
            // strictly newest first; pinned / important / same-emirate never lift an older post above a newer one.
            a.createdAt > b.createdAt
        }
    }

    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard let f = focus, !focusDone, let list = shown, list.contains(where: { $0.id == f }) else { return }
        focusDone = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(f, anchor: .top) }
    }

    var body: some View {
        Screen(knowledge && knowTab >= 0 ? KnowledgeHub.labels[knowTab] : (cat?.label ?? "All posts"),
               onBack: { if knowledge && knowTab >= 0 { knowTab = -1 } else { nav.back() } }, scroll: false,
               subtitle: (knowledge && knowTab >= 0) ? nil : (cat?.subtitle ?? sectionSubtitle("all"))) {   // 2.8.7, 2.9.4
            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        if knowledge && knowTab < 0 { KnowledgeHub { knowTab = $0 } }   // 2.8.7 round-icon tiles (was the 2.8.5 pills)
                        if gems { PillTabs(labels: ["Weekly Gems", "Member Places"], index: gemsTab) { gemsTab = $0 } }   // 2.8.7 existing pill tabs
                        if (!knowledge || knowTab == 2) && !(gems && gemsTab == 0) { Field("Search", $query) }
                        if SurprisesLogic290.matchesHeritageQuery(query) { HeritageMemoryCard(query: query) }
                        if let tip = (id == "all" ? nil : SmartEngine290.categoryTip(id)), query.isBlank { AdaptiveTipCard(tip: tip) }
                        if (!knowledge || knowTab == 2) && !(gems && gemsTab == 0) { ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(["All"] + EMIRATES.map { $0.name }, id: \.self) { e in
                                    ChoiceChip(text: e, on: e == emirate) { emirate = e }
                                }
                            }
                        } }
                        if cat == .blood { ChipRow(options: ["Any"] + BLOOD_GROUPS, selected: group) { group = $0 } }
                        if cat == .memberPicks {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(["All"] + MEMBER_PICK_TAGS, id: \.self) { tag in
                                        ChoiceChip(text: tag, on: tag == pickTag) { pickTag = tag }
                                    }
                                }
                            }
                        }
                        if cat == .seniorTravel {
                            ChipRow(options: ["All", "UAE → Kerala", "Kerala → UAE"], selected: travelDir) { travelDir = $0 }
                        }
                        if cat == .jobs { PillTabs(labels: ["Jobs", "Job Seekers"], index: jobTab) { jobTab = $0 } }   // 2.8.4 existing pill tabs
                        if cat == .jobs { Pill(text: "📄 Make my CV with AI", filled: false, expand: true) { nav.go(.cvMaker) } }   // 2.8.5
                        if cat == .demise {
                            Text("إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ").font(.system(size: 18)).foregroundColor(.indigo)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    if gems && gemsTab == 0 {
                        WeeklyGemsBody()   // 2.8.7
                    } else if knowledge && knowTab < 0 {
                        EmptyView()   // 2.8.7 the tiles above are the whole hub
                    } else if knowledge && knowTab != 2 {
                        KnowledgeBody(tab: knowTab).id("knowledge_\(knowTab)")   // 2.8.5
                    } else if let list = shown {
                        if list.isEmpty && catSnaps.isEmpty {
                            // 2.6.0 #101: one warm line in the member's language (only when the section itself is empty, not a search)
                            if query.isBlank && emirate == "All" { SmartEmpty(section: cat?.label ?? "All posts", fallback: "Nothing here right now.") }
                            else { Empty("Nothing here right now.") }
                        }
                        // 2.0.5: posts that expired since this member last saw them dissolve once
                        ForEach(catSnaps) { p in SnapItem(p: p) { snaps.remove(p.id) } }
                        let jobTerms = cat == .jobs ? JobMatch.terms(Graph.me) : []   // 2.6.0 #100
                        let divider = cat == nil ? -1 : dividerIndex(list, since: since)
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                            if i == divider { NewSinceDivider() }
                            let jm = p.isSeeker ? [] : JobMatch.matches(p, jobTerms)   // 2.8.4: no match line on Job Seeker posts
                            JobMatchLine(skills: jm)   // 2.6.0 #100: shown only on matching jobs
                            SuggestLine(p: p, shownMatch: !jm.isEmpty)   // 2.7.0 #105
                            PostCard(p: p, onOpen: { nav.go(.post(p.id)) },
                                     onCall: { Outbound.call(Outbound.contactFor(p)) },
                                     onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) })
                                .id(p.id)
                        }
                    } else {
                        ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
                    }
                }.padding(.bottom, 96)
            }
            // 2.4.0 (5) #86: coming from a compact Home card, scroll once to that post so the full card is in view
            .onChange(of: shown?.count ?? 0) { _ in scrollToFocus(proxy) }
            .onAppear { scrollToFocus(proxy) }
            }
        }
        .onAppear { if let c = cat { Graph.local205.markOpened(Tabs.forCat(c).key) }; if id != "all" { SmartEngine290.recordVisit(id) } }
        .task(id: "\(query)|\(vm.posts != nil)") { await runSmartSearch() }
        .task { await Suggest.shared.refresh() }   // 2.7.0 #105 server suggestions
        .onAppear { setQuiet() }
        .onChange(of: knowTab) { _ in setQuiet() }
        .onDisappear { V270AdState.shared.quiet = false }
        .fab(cat == nil ? Route.create(cat: nil, share: false, edit: nil)
             : (knowledge && knowTab != 2) ? nil   // 2.8.5: + Post only on Tips
             : (cat!.adminPostOnly && !session.state.isAdmin) ? nil
             : cat == .jobs ? Route.create(cat: cat!.rawValue, share: false, edit: nil, jobType: jobTab == 1 ? JobsLogic.seeker : nil)   // 2.8.4
             : Route.create(cat: cat!.rawValue, share: false, edit: nil))
        .seekerCheck(cat == .jobs ? vm.posts : nil)   // 2.8.4 30-day check for the member's own seeker post
        .onReceive(vm.$posts) { snaps.update($0, cats: cat.map { [$0.rawValue] }) }
    }

    private var catSnaps: [Post] {
        snaps.snaps.filter { cat != nil || $0.category != Cat.news.rawValue }
    }
}

// =====================================================================================
// Post detail: exactly two actions, Call and WhatsApp. The WhatsApp text always carries the app link.
// =====================================================================================
struct PostDetailScreen: View {
    let id: String
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var live: LiveDoc<Post>
    @State private var confirmSpec: ConfirmSpec? = nil
    @State private var reporting = false
    @ObservedObject private var v205 = V205State.shared

    init(id: String) {
        self.id = id
        _live = StateObject(wrappedValue: LiveDoc(Graph.posts.doc(id)) { Post.from(id: $0.documentID, data: $0.data()) })
    }

    var body: some View {
        Screen("Back to posts", onBack: { nav.back() }) {
            if !live.loaded {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            } else if let p = live.value {
                detail(p)
            } else {
                Empty("This post is not available. It may have been removed, or it is waiting for approval.")
                    // Next build: a tapped notification whose post is gone opens the post's category page instead
                    .onAppear {
                        if let fb = NotifRoute.fallbackRoute, NotifRoute.fallbackPostId == id {
                            NotifRoute.fallbackRoute = nil
                            nav.back()
                            nav.go(fb)
                        }
                    }
            }
        }
        .confirm($confirmSpec)
        // 2.0.5: reason chips; one report per member; 3 reports hide the post until an admin reviews it
        .sheet(isPresented: $reporting) { if let p = live.value { ReportSheet(p: p) } }
        // 2.5.1 #97: opening a post marks it read on this iPhone (its cards then show dimmed)
        .onAppear { ReadPosts.shared.mark(id) }
        .seekerCheck(live.value.map { [$0] })   // 2.8.4: the reminder push opens this post (own posts only)
    }

    @ViewBuilder
    private func detail(_ p: Post) -> some View {
        let mine = p.posterUid == Graph.uid
        NtCard {
            HStack(spacing: 6) {
                TagChip(p.jobsLabel, bg: p.cat.tint.color.opacity(0.45))
                if p.isSeeker { TagChip("Looking for work") }   // 2.8.4
                if p.isUrgent { UrgentBadge(p: p) }
                Spacer()
                Text("Posted \(timeAgo(p.createdAt))" + (p.editedAt > 0 ? " · Edited" : "")).font(.system(size: 12)).foregroundColor(.muted)
            }
            if let s = statusLabel(p), mine || session.state.isAdmin { TagChip(s, bg: Color(argb: 0xFFFDD95E).opacity(0.5)) }
            if p.pinned || p.resolved { HStack(spacing: 6) { PostTopChips(p: p) } }
            if p.cat == .demise { Text("إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ").font(.system(size: 17)).foregroundColor(.indigo).modifier(NoAdsWhileShown()) }   // 2.7.0 #111
            Text(p.title).font(.system(size: 21, weight: .bold)).foregroundColor(.ink)
            PostPhoto(p: p)
            SuggestedCategoryLabel(p: p)   // 2.6.0 #102 (nothing when missing or the same)
            PostBody260(p: p)   // 2.3.1 #66 links; 2.6.0 cleaned_text + "Original", translate link
            SkillChips(p: p) { s in nav.go(.catSearch("jobs", s)) }   // 2.6.0 #102 extracted_skills
            PostAiLines(p: p, mine: mine, isAdmin: session.state.isAdmin)   // 2.7.0 #111 quiet AI lines + #104 soft warning (nothing when missing)
            if !p.xs("descriptionMl").isBlank { Text(p.xs("descriptionMl")).font(.system(size: 15)).foregroundColor(Color(argb: 0xFF3A3350)) }
            DetailFacts(p: p)
            // 2.0.7: auto news links to the full story (same style as the Govt page's "Official link")
            if !p.xs("link").isBlank {
                Pill(text: ["Read full story", p.xs("sourceName")].filter { !$0.isBlank }.joined(separator: " · "), filled: false, expand: true) {
                    Outbound.openUrl(p.xs("link"))
                }
            }
            let place = [p.area, emirateName(p.emirate)].filter { !$0.isBlank }.joined(separator: ", ")
            if !place.isBlank {
                // 2.3.2 #78: tap the location to pick a maps app (same text, no visual change)
                Text("📍 \(place)").font(.system(size: 14)).foregroundColor(.muted).onTapGesture {
                    let pinM = p.x.sub("mapPin")
                    if let la = pinM.num("lat") ?? p.lat, let lo = pinM.num("lng") ?? p.lng { Outbound.openMaps(la, lo, label: place) }
                    else { Outbound.openAddress(place) }
                }
            }
            if !p.posterName.isBlank && !p.isAuto { NameWithBadge(prefix: "Posted by ", name: p.posterName, uid: p.posterUid, size: 14) }
            // map pin: janaza masjid, or the post's own location
            let pin = p.x.sub("mapPin")
            if let lat = pin.num("lat") ?? p.lat, let lng = pin.num("lng") ?? p.lng {
                Pill(text: p.cat == .demise ? "Directions to the masjid" : "Directions", icon: "mappin.and.ellipse", filled: false, expand: true) {
                    Outbound.openMaps(lat, lng, label: p.cat == .demise ? p.xs("masjid") : p.xs("venue"))
                }
            }
            if p.cat == .demise {
                JanazahDetailsBlock(p: p, canEdit: mine || session.state.isAdmin)
            }
            if p.cat == .memberPicks && p.status == "approved" {
                Divider().background(Color.line)
                MemberPickRecommendRow(p: p)
            }
            let showShare = p.cat == .news || p.cat == .jobs
            if !p.isAuto || showShare {
                Divider().background(Color.line)
                let phone = Outbound.contactFor(p)
                CallWhatsAppRow(
                    onCall: { Outbound.call(phone) },
                    onWhatsApp: { Outbound.whatsApp(phone, Outbound.introFor(p)) },
                    waLabel: p.cat == .demise ? "Condolence" : nil,
                    onShare: showShare ? { Outbound.shareToWhatsApp(p) } : nil
                )
                // 2.5.0: job with a contact email: opens Mail with an editable cover letter (nothing is sent automatically)
                if !p.isAuto && p.cat == .jobs && Outbound.isEmail(p.xs("contactEmail")) && p.posterUid != Graph.uid {
                    ApplyByEmailButton(p: p)   // 2.8.5: attach the app-made CV or a file from the phone
                }
            }
        }

        // 2.0.5: Ameen, I can help, seen by, days left, resolve / extend / let go, admin pin and Show until
        PostDetail205(p: p, mine: mine, isAdmin: session.state.isAdmin) { nav.back() }

        // 2.0.4 Events registration (members) + attendee list (admins)
        if p.cat == .events && p.status == "approved" {
            EventDetails296Card(p: p, isAdmin: session.state.isAdmin, onAttendees: { nav.go(.eventAttendees(p.id)) }, onCashCollection: { nav.go(.eventCollect(p.id)) })
                .id("ntShot")
        }
        // 2.4.0 #83 event fee: "Fee · Paid · total", the event QR, and Collect for the organiser and admins
        if p.cat == .events && p.status == "approved" && p.collectsFee {
            EventFeeCard(p: p, canCollect: mine || session.state.isAdmin) { nav.go(.eventCollect(p.id)) }
        }

        if p.status == "approved" && !p.isAuto {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(p.cat == .demise ? "Condolence message" : "WhatsApp Preview").font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
                    Spacer()
                    Text(p.cat == .demise ? "To the family" : "Auto intro").font(.system(size: 12)).foregroundColor(.muted)
                }
                Text(Outbound.introFor(p)).font(.system(size: 14)).foregroundColor(.ink)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
                PrimaryButton(p.cat == .demise ? "Send condolence on WhatsApp" : "Send on WhatsApp") {
                    Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p))
                }
                // WhatsApp only (not a share sheet); the post link travels with the message
                SecondaryButton("Send to a WhatsApp group") { Outbound.whatsAppGroup(Outbound.summaryFor(p)) }
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.lavenderChip))
        }

        if mine || session.state.isAdmin {   // 2.2.2: admins can edit / delete any post
            NtCard {
                Heading(mine ? "Your post" : "Manage post (admin)")
                HStack(spacing: 10) {
                    Pill(text: "Edit", filled: false, expand: true) { nav.go(.create(cat: nil, share: false, edit: p.id)) }
                    Pill(text: "Delete", filled: false, expand: true) {
                        confirmSpec = ConfirmSpec(title: "Delete this post?", text: "This cannot be undone.", confirm: "Delete") {
                            launch { try? await Graph.posts.delete(p); nav.back() }
                        }
                    }
                }
                if mine && p.cat.canClose && !p.closed && !p.cat.canResolve {
                    let label = p.cat == .rooms ? "Mark as filled" : (p.cat == .blood || p.cat == .help) ? "Mark as resolved" : "Mark as closed"
                    SecondaryButton(label) { launch { try? await Graph.posts.close(p); nav.back() } }
                }
                Note(session.state.isAdmin ? "Admin edits keep the post's status and end date."
                     : Graph.posts.publishesInstantly(p) && p.status == "approved" ? "Edits to this post go live at once."
                     : "Editing sends the post back to FCB Dubai for approval.")
            }
        } else if p.status == "approved" && !p.isAuto {
            HStack(spacing: 10) {
                Button("Report this post") { reporting = true }
                    .font(.system(size: 13)).foregroundColor(.muted).padding(6)
                if !p.posterUid.isBlank {
                    if v205.blocked[p.posterUid] != nil {
                        Button("Unblock this member") {
                            launch { await Graph.engage.unblock(p.posterUid); Toast.show("Member unblocked") }
                        }
                        .font(.system(size: 13)).foregroundColor(.muted).padding(6)
                    } else {
                        Button("Block this member") {
                            confirmSpec = ConfirmSpec(title: "Block this member?",
                                text: "You will not see posts from \(p.posterName.ifBlank("this member")) any more. FCB Dubai admins are told, and you can unblock in More > Blocked members.",
                                confirm: "Block") {
                                launch {
                                    await Graph.engage.block(p)
                                    Toast.show("Member blocked. FCB Dubai admins have been told.")
                                    nav.back()
                                }
                            }
                        }
                        .font(.system(size: 13)).foregroundColor(.muted).padding(6)
                    }
                }
            }
        }

        if session.state.isAdmin {
            NtCard {
                Heading("Admin")
                SwitchRow(label: "Important notification", checked: p.important, sub: "Members cannot switch important notifications off") { v in
                    launch { try? await Graph.admin.setImportant(p, v) }
                }
                HStack(spacing: 10) {
                    if p.status == "flagged" { Pill(text: "Keep", filled: true, expand: true) { launch { try? await Graph.admin.keepFlagged(p) } } }
                    else if p.status != "approved" { Pill(text: "Approve", filled: true, expand: true) { launch { try? await Graph.admin.approvePost(p) } } }
                    if p.status != "rejected" { Pill(text: "Remove", filled: false, expand: true) { launch { try? await Graph.admin.rejectPost(p); nav.back() } } }
                }
            }
        }
    }
}

struct DetailFacts: View {
    let p: Post
    var body: some View {
        let r = rows()
        ForEach(r.indices, id: \.self) { i in
            let k = r[i].0, v = r[i].1
            if k == "Venue" || k == "Masjid" { KeyValue(k, v) { openPlace(v) } } else { KeyValue(k, v) }   // 2.3.2 #78
        }
        if p.expiresAt > 0 && !p.noExpiry && p.status == "approved" { Note("Stays in the app until \(fmtDateTime(p.expiresAt))") }
    }

    /// 2.3.2 #78: Venue / Masjid open the maps chooser (exact pin when the post has one)
    private func openPlace(_ v: String) {
        let pinM = p.x.sub("mapPin")
        if let la = pinM.num("lat") ?? p.lat, let lo = pinM.num("lng") ?? p.lng { Outbound.openMaps(la, lo, label: v); return }
        let place = [p.area, emirateName(p.emirate)].filter { !$0.isBlank }.joined(separator: ", ")
        Outbound.openAddress(place.isBlank || (!p.area.isBlank && v.localizedCaseInsensitiveContains(p.area)) ? v : "\(v), \(place)")
    }

    private func rows() -> [(String, String)] {
        switch p.cat {
        case .blood: return [("Blood group", p.xs("bloodGroup")), ("Hospital", p.xs("hospital")), ("Units needed", anyText(p.x["unitsNeeded"]))]
        case .rooms: return [("Type", p.xs("roomType")), ("Rent", anyText(p.x["rent"]).isBlank ? "" : "AED \(anyText(p.x["rent"]))")]
        case .jobs: return [("Role", p.xs("role")), ("Company", p.xs("company")), ("Skills", anyText(p.x["skills"]))]
        case .events: return [("Date", p.xs("eventDate")), ("Register by", p.xs("registrationLastDate")), ("Venue", p.xs("venue"))]
        case .demise: return [("Name", p.xs("deceasedName")), ("Masjid", p.xs("masjid")), ("Janaza prayer", p.xs("prayerTime")),
                              ("Family WhatsApp", Phone.display(p.xs("familyContact")))]   // 2.8.2: local form with 0
        case .carpoolOffer, .carpoolRequest:
            let forLabel = p.xs("carpoolFor") == "work" ? "Work" : p.xs("carpoolFor") == "school" ? "School" : ""
            return [("From", p.xs("carpoolFrom")), ("To", p.xs("carpoolTo")), ("Time", p.xs("carpoolTime")), ("Days", p.xs("carpoolDays")),
                    ("For", forLabel),
                    p.cat == .carpoolOffer ? ("Seats free", anyText(p.x["seatsFree"])) : ("Seats needed", anyText(p.x["seatsNeeded"]))]
        case .ladies: return [("Topic", p.xs("ladiesCategory"))]
        case .ladiesDiscount: return [("Shop", p.xs("shop")), ("Offer", p.xs("offer")), ("Valid till", p.xs("validity"))]
        case .schoolBook: return [("School", p.xs("school")), ("Curriculum", p.xs("curriculum")), ("Grade", anyText(p.x["grade"])),
                                  ("Subject", p.xs("subject")), ("Condition", p.xs("condition")), ("Swap / give away", p.xs("mode"))]
        case .schoolUniform: return [("School", p.xs("school")), ("Size", anyText(p.x["size"])), ("Condition", p.xs("condition")), ("Swap / give away", p.xs("mode"))]
        case .schoolRideRequest, .schoolRideOffer:
            let t = p.x.sub("timing")
            return [("School", p.xs("school")), ("Area", p.xs("homeArea").ifBlank(p.xs("routeArea"))),
                    ("Timing", [anyText(t["kind"]), anyText(t["time"]), anyText(t["days"])].filter { !$0.isBlank }.joined(separator: " · ")),
                    ("Children", anyText(p.x["children"])), ("Seats free", anyText(p.x["seatsFree"]))]
        default: return []
        }
    }
}

// =====================================================================================
// My posts: the poster sees "Waiting for approval" on their own posts
// =====================================================================================
struct MyPostsScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var list = LiveList<Post>(Graph.posts.mineQuery()) { $0.posts() }
    var body: some View {
        Screen("My posts", onBack: { nav.back() }) {
            if list.items.isEmpty { Empty("You have not posted anything yet.") }
            ForEach(list.items) { p in
                PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) },
                         onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) }, showStatus: true)
            }
        }
        .fab(Route.create(cat: nil, share: false, edit: nil))
    }
}


/// 2.2.0: "4 Badges" pill (same white pill style); tap opens My Badges & Achievements.
struct HomeBadgesPill: View {
    let uid: String
    @State private var count = 0
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 0) {
                Text("\u{1F3C5}").font(.system(size: 14))
                Text(" \(count) Badges").font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 10).padding(.vertical, 8).background(Capsule().fill(Color.white))
        }.buttonStyle(.plain)
        .task(id: uid) { if !uid.isEmpty { count = await Graph.community.badgesOf(uid).filter { $0 != .creator }.count + (FirstMember.isFirst(uid) ? 1 : 0) } }
        .sheet(isPresented: $open) { AchievementsSheet(uid: uid, name: "My") }
    }
}
