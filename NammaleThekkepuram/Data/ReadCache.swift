import Combine
import Foundation
import FirebaseAuth
import FirebaseFirestore

/// 2.9.3: shared community lists (approved posts, UAE Govt Announcements, member / online counts) are read from the
/// shared copy first, so every phone does not read the same documents again. Any problem (offline, timeout, not ready,
/// signed out) returns nil and the caller uses the existing Firestore query exactly as before.
enum ReadCache {
    static let base = "https://nammale-live-rates.mshahid.workers.dev/api/cache/"
    static let timeout: TimeInterval = 3.5
    static let postsRefreshNs: UInt64 = 180_000_000_000
    static let statsRefreshNs: UInt64 = 180_000_000_000
    static let govtRefreshNs: UInt64 = 300_000_000_000

    /// ±15% random jitter so 1,000 phones do not poll in lockstep.
    static func jitterNs(_ base: UInt64) -> UInt64 {
        let delta = max(UInt64(1_000_000_000), base * 15 / 100)
        return base - delta + UInt64.random(in: 0...(delta * 2))
    }
    static let localWriteBypassMs: Int64 = 3 * 60_000

    /// posted after this phone creates, edits, closes or deletes a post
    static let localPostWrite = Notification.Name("ntLocalPostWrite")
    static let viewsUpdated = Notification.Name("ntViewsUpdated307")
    private static var viewsLock = NSLock()
    private static var viewsOverrides: [String: Int] = [:]

    static func recordFreshViews(postId: String, views: Int) {
        guard !postId.isEmpty, views > 0 else { return }
        var changed = false
        viewsLock.lock()
        if views > (viewsOverrides[postId] ?? 0) {
            viewsOverrides[postId] = views
            changed = true
        }
        viewsLock.unlock()
        if changed {
            if var list = memPosts {
                var memChanged = false
                for i in list.indices where list[i].id == postId && views > list[i].views {
                    list[i].views = views
                    memChanged = true
                }
                if memChanged { memPosts = list }
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: viewsUpdated, object: nil)
            }
        }
    }

    static func applyFreshViews(_ posts: [Post]) -> [Post] {
        viewsLock.lock()
        let ov = viewsOverrides
        viewsLock.unlock()
        guard !ov.isEmpty else { return posts }
        return posts.map { p in
            guard let v = ov[p.id], v > p.views else { return p }
            var c = p
            c.views = v
            return c
        }
    }
    static var lastLocalPostWriteMs: Int64 = 0

    static func noteLocalPostWrite() {
        lastLocalPostWriteMs = nowMs()
        NotificationCenter.default.post(name: localPostWrite, object: nil)
        V301.refreshShared()
    }

    static func localWriteRecent() -> Bool { nowMs() - lastLocalPostWriteMs < localWriteBypassMs }

    struct Stats { let membersCount: Int?; let onlineCount: Int? }

    private static func get(_ path: String) async -> [String: Any]? {
        guard let data = await getData(path) else { return nil }
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (o["ok"] as? NSNumber)?.boolValue == true else { return nil }
        return o
    }

    private static func getData(_ path: String) async -> Data? {
        guard let user = Graph.auth.currentUser, let token = try? await user.getIDToken() else { return nil }
        guard let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = "GET"
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    static func decodePosts(_ data: Data) -> [Post]? {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (o["ok"] as? NSNumber)?.boolValue == true,
              let arr = o["posts"] as? [[String: Any]], !arr.isEmpty else { return nil }
        let list = arr.compactMap { e -> Post? in
            guard let id = e["id"] as? String, let f = e["fields"] as? [String: Any] else { return nil }
            return Post.from(id: id, data: fsMap(f))
        }
        return list.isEmpty ? nil : list
    }

    private static let memLock = NSLock()
    private static var memRev: String? = nil
    private static var memPosts: [Post]? = nil

    static func diskPosts() -> [Post]? {
        let rev = V301.loadRev()
        memLock.lock()
        if let hit = memPosts, memRev == rev {
            memLock.unlock()
            return hit
        }
        memLock.unlock()
        guard let data = V301.loadPostsJSON(), let decoded = decodePosts(data) else { return nil }
        memLock.lock()
        memRev = rev
        memPosts = decoded
        memLock.unlock()
        return decoded
    }

    static func diskPostsAsync() async -> [Post]? {
        let rev = V301.loadRev()
        memLock.lock()
        if let hit = memPosts, memRev == rev {
            memLock.unlock()
            return hit
        }
        memLock.unlock()
        return await Task.detached(priority: .userInitiated) {
            diskPosts()
        }.value
    }

    static func allPostsOnceAsync() async -> [Post] {
        await diskPostsAsync() ?? []
    }

    static func stats() async -> Stats? {
        guard let o = await get("stats") else { return nil }
        let m = (o["membersCount"] as? NSNumber)?.intValue
        let n = (o["onlineCount"] as? NSNumber)?.intValue
        let mm = (m ?? 0) > 0 ? m : nil
        let nn = (n ?? -1) >= 0 ? n : nil
        if mm == nil && nn == nil { return nil }
        return Stats(membersCount: mm, onlineCount: nn)
    }

    /// latest approved, non-ladies posts; nil = use Firestore
    /// 3.0.2: synchronous read of already-cached posts (zero extra Firestore/network reads).
    static func allPostsOnce() -> [Post] {
        diskPosts() ?? []
    }

    static func posts(force: Bool = false) async -> [Post]? {
        if !force && localWriteRecent() { return await diskPostsAsync() }
        let saved = await diskPostsAsync()
        let rev = await V301.feedVersion()
        if !force, let saved = saved, let rev = rev, let local = V301.loadRev(), rev == local {
            return saved
        }
        guard let data = await getData("posts") else { return saved }
        let list = await Task.detached(priority: .userInitiated) { decodePosts(data) }.value
        guard let list = list else { return saved }
        V301.savePostsJSON(data, rev: rev)
        memLock.lock()
        memRev = rev
        memPosts = list
        memLock.unlock()
        return list
    }

    /// approved UAE Govt Announcements, newest added first (same order as GovRepo.map); nil = use Firestore
    static func govt() async -> [GovItem]? {
        guard let o = await get("govt-news"), let arr = o["items"] as? [[String: Any]], !arr.isEmpty else { return nil }
        let list = arr.compactMap { e -> GovItem? in
            guard let id = e["id"] as? String, let f = e["fields"] as? [String: Any] else { return nil }
            return GovItem.from(id: id, data: fsMap(f))
        }.sorted { $0.createdAt > $1.createdAt }
        return list.isEmpty ? nil : list
    }

    // MARK: Firestore REST value decoding
    static func fsMap(_ fields: [String: Any]) -> Doc {
        var out: Doc = [:]
        for (k, v) in fields { if let d = fsValue(v) { out[k] = d } }
        return out
    }

    static func fsValue(_ v: Any) -> Any? {
        guard let o = v as? [String: Any] else { return nil }
        if let s = o["stringValue"] as? String { return s }
        if let i = o["integerValue"] { return (i as? String).flatMap { Int64($0) }.map { NSNumber(value: $0) } ?? (i as? NSNumber) }
        if let d = o["doubleValue"] as? NSNumber { return d }
        if let b = o["booleanValue"] as? Bool { return b }
        if let t = o["timestampValue"] as? String { return parseTs(t) }
        if o.keys.contains("nullValue") { return nil }
        if let a = o["arrayValue"] as? [String: Any] { return ((a["values"] as? [Any]) ?? []).map { fsValue($0) ?? NSNull() } }
        if let m = o["mapValue"] as? [String: Any] { return fsMap((m["fields"] as? [String: Any]) ?? [:]) }
        if let g = o["geoPointValue"] as? [String: Any] {
            return GeoPoint(latitude: (g["latitude"] as? NSNumber)?.doubleValue ?? 0, longitude: (g["longitude"] as? NSNumber)?.doubleValue ?? 0)
        }
        return nil
    }

    static func parseTs(_ s: String) -> Timestamp? {
        // Firestore REST timestamps: 2026-12-20T02:41:20Z or with 1-9 fractional digits
        guard s.hasSuffix("Z"), s.count >= 20 else { return nil }
        let base = String(s.prefix(19))
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "UTC")
        df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        guard let d = df.date(from: base) else { return nil }
        var frac = 0.0
        if s.count > 21 {
            let f = String(s.dropFirst(20).dropLast())
            if let v = Double("0." + f) { frac = v }
        }
        return Timestamp(date: d.addingTimeInterval(frac))
    }
}

/// Same filtering as PostRepo's feed query + tidy(): approved, matching ladies flag, not expired, category, newest first.
@MainActor
func readCachePickPosts(_ all: [Post], cats: [String], ladies: Bool, limit: Int) -> [Post] {
    let all = ReadCache.applyFreshViews(all)
    let now = nowMs()
    let blocked = Graph.local205.blockedUids()
    let me = Graph.uid, admin = V270Rules.adminCache
    return all.filter { $0.status == "approved" && $0.ladiesOnly == ladies && !EventSafeguards302.isPostExpired($0, now: now) }
        .filter { cats.isEmpty || cats.contains($0.category) }
        .filter { !$0.closed && !blocked.contains($0.posterUid) && V270Rules.visible($0, me: me, admin: admin) }
        .sorted { $0.createdAt > $1.createdAt }
        .prefix(limit).map { $0 }
}

/// 2.9.3: approved UAE Govt Announcements, shared copy first (refreshed every few minutes while open); the Firestore
/// listener only when it is not available. Same `items` / `loaded` as LiveList, so the screens are unchanged.
@MainActor
final class GovCacheList: ObservableObject {
    @Published var items: [GovItem] = []
    @Published var loaded = false
    private var live: LiveList<GovItem>?
    private var bag: [AnyCancellable] = []
    private var task: Task<Void, Never>?

    init() {
        #if SCREENSHOTS
        attachLive(); return
        #endif
        task = Task { [weak self] in
            guard let self = self else { return }
            if let first = await ReadCache.govt() {
                if Task.isCancelled { return }
                self.items = first; self.loaded = true
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: ReadCache.jitterNs(ReadCache.govtRefreshNs))
                    if Task.isCancelled { return }
                    if let next = await ReadCache.govt() { self.items = next }
                }
            } else if !Task.isCancelled {
                self.attachLive()
            }
        }
    }

    private func attachLive() {
        let l = LiveList<GovItem>(Graph.gov.approvedQuery, map: GovRepo.map)
        live = l
        bag.append(l.$items.combineLatest(l.$loaded).sink { [weak self] items, loaded in
            self?.items = items; if loaded { self?.loaded = true }
        })
    }

    deinit { task?.cancel() }
}
