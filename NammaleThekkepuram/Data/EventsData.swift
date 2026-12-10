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
    var id: String { uid }

    static func from(id: String, data d: Doc?) -> Registration? {
        guard let d = d else { return nil }
        return Registration(uid: id, name: d.str("name"), attending: d.bool("attending", true), people: Int(d.num("people") ?? 0),
                            food: d.str("food"), foodNotes: d.str("foodNotes"), createdAt: d.ms("createdAt"), updatedAt: d.ms("updatedAt"))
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

    /// Creates or updates the member's registration and appends a log entry in one batch.
    @MainActor
    func save(_ postId: String, attending: Bool, people: Int, food: String, foodNotes: String, isNew: Bool) async throws {
        guard let uid = Graph.uid else { throw AppError("Not signed in") }
        let name = Graph.me.fullName
        let p = attending ? min(max(people, 1), 50) : 0
        let f = attending ? food : Food.none
        let notes = attending ? String(foodNotes.trimmed.prefix(200)) : ""
        var data: Doc = [
            "uid": uid, "name": name, "attending": attending, "people": NSNumber(value: Int64(p)),
            "food": f, "foodNotes": notes, "updatedAt": FieldValue.serverTimestamp(),
        ]
        let b = db.batch()
        let ref = regs(postId).document(uid)
        if isNew { data["createdAt"] = FieldValue.serverTimestamp(); b.setData(data, forDocument: ref) }
        else { b.updateData(data, forDocument: ref) }
        b.setData([
            "uid": uid, "name": name, "action": isNew ? "registered" : "updated",
            "attending": attending, "people": NSNumber(value: Int64(p)), "food": f, "foodNotes": notes,
            "at": FieldValue.serverTimestamp(),
        ], forDocument: log(postId).document())
        try await b.commit()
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
        for d in s.documents { try? await d.reference.delete() }
    }
}
