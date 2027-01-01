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

/// 3.0.0: Per-kid event registration details (Son/Daughter, age group, Veg/Non-Veg).
struct EventKidDetail: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var relation: String = "Son"        // "Son" or "Daughter"
    var ageGroup: String = "5–10"       // "Under 5", "5–10", "11–16"
    var food: String = Food.nonveg      // Food.nonveg or Food.veg

    static let relations = ["Son", "Daughter"]
    static let ageGroups = ["Under 5", "5–10", "11–16"]

    func toMap() -> Doc {
        ["id": id, "relation": relation, "ageGroup": ageGroup, "food": food]
    }

    static func from(_ raw: Any?) -> EventKidDetail? {
        guard let m = raw as? Doc else { return nil }
        return EventKidDetail(
            id: m.str("id").ifBlank(UUID().uuidString),
            relation: m.str("relation").ifBlank("Son"),
            ageGroup: m.str("ageGroup").ifBlank("5–10"),
            food: m.str("food").ifBlank(Food.nonveg)
        )
    }
}

/// 3.0.0: Individual one-time scratch-to-redeem food coupon per registered family member.
struct EventFoodCoupon: Codable, Equatable, Identifiable {
    var id: String
    var holderLabel: String
    var food: String
    var redeemedAt: Int64 = 0

    var isRedeemed: Bool { redeemedAt > 0 }
    var isVeg: Bool { food == Food.veg }

    func toMap() -> Doc {
        ["id": id, "holderLabel": holderLabel, "food": food, "redeemedAt": NSNumber(value: redeemedAt)]
    }

    static func from(_ raw: Any?) -> EventFoodCoupon? {
        guard let m = raw as? Doc else { return nil }
        let cid = m.str("id")
        guard !cid.isBlank else { return nil }
        return EventFoodCoupon(
            id: cid,
            holderLabel: m.str("holderLabel").ifBlank("Member"),
            food: m.str("food").ifBlank(Food.nonveg),
            redeemedAt: Int64(m.num("redeemedAt") ?? 0)
        )
    }
}

/// 3.0.0: Permanent on-device lock for scratched food coupons + local registration pass metadata fallback.
enum EventCouponLocalStore {
    private static func redeemKey(_ postId: String, _ uid: String, _ couponId: String) -> String {
        "nt3_coupon_redeemed_\(postId)_\(uid)_\(couponId)"
    }
    private static func regNoKey(_ postId: String, _ uid: String) -> String {
        "nt3_event_regno_\(postId)_\(uid)"
    }
    private static func metaKey(_ postId: String, _ uid: String) -> String {
        "nt3_event_meta_\(postId)_\(uid)"
    }

    struct LocalMeta: Codable {
        var regNumber: Int
        var adultFoods: [String]
        var kidDetails: [EventKidDetail]
    }

    static func redeemedAt(postId: String, uid: String, couponId: String) -> Int64 {
        Int64(UserDefaults.standard.integer(forKey: redeemKey(postId, uid, couponId)))
    }

    static func lockRedeemed(postId: String, uid: String, couponId: String, at ms: Int64) {
        let k = redeemKey(postId, uid, couponId)
        let existing = UserDefaults.standard.object(forKey: k) as? Int64 ?? 0
        if existing <= 0 {
            UserDefaults.standard.set(ms, forKey: k)
        }
    }

    static func redeemedMs(postId: String, uid: String, couponId: String) -> Int64 {
        let k = redeemKey(postId, uid, couponId)
        if let v = UserDefaults.standard.object(forKey: k) as? Int64, v > 0 { return v }
        if let v = UserDefaults.standard.object(forKey: k) as? NSNumber, v.int64Value > 0 { return v.int64Value }
        return 0
    }

    static func saveMeta(postId: String, uid: String, regNumber: Int, adultFoods: [String], kidDetails: [EventKidDetail]) {
        if regNumber > 0 { UserDefaults.standard.set(regNumber, forKey: regNoKey(postId, uid)) }
        if let d = try? JSONEncoder().encode(LocalMeta(regNumber: regNumber, adultFoods: adultFoods, kidDetails: kidDetails)) {
            UserDefaults.standard.set(d, forKey: metaKey(postId, uid))
        }
    }

    static func loadMeta(postId: String, uid: String) -> LocalMeta? {
        guard let d = UserDefaults.standard.data(forKey: metaKey(postId, uid)) else { return nil }
        return try? JSONDecoder().decode(LocalMeta.self, from: d)
    }

    static func loadRegNo(postId: String, uid: String) -> Int {
        UserDefaults.standard.integer(forKey: regNoKey(postId, uid))
    }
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
    /// 3.0.0: Unique registration number (#01, #02...) for envelope & counter, per-person food choices, kids details, and one-time scratch coupons.
    var regNumber: Int = 0
    var adultFoods: [String] = []
    var kidDetails: [EventKidDetail] = []
    var coupons: [EventFoodCoupon] = []
    var emirate: String = ""
    var whatsapp: String = ""
    var id: String { uid }

    var regNumberLabel: String {
        regNumber > 0 ? "#\(regNumber)" : ""
    }

    /// Builds individual food coupons for Member, each Adult companion, and each Kid, preserving any already-redeemed lock timestamps.
    static func buildCoupons(memberName: String, adultFoods: [String], kidDetails: [EventKidDetail], existing: [EventFoodCoupon], postId: String, uid: String) -> [EventFoodCoupon] {
        var existingById: [String: Int64] = [:]
        for c in existing where c.redeemedAt > 0 { existingById[c.id] = c.redeemedAt }
        var out: [EventFoodCoupon] = []
        let first = memberName.trimmed.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? "Member"
        for (idx, af) in adultFoods.enumerated() {
            let cid = "adult_\(idx + 1)"
            let label = idx == 0 ? "\(first) (Member)" : "Adult \(idx + 1)"
            let lock = max(existingById[cid] ?? 0, EventCouponLocalStore.redeemedMs(postId: postId, uid: uid, couponId: cid))
            out.append(EventFoodCoupon(id: cid, holderLabel: label, food: af == Food.veg ? Food.veg : Food.nonveg, redeemedAt: lock))
        }
        for (idx, k) in kidDetails.enumerated() {
            let cid = "kid_\(idx + 1)"
            let label = "\(k.relation) (\(k.ageGroup))"
            let lock = max(existingById[cid] ?? 0, EventCouponLocalStore.redeemedMs(postId: postId, uid: uid, couponId: cid))
            out.append(EventFoodCoupon(id: cid, holderLabel: label, food: k.food == Food.veg ? Food.veg : Food.nonveg, redeemedAt: lock))
        }
        return out
    }

    /// Returns resolved coupons (Firestore + local permanent lock fallback, or synthesized for older registrations).
    func resolvedCoupons(postId: String) -> [EventFoodCoupon] {
        let local = EventCouponLocalStore.loadMeta(postId: postId, uid: uid)
        let aFoods: [String]
        let kDetails: [EventKidDetail]
        if !coupons.isEmpty {
            return coupons.map { c in
                let lock = max(c.redeemedAt, EventCouponLocalStore.redeemedMs(postId: postId, uid: uid, couponId: c.id))
                return EventFoodCoupon(id: c.id, holderLabel: c.holderLabel, food: c.food, redeemedAt: lock)
            }
        }
        if !adultFoods.isEmpty || !kidDetails.isEmpty {
            aFoods = adultFoods
            kDetails = kidDetails
        } else if let l = local, (!l.adultFoods.isEmpty || !l.kidDetails.isEmpty) {
            aFoods = l.adultFoods
            kDetails = l.kidDetails
        } else {
            let aCount = max(adults > 0 ? adults : max(people - kids, 1), 1)
            let defFood = food == Food.veg ? Food.veg : Food.nonveg
            aFoods = Array(repeating: defFood, count: aCount)
            kDetails = (0..<max(kids, 0)).map { i in EventKidDetail(id: "k_\(i)", relation: "Son", ageGroup: "5–10", food: defFood) }
        }
        return Registration.buildCoupons(memberName: name, adultFoods: aFoods, kidDetails: kDetails, existing: coupons, postId: postId, uid: uid)
    }

    /// The reply as the headcount sees it. Older replies: the member + (people - 1) extra adults.
    func row() -> RsvpRow {
        familyComing ? RsvpRow(uid: uid, attending: attending, familyComing: true, spouse: spouse, adultKids: adultKids, childKids: childKids, guests: 0, coupleKey: coupleKey)
            : RsvpRow(uid: uid, attending: attending, guests: max(people - 1, 0), coupleKey: coupleKey)
    }

    static func from(id: String, data d: Doc?) -> Registration? {
        guard let d = d else { return nil }
        let aFoods = d.strList("adultFoods")
        let kDetails = (d["kidDetails"] as? [Any])?.compactMap { EventKidDetail.from($0) } ?? []
        let coups = (d["coupons"] as? [Any])?.compactMap { EventFoodCoupon.from($0) } ?? []
        return Registration(uid: id, name: d.str("name"), attending: d.bool("attending", true), people: Int(d.num("people") ?? 0),
                            food: d.str("food"), foodNotes: d.str("foodNotes"), createdAt: d.ms("createdAt"), updatedAt: d.ms("updatedAt"),
                            familyComing: d.bool("familyComing"), adults: Int(d.num("adults") ?? -1), kids: Int(d.num("kids") ?? 0),
                            coupleKey: d.str("coupleKey"), spouse: d.bool("spouse"),
                            adultKids: Int(d.num("adultKids") ?? 0), childKids: Int(d.num("childKids") ?? 0), freeKids: Int(d.num("freeKids") ?? 0),
                            regNumber: Int(d.num("regNumber") ?? 0), adultFoods: aFoods, kidDetails: kDetails, coupons: coups,
                            emirate: d.str("emirate"), whatsapp: d.str("whatsapp"))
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
              familyComing: Bool = false, adultsOverride: Int? = nil, kidsOverride: Int? = nil, freeKids: Int = 0,
              adultFoods: [String] = [], kidDetails: [EventKidDetail] = [],
              existingRegNumber: Int = 0, existingCoupons: [EventFoodCoupon] = []) async throws {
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
        if let a = adultsOverride, let k = kidsOverride {
            adults = min(max(a, 1), 30); kids = min(max(k, 0), 30)
            if adults < 2 { spouseFlag = false }
            adultKidsN = max(0, adults - 1 - (spouseFlag ? 1 : 0))
            p = min(adults + kids, 50)
        }
        // 3.0.0: Assign unique sequential registration number (#01, #02...) on first registration
        var assignedRegNo = existingRegNumber > 0 ? existingRegNumber : EventCouponLocalStore.loadRegNo(postId: postId, uid: uid)
        if attending && assignedRegNo <= 0 {
            let countSnap = try? await Graph.family.counts(postId).getDocuments()
            let existingCount = countSnap?.documents.filter { ($0.data()["attending"] as? Bool) == true && $0.documentID != uid }.count ?? 0
            assignedRegNo = max(existingCount + 1, 1)
        }
        let resolvedAdultFoods = adultFoods.isEmpty ? Array(repeating: (food == Food.veg ? Food.veg : Food.nonveg), count: max(adults, 1)) : adultFoods
        let generatedCoupons = attending
            ? Registration.buildCoupons(memberName: name, adultFoods: resolvedAdultFoods, kidDetails: kidDetails, existing: existingCoupons, postId: postId, uid: uid)
            : []
        if attending {
            EventCouponLocalStore.saveMeta(postId: postId, uid: uid, regNumber: assignedRegNo, adultFoods: resolvedAdultFoods, kidDetails: kidDetails)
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
            "regNumber": n(assignedRegNo),
            "adultFoods": resolvedAdultFoods,
            "kidDetails": kidDetails.map { $0.toMap() },
            "coupons": generatedCoupons.map { $0.toMap() },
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

    /// 3.0.0: Permanently redeems a single food coupon (locks locally + persists to Firestore). Cannot be un-scratched.
    @MainActor
    func redeemCoupon(_ postId: String, couponId: String, coupons: [EventFoodCoupon]) async -> Int64 {
        guard let uid = Graph.uid else { return 0 }
        let existingLocal = EventCouponLocalStore.redeemedMs(postId: postId, uid: uid, couponId: couponId)
        if existingLocal > 0 { return existingLocal }
        let ts = nowMs()
        EventCouponLocalStore.lockRedeemed(postId: postId, uid: uid, couponId: couponId, at: ts)
        let updated = coupons.map { c -> EventFoodCoupon in
            if c.id == couponId && c.redeemedAt <= 0 {
                var copy = c; copy.redeemedAt = ts; return copy
            }
            return c
        }
        try? await regs(postId).document(uid).updateData(["coupons": updated.map { $0.toMap() }, "updatedAt": FieldValue.serverTimestamp()])
        return ts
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
