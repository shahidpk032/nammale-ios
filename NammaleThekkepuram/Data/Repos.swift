import Foundation
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

// Port of data/Repos.kt. Same queries, same fields, same rules-driven behaviour.

private let DAY: Int64 = 86_400_000

struct AppError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

extension QuerySnapshot {
    func posts() -> [Post] { documents.compactMap { Post.from(id: $0.documentID, data: $0.data()) } }
    func users() -> [UserProfile] { documents.compactMap { UserProfile.from(id: $0.documentID, data: $0.data()) } }
    func invites() -> [Invite] { documents.compactMap { Invite.from(id: $0.documentID, data: $0.data()) } }
}

private extension Array where Element == Post {
    /// 2.0.6: posts of members this member blocked are hidden.
    func tidy() -> [Post] {
        let blocked = Graph.local205.blockedUids()
        return filter { !$0.closed && !blocked.contains($0.posterUid) }.sorted { $0.createdAt > $1.createdAt }
    }
}

// =====================================================================================
// Users, onboarding, business directory, feedback, account deletion
// =====================================================================================
final class UserRepo {
    private var db: Firestore { Graph.db }

    /// First submit of the mandatory profile: status = pending, invitedBy copied from the invite (if any).
    func submitOnboarding(_ p: UserProfile) async throws {
        guard let u = Graph.auth.currentUser else { throw AppError("Not signed in") }
        let email = (u.email ?? "").lowercased()
        var invite: Invite? = nil
        if !email.isEmpty, let s = try? await db.collection("invites").document(email).getDocument(), s.exists {
            invite = Invite.from(id: s.documentID, data: s.data())
        }
        var q = p; q.email = email
        var data = q.ownerFields()
        data["status"] = "pending"
        data["blocked"] = false
        data["verifiedParent"] = false
        data["createdAt"] = FieldValue.serverTimestamp()
        if let inv = invite, !inv.invitedBy.isBlank {
            data["invitedBy"] = inv.invitedBy
            data["invitedByName"] = inv.invitedByName
        }
        try await db.collection("users").document(u.uid).setData(data)
        if invite != nil {
            try? await db.collection("invites").document(email).updateData([
                "status": "joined", "joinedUid": u.uid, "joinedAt": FieldValue.serverTimestamp(),
            ])
        }
        Graph.local.pendingInviteEmail = ""
    }

    /// Later edits from Settings. Admin-only fields are never sent.
    func updateProfile(_ p: UserProfile) async throws {
        guard let uid = Graph.uid else { return }
        try await db.collection("users").document(uid).updateData(p.ownerFields())
        var q = p; q.uid = uid
        await syncDirectory(q)
    }

    /// Public projection for business-type search. Written only for members who run a business.
    func syncDirectory(_ p: UserProfile) async {
        guard let uid = Graph.uid else { return }
        let dir = db.collection("businessDirectory").document(uid)
        let contact = db.collection("businessContact").document(uid)
        do {
            if p.hasBusiness && !p.businessName.isBlank {
                try await dir.setData([
                    "displayName": p.fullName, "businessName": p.businessName,
                    "businessType": p.businessType, "emirate": p.emirate, "area": p.area,
                ])
                try await contact.setData(["phone": p.phone])
            } else {
                try await dir.delete(); try await contact.delete()
            }
        } catch { print("NT syncDirectory: \(error.localizedDescription)") }
    }

    func directoryQuery(type: String?) -> Query {
        var q: Query = db.collection("businessDirectory")
        if let t = type, !t.isBlank { q = q.whereField("businessType", isEqualTo: t) }
        return q.limit(to: 300)
    }

    /// One document at a time (rules allow get, not list). The number is used for the buttons, never shown.
    func businessPhone(_ uid: String) async -> String {
        (try? await db.collection("businessContact").document(uid).getDocument().data()?["phone"] as? String) ?? ""
    }

    @MainActor
    func sendFeedback(_ text: String, anonymous: Bool) async throws {
        var data: Doc = ["text": text.trimmed, "anonymous": anonymous, "createdAt": FieldValue.serverTimestamp()]
        if !anonymous {            // the uid is stored only when the member chose to send with their name
            data["senderUid"] = Graph.uid ?? ""
            data["senderName"] = Graph.me.fullName
        }
        _ = try await db.collection("feedback").addDocument(data: data)
    }

    func saveNotificationSettings() async {
        guard let uid = Graph.uid else { return }
        try? await db.collection("users").document(uid).collection("settings").document("notifications")
            .setData(Graph.local.allNotif())
    }

    func pullNotificationSettings() async {
        guard let uid = Graph.uid,
              let s = try? await db.collection("users").document(uid).collection("settings").document("notifications").getDocument()
        else { return }
        for (k, v) in s.data() ?? [:] { if let b = v as? Bool { Graph.local.setNotif(k, b) } }
    }

    /// Deletes the member's posts, directory entries, settings, profile and finally the auth user.
    func deleteAccount() async throws {
        guard let u = Graph.auth.currentUser else { return }
        let uid = u.uid
        let mine = try await db.collection("posts").whereField("posterUid", isEqualTo: uid).getDocuments()
        let docs = mine.documents
        var i = 0
        while i < docs.count {
            let b = db.batch()
            for d in docs[i..<min(i + 200, docs.count)] {
                b.deleteDocument(d.reference)
                b.deleteDocument(db.collection("postPhotos").document(d.documentID))
            }
            try await b.commit()
            i += 200
        }
        try? await db.collection("businessDirectory").document(uid).delete()
        try? await db.collection("businessContact").document(uid).delete()
        if let alerts = try? await db.collection("users").document(uid).collection("rateAlerts").getDocuments() {
            for d in alerts.documents { try? await d.reference.delete() }
        }
        // 2.0.4: flight alerts and event registrations
        await Graph.flights.deleteAllAlerts()
        await Graph.events.deleteMine()
        // 2.0.5: presence, push tokens, walkers leaderboard entry, saved posts
        await Graph.community.deleteMine()
        try? await db.collection("users").document(uid).collection("settings").document("saved").delete()
        try? await db.collection("users").document(uid).collection("settings").document("blocked").delete()
        try? await db.collection("users").document(uid).collection("settings").document("notifications").delete()
        // 2.1.0: an approved member's own deletion takes 1 off the live member count, in the same batch
        let userRef = db.collection("users").document(uid)
        var batched = false
        let wasApproved = await MainActor.run { Graph.me.uid == uid && Graph.me.status == "approved" }
        if wasApproved {
            let b = db.batch()
            b.deleteDocument(userRef)
            b.updateData(["count": FieldValue.increment(Int64(-1))], forDocument: db.document("stats/members"))
            batched = (try? await b.commit()) != nil
        }
        if !batched { try await userRef.delete() }
        try await u.delete()      // may throw "recent login required": the UI asks the member to sign in again
        try? Graph.auth.signOut()
    }
}

// =====================================================================================
// Posts
// =====================================================================================
final class PostRepo {
    private var db: Firestore { Graph.db }
    private var col: CollectionReference { db.collection("posts") }

    /// Approved, non-expired posts of the given categories (all general categories when empty).
    func feedQuery(_ cats: [String], ladies: Bool = false, limit: Int = 200) -> Query {
        var q: Query = col.whereField("status", isEqualTo: "approved").whereField("ladiesOnly", isEqualTo: ladies)
        if cats.count == 1 { q = q.whereField("category", isEqualTo: cats[0]) }
        else if !cats.isEmpty { q = q.whereField("category", in: cats) }
        return q.whereField("expiresAt", isGreaterThan: Timestamp(date: Date())).limit(to: limit)
    }

    static func mapFeed(_ s: QuerySnapshot) -> [Post] { s.posts().tidy() }

    func feedOnce(_ cats: [String], ladies: Bool = false, limit: Int = 200) async throws -> [Post] {
        try await feedQuery(cats, ladies: ladies, limit: limit).getDocuments().posts().tidy()
    }

    /// Posts approved after `sinceMs`; one small query used by the alert and digest checks.
    func approvedSince(_ sinceMs: Int64, ladies: Bool) async throws -> [Post] {
        try await col.whereField("status", isEqualTo: "approved").whereField("ladiesOnly", isEqualTo: ladies)
            .whereField("approvedAt", isGreaterThan: tsOf(sinceMs)).order(by: "approvedAt").limit(to: 50)
            .getDocuments().posts()
    }

    func mineQuery() -> Query? {
        guard let uid = Graph.uid else { return nil }
        return col.whereField("posterUid", isEqualTo: uid).order(by: "createdAt", descending: true).limit(to: 100)
    }

    func mineOnce() async throws -> [Post] {
        guard let q = mineQuery() else { return [] }
        return try await q.getDocuments().posts()
    }

    func doc(_ id: String) -> DocumentReference { col.document(id) }

    func get(_ id: String) async -> Post? {
        guard let s = try? await col.document(id).getDocument(), s.exists else { return nil }
        return Post.from(id: s.documentID, data: s.data())
    }

    func photoBytes(_ postId: String) async -> Data? {
        guard let b64 = try? await db.collection("postPhotos").document(postId).getDocument().data()?["b64"] as? String
        else { return nil }
        return Data(base64Encoded: b64, options: .ignoreUnknownCharacters)
    }

    /// 2.0.5: every post lasts 10 days (Demise News too). Events stay until the day after the event date.
    func expiryFor(_ cat: Cat, dateMs: Int64?) -> Int64 {
        let now = nowMs()
        let ten = now + Expiry.DAYS * DAY
        if cat == .events, let d = dateMs { return max(d + DAY, now + DAY) }                     // event date + 1
        if cat == .ladiesDiscount, let d = dateMs { return min(max(d + DAY, now + DAY), ten) }   // validity, max 10 days
        return ten
    }

    /// 2.0.5: true when this post can go live at once (general post, poster not flagged needsApproval).
    @MainActor
    func publishesInstantly(_ p: Post) -> Bool {
        Approval.instant(p.cat, priority: p.priority, moneyHelp: (p.x["moneyHelp"] as? Bool) != false,
                         needsApproval: Graph.me.needsApproval, aiFlagged: p.aiFlagged, admin: Graph.isAdmin)
    }

    private func contentMap(_ p: Post) -> Doc {
        var m: Doc = [
            "category": p.category, "title": String(p.title.trimmed.prefix(140)),
            "description": String(p.description.trimmed.prefix(4000)), "area": String(p.area.trimmed.prefix(80)),
            "emirate": p.emirate, "priority": p.cat == .demise ? "urgent" : p.priority,
            "contactPhone": p.contactPhone, "ladiesOnly": p.cat.ladiesOnly,
            "expiresAt": tsOf(p.expiresAt), "audience": p.audience,
            "aiFlagged": p.aiFlagged,
            "aiFlags": ["duplicateOf": p.aiDuplicateOf, "spamScore": p.aiSpamScore],
        ]
        if let la = p.lat, let ln = p.lng { m["location"] = ["lat": la, "lng": ln] } else { m["location"] = NSNull() }
        for (k, v) in p.x where Post.categoryKeys.contains(k) && !(v is NSNull) { m[k] = v }
        return m
    }

    /// 2.0.5: general posts publish at once; important posts (and repeat offenders) wait for an admin. Returns the new id.
    @MainActor
    func create(_ p: Post, photo: Data?) async throws -> String {
        guard let uid = Graph.uid else { throw AppError("Not signed in") }
        let ref = col.document()
        var data = contentMap(p)
        data["posterUid"] = uid
        data["posterName"] = Graph.me.fullName
        let instant = publishesInstantly(p)
        data["status"] = instant ? "approved" : "pending"
        if instant { data["approvedAt"] = FieldValue.serverTimestamp() }
        data["important"] = false
        data["closed"] = false
        data["createdAt"] = FieldValue.serverTimestamp()
        data["photoUrl"] = ""
        data["inlinePhoto"] = false
        let batch = db.batch()
        await attachPhoto(ref.documentID, ladies: p.cat.ladiesOnly, photo: photo, data: &data, batch: batch)
        batch.setData(data, forDocument: ref)
        try await batch.commit()
        return ref.documentID
    }

    /// Editing: a live general post stays live (keeping its end date); otherwise it goes back to admin approval.
    @MainActor
    func update(_ p: Post, photo: Data?, before: Post? = nil) async throws {
        var data = contentMap(p)
        let stayLive = before?.status == "approved" && publishesInstantly(p)
        data["status"] = stayLive ? "approved" : "pending"
        if stayLive, p.cat != .events, let b = before { data["expiresAt"] = tsOf(b.expiresAt) }
        data["updatedAt"] = FieldValue.serverTimestamp()
        let batch = db.batch()
        if photo != nil { await attachPhoto(p.id, ladies: p.cat.ladiesOnly, photo: photo, data: &data, batch: batch) }
        batch.updateData(data, forDocument: col.document(p.id))
        try await batch.commit()
    }

    @MainActor
    private func attachPhoto(_ postId: String, ladies: Bool, photo: Data?, data: inout Doc, batch: WriteBatch) async {
        guard let photo = photo, let uid = Graph.uid else { return }
        if Graph.config.useStorage {
            let ref = Storage.storage().reference().child("posts/\(uid)/\(postId).jpg")
            if (try? await ref.putDataAsync(photo)) != nil, let url = try? await ref.downloadURL() {
                data["photoUrl"] = url.absoluteString
                data["inlinePhoto"] = false
                return
            }
        }
        // Spark fallback: compressed photo stored inline, in its own document
        batch.setData([
            "posterUid": uid, "ladiesOnly": ladies, "b64": photo.base64EncodedString(),
        ], forDocument: db.collection("postPhotos").document(postId))
        data["inlinePhoto"] = true
        data["photoUrl"] = ""
    }

    /// Mark filled / resolved / closed: the post leaves the feed at once.
    func close(_ p: Post) async throws {
        var m: Doc = ["closed": true, "expiresAt": Timestamp(date: Date()), "updatedAt": FieldValue.serverTimestamp()]
        if p.cat == .rooms { m["filled"] = true }
        try await col.document(p.id).updateData(m)
    }

    func delete(_ p: Post) async throws {
        let b = db.batch()
        b.deleteDocument(col.document(p.id))
        b.deleteDocument(db.collection("postPhotos").document(p.id))
        try await b.commit()
    }

    func report(_ p: Post, reason: String) async throws {
        _ = try await db.collection("reports").addDocument(data: [
            "postId": p.id, "postTitle": String(p.title.prefix(140)), "reason": String(reason.trimmed.prefix(500)),
            "reporterUid": Graph.uid ?? "", "resolved": false, "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    /// The poster's own recent posts, for the duplicate check (last 7 days).
    func recentMine() async -> [Post] {
        ((try? await mineOnce()) ?? []).filter { $0.createdAt > nowMs() - 7 * DAY || $0.createdAt == 0 }
    }
}

// =====================================================================================
// Invites by email (+ WhatsApp fallback when the Spark email quota is used up)
// =====================================================================================
enum InviteResult {
    case emailSent
    /// Invite saved, but the daily email-link quota (5 on Spark) is used up: offer WhatsApp.
    case quotaExceeded
    case saved(String)
    case failed(String)
}

final class InviteRepo {
    private var db: Firestore { Graph.db }

    func actionCodeSettings(email: String, byUid: String) -> ActionCodeSettings {
        let s = ActionCodeSettings()
        s.url = URL(string: Links.invite(email: email, byUid: byUid))
        s.handleCodeInApp = true
        s.setAndroidPackageName("com.mythekkepuram.app", installIfNotAvailable: true, minimumVersion: "24")
        s.setIOSBundleID("com.mythekkepuram.app")
        s.linkDomain = Links.linkDomain       // Firebase Hosting link domain (Dynamic Links are shut down)
        return s
    }

    static func isValidEmail(_ e: String) -> Bool {
        e.range(of: #"^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#, options: .regularExpression) != nil
    }

    @MainActor
    func send(_ rawEmail: String, sendEmail: Bool = true) async -> InviteResult {
        guard let uid = Graph.uid else { return .failed("Not signed in") }
        let email = rawEmail.trimmed.lowercased()
        if !InviteRepo.isValidEmail(email) { return .failed("Enter a valid email") }
        let ref = db.collection("invites").document(email)
        let existing = try? await ref.getDocument()
        if existing == nil || !(existing!.exists) {
            do {
                try await ref.setData([
                    "email": email, "invitedBy": uid, "invitedByName": Graph.me.fullName,
                    "createdAt": FieldValue.serverTimestamp(), "status": "sent",
                ])
            } catch {
                // a failure here normally means somebody else already invited this email
                return .failed("This email has already been invited")
            }
        }
        if !sendEmail { return .quotaExceeded }
        do {
            try await Graph.auth.sendSignInLink(toEmail: email, actionCodeSettings: actionCodeSettings(email: email, byUid: uid))
            Graph.local.lastInviteSentEmail = email
            return .emailSent
        } catch {
            let ns = error as NSError
            let code = AuthErrorCode(rawValue: ns.code)
            let msg = "\(ns.code) \(ns.localizedDescription) \(ns.userInfo)"
            print("NT invite email failed: \(ns.code)")
            if code == .quotaExceeded || code == .tooManyRequests || isQuota(msg) { return .quotaExceeded }
            return .saved("The invite is saved, but the email could not be sent (\(ns.code)).")
        }
    }

    private func isQuota(_ m: String) -> Bool {
        let t = m.uppercased()
        return t.contains("QUOTA") || t.contains("TOO_MANY") || t.contains("TOO-MANY") || t.contains("TOO MANY") || t.contains("RESOURCE_EXHAUSTED")
    }

    func mineQuery() -> Query? {
        guard let uid = Graph.uid else { return nil }
        return db.collection("invites").whereField("invitedBy", isEqualTo: uid)
            .order(by: "createdAt", descending: true).limit(to: 200)
    }

    func whatsAppText(_ email: String) -> String {
        let uid = Graph.uid ?? ""
        return "Assalamu Alaikum. You are invited to NAMMALE THEKKEPURAM, the community app for Thekkepuram people in the UAE " +
            "(initiated by FCB Dubai).\n\nOpen: \(Links.invite(email: email, byUid: uid))\nGet the app: \(Links.storeLinks)\n\n" +
            "Sign in with Google using \(email). FCB Dubai admins approve new members."
    }
}

// =====================================================================================
// Live rates (gold, petrol, INR) and personal price alerts
// =====================================================================================
/// Pluggable provider so a real gold / petrol feed can be added later without touching the UI.
protocol RateSource {
    var type: String { get }
    /// main value plus named values, or nil when the source has nothing new
    func fetch() async -> (Double, [String: Double])?
}

/// INR per 1 AED from a free, no-key API.
struct InrRateSource: RateSource {
    let type = "inr"
    func fetch() async -> (Double, [String: Double])? {
        guard let url = URL(string: "https://open.er-api.com/v6/latest/AED") else { return nil }
        var req = URLRequest(url: url); req.timeoutInterval = 15
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rates = o["rates"] as? [String: Any],
              let inr = (rates["INR"] as? NSNumber)?.doubleValue, inr > 0
        else { return nil }
        return (inr, ["INR": inr])
    }
}

final class RatesRepo {
    private var db: Firestore { Graph.db }
    private let sources: [RateSource] = [InrRateSource()]   // gold / petrol: admin Rates editor

    var query: Query { db.collection("rates") }
    static func mapRates(_ s: QuerySnapshot) -> [Rate] { s.documents.compactMap { Rate.from(id: $0.documentID, data: $0.data()) } }

    func allOnce() async throws -> [String: Rate] {
        var m: [String: Rate] = [:]
        for r in RatesRepo.mapRates(try await query.getDocuments()) { m[r.type] = r }
        return m
    }

    /// Admin only (rules). Keeps the last 30 history points for the rate-detail screen.
    func setRate(_ type: String, value: Double, values: [String: Double], source: String) async throws {
        let ref = db.collection("rates").document(type)
        let old = (try? await ref.getDocument()).flatMap { Rate.from(id: type, data: $0.data()) }
        let hist = Array(((old?.history ?? []) + [RatePoint(t: nowMs(), v: value)]).suffix(30))
        try await ref.setData([
            "value": value, "values": values, "updatedAt": FieldValue.serverTimestamp(), "source": source,
            "history": hist.map { ["t": NSNumber(value: $0.t), "v": $0.v] },
        ])
    }

    /// Admin devices refresh INR at most every 3 hours and write it back; everyone else reads Firestore.
    @MainActor
    func refreshInrIfDue() async {
        if !Graph.isAdmin && !Graph.local.admin { return }
        let now = nowMs()
        if now - Graph.local.lastInrFetchMs < 3 * 3_600_000 { return }
        Graph.local.lastInrFetchMs = now
        for src in sources {
            guard let r = await src.fetch() else { continue }
            try? await setRate(src.type, value: r.0, values: r.1, source: "open.er-api.com")
        }
    }

    func alertsCol() -> CollectionReference? {
        Graph.uid.map { db.collection("users").document($0).collection("rateAlerts") }
    }
    static func mapAlerts(_ s: QuerySnapshot) -> [RateAlert] { s.documents.compactMap { RateAlert.from(id: $0.documentID, data: $0.data()) } }

    func alertsOnce() async -> [RateAlert] {
        guard let c = alertsCol(), let s = try? await c.getDocuments() else { return [] }
        return RatesRepo.mapAlerts(s)
    }

    func saveAlert(_ a: RateAlert) async throws {
        guard let c = alertsCol() else { return }
        if a.id.isBlank { _ = try await c.addDocument(data: a.toMap()) }
        else { try await c.document(a.id).setData(a.toMap(), merge: true); Graph.local.setAlertFired(a.id, false) }
    }

    func deleteAlert(_ id: String) async throws { try await alertsCol()?.document(id).delete() }
}

// =====================================================================================
// Admin tools (FCB Dubai). Every write here is also enforced by firestore.rules.
// =====================================================================================
final class AdminRepo {
    private var db: Firestore { Graph.db }

    var pendingUsersQuery: Query {
        db.collection("users").whereField("status", isEqualTo: "pending").order(by: "createdAt", descending: true).limit(to: 200)
    }

    func members() async throws -> [UserProfile] {
        try await db.collection("users").limit(to: 3000).getDocuments().users()
            .sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
    }

    func setUserStatus(_ u: UserProfile, _ status: String) async throws {
        let userRef = db.collection("users").document(u.uid)
        let fields: [String: Any] = ["status": status, "approvedBy": Graph.uid ?? "", "approvedAt": FieldValue.serverTimestamp()]
        // 2.1.0: live member count. +1 / -1 only when the status really changes to / from "approved", in the same batch.
        let delta = (status == "approved" ? 1 : 0) - (u.status == "approved" ? 1 : 0)
        if delta != 0 {
            let b = db.batch()
            b.updateData(fields, forDocument: userRef)
            b.updateData(["count": FieldValue.increment(Int64(delta)), "updatedAt": FieldValue.serverTimestamp()],
                         forDocument: db.document("stats/members"))
            do { try await b.commit() } catch { try await userRef.updateData(fields) }   // stats missing: approval still goes through
        } else {
            try await userRef.updateData(fields)
        }
        if status == "approved" && !u.email.isBlank {
            try? await db.collection("invites").document(u.email.lowercased()).updateData(["status": "approved"])
        }
    }

    func setBlocked(_ uid: String, _ blocked: Bool) async throws {
        try await db.collection("users").document(uid).updateData(["blocked": blocked])
    }

    func setVerifiedParent(_ uid: String, _ v: Bool) async throws {
        try await db.collection("users").document(uid).updateData(["verifiedParent": v])
    }

    func postsByStatus(_ status: String) -> Query {
        db.collection("posts").whereField("status", isEqualTo: status).order(by: "createdAt", descending: true).limit(to: 200)
    }

    var aiFlaggedQuery: Query {
        db.collection("posts").whereField("aiFlagged", isEqualTo: true).order(by: "createdAt", descending: true).limit(to: 100)
    }

    /// 2.0.5: approval starts the 10-day life (unless an admin set "Show until", or it is an event with a date).
    func approvePost(_ p: Post) async throws {
        var m: Doc = ["status": "approved", "approvedBy": Graph.uid ?? "", "approvedAt": FieldValue.serverTimestamp()]
        if !p.adminExpiry && p.cat != .events { m["expiresAt"] = tsOf(nowMs() + Expiry.DAYS * DAY) }
        try await db.collection("posts").document(p.id).updateData(m)
        // approving the one checked post of a repeat offender lets them post freely again
        if !p.posterUid.isBlank, let u = try? await db.collection("users").document(p.posterUid).getDocument(),
           (u.data()?["needsApproval"] as? Bool) == true {
            try? await setNeedsApproval(p.posterUid, false)
        }
    }

    /// Remove: a post that was live or auto-hidden counts as an offence (2 in 30 days = needsApproval).
    func rejectPost(_ p: Post) async throws {
        let wasPublic = p.status == "approved" || p.status == "flagged"
        var m: Doc = ["status": "rejected", "approvedBy": Graph.uid ?? ""]
        if wasPublic { m["removedAt"] = FieldValue.serverTimestamp() }
        try await db.collection("posts").document(p.id).updateData(m)
        if wasPublic && !p.posterUid.isBlank { try? await checkOffender(p.posterUid) }
    }

    /// 2.0.5: "Keep" on a post hidden by 3 reports: live again; the reports so far no longer count.
    func keepFlagged(_ p: Post) async throws {
        try await db.collection("posts").document(p.id).updateData([
            "status": "approved", "flagCount": 0, "flaggedAt": FieldValue.delete(), "flagKept": true,
        ])
    }

    var flaggedPostsQuery: Query { db.collection("posts").whereField("status", isEqualTo: "flagged").limit(to: 100) }

    func flagReasons(_ postId: String) async -> [String: Int] {
        guard let s = try? await db.collection("posts").document(postId).collection("flags").getDocuments() else { return [:] }
        var out: [String: Int] = [:]
        for d in s.documents { out[(d.data()["reason"] as? String) ?? "other", default: 0] += 1 }
        return out
    }

    func setNeedsApproval(_ uid: String, _ on: Bool) async throws {
        var m: Doc = ["needsApproval": on]
        if !on { m["needsApprovalClearedAt"] = FieldValue.serverTimestamp() }
        try await db.collection("users").document(uid).updateData(m)
    }

    /// 2 posts removed or auto-hidden within 30 days (since the last clearance) -> needsApproval. The worker cron repeats this.
    func checkOffender(_ uid: String) async throws {
        let u = try await db.collection("users").document(uid).getDocument()
        let d = u.data() ?? [:]
        if d.bool("needsApproval") { return }
        let since = max(d.ms("needsApprovalClearedAt"), nowMs() - 30 * DAY)
        let posts = try await db.collection("posts").whereField("posterUid", isEqualTo: uid).limit(to: 200).getDocuments().posts()
        let offences = posts.filter { ($0.status == "rejected" && $0.removedAt > since) || ($0.status == "flagged" && $0.flaggedAt > since) }.count
        if offences >= 2 { try await setNeedsApproval(uid, true) }
    }

    /// "Keep" on an AI-flagged post clears the flag.
    func clearFlag(_ p: Post) async throws { try await db.collection("posts").document(p.id).updateData(["aiFlagged": false]) }

    func setImportant(_ p: Post, _ important: Bool) async throws {
        try await db.collection("posts").document(p.id).updateData(["important": important])
    }

    var reportsQuery: Query {
        db.collection("reports").whereField("resolved", isEqualTo: false).order(by: "createdAt", descending: true).limit(to: 200)
    }
    static func mapReports(_ s: QuerySnapshot) -> [Report] {
        s.documents.map { d in
            let m = d.data()
            return Report(id: d.documentID, postId: m.str("postId"), postTitle: m.str("postTitle"), reason: m.str("reason"),
                          reporterUid: m.str("reporterUid"), createdAt: m.ms("createdAt"))
        }
    }

    /// Keep = just resolve the report. Remove = reject the post too.
    func resolveReport(_ r: Report, remove: Bool) async throws {
        if remove {
            if let p = await Graph.posts.get(r.postId) { try? await rejectPost(p) }
            else { try? await db.collection("posts").document(r.postId).updateData(["status": "rejected"]) }
        }
        try await db.collection("reports").document(r.id).updateData(["resolved": true])
    }

    func addAdmin(_ email: String) async throws {
        try await db.document("config/app").setData(["admins": FieldValue.arrayUnion([email.trimmed.lowercased()])], merge: true)
    }

    func removeAdmin(_ email: String) async throws {
        try await db.document("config/app").updateData(["admins": FieldValue.arrayRemove([email.trimmed.lowercased()])])
    }

    /// 2.1.0: any admin's Admin switch on a member card (the owner can never be switched off).
    func setAdmin(_ email: String, _ on: Bool) async throws {
        let e = email.trimmed.lowercased()
        if e.isEmpty || e == OWNER_EMAIL { return }
        if on { try await addAdmin(e) } else { try await removeAdmin(e) }
    }

    /// 2.1.0: owner only. POST {uid} to the Cloudflare worker nammale-live-rates (POST /admin/removeMember) with the
    /// owner's Firebase ID token. The worker checks the caller is the owner, then deletes the member's sign-in,
    /// profile, posts and other data. Firebase stays on the free Spark plan (no Cloud Functions).
    /// Returns nil on success, or a message for a toast.
    func removeMember(_ uid: String) async -> String? {
        let unavailable = "Remove account is not available yet: the server step is not set up."
        guard let user = Graph.auth.currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: "\(Links.worker)/admin/removeMember") else { return "Please sign in again and try." }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["uid": uid])
        guard let (data, resp) = try? await URLSession.shared.data(for: req), let http = resp as? HTTPURLResponse else {
            return "Could not remove the account. Check the connection and try again."
        }
        let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let code = http.statusCode
        if (200..<300).contains(code) && (o?["ok"] as? Bool) == true { return nil }
        // 404 = route not on the deployed worker yet; 5xx without JSON = not set up
        if code == 404 || code == 503 || ((500..<600).contains(code) && o == nil) { return unavailable }
        if code == 401 || code == 403 { return "Only the owner account can remove members." }
        if code == 400 { let m = (o?["error"] as? String) ?? ""; return m.isEmpty ? "This account cannot be removed." : m }
        return "Could not remove the account. Check the connection and try again."
    }

    var feedbackQuery: Query { db.collection("feedback").order(by: "createdAt", descending: true).limit(to: 300) }
    static func mapFeedback(_ s: QuerySnapshot) -> [Feedback] {
        s.documents.map { d in
            let m = d.data()
            return Feedback(id: d.documentID, text: m.str("text"), anonymous: m.bool("anonymous", true),
                            senderName: m.str("senderName"), createdAt: m.ms("createdAt"))
        }
    }

    var inviteLogQuery: Query { db.collection("invites").order(by: "createdAt", descending: true).limit(to: 500) }

    // ---- bulk WhatsApp: free assisted sender, progress saved in bulkMessages/{id} ----
    func createBulk(_ text: String, recipients: [UserProfile]) async throws -> String {
        let ref = db.collection("bulkMessages").document()
        try await ref.setData([
            "text": text,
            "recipients": recipients.map { ["uid": $0.uid, "name": $0.fullName, "phone": $0.phone] },
            "sentTo": [String](), "createdAt": FieldValue.serverTimestamp(), "createdBy": Graph.uid ?? "",
        ])
        return ref.documentID
    }

    func markBulkSent(_ id: String, uid: String) async throws {
        try await db.collection("bulkMessages").document(id).updateData(["sentTo": FieldValue.arrayUnion([uid])])
    }

    func latestBulk() async throws -> BulkMessage? {
        guard let d = try await db.collection("bulkMessages").order(by: "createdAt", descending: true).limit(to: 1)
            .getDocuments().documents.first else { return nil }
        let m = d.data()
        return BulkMessage(id: d.documentID, text: m.str("text"), recipients: (m["recipients"] as? [Doc]) ?? [],
                           sentTo: m.strList("sentTo"), createdAt: m.ms("createdAt"))
    }

    /// Auto-cleanup: admin devices mark expired posts in batches.
    func cleanupExpired() async {
        do {
            let old = try await db.collection("posts").whereField("status", isEqualTo: "approved")
                .whereField("expiresAt", isLessThan: Timestamp(date: Date())).limit(to: 200).getDocuments()
            if old.isEmpty { return }
            let b = db.batch()
            for d in old.documents { b.updateData(["status": "expired"], forDocument: d.reference) }
            try await b.commit()
        } catch { print("NT cleanupExpired: \(error.localizedDescription)") }
    }
}
