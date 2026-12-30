import Foundation
import UIKit
import UserNotifications
import FirebaseAuth
import FirebaseFirestore

// 3.0.4: event registration on the server (numbers from 1000), Share a ride, event photo albums, document reminders.

extension Post {
    /// false = the event is only posted, nobody registers
    var needsReg304: Bool { (x["needReg"] as? Bool) != false }
    var eventLocked304: Bool { EventRules304.deleteLocked(category: category, status: status, eventDate: xs("eventDate"), now: nowMs()) }
    var hasPhoto304: Bool { !photoUrl.isBlank || inlinePhoto }
    var venue304: String { xs("venue").trimmed.ifBlank(emirateName(emirate)) }
}

struct RegResult304 { var number = 0; var email = ""; var error: String? = nil }

enum Api304 {
    private static let offline = "Could not connect. Check your internet and try again."

    private static func get(_ path: String) async -> [String: Any]? {
        guard let tok = await V301.idToken(), let url = URL(string: V301.root + path) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "GET"
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func eventSummary(_ postId: String) async -> Headcount? {
        let q = postId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? postId
        guard let r = await get("/v304/event/summary?postId=\(q)"), (r["ok"] as? Bool) == true else { return nil }
        let adults = (r["adults"] as? NSNumber)?.intValue ?? 0
        let kids = (r["kids"] as? NSNumber)?.intValue ?? 0
        let total = (r["total"] as? NSNumber)?.intValue ?? (adults + kids)
        return Headcount(total: total, adults: adults, kids: kids)
    }

    static func pollSummary(_ postId: String) async -> [Int: Int]? {
        let q = postId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? postId
        guard let r = await get("/v304/poll/summary?postId=\(q)"), (r["ok"] as? Bool) == true else { return nil }
        let obj = (r["counts"] as? [String: Any]) ?? [:]
        var out: [Int: Int] = [:]
        for (k, v) in obj {
            if let idx = Int(k), let n = v as? NSNumber { out[idx] = n.intValue }
        }
        return out
    }

    static func pollBust(_ postId: String) async {
        _ = await post("/v304/poll/bust", ["postId": postId])
    }

    static func albumPhotos(_ albumId: String) async -> [EventPhoto304]? {
        let q = albumId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? albumId
        guard let r = await get("/v304/album/photos?albumId=\(q)"), (r["ok"] as? Bool) == true else { return nil }
        let arr = (r["photos"] as? [[String: Any]]) ?? []
        return arr.map { o in
            EventPhoto304(
                id: o["id"] as? String ?? "",
                uid: o["uid"] as? String ?? "",
                name: o["name"] as? String ?? "",
                url: o["url"] as? String ?? "",
                approved: (o["approved"] as? Bool) ?? true,
                at: (o["at"] as? NSNumber)?.int64Value ?? 0
            )
        }
    }

    static func albumBust(_ postId: String) async {
        guard !postId.isEmpty else { return }
        _ = await post("/v304/album/bust", ["postId": postId])
    }

    static func post(_ path: String, _ body: [String: Any]) async -> [String: Any]? {
        guard let tok = await V301.idToken(), let url = URL(string: V301.root + path) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.httpMethod = "POST"
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func register(_ postId: String, adults: Int, kids: Int, email: String, phone: String, whatsapp: String = "", emirate: String = "", note: String) async -> RegResult304 {
        let wa = whatsapp.trimmed.isEmpty ? phone.trimmed : whatsapp.trimmed
        guard let r = await post("/v304/event/register", ["postId": postId, "adults": adults, "kids": kids, "email": email.trimmed, "phone": phone.trimmed, "whatsapp": wa, "emirate": emirate.trimmed, "note": note.trimmed]) else { return RegResult304(error: offline) }
        if (r["ok"] as? Bool) == true { return RegResult304(number: (r["number"] as? NSNumber)?.intValue ?? 0, email: r["email"] as? String ?? "") }
        return RegResult304(error: (r["error"] as? String) ?? offline)
    }
    /// nil = cancelled, otherwise what went wrong.
    static func cancel(_ postId: String) async -> String? {
        guard let r = await post("/v304/event/cancel", ["postId": postId]) else { return offline }
        return (r["ok"] as? Bool) == true ? nil : ((r["error"] as? String) ?? offline)
    }
    /// After an edit: the server tells registered members when the date or the venue is different.
    static func changed(_ postId: String, wasDate: String, wasVenue: String) async {
        var next = 0
        for _ in 0..<20 {
            guard let r = await post("/v304/event/changed", ["postId": postId, "wasDate": wasDate, "wasVenue": wasVenue, "offset": next]) else { return }
            next = (r["next"] as? NSNumber)?.intValue ?? 0
            if next <= 0 { return }
        }
    }
    static func albumPing(_ postId: String) async { _ = await post("/v304/album/ping", ["postId": postId]) }
    /// Before the account is deleted: live events pass to FCB Dubai, own rides, photos and contact details are removed.
    static func leave() async { _ = await post("/v304/account/leave", [:]) }

    /// Email and WhatsApp number this member gave for this event, else the ones in the profile (never a hidden Apple email).
    static func contact(_ postId: String, profileEmail: String, profilePhone: String, profileEmirate: String = "") async -> (email: String, phone: String, whatsapp: String, emirate: String) {
        var d: [String: Any]? = nil
        if let uid = Graph.uid { d = (try? await Graph.db.collection("posts").document(postId).collection("regContacts").document(uid).getDocument())?.data() }
        let mail = (d?["email"] as? String ?? "").ifBlank(profileEmail)
        let ph = (d?["phone"] as? String ?? "").ifBlank(profilePhone)
        let wa = (d?["whatsapp"] as? String ?? "").ifBlank(ph)
        let em = (d?["emirate"] as? String ?? "").ifBlank(profileEmirate)
        return (EventRules304.hiddenApple(mail) ? "" : mail, ph, wa, em)
    }

    /// Admins: takes a bad event off the app without deleting it. It waits in the reported posts; "Keep" brings it back.
    static func hideEvent(_ p: Post) async -> Bool {
        (try? await Graph.posts.doc(p.id).updateData(["status": "flagged", "flaggedAt": FieldValue.serverTimestamp()])) != nil
    }
}

// ------------------------------------------------------------------ Share a ride
struct Ride304: Identifiable {
    var id: String, uid: String, name: String, phone: String, offer: Bool, area: String, leave: String, seats: Int
}

enum Rides304 {
    static var col: CollectionReference { Graph.db.collection("eventRides") }
    static func query(_ postId: String) -> Query { col.whereField("postId", isEqualTo: postId).limit(to: 100) }
    static func map(_ s: QuerySnapshot) -> [Ride304] {
        s.documents.map { d in
            let m = d.data()
            return Ride304(id: d.documentID, uid: m["uid"] as? String ?? "", name: m["name"] as? String ?? "", phone: m["phone"] as? String ?? "", offer: (m["offer"] as? Bool) == true,
                           area: m["area"] as? String ?? "", leave: m["leave"] as? String ?? "", seats: (m["seats"] as? NSNumber)?.intValue ?? 1)
        }.sorted { $0.offer != $1.offer ? $0.offer : $0.leave < $1.leave }
    }
    static func save(_ p: Post, name: String, phone: String, offer: Bool, area: String, leave: String, seats: Int) async -> Bool {
        guard let uid = Graph.uid else { return false }
        let end = EventRules304.dayStart(p.xs("eventDate")).map { $0 + EventRules304.dayMs - 1000 } ?? p.expiresAt
        return (try? await col.document(p.id + "_" + uid).setData([
            "postId": p.id, "uid": uid, "name": String(name.ifBlank("Member").prefix(60)), "phone": String(phone.prefix(20)), "offer": offer,
            "area": String(area.trimmed.prefix(40)), "leave": offer ? String(leave.prefix(8)) : "", "seats": min(max(seats, 1), 6),
            "endsAt": Timestamp(date: Date(timeIntervalSince1970: Double(end) / 1000)), "at": FieldValue.serverTimestamp(),
        ])) != nil
    }
    static func remove(_ id: String) async -> Bool { (try? await col.document(id).delete()) != nil }
}

// ------------------------------------------------------------------ Event photo albums (a member adds up to 5, an admin approves)
struct Album304: Identifiable, Equatable { var id: String, title: String, date: String }
struct EventPhoto304: Identifiable, Equatable { var id: String, uid: String, name: String, url: String, approved: Bool, at: Int64 }

enum Albums304 {
    static let perMember = 5
    private static var photos: CollectionReference { Graph.db.collection("eventPhotos") }
    private static func album(_ d: DocumentSnapshot) -> Album304? {
        d.data().map { Album304(id: d.documentID, title: $0["title"] as? String ?? "", date: $0["eventDate"] as? String ?? "") }
    }
    static func all() async -> [Album304] {
        guard let s = try? await Graph.db.collection("eventAlbums").limit(to: 60).getDocuments() else { return [] }
        return s.documents.compactMap { album($0) }.sorted { $0.date > $1.date }
    }
    static func one(_ id: String) async -> Album304? {
        guard let d = try? await Graph.db.collection("eventAlbums").document(id).getDocument() else { return nil }
        return album(d)
    }
    /// Approved photos for everyone (cached), plus this member's own waiting photos; admins get all. nil = could not load.
    static func load(_ postId: String, admin: Bool) async -> [EventPhoto304]? {
        let base = photos.whereField("postId", isEqualTo: postId)
        if !admin, let cached = await Api304.albumPhotos(postId) {
            let mineDocs = (try? await base.whereField("uid", isEqualTo: Graph.uid ?? "").limit(to: perMember).getDocuments().documents) ?? []
            let mine: [EventPhoto304] = mineDocs.map { d in
                let m = d.data()
                return EventPhoto304(id: d.documentID, uid: m["uid"] as? String ?? "", name: m["name"] as? String ?? "", url: m["url"] as? String ?? "", approved: (m["status"] as? String) == "approved",
                                     at: Int64(((m["at"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0) * 1000))
            }
            var seen = Set<String>()
            return (mine + cached).filter { seen.insert($0.id).inserted }
                .sorted { $0.approved != $1.approved ? !$0.approved : $0.at > $1.at }
        }
        var docs: [QueryDocumentSnapshot] = []
        do {
            if admin { docs = try await base.limit(to: 500).getDocuments().documents }
            else {
                docs = try await base.whereField("status", isEqualTo: "approved").limit(to: 500).getDocuments().documents
                docs += try await base.whereField("uid", isEqualTo: Graph.uid ?? "").limit(to: perMember).getDocuments().documents
            }
        } catch { return nil }
        var seen = Set<String>()
        return docs.filter { seen.insert($0.documentID).inserted }.map { d in
            let m = d.data()
            return EventPhoto304(id: d.documentID, uid: m["uid"] as? String ?? "", name: m["name"] as? String ?? "", url: m["url"] as? String ?? "", approved: (m["status"] as? String) == "approved",
                                 at: Int64(((m["at"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0) * 1000))
        }.sorted { $0.approved != $1.approved ? !$0.approved : $0.at > $1.at }
    }
    static func freeSlots(_ postId: String, have: [EventPhoto304]) -> [Int] {
        let uid = Graph.uid ?? ""
        let used = Set(have.filter { $0.uid == uid }.map { $0.id })
        return (1...perMember).filter { !used.contains("\(postId)_\(uid)_\($0)") }
    }
    static func add(_ postId: String, slot: Int, jpeg: Data, name: String) async -> Bool {
        guard let uid = Graph.uid, let url = await V301.uploadPhoto(jpeg) else { return false }
        return (try? await photos.document("\(postId)_\(uid)_\(slot)").setData(["postId": postId, "uid": uid, "name": String(name.ifBlank("Member").prefix(60)),
            "url": url, "slot": String(slot), "status": "pending", "at": FieldValue.serverTimestamp()])) != nil
    }
    static func approve(_ id: String) async -> Bool {
        let ok = (try? await photos.document(id).updateData(["status": "approved"])) != nil
        if ok { await Api304.albumBust(String(id.split(separator: "_").first ?? "")) }
        return ok
    }
    static func remove(_ id: String) async -> Bool {
        let ok = (try? await photos.document(id).delete()) != nil
        if ok { await Api304.albumBust(String(id.split(separator: "_").first ?? "")) }
        return ok
    }
}

// ------------------------------------------------------------------ Document expiry reminders (kept on this iPhone only)
enum Docs304 {
    private static let key = "nt_v304_docs"
    static let prefix = "doc304_"

    static func load() -> [Doc304] {
        let saved = UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Doc304].self, from: $0) } ?? []
        return DocRules304.merged(saved)
    }
    static func save(_ list: [Doc304]) { UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// Sets every reminder still to come again. Also run when the app opens, so nothing is missed.
    static func schedule() async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        if !old.isEmpty { center.removePendingNotificationRequests(withIdentifiers: old) }
        for d in load() {
            for (at, days) in DocRules304.coming(d.date) {
                let c = UNMutableNotificationContent()
                c.title = "\(d.name): \(DocRules304.leftText(days))"
                c.body = "Renew it in time. Tap to see your documents."
                c.sound = .default
                c.userInfo = ["route": "documents"]
                let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
                try? await center.add(UNNotificationRequest(identifier: "\(prefix)\(d.id)_\(days)", content: c, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}
