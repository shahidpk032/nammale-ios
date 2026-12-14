import Foundation
import FirebaseFirestore

/// 2.0.4 Events registration. Port of data/Events.kt.
///   posts/{postId}/registrations/{uid}      one per member (owner + admins can read; only admins can list)
///   posts/{postId}/registrationLog/{autoId} append-only log (admins read)
/// Exact fields and rules: SCHEMA.md.
enum Food {
    static let veg = "veg"
    static let nonveg = "nonveg"
    static let none = "none"
    static let labels: [(String, String)] = [(veg, "Vegetarian"), (nonveg, "Non-vegetarian"), (none, "No food needed")]
    static func label(_ k: String) -> String { labels.first { $0.0 == k }?.1 ?? "Not given" }
}

struct Registration: Identifiable {
    var uid = "", name = ""
    var attending = true
    var people = 1
    var food = Food.nonveg
    var foodNotes = ""
    var createdAt: Int64 = 0, updatedAt: Int64 = 0
    /// 2.1.1 family attendance (absent on replies from older app versions)
    var familyComing = false
    var adults = -1, kids = 0
    var coupleKey = ""
    var spouse = false
    var adultKids = 0, childKids = 0
    /// 2.4.1 #84: small kids who are free (absent on older replies = every kid pays)
    var freeKids = 0
    var id: String { uid }

    /// The reply as the headcount sees it. Older replies: the member + (people - 1) extra adults.
    func row() -> RsvpRow {
        familyComing ? RsvpRow(uid: uid, attending: attending, familyComing: true, spouse: spouse, adultKids: adultKids, childKids: childKids, guests: 0, coupleKey: coupleKey)
            : RsvpRow(uid: uid, attending: attending, guests: max(people - 1, 0), coupleKey: coupleKey)
    }

    static func from(id: String, data d: Doc?) -> Registration? {
        guard let d = d else { return nil }
        return Registration(uid: id, name: d.str("name"), attending: d.bool("attending", true), people: Int(d.num("people") ?? 0),
                            food: d.str("food"), foodNotes: d.str("foodNotes"), createdAt: d.ms("createdAt"), updatedAt: d.ms("updatedAt"),
                            familyComing: d.bool("familyComing"), adults: Int(d.num("adults") ?? -1), kids: Int(d.num("kids") ?? 0),
                            coupleKey: d.str("coupleKey"), spouse: d.bool("spouse"),
                            adultKids: Int(d.num("adultKids") ?? 0), childKids: Int(d.num("childKids") ?? 0), freeKids: Int(d.num("freeKids") ?? 0))
    }
}

struct RegistrationLog: Identifiable {
    var id = "", uid = "", name = "", action = ""
    var attending = false
    var people = 0
    var food = "", foodNotes = ""
    var at: Int64 = 0
}

final class EventsRepo {
    private var db: Firestore { Graph.db }
    func regs(_ postId: String) -> CollectionReference { db.collection("posts").document(postId).collection("registrations") }
    func log(_ postId: String) -> CollectionReference { db.collection("posts").document(postId).collection("registrationLog") }

    func mineRef(_ postId: String) -> DocumentReference? { Graph.uid.map { regs(postId).document($0) } }

    /// Creates or updates the member's registration, its numbers-only headcount row (2.1.1) and a log entry in one batch.
    /// familyComing = the family from the member's profile comes too; it is added to the count at this moment.
    @MainActor
    func save(_ postId: String, attending: Bool, people: Int, food: String, foodNotes: String, isNew: Bool,
              familyComing: Bool = false, adultsOverride: Int? = nil, kidsOverride: Int? = nil, freeKids: Int = 0) async throws {
        guard let uid = Graph.uid else { throw AppError("Not signed in") }
        let me = Graph.me
        let name = me.fullName
        let fam: FamilyInfo? = (attending && familyComing && (me.family?.hasMembers ?? false)) ? me.family : nil
        let coupleKey = attending ? await Graph.family.coupleKey(me) : ""
        var p = !attending ? 0 : (fam != nil ? min(max(fam!.size, 1), 50) : min(max(people, 1), 50))
        let guests = attending && fam == nil ? p - 1 : 0
        var adults = !attending ? 0 : (fam.map { 1 + ($0.hasSpouse ? 1 : 0) + $0.adultKids } ?? p)
        var kids = fam?.childKids ?? 0
        // 2.3.0 (5) #63: the member can edit the adults / kids actually coming (defaults come from the profile)
        var spouseFlag = fam?.hasSpouse == true
        var adultKidsN = fam?.adultKids ?? 0
        if fam != nil, let a = adultsOverride, let k = kidsOverride {
            adults = min(max(a, 1), 30); kids = min(max(k, 0), 30)
            if adults < 2 { spouseFlag = false }
            adultKidsN = max(0, adults - 1 - (spouseFlag ? 1 : 0))
            p = min(adults + kids, 50)
        }
        let fk = !attending ? 0 : min(max(freeKids, 0), min(max(p - 1, 0), fam != nil ? kids : p))   // 2.4.1 #84
        let f = attending ? food : Food.none
        let notes = attending ? String(foodNotes.trimmed.prefix(200)) : ""
        func n(_ v: Int) -> NSNumber { NSNumber(value: Int64(v)) }
        var data: Doc = [
            "uid": uid, "name": name, "attending": attending, "people": n(p),
            "food": f, "foodNotes": notes, "updatedAt": FieldValue.serverTimestamp(),
            "familyComing": fam != nil, "adults": n(adults), "kids": n(kids), "coupleKey": coupleKey,
            "spouse": spouseFlag, "adultKids": n(adultKidsN), "childKids": n(kids),
            "freeKids": n(fk),
        ]
        if isNew { data["createdAt"] = FieldValue.serverTimestamp() }
        let ref = regs(postId).document(uid)
        let logEntry: Doc = [
            "uid": uid, "name": name, "action": isNew ? "registered" : "updated",
            "attending": attending, "people": n(p), "food": f, "foodNotes": notes,
            "at": FieldValue.serverTimestamp(),
        ]
        let b = db.batch()
        if isNew { b.setData(data, forDocument: ref) } else { b.updateData(data, forDocument: ref) }
        b.setData([
            "uid": uid, "attending": attending, "familyComing": fam != nil, "spouse": spouseFlag,
            "adultKids": n(adultKidsN), "childKids": n(kids), "guests": n(guests),
            "coupleKey": coupleKey, "updatedAt": FieldValue.serverTimestamp(),
        ], forDocument: Graph.family.counts(postId).document(uid))
        b.setData(logEntry, forDocument: log(postId).document())
        do {
            try await b.commit()
        } catch {
            // Server rules older than 2.1.1: save the reply in the 2.0.4 shape so the member is still registered.
            let keep: Set<String> = ["uid", "name", "attending", "people", "food", "foodNotes", "updatedAt", "createdAt"]
            let old = data.filter { keep.contains($0.key) }
            let b2 = db.batch()
            if isNew { b2.setData(old, forDocument: ref) } else { b2.updateData(old, forDocument: ref) }
            b2.setData(logEntry, forDocument: log(postId).document())
            try await b2.commit()
        }
    }

    /// Admins only (rules).
    func allQuery(_ postId: String) -> Query { regs(postId).limit(to: 1000) }
    static func mapAll(_ s: QuerySnapshot) -> [Registration] {
        s.documents.compactMap { Registration.from(id: $0.documentID, data: $0.data()) }.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Admins only (rules).
    func logQuery(_ postId: String) -> Query { log(postId).order(by: "at", descending: true).limit(to: 500) }
    static func mapLog(_ s: QuerySnapshot) -> [RegistrationLog] {
        s.documents.map { d in
            let m = d.data()
            return RegistrationLog(id: d.documentID, uid: m.str("uid"), name: m.str("name"), action: m.str("action"),
                                   attending: m.bool("attending"), people: Int(m.num("people") ?? 0), food: m.str("food"),
                                   foodNotes: m.str("foodNotes"), at: m.ms("at"))
        }
    }

    /// Account deletion: remove this member's registrations (collection-group query; needs the 2.0.4 rules + index).
    func deleteMine() async {
        guard let uid = Graph.uid else { return }
        guard let s = try? await db.collectionGroup("registrations").whereField("uid", isEqualTo: uid).limit(to: 300).getDocuments() else { return }
        for d in s.documents {
            // 2.1.1: the headcount row sits beside the registration (same uid)
            if let post = d.reference.parent.parent { try? await post.collection("rsvpCounts").document(uid).delete() }
            try? await d.reference.delete()
        }
    }
}
