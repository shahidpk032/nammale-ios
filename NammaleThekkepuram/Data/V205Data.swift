import Foundation
import FirebaseAuth
import FirebaseFirestore

// Port of data/V205.kt (Android 2.0.5). Same collections, fields and batch shapes: the 2.0.5 firestore.rules check them.

// =====================================================================================
// Post engagement: Seen by, Ameen, I can help, Report, Save, Pin, Resolve, Extend, Show until
// =====================================================================================
final class EngageRepo {
    static let reasons: [(String, String)] = [("false_info", "False information"), ("spam", "Spam"),
                                              ("offensive", "Offensive"), ("other", "Other")]
    private var db: Firestore { Graph.db }
    private func post(_ id: String) -> DocumentReference { db.collection("posts").document(id) }

    /// "Seen by N": one marker doc per member + a +1 on the post, in one batch (the rules check both).
    func markSeen(_ p: Post) async {
        guard let uid = Graph.uid, p.posterUid != uid, p.status == "approved", !Graph.local205.viewed(p.id) else { return }
        Graph.local205.markViewed(p.id)
        let b = db.batch()
        b.setData(["at": FieldValue.serverTimestamp()], forDocument: post(p.id).collection("views").document(uid))
        b.updateData(["views": FieldValue.increment(Int64(1))], forDocument: post(p.id))
        if (try? await b.commit()) != nil {
            ReadCache.recordFreshViews(postId: p.id, views: p.views + 1)
        }     // already counted on another device
    }

    /// Ameen on Demise News: once per member.
    func ameen(_ p: Post) async -> Bool {
        guard let uid = Graph.uid, !Graph.local205.ameened(p.id) else { return false }
        Graph.local205.markAmeen(p.id)
        let b = db.batch()
        b.setData(["at": FieldValue.serverTimestamp()], forDocument: post(p.id).collection("ameen").document(uid))
        b.updateData(["ameen": FieldValue.increment(Int64(1))], forDocument: post(p.id))
        return (try? await b.commit()) != nil
    }

    /// Blood / Help: "I can help" (counts toward the Helper badge once the poster marks the request resolved).
    func helpingRef(_ p: Post) -> DocumentReference? { Graph.uid.map { post(p.id).collection("helpers").document($0) } }

    @MainActor
    func offerHelp(_ p: Post) async throws {
        guard let uid = Graph.uid else { return }
        try await post(p.id).collection("helpers").document(uid).setData([
            "uid": uid, "name": String(Graph.me.fullName.prefix(60)), "at": FieldValue.serverTimestamp()])
    }

    /// Report: one per member (flags/{uid}); the 3rd report hides the post for admin review.
    /// A copy also goes to reports/ so admins see the reason (same as 2.0.4).
    @MainActor
    func flag(_ p: Post, reason: String, note: String) async throws {
        guard let uid = Graph.uid else { return }
        let b = db.batch()
        b.setData(["uid": uid, "reason": reason, "note": String(note.trimmed.prefix(300)), "at": FieldValue.serverTimestamp()],
                  forDocument: post(p.id).collection("flags").document(uid))
        var m: Doc = ["flagCount": FieldValue.increment(Int64(1))]
        if p.flagCount + 1 >= 3 { m["status"] = "flagged"; m["flaggedAt"] = FieldValue.serverTimestamp() }
        b.updateData(m, forDocument: post(p.id))
        try await b.commit()
        let label = EngageRepo.reasons.first { $0.0 == reason }?.1 ?? ""
        try? await Graph.posts.report(p, reason: label + (note.isBlank ? "" : ": \(note)"))
    }

    func flagged(_ p: Post) async -> Bool {
        guard let uid = Graph.uid else { return false }
        return (try? await post(p.id).collection("flags").document(uid).getDocument().exists) ?? false
    }

    // ---- saved posts: users/{uid}/settings/saved { ids: [...] } ----
    func savedDoc() -> DocumentReference? {
        Graph.uid.map { db.collection("users").document($0).collection("settings").document("saved") }
    }

    func pullSaved() async {
        guard let d = savedDoc(), let s = try? await d.getDocument() else { return }
        Graph.local205.setSavedIds((s.data() ?? [:]).strList("ids"))
    }

    @discardableResult
    func toggleSave(_ postId: String) async -> Bool {
        guard let doc = savedDoc() else { return false }
        let now = Graph.local205.savedIds()
        let on = !now.contains(postId)
        Graph.local205.setSavedIds(on ? [postId] + now : now.filter { $0 != postId })
        try? await doc.setData(["ids": on ? FieldValue.arrayUnion([postId]) : FieldValue.arrayRemove([postId]),
                                "updatedAt": FieldValue.serverTimestamp()], merge: true)
        return on
    }

    // ---- 2.0.6 block a member: users/{uid}/settings/blocked { uids: [...], names: {uid: name} } (owner-only doc) ----
    func blockedDoc() -> DocumentReference? {
        Graph.uid.map { db.collection("users").document($0).collection("settings").document("blocked") }
    }

    /// uid -> name from the doc snapshot data; also mirrored on the phone so lists hide the members at once.
    static func blockedMap(_ d: [String: Any]) -> [String: String] {
        let names = d["names"] as? [String: Any] ?? [:]
        var out: [String: String] = [:]
        for u in d.strList("uids") { out[u] = (names[u] as? String) ?? "" }
        return out
    }

    func pullBlocked() async {
        guard let d = blockedDoc(), let s = try? await d.getDocument() else { return }
        Graph.local205.setBlocked(Self.blockedMap(s.data() ?? [:]))
    }

    /// Hides every post of the poster from this member and tells the admins (a report, like "Report this post").
    @discardableResult
    func block(_ p: Post) async -> Bool {
        guard let doc = blockedDoc(), !p.posterUid.isBlank, p.posterUid != Graph.uid else { return false }
        let name = String((p.posterName.isBlank ? "Member" : p.posterName).prefix(60))
        var m = Graph.local205.blockedNames(); m[p.posterUid] = name
        Graph.local205.setBlocked(m)
        var ok = true
        do {
            try await doc.setData(["uids": FieldValue.arrayUnion([p.posterUid]), "names": [p.posterUid: name],
                                   "updatedAt": FieldValue.serverTimestamp()], merge: true)
        } catch { ok = false }
        _ = try? await db.collection("reports").addDocument(data: [
            "postId": p.id, "postTitle": String("Member blocked: \(name)".prefix(140)),
            "reason": "Blocked by a member (post: \(p.title.prefix(80)))", "blockedUid": p.posterUid,
            "reporterUid": Graph.uid ?? "", "resolved": false, "createdAt": FieldValue.serverTimestamp(),
        ])
        return ok
    }

    func unblock(_ uid: String) async {
        guard let doc = blockedDoc() else { return }
        var m = Graph.local205.blockedNames(); m[uid] = nil
        Graph.local205.setBlocked(m)
        try? await doc.updateData(["uids": FieldValue.arrayRemove([uid]), "names.\(uid)": FieldValue.delete(),
                                   "updatedAt": FieldValue.serverTimestamp()])
    }

    func posts(_ ids: [String]) async -> [Post] {
        var out: [Post] = []
        for id in ids.prefix(60) { if let p = await Graph.posts.get(id) { out.append(p) } }
        return out
    }

    // ---- admin: one pinned post per tab (category) ----
    func pin(_ p: Post, _ on: Bool) async throws {
        let b = db.batch()
        if on {
            let others = try await db.collection("posts").whereField("category", isEqualTo: p.category)
                .whereField("pinned", isEqualTo: true).limit(to: 20).getDocuments()
            for d in others.documents where d.documentID != p.id { b.updateData(["pinned": false], forDocument: d.reference) }
        }
        b.updateData(["pinned": on, "pinnedAt": on ? FieldValue.serverTimestamp() : NSNull()], forDocument: post(p.id))
        try await b.commit()
    }

    // ---- 2.9.6 admin: pin up to 2 event posts to the Upcoming Events Home strip ----
    func pinHomeEvent(_ p: Post, _ on: Bool) async throws {
        let b = db.batch()
        if on {
            let snap = try await db.collection("posts")
                .whereField("category", isEqualTo: Cat.events.id)
                .whereField("pinnedHomeEvent", isEqualTo: true)
                .limit(to: 10).getDocuments()
            let others = snap.documents
                .filter { $0.documentID != p.id }
                .sorted { a, c in
                    let ta = (a.data()["pinnedHomeEventAt"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0
                    let tc = (c.data()["pinnedHomeEventAt"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0
                    return ta < tc
                }
            let excess = max(0, others.count - 1)
            for d in others.prefix(excess) {
                b.updateData(["pinnedHomeEvent": false, "pinnedHomeEventAt": NSNull()], forDocument: d.reference)
            }
        }
        b.updateData([
            "pinnedHomeEvent": on,
            "pinnedHomeEventAt": on ? FieldValue.serverTimestamp() : NSNull(),
        ], forDocument: post(p.id))
        try await b.commit()
    }

    /// Mark as resolved: the post stays with a "Resolved ✓" label until it expires.
    func resolve(_ p: Post) async throws {
        try await post(p.id).updateData(["resolved": true, "resolvedAt": FieldValue.serverTimestamp(),
                                         "updatedAt": FieldValue.serverTimestamp()])
    }

    /// Poster: +10 days, at most twice (30 days in all).
    func extend(_ p: Post) async throws {
        guard p.extendCount < Expiry.MAX_EXTENDS else { throw AppError("Only an admin can keep this post longer") }
        let base = max(p.expiresAt, nowMs())
        var m: Doc = ["expiresAt": tsOf(base + Expiry.DAYS * Expiry.DAY), "extendCount": p.extendCount + 1,
                      "updatedAt": FieldValue.serverTimestamp()]
        if p.status == "expired" { m["status"] = "approved" }
        try await post(p.id).updateData(m)
        Graph.local205.forgetShown([p.id])   // 2.8.5: a post that is live again is not snapped
    }

    /// Admin "Show until": a date (end of that day) or nil = No expiry.
    func setShowUntil(_ p: Post, _ untilMs: Int64?) async throws {
        let exp = untilMs ?? Expiry.NEVER_MS
        var m: Doc = ["expiresAt": tsOf(exp), "adminExpiry": true, "updatedAt": FieldValue.serverTimestamp()]
        if p.status == "expired" && exp > nowMs() { m["status"] = "approved" }
        try await post(p.id).updateData(m)
        Graph.local205.forgetShown([p.id])   // 2.8.5: a post that is live again is not snapped
    }
}

// =====================================================================================
// Welcome & house rules (config/welcome), badges, members & online, FCM tokens
// =====================================================================================
struct WelcomeText: Equatable {
    var bismillah = "Bismillahir Rahmanir Raheem"
    var title = "Welcome home, {firstName}!"
    var body = "Assalamu Alaikum, and a big, warm welcome to the Nammale Thekkepuram family. We're so happy you're here. "
        + "Wherever we live in the Emirates, we carry the warmth of Kozhikode with us: a cup of sulaimani for every guest, an open door "
        + "and a helping hand. This is our little home away from home, where we share good news, stand together in hard times and "
        + "look after one another.\n\nTo keep it a happy and peaceful place for everyone, we kindly ask you to follow these few simple rules:"
    var rules: [String] = [
        "Please be kind and respectful to everyone. Let's avoid insults, gossip and personal remarks.",
        "Kindly keep politics and religious debates out of the group, so we stay united.",
        "Please share only true information, and news or alerts from trusted sources.",
        "We request no spam, forwards or advertising without admin permission.",
        "Please respect everyone's privacy. Don't share anyone's number, photos or details without asking them first.",
        "The Ladies Only section is a safe space for our sisters. We kindly ask everyone to respect it.",
        "Help and money requests should be genuine. Admins may check them, only to protect everyone.",
        "Please keep all posts clean and suitable for the whole family.",
        "Admins may gently edit or remove posts, or members, that don't follow these rules.",
        "Let's always follow UAE laws and respect this country that welcomes us.",
    ]
    var closing = "Thank you for joining us. May Allah bless our community and keep us close, even far from home. 🤍"
    var button = "I agree and enter"
    var version = 1

    static func from(_ d: Doc?) -> WelcomeText {
        let def = WelcomeText()
        guard let d = d else { return def }
        let rules = d.strList("rules").filter { !$0.isBlank }
        return WelcomeText(bismillah: d.strOrNil("bismillah") ?? def.bismillah, title: d.strOrNil("title") ?? def.title,
                           body: d.strOrNil("body") ?? def.body, rules: rules.isEmpty ? def.rules : rules,
                           closing: d.strOrNil("closing") ?? def.closing, button: d.strOrNil("button") ?? def.button,
                           version: max(Int(d.num("version") ?? Double(def.version)), 1))
    }
}

/// Achievement badges, awarded only by the server (worker cron). Order = priority for the one badge shown.
enum Badge: String, CaseIterable {
    case creator, admin, founder, volunteer, helper, carpool, reporter, events, walker, business
    // 2.2.1 milestone badges (awarded by the Worker)
    case helpful, connector, one_year, verified, first_post
    case top_member   // 2.4.2 #90 weekly top member
    var emoji: String {
        switch self {
        case .admin: return "🛡"; case .founder: return "🌟"; case .volunteer: return "🙌"; case .helper: return "🤝"
        case .carpool: return "🚘"; case .reporter: return "📰"; case .events: return "📅"; case .walker: return "🚶"
        case .business: return "🏪"
        case .creator: return "🥇"; case .helpful: return "💜"; case .connector: return "🔗"; case .one_year: return "🎖"; case .verified: return "✅"; case .first_post: return "✍️"
        case .top_member: return "🏆"
        }
    }
    var label: String {
        switch self {
        case .admin: return "Admin"; case .founder: return "Founder Member"; case .volunteer: return "Volunteer"
        case .helper: return "Helper"; case .carpool: return "Carpool Hero"; case .reporter: return "Reporter"
        case .events: return "Event Regular"; case .walker: return "Walker"; case .business: return "Business"
        case .creator: return "1st"; case .helpful: return "Helpful Member"; case .connector: return "Community Connector"
        case .one_year: return "1 Year Member"; case .verified: return "Verified Member"; case .first_post: return "First Post"
        case .top_member: return "Top Member"
        }
    }
    var how: String {
        switch self {
        case .admin: return "FCB Dubai admin"; case .founder: return "One of the first 100 members"
        case .volunteer: return "Signed up to volunteer 3 times"; case .helper: return "Answered blood or help requests"
        case .carpool: return "Offered 5 rides"; case .reporter: return "3 approved news posts"
        case .events: return "Attended 5 events"; case .walker: return "Hits the daily step goal regularly"
        case .business: return "Has an approved business listing"
        case .creator: return "First member of NAMMALE THEKKEPURAM"; case .helpful: return "Offered help on 3 posts"
        case .connector: return "Invited 3 members who joined"; case .one_year: return "One year in the community"
        case .verified: return "Approved and agreed to the house rules"; case .first_post: return "Shared a first post"
        case .top_member: return "Picked as the weekly top member"
        }
    }
    static func of(_ k: String?) -> Badge? { Badge(rawValue: k ?? "") }
}

final class CommunityRepo {
    private var db: Firestore { Graph.db }

    /// server clock minus this phone's clock, in ms (0 until measured), so Android and iPhone use the same 5-minute window
    private(set) var serverOffsetMs: Int64 = 0
    private var serverOffsetKnown = false

    /// lastActive (+ appVersion/platform, same write), written at most every 3 minutes while the app is open.
    func ping(force: Bool = false) async {
        guard let uid = Graph.uid else { return }
        let now = nowMs()
        // until the server-time offset is known, write even inside the 3-minute throttle (once per app start)
        if !force && serverOffsetKnown && now - Graph.local205.lastPresenceMs < 5 * 60_000 { return }
        Graph.local205.lastPresenceMs = now
        let ref = db.collection("presence").document(uid)
        do { try await ref.setData(["lastActive": FieldValue.serverTimestamp(), "appVersion": (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""), "platform": "ios"]) } catch { return }
        // read our own lastActive back from the server: it is the server's clock at the write.
        // 2.9.2 Firestore reads: only until the offset is known (once per app start), not on every 3-minute ping.
        if !serverOffsetKnown, let snap = try? await ref.getDocument(source: .server),
           let ts = snap.get("lastActive") as? Timestamp {
            serverOffsetMs = Int64(ts.dateValue().timeIntervalSince1970 * 1000) - nowMs()
            serverOffsetKnown = true
        }
    }

    /// members active in the last 5 minutes (aggregate count query)
    func onlineCount() async -> Int? {
        if let n = await ReadCache.stats()?.onlineCount { return n }   // 2.9.3 shared copy first
        let q = db.collection("presence").whereField("lastActive", isGreaterThan: tsOf(nowMs() + serverOffsetMs - 10 * 60_000))
        guard let s = try? await q.count.getAggregation(source: .server) else { return nil }
        return s.count.intValue
    }

    private var cachedMembersCount: Int? = nil
    private var cachedMembersAt: Int64 = 0
    @MainActor func invalidateMembersCount() { cachedMembersAt = 0 }

    /// approved members: stats/members.count (cached 10 min in memory to cut Firestore reads); admins fall back to count query
    @MainActor
    func membersCount() async -> Int? {
        let now = nowMs()
        if let c = cachedMembersCount, now - cachedMembersAt < 60_000 { return c }
        if let v = await ReadCache.stats()?.membersCount { cachedMembersCount = v; cachedMembersAt = now; return v }   // 2.9.3 shared copy first
        if let s = try? await db.document("stats/members").getDocument(), let n = s.data()?.num("count"), n > 0 {
            let v = Int(n); cachedMembersCount = v; cachedMembersAt = now; return v
        }
        guard Graph.isAdmin else { return nil }
        let q = db.collection("users").whereField("status", isEqualTo: "approved")
        if let v = (try? await q.count.getAggregation(source: .server))?.count.intValue {
            cachedMembersCount = v; cachedMembersAt = now; return v
        }
        return nil
    }

    /// uid -> top badge key (stats/badges.top)
    func badgeTops() async -> [String: String] {
        guard let s = try? await db.document("stats/badges").getDocument() else { return [:] }
        var out: [String: String] = [:]
        for (k, v) in (s.data() ?? [:]).sub("top") { if let b = v as? String { out[k] = b } }
        return out
    }

    func badgesOf(_ uid: String) async -> [Badge] {
        guard let s = try? await db.collection("badges").document(uid).getDocument() else { return [] }
        let all = (s.data() ?? [:]).strList("all").compactMap { Badge.of($0) }
        return Badge.allCases.filter { all.contains($0) }
    }

    // ---- welcome & house rules (config/welcome, editable by admins) ----
    var welcomeRef: DocumentReference { db.document("config/welcome") }

    func agreeRules(_ version: Int) async throws {
        guard let uid = Graph.uid else { return }
        try await db.collection("users").document(uid).updateData([
            "rulesAgreedAt": FieldValue.serverTimestamp(), "rulesVersion": NSNumber(value: Int64(version)),
        ])
    }

    /// fcmTokens/{uid} = { email, tokens[], updatedAt }: lets the server alert one admin's devices. Owner write only.
    func saveToken(_ token: String) async {
        guard let u = Graph.auth.currentUser else { return }
        try? await db.collection("fcmTokens").document(u.uid).setData([
            "email": (u.email ?? "").lowercased(), "tokens": FieldValue.arrayUnion([token]),
            "updatedAt": FieldValue.serverTimestamp(),
        ], merge: true)
    }

    func deleteMine() async {
        guard let uid = Graph.uid else { return }
        try? await db.collection("presence").document(uid).delete()
        try? await db.collection("fcmTokens").document(uid).delete()
        try? await db.collection("walkers").document(uid).delete()
    }
}

// =====================================================================================
// Volunteer: volunteerNeeds/{id} + signups/{uid}
// =====================================================================================
struct VolunteerNeed: Identifiable, Equatable {
    var id = "", title = "", type = "event"
    var startAt: Int64 = 0
    var place = ""
    var slots = 0, count = 0
    var notes = ""
    var createdAt: Int64 = 0
    var createdByName = ""
    var createdBy = ""   // 2.8.1: Home shows only member-made items
    var full: Bool { slots > 0 && count >= slots }
    var typeLabel: String { VolunteerRepo.types.first { $0.0 == type }?.1 ?? "Other" }

    static func from(id: String, data d: Doc?) -> VolunteerNeed? {
        guard let d = d else { return nil }
        return VolunteerNeed(id: id, title: d.str("title"), type: d.strOrNil("type") ?? "other", startAt: d.ms("startAt"),
                             place: d.str("place"), slots: Int(d.num("slots") ?? 0), count: Int(d.num("count") ?? 0),
                             notes: d.str("notes"), createdAt: d.ms("createdAt"), createdByName: d.str("createdByName"),
                       createdBy: d.str("createdBy"))
    }
}

struct VolunteerSignup: Identifiable { var uid = "", name = "", phone = ""; var at: Int64 = 0; var id: String { uid } }

final class VolunteerRepo {
    static let types: [(String, String)] = [("event", "Event"), ("iftar", "Iftar distribution"),
                                            ("hospital", "Hospital visit"), ("other", "Other")]
    private var db: Firestore { Graph.db }
    private var col: CollectionReference { db.collection("volunteerNeeds") }

    /// upcoming needs (and those of the last 2 days)
    var needsQuery: Query {
        col.whereField("startAt", isGreaterThan: tsOf(nowMs() - 2 * Expiry.DAY)).order(by: "startAt").limit(to: 50)
    }
    /// 19 Dec 2026 (Mohamed): newest posted volunteer need first (was ordered by start date).
    static func map(_ s: QuerySnapshot) -> [VolunteerNeed] { s.documents.compactMap { VolunteerNeed.from(id: $0.documentID, data: $0.data()) }.sorted { $0.createdAt > $1.createdAt } }

    func createdSince(_ ms: Int64) async -> [VolunteerNeed] {
        guard let s = try? await col.whereField("createdAt", isGreaterThan: tsOf(ms)).order(by: "createdAt").limit(to: 10).getDocuments()
        else { return [] }
        return VolunteerRepo.map(s)
    }

    @MainActor
    func create(_ n: VolunteerNeed) async throws {
        _ = try await col.addDocument(data: [
            "title": String(n.title.trimmed.prefix(120)), "type": n.type, "startAt": tsOf(n.startAt),
            "place": String(n.place.trimmed.prefix(120)), "slots": NSNumber(value: Int64(n.slots)), "count": NSNumber(value: Int64(0)),
            "notes": String(n.notes.trimmed.prefix(500)), "createdBy": Graph.uid ?? "", "createdByName": Graph.me.fullName,
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    func delete(_ n: VolunteerNeed) async throws { try await col.document(n.id).delete() }

    func mineRef(_ needId: String) -> DocumentReference? { Graph.uid.map { col.document(needId).collection("signups").document($0) } }

    @MainActor
    func signUp(_ n: VolunteerNeed) async throws {
        guard let uid = Graph.uid else { return }
        let b = db.batch()
        b.setData(["uid": uid, "name": Graph.me.fullName, "phone": Graph.me.phone, "at": FieldValue.serverTimestamp()],
                  forDocument: col.document(n.id).collection("signups").document(uid))
        b.updateData(["count": FieldValue.increment(Int64(1))], forDocument: col.document(n.id))
        try await b.commit()
    }

    func withdraw(_ n: VolunteerNeed) async throws {
        guard let uid = Graph.uid else { return }
        let b = db.batch()
        b.deleteDocument(col.document(n.id).collection("signups").document(uid))
        b.updateData(["count": FieldValue.increment(Int64(-1))], forDocument: col.document(n.id))
        try await b.commit()
    }

    /// admins only (rules)
    func signupsQuery(_ needId: String) -> Query { col.document(needId).collection("signups").order(by: "at").limit(to: 300) }
    static func mapSignups(_ s: QuerySnapshot) -> [VolunteerSignup] {
        s.documents.map { d in let m = d.data(); return VolunteerSignup(uid: d.documentID, name: m.str("name"), phone: m.str("phone"), at: m.ms("at")) }
    }
}

// =====================================================================================
// Walkers: walkers/{uid} (opt-in daily totals) + walkGroups/{id}
// =====================================================================================
struct WalkerRow: Identifiable { var uid = "", name = ""; var weekTotal = 0; var id: String { uid } }

struct WalkGroup: Identifiable, Equatable {
    var id = "", park = ""
    var time: Int64 = 0
    var ladiesOnly = false
    var note = "", createdBy = "", createdByName = ""
    var members: [String] = []
    // 2.3.0 #52 challenge group
    var name = ""
    var daily = 0, milestone = 0
    var createdAt: Int64 = 0

    static func from(id: String, data d: Doc?) -> WalkGroup? {
        guard let d = d else { return nil }
        return WalkGroup(id: id, park: d.str("park"), time: d.ms("time"), ladiesOnly: d.bool("ladiesOnly"), note: d.str("note"),
                         createdBy: d.str("createdBy"), createdByName: d.str("createdByName"), members: d.strList("members"),
                         name: d.str("name"), daily: Int((d["daily"] as? NSNumber)?.intValue ?? 0), milestone: Int((d["milestone"] as? NSNumber)?.intValue ?? 0),
                         createdAt: d.ms("createdAt"))
    }
}

final class WalkersRepo {
    private var db: Firestore { Graph.db }

    private static var cal: Calendar {
        var c = Calendar(identifier: .gregorian); c.firstWeekday = 2; c.minimumDaysInFirstWeek = 4; c.timeZone = .current; return c
    }
    static func dayKey(_ ms: Int64 = nowMs()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"; return f.string(from: dateOf(ms))
    }
    /// ISO-like week key, e.g. "2026-W50" (weeks start on Monday)
    static func weekKey(_ ms: Int64 = nowMs()) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: dateOf(ms))
        return String(format: "%d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }
    /// the 7 day keys of this week, Monday first
    static func weekDays(_ ms: Int64 = nowMs()) -> [String] {
        let c = cal
        let start = c.dateInterval(of: .weekOfYear, for: dateOf(ms))?.start ?? dateOf(ms)
        return (0..<7).map { i in dayKey(Int64(c.date(byAdding: .day, value: i, to: start)!.timeIntervalSince1970 * 1000)) }
    }

    /// Uploads only daily totals of the last 14 days (opt-in).
    @MainActor
    func upload(_ days: [String: Int], goal: Int) async throws {
        guard let uid = Graph.uid else { return }
        var keep: [String: NSNumber] = [:]
        for k in days.keys.sorted().suffix(14) { keep[k] = NSNumber(value: Int64(min(max(days[k] ?? 0, 0), 100_000))) }
        let week = WalkersRepo.weekDays().reduce(0) { $0 + min(max(days[$1] ?? 0, 0), 100_000) }
        try await db.collection("walkers").document(uid).setData([
            "name": Graph.me.fullName, "days": keep, "weekKey": WalkersRepo.weekKey(), "weekTotal": NSNumber(value: Int64(week)),
            "goal": NSNumber(value: Int64(min(max(goal, 1000), 50_000))), "updatedAt": FieldValue.serverTimestamp(),
        ])
    }

    func optOut() async { if let uid = Graph.uid { try? await db.collection("walkers").document(uid).delete() } }

    var leaderboardQuery: Query {
        db.collection("walkers").whereField("weekKey", isEqualTo: WalkersRepo.weekKey())
            .order(by: "weekTotal", descending: true).limit(to: 20)
    }
    static func mapRows(_ s: QuerySnapshot) -> [WalkerRow] {
        s.documents.map { d in let m = d.data(); return WalkerRow(uid: d.documentID, name: m.str("name"), weekTotal: Int(m.num("weekTotal") ?? 0)) }
    }

    func groupsQuery(ladies: Bool) -> Query {
        db.collection("walkGroups").whereField("ladiesOnly", isEqualTo: ladies)
            .whereField("time", isGreaterThan: tsOf(nowMs() - 3 * 3_600_000)).order(by: "time").limit(to: 30)
    }
    static func mapGroups(_ s: QuerySnapshot) -> [WalkGroup] { s.documents.compactMap { WalkGroup.from(id: $0.documentID, data: $0.data()) } }

    @MainActor
    func createGroup(_ g: WalkGroup) async throws {
        guard let uid = Graph.uid else { return }
        var m: [String: Any] = [
            "park": String(g.park.trimmed.prefix(80)), "time": tsOf(g.time), "ladiesOnly": g.ladiesOnly,
            "note": String(g.note.trimmed.prefix(300)), "createdBy": uid, "createdByName": Graph.me.fullName,
            "members": [uid], "createdAt": FieldValue.serverTimestamp(),
        ]
        if !g.name.trimmed.isEmpty { m["name"] = String(g.name.trimmed.prefix(60)) }
        if g.daily > 0 { m["daily"] = g.daily }
        if g.milestone > 0 { m["milestone"] = g.milestone }
        if g.park.trimmed.isEmpty { m.removeValue(forKey: "park"); m["anytime"] = true }
        let ref = try await db.collection("walkGroups").addDocument(data: m)
        V230Api.walkNotify(ref.documentID)   // 2.3.0 #52: Interested walkers only
    }

    func join(_ g: WalkGroup, _ on: Bool) async throws {
        guard let uid = Graph.uid else { return }
        try await db.collection("walkGroups").document(g.id)
            .updateData(["members": on ? FieldValue.arrayUnion([uid]) : FieldValue.arrayRemove([uid])])
    }

    func deleteGroup(_ g: WalkGroup) async throws { try await db.collection("walkGroups").document(g.id).delete() }
}

// =====================================================================================
// UAE Govt Announcements: govNews/{id}. Auto items from the worker; member items pending until approved.
// =====================================================================================
struct GovItem: Identifiable, Equatable {
    var id = "", title = "", source = "", url = "", summary = ""
    var publishedAt: Int64 = 0
    var status = "approved"
    var auto = true
    var submittedByName = ""
    var createdAt: Int64 = 0   // 19 Dec 2026: when the item was added to the app (sorting only; the card still shows publishedAt)

    static func from(id: String, data d: Doc?) -> GovItem? {
        guard let d = d else { return nil }
        let pub = d.ms("publishedAt")
        return GovItem(id: id, title: d.str("title"), source: d.str("source"), url: d.str("url"), summary: d.str("summary"),
                       publishedAt: pub > 0 ? pub : d.ms("createdAt"), status: d.strOrNil("status") ?? "approved",
                       auto: d.bool("auto"), submittedByName: d.str("submittedByName"),
                       createdAt: d.ms("createdAt") > 0 ? d.ms("createdAt") : pub)
    }
}

final class GovRepo {
    private var db: Firestore { Graph.db }
    private var col: CollectionReference { db.collection("govNews") }

    var approvedQuery: Query { col.whereField("status", isEqualTo: "approved").order(by: "publishedAt", descending: true).limit(to: 80) }
    var pendingQuery: Query { col.whereField("status", isEqualTo: "pending").limit(to: 50) }
    func minePendingQuery() -> Query? {
        Graph.uid.map { col.whereField("submittedBy", isEqualTo: $0).whereField("status", isEqualTo: "pending").limit(to: 20) }
    }
    /// 19 Dec 2026 (Mohamed): newest added first (createdAt), whatever the article's publish date.
    static func map(_ s: QuerySnapshot) -> [GovItem] { s.documents.compactMap { GovItem.from(id: $0.documentID, data: $0.data()) }.sorted { $0.createdAt > $1.createdAt } }

    func approvedSince(_ ms: Int64) async -> [GovItem] {
        guard let s = try? await col.whereField("status", isEqualTo: "approved").whereField("publishedAt", isGreaterThan: tsOf(ms))
            .order(by: "publishedAt").limit(to: 20).getDocuments() else { return [] }
        return GovRepo.map(s)
    }

    @MainActor
    func submit(title: String, source: String, url: String, summary: String) async throws {
        _ = try await col.addDocument(data: [
            "title": String(title.trimmed.prefix(200)), "source": String(source.trimmed.prefix(80)),
            "url": String(url.trimmed.prefix(500)), "summary": String(summary.trimmed.prefix(1000)),
            "status": "pending", "auto": false, "submittedBy": Graph.uid ?? "", "submittedByName": Graph.me.fullName,
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    func approve(_ g: GovItem) async throws {
        try await col.document(g.id).updateData(["status": "approved", "publishedAt": FieldValue.serverTimestamp()])
    }
    func reject(_ g: GovItem) async throws { try await col.document(g.id).updateData(["status": "rejected"]) }
}
