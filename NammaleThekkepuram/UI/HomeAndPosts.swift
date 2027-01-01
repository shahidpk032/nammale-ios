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
    private var viewsObs: NSObjectProtocol? = nil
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
            viewsObs = NotificationCenter.default.addObserver(forName: ReadCache.viewsUpdated, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self else { return }
                    if let all = self.cachedAll, self.feed == nil {
                        self.posts = readCachePickPosts(all, cats: cats, ladies: false, limit: limit)
                    } else if let cur = self.posts {
                        self.posts = ReadCache.applyFreshViews(cur)
                    }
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

    func refreshNow() async {
        guard feed == nil else { return }
        if let next = await ReadCache.posts(force: true) {
            cachedAll = next
            posts = readCachePickPosts(next, cats: cats, ladies: false, limit: limit)
        }
    }

    private func runCache(cats: [String], limit: Int) async {
        if posts == nil, let disk = await ReadCache.diskPostsAsync() {
            cachedAll = disk
            posts = readCachePickPosts(disk, cats: cats, ladies: false, limit: limit)
        }
        let first = await ReadCache.posts()
        if let first = first {
            if Task.isCancelled || feed != nil { return }
            cachedAll = first
            posts = readCachePickPosts(first, cats: cats, ladies: false, limit: limit)
        } else if posts == nil {
            if !Task.isCancelled && feed == nil { attachLive(cats: cats, ladies: false, limit: limit) }
            return
        }
        var backoffNs: UInt64 = (first == nil) ? 30_000_000_000 : ReadCache.postsRefreshNs
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: ReadCache.jitterNs(backoffNs))
            if Task.isCancelled || feed != nil { return }
            if let next = await ReadCache.posts() {
                cachedAll = next
                posts = readCachePickPosts(next, cats: cats, ladies: false, limit: limit)
                backoffNs = ReadCache.postsRefreshNs
            } else {
                backoffNs = min(backoffNs * 2, ReadCache.postsRefreshNs)
            }
        }
    }

    deinit {
        cacheTask?.cancel()
        if let o = writeObs { NotificationCenter.default.removeObserver(o) }
        if let o = blockedObs { NotificationCenter.default.removeObserver(o) }
        if let o = viewsObs { NotificationCenter.default.removeObserver(o) }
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

private let classifiedAllCats307: [String] = [
    "classifieds", "rooms", "school_book", "school_uniform",
    "school_ride_request", "school_ride_offer", "school_tuition", "school_madrasa",
    "carpool_offer", "carpool_request", "hajj", "businesses", "ourBusinesses"
]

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
    @State private var classifiedFilter = "All"
    @State private var jobTab = 0   // 2.8.4 Jobs page: 0 Jobs, 1 Job Seekers
    // 2.8.5 Knowledge (was Innovation): 0 Quran, 1 Hadith, 2 Tips (member posts), 3 Did you know
    @State private var knowTab = -1   // 2.8.7: -1 = Knowledge tiles
    private var knowledge: Bool { cat == .innovation }
    // 2.8.7 Hidden Gems: 0 Weekly Gems (config/hiddenGems), 1 Member Places (posts)
    @State private var gemsTab = 0
    private var gems: Bool { cat == .gems }
    private func setQuiet() { V270AdState.shared.quiet = knowledge && (0...1).contains(knowTab) }   // 2.8.7: the tile hub keeps the banner;   // no banner on Quran / Hadith
    @State private var query = ""
    @State private var searchOpen = false
    /// 2.0.5: "New since your last visit" (read before this visit is recorded)
    @State private var since: Int64 = 0
    @StateObject private var snaps = SnapTracker()   // 2.8.5: iPhone port of the Android vanish animation for expired posts

    let focus: String?
    @State private var focusDone = false
    @State private var visibleCount = V301.pageSize

    // 2.6.0 #101 smart search: a natural phrase with no direct hits is mapped (Gemini, cached) to category, emirate and keywords
    @State private var smart: AI.SmartQuery? = nil

    init(id: String, cat: Cat?, focus: String? = nil, initialQuery: String = "") {
        self.id = id; self.cat = cat; self.focus = focus
        _query = State(initialValue: initialQuery)
        _searchOpen = State(initialValue: !initialQuery.isBlank)
        // 3.0.0: Quran, Hadith, Tips and Did you know are pages of their own in Prayer & Knowledge
        if cat == .innovation, let f = focus, let i = ["quran", "hadith", "tips", "dyk"].firstIndex(of: f) { _knowTab = State(initialValue: i) }
        else if cat == .innovation, let f = focus, !f.isEmpty { _knowTab = State(initialValue: 2) }   // 2.8.7: a Home tip opens Tips
        let feedCats: [String] = cat == nil ? [] : (cat == .classifieds ? classifiedAllCats307 : [cat!.rawValue])
        _vm = StateObject(wrappedValue: FeedModel(cats: feedCats))
        if let c = cat { _since = State(initialValue: Graph.local205.lastOpened(Tabs.forCat(c).key)) }
    }

    private func hay(_ p: Post) -> [String] {
        [p.title, p.description, p.cleanedText, p.area, postFacts(p), p.extractedSkills.joined(separator: " ")]
    }
    private func base(_ p: Post) -> Bool {
        (cat != nil || HomeAllowlist290.allowedOnViewAll(p)) &&   // 2.9.0: "View all" uses exact 10-category allowlist & respects hideFromHome
        (emirate == "All" || emirateName(p.emirate) == emirate) &&
        (cat != .blood || group == "Any" || p.xs("bloodGroup") == group) &&
        (cat != .classifieds || {
            switch classifiedFilter {
            case "All": return p.category != "freebies"
            case "Items for sale": return p.category == "classifieds" && p.xs("itemType") != "car"
            case "Cars": return p.category == "classifieds" && p.xs("itemType") == "car"
            case "Rooms": return p.category == "rooms"
            case "School": return p.category.hasPrefix("school_")
            case "Rides": return p.category == "carpool_offer" || p.category == "carpool_request"
            case "Hajj & Umrah": return p.category == "hajj"
            case "Businesses": return p.category == "businesses" || p.category == "ourBusinesses"
            default: return true
            }
        }())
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

    /// 3.0.0: the header already shows the page's own name, icon and line
    private var title300: String {
        if knowledge && knowTab >= 0 { return KnowledgeHub.labels[knowTab] }
        guard let c = cat else { return "All posts" }
        return V3.byRoute("cat/" + c.rawValue)?.label ?? c.label
    }

    @ViewBuilder
    private func feedRow308(i: Int, p: Post) -> some View {
        if cat == .events {
            if i == 0 && query.isBlank {
                EventHeroCard308(p: p) { nav.go(.post(p.id)) }
            } else {
                EventRowCard308(p: p) { nav.go(.post(p.id)) }
            }
        } else {
            PostCard(p: p, onOpen: { nav.go(.post(p.id)) },
                     onCall: { Outbound.call(Outbound.contactFor(p)) },
                     onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) })
        }
    }

    private func scrollToFocus(_ proxy: ScrollViewProxy) {
        guard let f = focus, !focusDone, let list = shown, let idx = list.firstIndex(where: { $0.id == f }) else { return }
        if idx >= visibleCount { visibleCount = idx + 1 }
        focusDone = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(f, anchor: UnitPoint(x: 0.5, y: 0.24)) }
    }

    var body: some View {
        ScrollViewReader { proxy in
            let hasLocalSearch = (!knowledge || knowTab == 2) && !(gems && gemsTab == 0)
            Screen(title300, onBack: { if knowledge && knowTab >= 0 && (focus ?? "").isEmpty { knowTab = -1 } else { nav.back() } }, subtitle: cat == nil ? "From every category, newest first" : nil, showGlobalSearch: !hasLocalSearch, actions: {
                if hasLocalSearch {
                    HeaderSearchLensButton308(isOpen: $searchOpen, query: $query)
                }
            }) {
                LazyVStack(alignment: .leading, spacing: Compact.gap) {
                    VStack(alignment: .leading, spacing: fit(8)) {
                        if knowledge && knowTab < 0 { KnowledgeHub { knowTab = $0 } }   // 2.8.7 round-icon tiles (was the 2.8.5 pills)
                        if cat == .classifieds {
                        ClassifiedsTiles300()
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: fit(7)) {
                                ForEach(["All", "Items for sale", "Cars", "Rooms", "School", "Rides", "Hajj & Umrah", "Businesses"], id: \.self) { f in
                                    let on = f == classifiedFilter
                                    Button { classifiedFilter = f } label: {
                                        Text(f)
                                            .font(.nt(size: 13, weight: .semibold))
                                            .foregroundColor(on ? .white : .brandText)
                                            .padding(.horizontal, Compact.card).padding(.vertical, fit(7))
                                            .background(on ? Color.indigo : Color.lavenderChip)
                                            .clipShape(Capsule())
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }   // 3.0.0: Classifieds holds cars, rooms, school, rides and the businesses
                        if gems { PillTabs(labels: ["Weekly Gems", "Member Places"], index: gemsTab) { gemsTab = $0 } }   // 2.8.7 existing pill tabs
                        if (!knowledge || knowTab == 2) && !(gems && gemsTab == 0) { ExpandableSearchBar308(placeholder: "Search…", text: $query, isOpen: $searchOpen) }
                        if SurprisesLogic290.matchesHeritageQuery(query) { HeritageMemoryCard(query: query) }
                        // 3.0.8: Uncluttered feed — keep real posts as hero right at the top
                        if (!knowledge || knowTab == 2) && !(gems && gemsTab == 0) { ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: fit(8)) {
                                ForEach(["All"] + EMIRATES.map { $0.name }, id: \.self) { e in
                                    ChoiceChip(text: e, on: e == emirate) { emirate = e }
                                }
                            }
                        } }
                        if cat == .blood {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: fit(7)) {
                                    ForEach(["Any"] + BLOOD_GROUPS, id: \.self) { g in
                                        ChoiceChip(text: g, on: g == group) { group = g }
                                    }
                                }
                            }
                        }
                        if cat == .memberPicks {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: fit(8)) {
                                    ForEach(["All"] + MEMBER_PICK_TAGS, id: \.self) { tag in
                                        ChoiceChip(text: tag, on: tag == pickTag) { pickTag = tag }
                                    }
                                }
                            }
                        }
                        if cat == .seniorTravel {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: fit(7)) {
                                    ForEach(["All", "UAE → Kerala", "Kerala → UAE"], id: \.self) { dir in
                                        ChoiceChip(text: dir, on: dir == travelDir) { travelDir = dir }
                                    }
                                }
                            }
                        }
                        if cat == .jobs {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: fit(7)) {
                                    ChoiceChip(text: "Jobs", on: jobTab == 0) { jobTab = 0 }
                                    ChoiceChip(text: "Job Seekers", on: jobTab == 1) { jobTab = 1 }
                                    Button { nav.go(.cvMaker) } label: {
                                        HStack(spacing: fit(4)) {
                                            Image(systemName: "doc.text.fill").font(.system(size: fit(11)))
                                            Text("CV Maker").font(.nt(size: 12.5, weight: .semibold))
                                        }
                                        .foregroundColor(.brandText)
                                        .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                                        .background(Capsule().fill(Color.lavenderChip))
                                    }.buttonStyle(.plain)
                                    Button { nav.go(.paste) } label: {
                                        HStack(spacing: fit(4)) {
                                            Image(systemName: "doc.on.clipboard").font(.system(size: fit(11)))
                                            Text("Paste WhatsApp").font(.nt(size: 12.5, weight: .semibold))
                                        }
                                        .foregroundColor(.brandText)
                                        .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                                        .background(Capsule().fill(Color.lavenderChip))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        if let c = cat, [Cat.demise, .blood, .rooms, .classifieds].contains(c) {
                            HStack {
                                Button { nav.go(.paste) } label: {
                                    HStack(spacing: fit(5)) {
                                        Image(systemName: "doc.on.clipboard").font(.system(size: fit(11)))
                                        Text("Paste WhatsApp").font(.nt(size: 12, weight: .semibold))
                                    }
                                    .foregroundColor(.brandText)
                                    .padding(.horizontal, fit(11)).padding(.vertical, fit(5))
                                    .background(Capsule().fill(Color.lavenderChip))
                                }.buttonStyle(.plain)
                                Spacer(minLength: 0)
                            }
                        }
                        if cat == .demise {
                            Text("إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ").font(.nt(size: 18)).foregroundColor(.brandText)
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
                        let page = Array(list.prefix(visibleCount).enumerated())
                        ForEach(page, id: \.element.id) { i, p in
                            if i == divider { NewSinceDivider() }
                            let jm = p.isSeeker ? [] : JobMatch.matches(p, jobTerms)   // 2.8.4: no match line on Job Seeker posts
                            JobMatchLine(skills: jm)   // 2.6.0 #100: shown only on matching jobs
                            SuggestLine(p: p, shownMatch: !jm.isEmpty)   // 2.7.0 #105
                            feedRow308(i: i, p: p)
                                .id(p.id)
                                .onAppear {
                                    if i >= min(visibleCount, list.count) - 2 && visibleCount < list.count {
                                        visibleCount = min(visibleCount + V301.pageSize, list.count)
                                    }
                                }
                        }
                        if visibleCount < list.count {
                            Button("Load more") { visibleCount = min(visibleCount + V301.pageSize, list.count) }
                                .font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                                .frame(maxWidth: .infinity).padding(.vertical, fit(8))
                        }
                    } else {
                        ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
                    }
                }
            }
            // 2.4.0 (5) #86: coming from a compact Home card, scroll once to that post so the full card is in view
            .onChange(of: shown?.count ?? 0) { _ in scrollToFocus(proxy) }
            .onChange(of: query) { _ in visibleCount = V301.pageSize }
            .onChange(of: emirate) { _ in visibleCount = V301.pageSize }
            .refreshable { await vm.refreshNow() }
            .onAppear { scrollToFocus(proxy) }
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
        .onReceive(vm.$posts) { ps in snaps.update(ps, cats: cat.map { [$0.rawValue] }); if let ids = ps?.prefix(50).map({ $0.id }), !ids.isEmpty { Task { await SeenBy308.shared.prefetch(ids: ids) } } }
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
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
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
        // Next update: the confirmation alert sits on its own hidden host view. On the post page the alert shared one view
        // with the Report sheet and the job-seeker sheet, and iOS can silently drop an alert that shares a view with sheets,
        // so "Let it go" (and Block / Delete / Approve confirmations) never opened.
        .background {
            Color.clear.frame(width: 0, height: 0).confirm($confirmSpec).accessibilityHidden(true)
        }
        // 2.0.5: reason chips; one report per member; 3 reports hide the post until an admin reviews it
        .sheet(isPresented: $reporting) { if let p = live.value { ReportSheet(p: p) } }
        // 2.5.1 #97: opening a post marks it read on this iPhone (its cards then show dimmed)
        .onAppear {
            ReadPosts.shared.mark(id)
            if let p = live.value, p.views > 0 { ReadCache.recordFreshViews(postId: p.id, views: p.views) }
        }
        .onChange(of: live.value?.views ?? 0) { newViews in
            if let p = live.value, !p.id.isEmpty, newViews > 0 {
                ReadCache.recordFreshViews(postId: p.id, views: newViews)
            }
        }
        .seekerCheck(live.value.map { [$0] })   // 2.8.4: the reminder push opens this post (own posts only)
    }

    @ViewBuilder
    private func detail(_ p: Post) -> some View {
        let mine = p.posterUid == Graph.uid
        // 3.0.0 (build 46): compact post page; every admin option sits together at the very bottom
        VStack(alignment: .leading, spacing: fit(8)) {
        NtCard {
            if p.cat == .classifieds { Color.clear.frame(height: 0).modifier(ClassifiedWhileShown309(on: true)) }   // 3.0.9: the advert shows here
            HStack(spacing: fit(6)) {
                TagChip(tagLabel300(p), bg: pageOf(p.cat).color.opacity(0.45))
                if p.isSeeker { TagChip("Looking for work") }   // 2.8.4
                if p.isUrgent { UrgentBadge(p: p) }
                Spacer()
                Text("Posted \(timeAgo(p.createdAt))" + (p.editedAt > 0 ? " · Edited" : "")).font(.nt(size: 12)).foregroundColor(.muted)
            }
            if let s = statusLabel(p), mine || session.state.isAdmin { TagChip(s, bg: Color(argb: 0xFFFDD95E).opacity(0.5)) }
            if p.pinned || p.resolved { HStack(spacing: fit(6)) { PostTopChips(p: p) } }
            if p.cat == .demise { Text("إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ").font(.nt(size: 17)).foregroundColor(.brandText).modifier(NoAdsWhileShown()) }   // 2.7.0 #111
            Text(p.title).font(.nt(size: 21, weight: .bold)).foregroundColor(.ink)
            if CarLogic.isCar(p) || ClassifiedPhotos.countOf(p) > 1 { CarPhotos300(p: p) } else { PostPhoto(p: p) }   // 3.1.0: Classifieds up to 4 photos
            SuggestedCategoryLabel(p: p)   // 2.6.0 #102 (nothing when missing or the same)
            PostBody260(p: p)   // 2.3.1 #66 links; 2.6.0 cleaned_text + "Original", translate link
            SkillChips(p: p) { s in nav.go(.catSearch("jobs", s)) }   // 2.6.0 #102 extracted_skills
            PostAiLines(p: p, mine: mine, isAdmin: session.state.isAdmin)   // 2.7.0 #111 quiet AI lines + #104 soft warning (nothing when missing)
            if !p.xs("descriptionMl").isBlank { Text(p.xs("descriptionMl")).font(.nt(size: 15)).foregroundColor(Color.bodyInk) }
            DetailFacts(p: p)
            // 2.0.7: auto news links to the full story (same style as the Govt page's "Official link")
            if !p.xs("link").isBlank {
                Pill(text: ["Read full story", p.xs("sourceName")].filter { !$0.isBlank }.joined(separator: " · "), filled: false, expand: true) {
                    Outbound.openUrl(p.xs("link"))
                }
            }
            let place = dedupPlace(p.area, p.emirate)
            if !place.isBlank {
                // 2.3.2 #78: tap the location to pick a maps app (same text, no visual change)
                Text(place).font(.nt(size: 14)).foregroundColor(.muted).onTapGesture {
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
                MemberPickRecommendRow(p: p)
            }
            let showShare = p.cat != .ladies && p.cat != .ladiesDiscount
            // Build 78: an approved Event shows Register + WhatsApp (or the compact pass actions) right below the post instead
            if (!p.isAuto || showShare) && !(p.cat == .events && p.status == "approved") {
                let phone = Outbound.contactFor(p)
                CallWhatsAppRow(
                    onCall: { Outbound.call(phone) },
                    onWhatsApp: { Outbound.whatsApp(phone, Outbound.introFor(p)) },
                    waLabel: p.cat == .demise ? "Condolence" : nil,
                    onShare: showShare ? { Outbound.shareToWhatsApp(p) } : nil,
                    showContact: Outbound.showsDirectContact(p)
                )
                // 2.5.0: job with a contact email: opens Mail with an editable cover letter (nothing is sent automatically)
                if !p.isAuto && p.cat == .jobs && Outbound.isEmail(p.xs("contactEmail")) && p.posterUid != Graph.uid {
                    ApplyByEmailButton(p: p)   // 2.8.5: attach the app-made CV or a file from the phone
                }
            }
        }

        // Build 78: Event registration / compact Event Pass directly below the event post
        if p.cat == .events && p.status == "approved" {
            EventDetails296Card(p: p, isAdmin: session.state.isAdmin, onAttendees: { nav.go(.eventAttendees(p.id)) })
        }

        // 2.0.5: Ameen, I can help, seen by, days left, resolve / extend / let go, admin pin and Show until
        PostDetail205(p: p, mine: mine, isAdmin: session.state.isAdmin, onConfirm: { confirmSpec = $0 }) { nav.back() }

        // 2.0.4 Events registration (members) + attendee list (admins)
        if p.cat == .events && p.status == "approved" {
            MemberGamesCard309(p: p, admin: session.state.isAdmin)   // 3.0.9: registered members join a game from here
            if session.state.isAdmin || OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: false) {
                GamesCard305(p: p, admin: session.state.isAdmin)   // 3.0.5 event games: admins and organizer only
            }
            RideCard304(p: p)   // 3.0.4
            if Upcoming300.day(p) == UpcomingEventsLogic296.dubaiTodayYmd() { PrimaryButton("Event photos") { nav.go(.album(p.id)) } }
        }
        if p.cat == .events { EventCardTools300(p: p, canEdit: mine || session.state.isAdmin) }   // 3.0.0 invite picture

        // 3.0.0 (build 46): no "WhatsApp Preview" / "Auto intro" box in any category; the pre-filled intro goes straight into WhatsApp to edit there
        if p.status == "approved" && !p.isAuto {
            HStack(spacing: fit(8)) {
                // Demise News: the condolence goes only to the relative's number; hidden when none was entered
                if Outbound.showsDirectContact(p) {
                    Pill(text: p.cat == .demise ? "Send condolence on WhatsApp" : "Send on WhatsApp", icon: "paperplane", filled: true, expand: true) {
                        Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p))
                    }
                }
                // WhatsApp only (not a share sheet); the post link travels with the message
                Pill(text: "Send to a WhatsApp group", icon: "person.3", filled: false, expand: true) { Outbound.whatsAppGroup(Outbound.summaryFor(p)) }
            }
        }

        if !mine && !session.state.isAdmin && p.status == "approved" && !p.isAuto {
            HStack(spacing: Compact.gap) {
                Button("Report this post") { reporting = true }
                    .font(.nt(size: 13)).foregroundColor(.muted).padding(fit(6))
                if !p.posterUid.isBlank {
                    if v205.blocked[p.posterUid] != nil {
                        Button("Unblock this member") {
                            launch { await Graph.engage.unblock(p.posterUid); Toast.show("Member unblocked") }
                        }
                        .font(.nt(size: 13)).foregroundColor(.muted).padding(fit(6))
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
                        .font(.nt(size: 13)).foregroundColor(.muted).padding(fit(6))
                    }
                }
            }
        }

        // 3.0.0 (build 46): all admin options (and the poster's own Edit / Delete) together at the very bottom
        PostAdminSection300(p: p, mine: mine, isAdmin: session.state.isAdmin,
                            onConfirm: { confirmSpec = $0 },
                            onEdit: { nav.go(editRoute300(p)) },
                            onDelete: {
                                let isEv302 = p.cat == .events
                                confirmSpec = ConfirmSpec(
                                    title: isEv302 ? "Are you sure you want to delete this event?" : "Delete this post?",
                                    text: isEv302 ? "The event and all its registrations will be backed up safely before removal." : "This cannot be undone.",
                                    confirm: "Delete"
                                ) {
                                    launch { try? await Graph.posts.delete(p); nav.back() }
                                }
                            },
                            onGone: { nav.back() })
        }
    }
}

// =====================================================================================
// 3.0.0 (build 46): one compact section at the very bottom of a post page with every admin option:
// pin / Show until, auto attendance by location, Edit / Delete (admin or the poster), Edit event card,
// important notification, Approve / Keep / Remove. Members who are not the poster never see it.
// =====================================================================================
struct PostAdminSection300: View {
    let p: Post
    let mine: Bool
    let isAdmin: Bool
    let onConfirm: (ConfirmSpec) -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onGone: () -> Void
    @EnvironmentObject var nav: Nav
    @State private var showUntil = false
    @State private var autoOn: Bool = false
    @State private var expanded: Bool = false

    var body: some View {
        if mine || isAdmin {
            NtCard {
                Button { withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() } } label: {
                    HStack(spacing: fit(6)) {
                        Image(systemName: isAdmin ? "shield.lefthalf.filled" : "pencil").font(.system(size: fit(13), weight: .semibold)).foregroundColor(.headingInk)
                        Text(isAdmin ? "Admin tools" : "Your post").font(.head(14.5)).foregroundColor(.headingInk)
                        Spacer()
                        Text(expanded ? "Hide ▴" : "Show ▾").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.accentText)
                    }
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
                if !isAdmin || expanded {

                HStack(spacing: fit(8)) {
                    Pill(text: "Edit", filled: false, expand: true, onClick: onEdit)
                    if !p.deleteLocked302 { Pill(text: "Delete", filled: false, expand: true, onClick: onDelete) }   // 3.0.2: hidden on locked posts
                    if p.cat == .events {
                        Pill(text: "Event poster", filled: false, expand: true) { nav.go(.create(cat: nil, share: false, edit: p.id)) }
                    }
                }
                if p.eventLocked304 {   // 3.0.4
                    InfoLine304(text: "This event cannot be deleted. It goes away by itself after \(EventRules304.niceDate(p.xs("eventDate"))).", lock: true)
                    if isAdmin {
                        Pill(text: "Hide event", filled: false, expand: true) {
                            onConfirm(ConfirmSpec(title: "Hide this event?", text: "Members will not see it. Registrations stay saved. Press Keep to show it again.", confirm: "Hide") {
                                launch { if await Api304.hideEvent(p) { Toast.show("Event hidden") } else { Toast.show("Could not hide the event") } }
                            })
                        }
                    }
                }
                if mine && p.cat.canClose && !p.closed && !p.cat.canResolve {
                    let label = p.cat == .classifieds ? "Mark as sold" : p.cat == .rooms ? "Mark as filled" : (p.cat == .blood || p.cat == .help) ? "Mark as resolved" : "Mark as closed"
                    SecondaryButton(label) { launch { try? await Graph.posts.close(p); onGone() } }
                }

                if isAdmin {
                    if p.status == "approved" {
                        SwitchRow(label: "Pin to the top of \(Tabs.forCat(p.cat).label)", checked: p.pinned, sub: "One pinned post per tab") { on in
                            launch { try? await Graph.engage.pin(p, on) }
                        }
                        if p.cat == .events {
                            // 3.0.2: "Pin to Upcoming Events on Home" toggle removed; Home shows all open upcoming events automatically
                            SwitchRow(label: "Auto attendance by location", checked: autoOn,
                                      sub: "Members who stay at the venue for 15 minutes are marked attending" + (p.lat == nil ? ". Add a map location to this event first." : "")) { v in
                                autoOn = v
                                launch {
                                    do { try await Graph.posts.doc(p.id).updateData(["autoAttendance": v]) }
                                    catch { autoOn = !v; Toast.show("Could not change it: " + error.localizedDescription) }
                                }
                            }
                        }
                        HStack {
                            Text(p.noExpiry ? "Show until: No expiry" : "Show until: \(fmtDateTime(p.expiresAt))")
                                .font(.nt(size: 13)).foregroundColor(.muted)
                            Spacer()
                            Pill(text: "Change", filled: false) { showUntil = true }
                        }
                        if p.extendCount >= Expiry.MAX_EXTENDS {
                            Pill(text: "Extend 10 more days", filled: false, expand: true) {
                                launch { try? await Graph.engage.setShowUntil(p, max(p.expiresAt, nowMs()) + Expiry.DAYS * Expiry.DAY) }
                            }
                        }
                    }
                    // Home Important: only Help, Blood and Demise can be marked Important
                    if HomeImportant.eligible(p.cat) {
                    SwitchRow(label: "Important notification", checked: p.important, sub: "Members cannot switch important notifications off. First in Latest posts on Home for 24 hours.") { v in
                        launch { try? await Graph.admin.setImportant(p, v) }
                    }
                    }
                    // 3.0.2: duplicate "Remove" button removed; the single Delete button above (with confirmation + event backup) is the only delete action
                    if p.status == "flagged" || p.status != "approved" {
                        HStack(spacing: fit(8)) {
                            if p.status == "flagged" { Pill(text: "Keep", filled: true, expand: true) { onConfirm(ConfirmSpec(title: "Are you sure?", text: "Keep \"\(p.title)\" live in the community?", confirm: "Keep") { launch { try? await Graph.admin.keepFlagged(p) } }) } }
                            else if p.status != "approved" { Pill(text: "Approve", filled: true, expand: true) { onConfirm(ConfirmSpec(title: "Are you sure?", text: "Approve and publish \"\(p.title)\" for all members?", confirm: "Approve") { launch { try? await Graph.admin.approvePost(p) } }) } }
                        }
                    }
                }
                Note(isAdmin ? "Admin edits keep the post's status and end date."
                     : Graph.posts.publishesInstantly(p) && p.status == "approved" ? "Edits to this post go live at once."
                     : "Editing sends the post back to FCB Dubai for approval.")
                }
            }
            .onAppear {
                autoOn = p.autoAttendance
                let t: String = {
                    switch p.cat {
                    case .jobs: return "jobs"
                    case .help, .blood: return "help"
                    case .businesses, .ourBusinesses: return "business"
                    case .events: return "events"
                    default: return "general"
                    }
                }()
                DailyTips302.recordInterest(t)
            }
            .onChange(of: p.autoAttendance) { autoOn = $0 }
        .sheet(isPresented: $showUntil) {
                ShowUntilSheet(current: (!p.noExpiry && p.expiresAt > 0) ? p.expiresAt : nil) { ms in
                    showUntil = false
                    launch { try? await Graph.engage.setShowUntil(p, ms) }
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
            if k == "Date" && p.cat == .events && !p.eventDateNote().isEmpty {
                Text(p.eventDateNote()).font(.nt(size: 12)).foregroundColor(.muted)   // Eid Day: "Date may change with moon sighting"
            }
        }
        if p.expiresAt > 0 && !p.noExpiry && p.status == "approved" { Note("Stays in the app until \(fmtDateTime(p.expiresAt))") }
    }

    /// 2.3.2 #78: Venue / Masjid open the maps chooser (exact pin when the post has one)
    private func openPlace(_ v: String) {
        let pinM = p.x.sub("mapPin")
        if let la = pinM.num("lat") ?? p.lat, let lo = pinM.num("lng") ?? p.lng { Outbound.openMaps(la, lo, label: v); return }
        let place = dedupPlace(p.area, p.emirate)
        Outbound.openAddress(place.isBlank || (!p.area.isBlank && v.localizedCaseInsensitiveContains(p.area)) ? v : "\(v), \(place)")
    }

    private func rows() -> [(String, String)] {
        switch p.cat {
        case .blood: return [("Blood group", p.xs("bloodGroup")), ("Hospital", p.xs("hospital")), ("Units needed", anyText(p.x["unitsNeeded"])), ("Needed by", p.xs("neededBy"))]
        case .classifieds:   // 3.0.0 cars
            if !CarLogic.isCar(p) { return [] }
            let n = CarLogic.price(p)
            return [("Price", n > 0 ? "AED " + CarLogic.group(n) : ""), ("Year", p.xs("carYear")), ("Kilometres", CarLogic.km(p)), ("Gearbox", p.xs("carGear")), ("Fuel", p.xs("carFuel")),
                    ("Specs", p.xs("carSpecs")), ("Owners", p.xs("carOwners")), ("Accidents", p.xs("carAccident")), ("Registered until", p.xs("carRegUntil"))]
        case .memberPicks: return [("Category", p.xs("pickCategory"))]
        case .hajj: return [("Trip", p.xs("tripType")), ("Travel date", DateWords.full(p.xs("travelDate"))), ("Group", p.xs("groupName"))]
        case .carry, .seniorTravel: return [("Direction", p.xs("direction").ifBlank(p.xs("travelRoute"))), ("Travel date", DateWords.full(p.xs("travelDate"))), ("Flight", p.xs("flightNumber")), ("Airports", p.xs("airports")), ("Can carry", p.xs("canCarry"))]
        case .freebies: return [("Until", DateWords.full(p.xs("eventDate")))]
        case .rooms: return [("Type", p.xs("roomType")), ("Rent", anyText(p.x["rent"]).isBlank ? "" : "AED \(anyText(p.x["rent"]))")]
        case .jobs: return [("Role", p.xs("role")), ("Company", p.xs("company")), ("Skills", anyText(p.x["skills"]))]
        case .events: return [("Date", p.eventDisplayDate(DateWords.full(p.xs("eventDate")))), ("Register by", DateWords.full(p.xs("registrationLastDate"))), ("Venue", p.xs("venue"))]
        case .demise: return [("Name", p.xs("deceasedName")), ("Masjid", p.xs("masjid")), ("Janaza prayer", p.xs("prayerTime")),
                              ("Family WhatsApp", Phone.display(p.xs("familyContact")))]   // 2.8.2: local form with 0
        case .carpoolOffer, .carpoolRequest:
            let forLabel = p.xs("carpoolFor") == "work" ? "Work" : p.xs("carpoolFor") == "school" ? "School" : ""
            return [("From", p.xs("carpoolFrom")), ("To", p.xs("carpoolTo")), ("Time", DateWords.time(p.xs("carpoolTime"))), ("Days", p.xs("carpoolDays")),
                    ("For", forLabel),
                    p.cat == .carpoolOffer ? ("Seats free", anyText(p.x["seatsFree"])) : ("Seats needed", anyText(p.x["seatsNeeded"]))]
        case .ladies: return [("Topic", p.xs("ladiesCategory"))]
        case .ladiesDiscount: return [("Shop", p.xs("shop")), ("Offer", p.xs("offer")), ("Valid till", DateWords.full(p.xs("validity")))]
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
            if !list.loaded {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
            } else if list.items.isEmpty {
                Empty("You have not posted anything yet.")
            } else {
                PagedList(list.items) { p in
                    PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) },
                             onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) }, showStatus: true)
                }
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
                NtIcon("medal", 18)
                Text(" \(count) Badges").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, fit(10)).padding(.vertical, fit(8)).background(Capsule().fill(Color.cardBg))
        }.buttonStyle(.plain)
        .task(id: uid) { if !uid.isEmpty { count = await Graph.community.badgesOf(uid).filter { $0 != .creator }.count + (FirstMember.isFirst(uid) ? 1 : 0) } }
        .sheet(isPresented: $open) { AchievementsSheet(uid: uid, name: "My") }
    }
}
