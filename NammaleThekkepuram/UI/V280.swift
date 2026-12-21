import SwiftUI
import UIKit
import FirebaseFirestore

// 2.8.0 (16 Dec 2026, approved preview): grouped Home tiles, Sports, emirate topics, quiet AI helpers.
// New screens reuse the existing components only (Screen, NtCard, TileView, Pill, ChoiceChip, TagChip, KeyValue, Note).

// MARK: - Emirate (codes AUH/DXB/SHJ/AJM/UAQ/RAK/FUJ, FCM topics em_<slug>)
enum V280Emirate {
    static let topicSlug: [String: String] = ["AUH": "abudhabi", "DXB": "dubai", "SHJ": "sharjah", "AJM": "ajman",
                                              "UAQ": "uaq", "RAK": "rak", "FUJ": "fujairah"]
    static func norm(_ c: String) -> String {
        if c == "AIN" { return "AUH" }
        if topicSlug[c] != nil { return c }
        return EMIRATES.first { $0.name.caseInsensitiveCompare(c) == .orderedSame }?.code ?? ""
    }
    /// Member's emirate: the device location fix, else the place picked in the existing chooser, else the profile emirate.
    static func code() -> String {
        if Loc.isAuto, let a = Loc.autoPlace(), !norm(a.code).isEmpty { return norm(a.code) }
        if !Loc.isAuto, !norm(Graph.local.prayerPlace).isEmpty { return norm(Graph.local.prayerPlace) }
        let prof = norm(Graph.local.emirate)
        return prof.isEmpty ? "DXB" : prof
    }
    static func same(_ postEmirate: String, _ mine: String) -> Bool { !postEmirate.isEmpty && norm(postEmirate) == mine }
    /// Called when the effective place changes: re-follow the emirate topics when the emirate is different.
    @MainActor static func placeChanged() {
        guard Graph.uid != nil, Graph.local.approved else { return }
        if UserDefaults.standard.string(forKey: "v280_em_synced") != code() { Push.syncTopics() }
    }
    /// Push.syncTopics helper: em_<slug> for the member's emirate on, the others off, plus the em_set marker.
    @MainActor static func syncTopics(_ set: (String, Bool) -> Void) {
        let mine = code()
        for (c, s) in topicSlug { set("em_" + s, c == mine) }
        set("em_set", true)
        UserDefaults.standard.set(mine, forKey: "v280_em_synced")
    }
}

// MARK: - Quiet AI (on device, no chat)
enum V280Quiet {
    static let bundleKey = "v280_bundle"
    static var bundle: Bool {
        get { UserDefaults.standard.object(forKey: bundleKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: bundleKey) }
    }
    /// Low-priority tabs bundled into the morning digest (Classifieds, Offers, Innovation, News, Govt).
    static let lowTabs: Set<String> = ["classifieds", "businesses", "innovation", "news", "govt"]
    static func isLow(_ c: Cat) -> Bool { lowTabs.contains(Tabs.forCat(c).key) }

    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func has(_ t: String, _ p: String) -> Bool { rx(p).firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil }

    static func guessEmirate(_ t: String) -> String? {
        let m: [(String, String)] = [("\\babu ?dhabi\\b|\\bal ?ain\\b|\\bauh\\b", "AUH"), ("\\bsharjah\\b|\\bshj\\b", "SHJ"), ("\\bajman\\b", "AJM"),
                                     ("\\bumm al ?quwain\\b|\\buaq\\b", "UAQ"), ("\\bras al ?khaimah\\b|\\brak\\b", "RAK"),
                                     ("\\bfujairah\\b", "FUJ"), ("\\bdubai\\b|\\bdxb\\b", "DXB")]
        var best: (Int, String)? = nil
        for (p, c) in m {
            if let r = rx(p).firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), best == nil || r.range.location < best!.0 { best = (r.range.location, c) }
        }
        return best?.1
    }
    /// "7pm", "7:30 am", "19:15" -> "HH:MM" (24 hour)
    static func guessTime(_ t: String) -> String? {
        let ns = NSRange(t.startIndex..., in: t)
        if let r = rx("\\b(\\d{1,2})(?:[:.](\\d{2}))?\\s*(am|pm)\\b").firstMatch(in: t, range: ns),
           let hR = Range(r.range(at: 1), in: t), var h = Int(t[hR]), h >= 1, h <= 12 {
            let m = Range(r.range(at: 2), in: t).flatMap { Int(t[$0]) } ?? 0
            let ap = Range(r.range(at: 3), in: t).map { t[$0].lowercased() } ?? "am"
            if ap == "pm" && h < 12 { h += 12 }
            if ap == "am" && h == 12 { h = 0 }
            return String(format: "%02d:%02d", h, min(m, 59))
        }
        if let r = rx("\\b([01]?\\d|2[0-3]):([0-5]\\d)\\b").firstMatch(in: t, range: ns),
           let hR = Range(r.range(at: 1), in: t), let mR = Range(r.range(at: 2), in: t), let h = Int(t[hR]), let m = Int(t[mR]) {
            return String(format: "%02d:%02d", h, m)
        }
        return nil
    }
    static func guessCat(_ t: String) -> Cat? {
        if has(t, "\\b(bed ?space|partition|room for rent|room available|sharing room|studio for rent|flat for rent|room wanted)\\b") { return .rooms }
        if has(t, "\\b(need a (ride|lift)|looking for (a )?(ride|lift|carpool)|anyone going)\\b") { return .carpoolRequest }
        if has(t, "\\b(carpool|seats? (free|available)|offering (a )?(ride|lift))\\b") { return .carpoolOffer }
        if has(t, "\\b(vacancy|hiring|job opening|we are looking for .* (staff|driver|accountant|engineer|salesman))\\b") { return .jobs }
        if has(t, "\\b(for sale|selling|used .* sale)\\b") { return .classifieds }
        return nil
    }
    static func guessGame(_ t: String) -> String? {
        if has(t, "\\bcricket\\b") { return "Cricket" }
        if has(t, "\\b(football|futsal|soccer)\\b") { return "Football" }
        if has(t, "\\bbadminton\\b") { return "Badminton" }
        return nil
    }

    /// Fills the post type, emirate and time from what the member typed (once each, never over the member's own entries).
    @MainActor static func fill(_ vm: CreatePostModel) {
        guard vm.editId == nil else { return }
        let t = vm.title + " " + vm.details
        if t.trimmed.count < 12 { return }
        if !vm.catLocked && !vm.quiet.contains("cat"), let c = guessCat(t), c != vm.cat {
            vm.quiet.insert("cat"); vm.cat = c; catChanged(vm)
        }
        if !vm.quiet.contains("emirate"), let e = guessEmirate(t) { vm.quiet.insert("emirate"); vm.emirate = e }
        if let hm = guessTime(t) {
            if vm.cat.isCarpool && vm.f("carpoolTime").isBlank { vm.setX("carpoolTime", hm) }
            if vm.cat.isRide && vm.f("time").isBlank { vm.setX("time", hm) }
        }
    }
    /// Rooms and ride posts start on the member's own emirate (the member can still change it).
    @MainActor static func catChanged(_ vm: CreatePostModel) {
        guard vm.editId == nil, !vm.quiet.contains("emirate") else { return }
        if vm.cat == .rooms || vm.cat.isCarpool || vm.cat.isRide { vm.emirate = V280Emirate.code() }
    }
}

// MARK: - Groups
enum V280Groups {
    static func title(_ key: String) -> String {
        switch key {
        case "market": return "Market"
        case "ourthekkepuram": return "Our Thekkepuram"
        case "helpvol": return "Help & Volunteer"
        case "roomsrides": return "Rooms & Rides"
        case "funfit": return "Fun & Fitness"
        default: return ""
        }
    }
    static func children(_ key: String) -> [Tile] {
        switch key {
        case "market": return [Tile(label: "Supermarket", emoji: "🛒", tint: .pink, route: "supermarket"),
                               Tile(label: Cat.businesses.label, emoji: Cat.businesses.emoji, tint: Cat.businesses.tint, route: "cat/businesses"),
                               Tile(label: "Freebies", emoji: "🎁", tint: .sky, route: "cat/freebies")]   // 2.9.0
        case "ourthekkepuram": return [Tile(label: "History of Thekkepuram", emoji: "📜", tint: .sky, route: "history"),
                                       Tile(label: "Thekkepuram Diaries", emoji: "📷", tint: .pink, route: "diaries"),
                                       Tile(label: "Thekkepuram Podcast", emoji: "🎙️", tint: .sky, route: "podcast"),
                                       Tile(label: "My Relatives", emoji: "👨‍👩‍👧‍👦", tint: .lav, route: "relatives")]   // 2.9.5
        case "helpvol": return [Tile(label: "Help", emoji: Cat.help.emoji, tint: Cat.help.tint, route: "cat/help"),
                                Tile(label: "Volunteer", emoji: "🙌", tint: .sky, route: "volunteer"),
                                Tile(label: "Hajj & Umrah", emoji: Cat.hajj.emoji, tint: Cat.hajj.tint, route: "cat/hajj"),   // 2.8.5
                                Tile(label: Cat.carry.label, emoji: Cat.carry.emoji, tint: Cat.carry.tint, route: "cat/carry"),
                                Tile(label: "New to the UAE", emoji: "🧭", tint: .sky, route: "uaeguide"),   // 2.8.6
                                Tile(label: "Member Picks", emoji: Cat.memberPicks.emoji, tint: Cat.memberPicks.tint, route: "cat/member_picks"),   // 2.9.4
                                Tile(label: "Senior Travel", emoji: Cat.seniorTravel.emoji, tint: Cat.seniorTravel.tint, route: "cat/senior_travel")]   // 2.9.4
        case "roomsrides": return [Tile(label: "Rooms", emoji: Cat.rooms.emoji, tint: Cat.rooms.tint, route: "cat/rooms"),
                                   Tile(label: "Rides", emoji: Cat.carpoolOffer.emoji, tint: .yellow, route: "carpool")]
        case "funfit": return [Tile(label: "Fun", emoji: "🎯", tint: .yellow, route: "funtime"),
                               Tile(label: "Fitness", emoji: "🚶", tint: .yellow, route: "walkers"),
                               Tile(label: "Sports", emoji: "🏏", tint: .pink, route: "sports"),
                               Tile(label: "Tools", emoji: "🧰", tint: .sky, route: "tools"),          // 2.8.3: moved from More
                               Tile(label: "Member Match", emoji: "🤝", tint: .pink, route: "match"),
                               Tile(label: "Hidden Gems", emoji: "💎", tint: .sky, route: "cat/gems")]   // 2.8.7
        default: return []
        }
    }
    /// The group page a moved screen lives under (deep links and pushes open it underneath).
    static func parent(_ r: Route) -> String? {
        switch r {
        case .supermarket, .flyer: return "market"
        case .cat(let id), .catFocus(let id, _), .catSearch(let id, _):
            switch id { case "businesses", "freebies": return "market"; case "help", "hajj", "carry", "member_picks", "senior_travel": return "helpvol"; case "gems": return "funfit"; case "rooms": return "roomsrides"; default: return nil }
        case .history, .diaries, .podcast, .relatives: return "ourthekkepuram"
        case .volunteer, .uaeGuide: return "helpvol"   // 2.8.6
        case .carpool, .where2Live: return "roomsrides"
        case .funtime, .walkers, .sports: return "funfit"
        default: return nil
        }
    }
}

/// Unread counts per tab (same rule as the Home grid).
@MainActor func v280Unread(posts: [Post], needs: [VolunteerNeed], gov: [GovItem], pods: [Episode] = []) -> [String: Int] {
    let l5 = Graph.local205
    var m: [String: Int] = [:]
    for p in posts {
        let t = Tabs.forCat(p.cat)
        let isAutomated = p.isAuto || (p.x["adminAdded"] as? Bool) == true || (p.x["source"] as? String) == "job_portal" || (p.x["jobPortal"] as? Bool) == true || (p.x["externalJob"] as? Bool) == true || (p.x["localNews"] as? Bool) == true
        if (p.approvedAt > 0 ? p.approvedAt : p.createdAt) > l5.lastOpened(t.key) && !l5.viewed(p.id) && (isAutomated || p.posterUid != Graph.uid) { m[t.key, default: 0] += 1 }
    }
    m["volunteer"] = needs.filter { $0.createdAt > l5.lastOpened("volunteer") }.count
    m["govt"] = gov.filter { $0.publishedAt > l5.lastOpened("govt") }.count
    m["podcast"] = pods.filter { $0.createdAt > l5.lastOpened("podcast") }.count
    return m
}

/// A tile's badge; a group tile shows the sum of its children's badges.
func v280TileCount(_ t: Tile, counts: [String: Int], fun: Int) -> Int {
    if t.locked { return 0 }
    if t.route == "funtime" { return fun }
    if t.route.hasPrefix("group/") {
        return V280Groups.children(String(t.route.dropFirst(6))).reduce(0) { $0 + v280TileCount($1, counts: counts, fun: fun) }
    }
    guard let tab = Tabs.all.first(where: { $0.route == t.route && $0 != Tabs.members && $0 != Tabs.yourPosts }) else { return 0 }
    return counts[tab.key] ?? 0
}

/// Opening Carpool, School, Ladies Only or Our Businesses clears its badge (as on Home).
@MainActor func v280TileTapped(_ route: String) {
    switch route {
    case "carpool": Graph.local205.markOpened("carpool")
    case "school": Graph.local205.markOpened("school")
    case "ladies": Graph.local205.markOpened("ladies")
    case "biz": Graph.local205.markOpened("businesses")
    default: break
    }
}

struct GroupScreen: View {
    let key: String
    @EnvironmentObject var nav: Nav
    @StateObject private var vm = FeedModel(cats: [], limit: 200)
    @StateObject private var needs = LiveList<VolunteerNeed>(Graph.volunteer.needsQuery, map: VolunteerRepo.map)
    @StateObject private var funInbox = FunInbox()
    @State private var opened = 0

    var body: some View {
        let tiles = V280Groups.children(key)
        let counts: [String: Int] = { _ = opened; return v280Unread(posts: vm.posts ?? [], needs: needs.items, gov: []) }()
        Screen(V280Groups.title(key), onBack: { nav.back() }, subtitle: sectionSubtitle(key)) {
            // 2.8.7: more than 5 tiles (Fun & Fitness with Hidden Gems) wrap 4 per row, like the Home grid
            let rows: [[Tile]] = tiles.count > 5 ? stride(from: 0, to: tiles.count, by: 4).map { Array(tiles[$0..<min($0 + 4, tiles.count)]) } : [tiles]
            VStack(spacing: 4) {
                ForEach(rows.indices, id: \.self) { ri in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(rows[ri]) { t in
                            TileView(t: t, count: v280TileCount(t, counts: counts, fun: funInbox.count)) {
                                v280TileTapped(t.route); opened += 1; nav.go(t.route)
                            }.frame(maxWidth: .infinity)
                        }
                        ForEach(0..<max(0, 4 - rows[ri].count), id: \.self) { _ in Spacer().frame(maxWidth: .infinity) }
                    }
                }
            }.padding(.horizontal, -4).padding(.top, 8)
            if key == "roomsrides" {
                Where2LiveEntryCard { nav.go("where2live") }
            }
        }
        .fab(Route?.none)
        .onAppear { opened += 1 }
    }
}

// MARK: - Sports (sportsGames)
struct SportsGame: Identifiable, Equatable {
    var id = "", game = "cricket", title = "", locationText = ""
    var whenAt: Int64 = 0
    var lat: Double? = nil, lng: Double? = nil
    var fee = "", emirate = "", createdBy = "", createdByName = ""
    var maxPlayers = 0
    var members: [String] = []
    var createdAt: Int64 = 0   // 19 Dec 2026: sorting only

    static func from(_ id: String, _ d: Doc) -> SportsGame {
        SportsGame(id: id, game: d.str("game"), title: d.str("title"), locationText: d.str("locationText"), whenAt: d.ms("whenAt"),
                   lat: d.num("lat"), lng: d.num("lng"), fee: d.str("fee"), emirate: d.str("emirate"),
                   createdBy: d.str("createdBy"), createdByName: d.str("createdByName"),
                   maxPlayers: Int(d.num("maxPlayers") ?? 0), members: d.strList("members"),
                   createdAt: d.ms("createdAt"))
    }
}

final class SportsRepo {
    static let shared = SportsRepo()
    private var db: Firestore { Graph.db }
    var upcomingQuery: Query {
        db.collection("sportsGames").whereField("whenAt", isGreaterThan: tsOf(nowMs() - 3 * 3_600_000)).order(by: "whenAt").limit(to: 50)
    }
    /// 19 Dec 2026 (Mohamed): newest posted game first.
    static func map(_ s: QuerySnapshot) -> [SportsGame] { s.documents.map { SportsGame.from($0.documentID, $0.data()) }.sorted { $0.createdAt > $1.createdAt } }

    @MainActor func create(_ g: SportsGame) async throws {
        guard let uid = Graph.uid else { return }
        var m: [String: Any] = [
            "game": g.game, "title": String(g.title.trimmed.prefix(80)), "whenAt": tsOf(g.whenAt),
            "locationText": String(g.locationText.trimmed.prefix(120)), "emirate": g.emirate,
            "createdBy": uid, "createdByName": Graph.me.fullName, "members": [uid], "createdAt": FieldValue.serverTimestamp(),
        ]
        if let la = g.lat, let ln = g.lng { m["lat"] = la; m["lng"] = ln }
        if !g.fee.trimmed.isEmpty { m["fee"] = String(g.fee.trimmed.prefix(60)) }
        if g.maxPlayers > 0 { m["maxPlayers"] = g.maxPlayers }
        _ = try await db.collection("sportsGames").addDocument(data: m)
    }
    func join(_ g: SportsGame, _ on: Bool) async throws {
        guard let uid = Graph.uid else { return }
        try await db.collection("sportsGames").document(g.id).updateData(["members": on ? FieldValue.arrayUnion([uid]) : FieldValue.arrayRemove([uid])])
    }
    func delete(_ g: SportsGame) async throws { try await db.collection("sportsGames").document(g.id).delete() }
}

private func gameLabel(_ g: String) -> String { g.isEmpty ? "Game" : g.prefix(1).uppercased() + g.dropFirst() }

struct SportsScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var list = LiveList<SportsGame>(SportsRepo.shared.upcomingQuery, map: SportsRepo.map)
    @State private var filter = "All"
    @State private var busy = ""
    @State private var deleting: SportsGame? = nil
    @State private var pushTarget: PushTarget289? = nil
    @State private var expandedGameId: String? = nil
    @State private var joinedByGame: [String: [JoinedMember]] = [:]
    @State private var loadingJoinedId: String? = nil
    @State private var removingGame: SportsGame? = nil
    @State private var removingMember: JoinedMember? = nil

    var body: some View {
        let me = Graph.uid ?? ""
        let shown = list.items.filter { filter == "All" || $0.game == filter.lowercased() }
            .sorted { $0.createdAt > $1.createdAt }   // 19 Dec 2026 (Mohamed): newest posted first (was same emirate, then game time)
        Screen("Sports", onBack: { nav.back() }, subtitle: sectionSubtitle("sports")) {
            NtCard {
                Heading("Play together")
                Note("Cricket, football, badminton and more. Post a game with the time and place, and members can join. A fee, if any, is shown for information only. The app never takes payments.")
                Pill(text: "Post a game", icon: "plus", filled: true, expand: true) { nav.go(.sportsPost) }
            }
            ChipRow(options: ["All", "Cricket", "Football", "Badminton", "Other"], selected: filter) { filter = $0 }
            if !list.loaded {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            } else if shown.isEmpty {
                Empty("No games planned yet. Tap Post a game to invite members.")
            }
            ForEach(shown) { g in
                let joined = g.members.contains(me)
                let full = g.maxPlayers > 0 && g.members.count >= g.maxPlayers && !joined
                NtCard {
                    HStack(spacing: 6) {
                        TagChip(gameLabel(g.game), bg: Tint.pink.color.opacity(0.45))
                        if !g.emirate.isEmpty { TagChip(emirateName(V280Emirate.norm(g.emirate))) }
                        Spacer()
                        Text(fmtDateTime(g.whenAt)).font(.system(size: 12)).foregroundColor(.muted)
                    }
                    Text(g.title.ifBlank(gameLabel(g.game))).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                    KeyValue("Where", g.locationText, onTap: g.lat == nil ? nil : { Outbound.openMaps(g.lat ?? 0, g.lng ?? 0, label: g.locationText) })
                    KeyValue("Fee", g.fee.isBlank ? "Free" : g.fee + " (info only)")
                    KeyValue("Players", "\(g.members.count) joined" + (g.maxPlayers > 0 ? " of \(g.maxPlayers)" : ""))
                    KeyValue("Organiser", g.createdByName)
                    HStack(spacing: 10) {
                        Pill(text: joined ? "Leave" : (full ? "Full" : "Join"), icon: joined ? "xmark" : "checkmark", filled: !joined,
                             enabled: !full && busy != g.id, expand: true) { toggle(g, !joined) }
                        if let la = g.lat, let ln = g.lng {
                            Pill(text: "Map", icon: "mappin.and.ellipse", filled: false) { Outbound.openMaps(la, ln, label: g.locationText) }
                        }
                    }
                    if OrganiserLogic.canManage(ownerUid: g.createdBy, myUid: me, isAdmin: session.state.isAdmin) {
                        Divider().background(Color.line)
                        HStack(spacing: 8) {
                            Pill(text: "Joined (\(g.members.count))", icon: "person.2.fill", filled: false, expand: true) {
                                if expandedGameId == g.id {
                                    expandedGameId = nil
                                } else {
                                    expandedGameId = g.id
                                    loadingJoinedId = g.id
                                    Task {
                                        if let res = await V289Api.joined(kind: "sports", id: g.id) {
                                            joinedByGame[g.id] = res
                                        } else {
                                            Toast.show("Could not load joined players.")
                                        }
                                        if loadingJoinedId == g.id { loadingJoinedId = nil }
                                    }
                                }
                            }
                            Pill(text: "Notify joined", icon: "bell.fill", filled: true, enabled: !g.members.isEmpty, expand: true) {
                                pushTarget = PushTarget289(kind: "sports", id: g.id, title: g.title.ifBlank(gameLabel(g.game)), count: g.members.count)
                            }
                        }
                        if expandedGameId == g.id {
                            if loadingJoinedId == g.id {
                                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(8)
                            } else {
                                let players = joinedByGame[g.id] ?? []
                                if players.isEmpty {
                                    Note("No joined players yet.")
                                } else {
                                    ForEach(players) { m in
                                        JoinedMemberRow(member: m, kind: "sports", title: g.title.ifBlank(gameLabel(g.game))) {
                                            removingGame = g; removingMember = m
                                        }
                                    }
                                }
                            }
                        }
                        Pill(text: "Delete game", filled: false, expand: true) { deleting = g }
                    }
                }
            }
        }
        .fab(Route.sportsPost)
        .confirmationDialog("Delete this game?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let g = deleting { Task { do { try await SportsRepo.shared.delete(g); Toast.show("Game deleted.") } catch { Toast.show("Could not delete. Please try again.") } } }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        }
        .sheet(item: $pushTarget) { t in OrganiserPushSheet(target: t) }
        .confirmationDialog("Remove joiner?", isPresented: Binding(get: { removingMember != nil }, set: { if !$0 { removingMember = nil; removingGame = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let g = removingGame, let m = removingMember {
                    Task {
                        let ok = await V289Api.removeJoiner(kind: "sports", id: g.id, targetUid: m.uid)
                        if ok {
                            joinedByGame[g.id] = (joinedByGame[g.id] ?? []).filter { $0.uid != m.uid }
                            Toast.show("Removed \(m.name).")
                        } else {
                            Toast.show("Could not remove. Please try again.")
                        }
                    }
                }
                removingMember = nil; removingGame = nil
            }
            Button("Cancel", role: .cancel) { removingMember = nil; removingGame = nil }
        } message: {
            if let g = removingGame, let m = removingMember {
                Text("Remove \(m.name) from \"\(g.title.ifBlank(gameLabel(g.game)))\"? They can join again if a spot is open.")
            }
        }
    }

    private func toggle(_ g: SportsGame, _ on: Bool) {
        busy = g.id
        Task {
            do { try await SportsRepo.shared.join(g, on); Toast.show(on ? "You joined. See you at the game!" : "You left the game.") }
            catch { Toast.show("Could not update. Please try again.") }
            busy = ""
        }
    }
}

struct SportsPostScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var game = "Cricket"
    @State private var gameTouched = false
    @State private var title = ""
    @State private var when = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date().addingTimeInterval(86_400)) ?? Date()
    @State private var place = ""
    @State private var pin: Pin? = nil
    @State private var fee = ""
    @State private var maxPlayers = ""
    @State private var busy = false
    @State private var error: String? = nil

    var body: some View {
        Screen("Post a game", onBack: { nav.back() }) {
            NtCard {
                Text("Game").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                ChipRow(options: ["Cricket", "Football", "Badminton", "Other"], selected: game) { game = $0; gameTouched = true }
                Field("Title (e.g. Friday evening cricket)", Binding(get: { title }, set: { v in
                    title = String(v.prefix(80))
                    if !gameTouched, let g = V280Quiet.guessGame(v) { game = g }   // quiet auto-fill
                }))
                DatePicker("Date and time", selection: $when, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo).tint(.indigo)
                Field("Location (ground, park or court)", $place)
                LocationPicker(label: "Location pin", value: pin) { pin = $0 }
                Field("Fee per person (optional)", $fee, placeholder: "e.g. AED 20 for the court")
                Field("Max players (optional)", $maxPlayers, keyboard: .numberPad)
                Note("The fee is only information for players. Payments are never made in the app.")
            }
            if let e = error { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
            PrimaryButton("Post game", enabled: !place.isBlank, busy: busy) { submit() }
        }
        .fab(Route?.none)
    }

    private func submit() {
        if place.isBlank { error = "Enter the location"; return }
        busy = true; error = nil
        let g = SportsGame(game: game.lowercased(), title: title, locationText: place, whenAt: Int64(when.timeIntervalSince1970 * 1000),
                           lat: pin?.lat, lng: pin?.lng, fee: fee, emirate: V280Emirate.code(), maxPlayers: Int(maxPlayers.trimmed) ?? 0)
        Task {
            do { try await SportsRepo.shared.create(g); busy = false; Toast.show("Game posted. Members can join now."); nav.back() }
            catch { busy = false; self.error = "Could not post the game. Please try again." }
        }
    }
}

// MARK: - School: Home Tuition and Madrasa posts
struct V280SchoolPosts: View {
    let cat: Cat
    @EnvironmentObject var nav: Nav
    @StateObject private var vm: FeedModel
    init(cat: Cat) { self.cat = cat; _vm = StateObject(wrappedValue: FeedModel(cats: [cat.rawValue])) }

    var body: some View {
        if let posts = vm.posts {
            if posts.isEmpty {
                Empty(cat == .schoolTuition ? "No home tuition posts yet. Tap + Post to offer tuition or find a tutor."
                      : "No madrasa posts yet. Tap + Post to share madrasa classes or ask for one.")
            }
            ForEach(posts) { p in
                NtCard(onClick: { nav.go(.post(p.id)) }) {
                    HStack(spacing: 6) {
                        TagChip(p.xs("mode") == "need" ? "Looking for" : (cat == .schoolTuition ? "Offering" : "Classes"), bg: cat.tint.color.opacity(0.45))
                        Spacer()
                        Text(timeAgo(p.createdAt)).font(.system(size: 12)).foregroundColor(.muted)
                    }
                    Text(p.title).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                    let facts = [p.xs("subject"), p.xs("madrasaName"), p.xs("grade"), p.xs("ages"), p.xs("timings"), p.area].filter { !$0.isBlank }.joined(separator: " · ")
                    if !facts.isBlank { Text(facts).font(.system(size: 13)).foregroundColor(.violet) }
                    if !p.posterName.isBlank { Text("Listed by \(p.posterName)").font(.system(size: 12)).foregroundColor(.muted) }
                    HStack(spacing: 10) {
                        Pill(text: "Call", icon: "phone.fill", filled: false, expand: true) { Outbound.call(p.contactPhone) }
                        Pill(text: "WhatsApp", icon: "paperplane.fill", filled: true, expand: true) { Outbound.whatsApp(p.contactPhone, Outbound.introFor(p)) }
                    }
                }
            }
        } else { ProgressView().tint(.violet) }
    }
}

// MARK: - Prayer: Dua & Adhkar row
struct V280DuaCard: View {
    let onOpen: () -> Void
    var body: some View {
        NtCard(onClick: onOpen) {
            HStack(spacing: 14) {
                Image(systemName: "book.fill").font(.system(size: 18, weight: .semibold)).foregroundColor(.indigo)
                    .frame(width: 44, height: 44).background(Circle().fill(Tint.yellow.color))
                Text("Dua & Adhkar").font(.system(size: 17, weight: .semibold)).foregroundColor(.ink)
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.muted)
            }
        }
    }
}

// MARK: - Emirate filter chips (same chip style as the category pages)
struct V280EmirateChips: View {
    @Binding var selected: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All"] + EMIRATES.map { $0.name }, id: \.self) { e in ChoiceChip(text: e, on: e == selected) { selected = e } }
            }
        }
    }
}
