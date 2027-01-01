import SwiftUI
import FirebaseFirestore

// 2.8.1 "All post must come in home" (Mohamed, 16 Dec 2026): Home "Latest posts" lists every kind of post in the app,
// newest first, in the SAME compact summary card (NtCard + TagChip + time ago + title + small thumbnail). No new style.
// Battery/data: each extra source is capped (10; flyers 5), fetched once and cached for 15 minutes; regular posts,
// Volunteer and Govt reuse the listeners Home already had; podcasts use one small approved-only listener while Home is shown.

/// One row of the Home "Latest posts" list, whatever collection it came from.
struct HomeFeedRow: Identifiable {
    let key: String, label: String, tint: Tint, title: String, at: Int64, route: String
    var thumbB64 = ""
    var post: Post? = nil
    var id: String { key }
}

/// Pure merge/sort rules (same as Android data/HomeFeed.kt).
enum HomeFeedLogic {
    static let homeMax = 40
    static let perSource = 10

    static func merge(_ sources: [[HomeFeedRow]]) -> [HomeFeedRow] {
        var seen = Set<String>(); var out: [HomeFeedRow] = []
        for r in sources.joined() where !seen.contains(r.key) { seen.insert(r.key); out.append(r) }
        return Array(out.sorted { $0.at > $1.at }.prefix(homeMax))   // newest first (as Home already did)
    }

    /// 2.8.3: Ministry of Economy prices (source "official") never reach Home (safety net; the server hides them too).
    /// Member-posted supermarket prices only (website prices are not member posts), newest first, capped.
    /// 2.8.1 (owner 13:40 "LIKE WEEKLY OFFERS NO NEED"): weekly offer flyers are no longer shown on Home.
    static func market(_ d: SmData) -> [HomeFeedRow] {
        d.prices.filter { !$0.fromWebsite && !$0.byName.isBlank && $0.at > 0 && $0.price > 0 && $0.source != "official" }.sorted { $0.at > $1.at }.prefix(perSource).map { p -> HomeFeedRow in
            let name = (p.productName.isBlank ? p.itemKey : p.productName)
            return HomeFeedRow(key: "smprice:\(p.itemKey):\(p.store):\(p.at)", label: "Supermarket", tint: .yellow,
                               title: name.prefix(1).uppercased() + name.dropFirst() + " · AED " + String(format: "%.2f", p.price) + " at " + p.store,
                               at: p.at, route: "supermarket/item/" + p.itemKey)
        }
    }

    /// 2.8.1 (owner 16 Dec 13:40 "ONLY SHOW POST BY MEMBERS IN HOME PAGE, NOT AUTOMATIC ONES").
    /// Member-made = has the member's uid and none of: auto / localNews (server news), jobPortal / externalJob / source "job_portal"
    /// (daily Job Portal routine), adminAdded / addedBy "admin" (admin panel or a routine).
    static func memberMade(_ p: Post) -> Bool {
        !p.posterUid.isBlank && !p.isAuto && (p.x["localNews"] as? Bool) != true && (p.x["jobPortal"] as? Bool) != true &&
            (p.x["externalJob"] as? Bool) != true && (p.x["source"] as? String) != "job_portal" &&
            (p.x["adminAdded"] as? Bool) != true && (p.x["addedBy"] as? String) != "admin"
    }

    /// Podcast episode uploaded by a member (not admin/routine-added).
    static func memberEpisode(_ e: Episode) -> Bool {
        !e.uploaderUid.isBlank && e.uploaderUid != "admin" && !e.adminAdded && e.series.isBlank
    }

    /// Diary photo / history memory / game / group written by a member (a real member uid, not "admin").
    static func memberAuthor(_ uid: String) -> Bool { !uid.isBlank && uid != "admin" }

    static func post(_ p: Post) -> HomeFeedRow {
        HomeFeedRow(key: p.id, label: p.cat.label, tint: p.cat.tint, title: p.title, at: p.approvedAt > 0 ? p.approvedAt : p.createdAt,
                    route: "cat/\(p.cat.rawValue)?focus=\(p.id)", post: p)
    }

    static func volunteer(_ l: [VolunteerNeed]) -> [HomeFeedRow] {
        Array(l.filter { memberAuthor($0.createdBy) }.sorted { $0.createdAt > $1.createdAt }.prefix(perSource)).map {
            HomeFeedRow(key: "volunteer:" + $0.id, label: "Volunteer", tint: .sky, title: $0.title, at: $0.createdAt, route: "volunteer") }
    }

    /// Member-shared UAE Govt announcements only; automatic ones stay inside their section (same rule as auto News, 2.0.8).
    static func govt(_ l: [GovItem]) -> [HomeFeedRow] {
        Array(l.filter { !$0.auto }.sorted { $0.publishedAt > $1.publishedAt }.prefix(perSource)).map {
            HomeFeedRow(key: "govt:" + $0.id, label: "UAE Govt Announcements", tint: .sky, title: $0.title, at: $0.publishedAt, route: "govt") }
    }

    static func podcasts(_ l: [Episode]) -> [HomeFeedRow] {
        let now = nowMs()
        return Array(l.filter { $0.status == "approved" && $0.availableUntil > now }  .sorted { $0.postedAt > $1.postedAt }   // owner 13:46 "PODCAST KEEP": all approved episodes, incl. weekly Tharavad series
                        .prefix(perSource)).map {
            HomeFeedRow(key: "podcast:" + $0.id, label: "Thekkepuram Podcast", tint: .lav, title: $0.title.isBlank ? "New episode" : $0.title,
                        at: $0.postedAt, route: "podcast/" + $0.id, thumbB64: $0.coverB64) }
    }
}

/// Extra (non-"posts") sources for Home: approved podcasts (live, while Home is shown) and capped one-shot reads cached for 15 minutes.
@MainActor
final class HomeFeedSources: ObservableObject {
    @Published var extra: [HomeFeedRow] = HomeFeedSources.cache ?? []
    @Published var pods: [Episode] = []
    private static var cache: [HomeFeedRow]? = nil
    private static var at: Int64 = 0
    private var reg: ListenerRegistration?

    func startPodcasts() {
        if reg != nil { return }
        reg = Graph.db.collection("podcasts").whereField("status", isEqualTo: "approved").limit(to: 40).addSnapshotListener { [weak self] s, _ in
            guard let s = s else { return }
            let list = s.documents.map { Episode.from($0) }
            DispatchQueue.main.async { self?.pods = list }
        }
    }
    func stopPodcasts() { reg?.remove(); reg = nil }

    func refresh(force: Bool = false) async {
        let now = nowMs()
        if !force, let c = Self.cache, now - Self.at < 15 * 60_000 { extra = c; return }
        let db = Graph.db
        let cap = HomeFeedLogic.perSource
        func t(_ x: [String: Any], _ k: String) -> Int64 { (x[k] as? Timestamp).map { Int64($0.dateValue().timeIntervalSince1970 * 1000) } ?? 0 }
        async let diariesQ = Self.docs(db.collection("diaries").order(by: "createdAt", descending: true).limit(to: cap))
        async let historyQ = Self.docs(db.collection("history").order(by: "createdAt", descending: true).limit(to: cap))
        async let sportsQ = Self.docs(db.collection("sportsGames").order(by: "createdAt", descending: true).limit(to: cap))
        async let walksQ = Self.docs(db.collection("walkGroups").whereField("ladiesOnly", isEqualTo: false).limit(to: 30))
        async let smQ = Self.market()
        var rows: [HomeFeedRow] = []
        for d in await diariesQ {
            let x = d.data(); guard HomeFeedLogic.memberAuthor(x["uid"] as? String ?? "") else { continue }; let cap = (x["caption"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (x["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            rows.append(HomeFeedRow(key: "diary:" + d.documentID, label: "Thekkepuram Diaries", tint: .pink,
                                    title: cap.isEmpty ? "New photo" + (name.isEmpty ? "" : " by " + name) : cap, at: t(x, "createdAt"), route: "diaries",
                                    thumbB64: x["thumb"] as? String ?? ""))
        }
        for d in await historyQ {
            let x = d.data(); guard HomeFeedLogic.memberAuthor(x["uid"] as? String ?? "") else { continue }; let title = x["title"] as? String ?? ""
            rows.append(HomeFeedRow(key: "history:" + d.documentID, label: "History of Thekkepuram", tint: .yellow,
                                    title: title.isBlank ? "A Thekkepuram memory" : title, at: t(x, "createdAt"), route: "history"))
        }
        for d in await sportsQ {
            let x = d.data(); guard HomeFeedLogic.memberAuthor(x["createdBy"] as? String ?? "") else { continue }; let whenAt = t(x, "whenAt")
            if whenAt > 0 && whenAt < now - 3 * 3_600_000 { continue }   // game already played
            let g = (x["game"] as? String ?? ""); let game = g.isEmpty ? "Game" : g.prefix(1).uppercased() + g.dropFirst()
            let title0 = x["title"] as? String ?? ""; let title = title0.isBlank ? game : title0
            let place = x["locationText"] as? String ?? ""
            rows.append(HomeFeedRow(key: "sports:" + d.documentID, label: "Sports", tint: .sky,
                                    title: place.isBlank ? title : title + " · " + place, at: t(x, "createdAt"), route: "sports"))
        }
        let walks = (await walksQ).compactMap { WalkGroup.from(id: $0.documentID, data: $0.data()) }
            .filter { $0.createdAt > 0 && HomeFeedLogic.memberAuthor($0.createdBy) }.sorted { $0.createdAt > $1.createdAt }.prefix(cap)
        for g in walks {
            rows.append(HomeFeedRow(key: "walk:" + g.id, label: "Fitness", tint: .yellow,
                                    title: (g.name.isBlank ? "Walking group" : g.name) + (g.park.isBlank ? "" : " · " + g.park), at: g.createdAt, route: "walkers"))
        }
        if let sm = await smQ { rows += HomeFeedLogic.market(sm) }
        Self.cache = rows; Self.at = now; extra = rows
    }
    private static func docs(_ q: Query) async -> [QueryDocumentSnapshot] {
        (try? await q.getDocuments())?.documents ?? []
    }
    private static func market() async -> SmData? {
        if let c = SmRepo.cache { return c }
        return await SmRepo.load()
    }
    deinit { reg?.remove() }
}

/// One Home summary card for any kind of item. Posts use the existing CompactHomeCard unchanged.
struct HomeFeedCard: View {
    let r: HomeFeedRow
    let onOpen: () -> Void
    @State private var thumb: UIImage? = nil
    var body: some View {
        if let p = r.post {
            CompactHomeCard(p: p, onOpen: onOpen)
        } else {
            ReadStateCard(postId: r.key) { card }
        }
    }
    private var card: some View {
        NtCard(onClick: { ReadPosts.shared.mark(r.key); onOpen() }) {
            HStack(spacing: Compact.gap) {
                VStack(alignment: .leading, spacing: fit(6)) {
                    HStack(spacing: fit(6)) {
                        TagChip(r.label, bg: r.tint.color.opacity(0.45))
                        Spacer()
                        Text(timeAgo(r.at)).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    Text(r.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                    ReadStatusLabel308(postId: r.key)
                }
                if let t = thumb {
                    Image(uiImage: t).resizable().scaledToFill().frame(width: fit(56), height: fit(56))
                        .clipShape(RoundedRectangle(cornerRadius: fit(12))).background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.lavenderChip))
                }
            }
        }
        .task(id: r.key) {
            if r.thumbB64.isEmpty || thumb != nil { return }
            let b = r.thumbB64
            thumb = await Task.detached(priority: .utility) { DiaryImg.decode(b) }.value
        }
    }
}
