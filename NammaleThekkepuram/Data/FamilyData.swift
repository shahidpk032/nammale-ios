import Foundation
import FirebaseFirestore

/// 2.1.1 family features. Port of data/Family.kt; same Firestore shape on Android and iOS:
///   users/{uid}.family          { hasSpouse: bool, kids: [{ gender: "daughter"|"son", ageGroup: "child"|"adult" }] } (optional)
///   users/{uid}.spouseEmail     lowercase email or "" (optional)
///   users/{uid}.linkedSpouseUid uid found for spouseEmail or ""
///   memberEmails/{emailLower}   { uid }            get-only lookup (no list) so a spouse can be found by email
///   spouseLinks/{uid}           { spouseUid, updatedAt } get-only; a couple is linked when both point at each other
///   posts/{postId}/rsvpCounts/{uid} numbers only (no names), readable by approved members for the event headcount
enum Kid {
    static let daughter = "daughter", son = "son", child = "child", adult = "adult"
}

struct FamilyKid: Equatable {
    var gender = Kid.daughter
    var ageGroup = Kid.child
    func toMap() -> Doc { ["gender": gender, "ageGroup": ageGroup] }
}

struct FamilyInfo: Equatable {
    static let maxKids = 12
    var hasSpouse = false
    var kids: [FamilyKid] = []
    var adultKids: Int { kids.filter { $0.ageGroup == Kid.adult }.count }
    var childKids: Int { kids.filter { $0.ageGroup != Kid.adult }.count }
    /// someone besides the member who could come to an event
    var hasMembers: Bool { hasSpouse || !kids.isEmpty }
    /// people when the whole family comes, the member included
    var size: Int { 1 + (hasSpouse ? 1 : 0) + kids.count }

    func toMap() -> Doc { ["hasSpouse": hasSpouse, "kids": kids.prefix(FamilyInfo.maxKids).map { $0.toMap() }] }

    static func from(_ v: Any?) -> FamilyInfo? {
        guard let d = v as? Doc else { return nil }
        let kids: [FamilyKid] = ((d["kids"] as? [Any]) ?? []).compactMap { k in
            guard let m = k as? Doc else { return nil }
            return FamilyKid(gender: m.str("gender") == Kid.son ? Kid.son : Kid.daughter,
                             ageGroup: m.str("ageGroup") == Kid.adult ? Kid.adult : Kid.child)
        }
        return FamilyInfo(hasSpouse: d.bool("hasSpouse"), kids: Array(kids.prefix(maxKids)))
    }
}

/// Earning member = runs a business, or a profession / workplace that is not one of the non-earning words.
enum Earning {
    private static let notEarning = ["student", "housewife", "house wife", "homemaker", "home maker", "not working", "unemployed",
                                     "retired", "job seeker", "jobseeker", "looking for job", "searching", "none", "nil", "n/a", "na", "-"]
    private static func nonEarning(_ s: String) -> Bool {
        let t = s.trimmed.lowercased()
        return t.isEmpty || notEarning.contains { t == $0 || ($0.count > 3 && t.contains($0)) }
    }
    static func isEarning(_ p: UserProfile) -> Bool { p.hasBusiness || !nonEarning(p.profession) || !nonEarning(p.workplace) }
}

/// One member's reply as the headcount sees it (numbers only).
struct RsvpRow: Equatable, Identifiable {
    var uid: String
    var attending: Bool
    var familyComing = false
    var spouse = false
    var adultKids = 0
    var childKids = 0
    var guests = 0
    var coupleKey = ""
    var id: String { uid }

    static func from(id: String, data m: Doc?) -> RsvpRow? {
        guard let m = m else { return nil }
        return RsvpRow(uid: id, attending: m.bool("attending"), familyComing: m.bool("familyComing"), spouse: m.bool("spouse"),
                       adultKids: Int(m.num("adultKids") ?? 0), childKids: Int(m.num("childKids") ?? 0),
                       guests: Int(m.num("guests") ?? 0), coupleKey: m.str("coupleKey"))
    }
}

struct Headcount: Equatable {
    var total = 0, adults = 0, kids = 0
    /// "12 attending · 8 adults, 4 kids"
    var line: String { "\(total) attending · \(adults) \(adults == 1 ? "adult" : "adults"), \(kids) \(kids == 1 ? "kid" : "kids")" }

    /// Each attending member is 1 adult. A family that comes adds the spouse (1 adult), adult kids (adults) and children (kids).
    /// A linked couple shares one family: the two spouses and their kids are counted once in total, whether one or both reply.
    /// Extra people from the old "How many people" field are adults.
    static func of(_ rows: [RsvpRow]) -> Headcount {
        var adults = 0, kids = 0
        let groups = Dictionary(grouping: rows.filter { $0.attending }) { $0.coupleKey.isEmpty ? "u:" + $0.uid : $0.coupleKey }
        for (key, g) in groups {
            var persons = Set(g.map { $0.uid })
            var extraSpouse = 0
            let fam = g.filter { $0.familyComing }
            if fam.contains(where: { $0.spouse }) {
                if key.hasPrefix("u:") { extraSpouse = 1 } else { key.split(separator: "_").forEach { persons.insert(String($0)) } }
            }
            adults += persons.count + extraSpouse + (fam.map { $0.adultKids }.max() ?? 0) + g.reduce(0) { $0 + $1.guests }
            kids += fam.map { $0.childKids }.max() ?? 0
        }
        return Headcount(total: adults + kids, adults: adults, kids: kids)
    }

    static func coupleKey(_ a: String, _ b: String) -> String { a.isEmpty || b.isEmpty || a == b ? "" : [a, b].sorted().joined(separator: "_") }
}

/// Profile completion (0..100): required fields + optional ones (blood group, skills, family details, spouse link).
enum ProfileScore {
    static func checks(_ p: UserProfile) -> [Bool] {
        var list = [!p.fullName.isBlank, !p.houseName.isBlank, !p.profession.isBlank, !p.phone.isBlank, !p.emirate.isBlank,
                    !p.area.isBlank, !p.workplace.isBlank, !p.gender.isBlank, !p.bloodGroup.isBlank, !p.skills.isEmpty, p.family != nil]
        // the spouse link only counts for members who said they have a spouse
        if p.family?.hasSpouse == true { list.append(!p.spouseEmail.isBlank) }
        return list
    }
    static func percent(_ p: UserProfile) -> Int { let c = checks(p); return c.filter { $0 }.count * 100 / c.count }
    /// Gentle reminders: 10th app open, then every 5 more (15, 20, 25 ...) while the profile is not complete.
    static func remindAt(_ opens: Int) -> Bool { opens >= 10 && (opens - 10) % 5 == 0 }
}

enum SpouseLink { case none, notFound, waiting, linked }

final class FamilyRepo {
    private var db: Firestore { Graph.db }

    /// Lets a spouse find this member by email. Written for the member's own email only (rules).
    func indexMyEmail() async {
        guard let u = Graph.auth.currentUser else { return }
        let email = (u.email ?? "").trimmed.lowercased()
        guard !email.isEmpty else { return }
        try? await db.collection("memberEmails").document(email).setData(["uid": u.uid])
    }

    /// uid of the member with this email, or "" when none is found / not allowed yet.
    func findUid(_ email: String) async -> String {
        let e = email.trimmed.lowercased()
        guard !e.isEmpty, !e.contains("/") else { return "" }
        return ((try? await db.collection("memberEmails").document(e).getDocument())?.data()?["uid"] as? String) ?? ""
    }

    /// Saves this member's side of the spouse link.
    func saveLink(_ spouseUid: String) async {
        guard let uid = Graph.uid else { return }
        let ref = db.collection("spouseLinks").document(uid)
        if spouseUid.isEmpty { try? await ref.delete() }
        else { try? await ref.setData(["spouseUid": spouseUid, "updatedAt": FieldValue.serverTimestamp()]) }
    }

    /// Linked = the spouse also entered this member's email (both spouseLinks point at each other).
    func status(_ p: UserProfile) async -> SpouseLink {
        if p.spouseEmail.isBlank { return .none }
        if p.linkedSpouseUid.isBlank { return .notFound }
        guard let me = Graph.uid else { return .none }
        let back = (try? await db.collection("spouseLinks").document(p.linkedSpouseUid).getDocument())?.data()?["spouseUid"] as? String
        return back == me ? .linked : .waiting
    }

    /// The couple key for RSVPs, only when the link is confirmed on both sides.
    func coupleKey(_ p: UserProfile) async -> String {
        guard let me = Graph.uid else { return "" }
        return await status(p) == .linked ? Headcount.coupleKey(me, p.linkedSpouseUid) : ""
    }

    func deleteMine(email: String) async {
        guard let uid = Graph.uid else { return }
        try? await db.collection("spouseLinks").document(uid).delete()
        if !email.isEmpty { try? await db.collection("memberEmails").document(email.lowercased()).delete() }
    }

    // ---- event headcount ----
    func counts(_ postId: String) -> CollectionReference { db.collection("posts").document(postId).collection("rsvpCounts") }
    func rowsQuery(_ postId: String) -> Query { counts(postId).limit(to: 1000) }
    static func mapRows(_ s: QuerySnapshot) -> [RsvpRow] { s.documents.compactMap { RsvpRow.from(id: $0.documentID, data: $0.data()) } }
}

/// 3.0.4 scaling: reads aggregated event headcount from the shared summary endpoint instead of listening to 1,000+ docs.
@MainActor
final class EventHeadcount304: ObservableObject {
    @Published var count = Headcount()
    private var pollTask: Task<Void, Never>? = nil
    private var myReg: ListenerRegistration? = nil
    private var myRow: RsvpRow? = nil
    private var firstSnap = true

    init(postId: String) {
        guard !postId.isEmpty else { return }
        if let uid = Graph.uid, !uid.isEmpty {
            myReg = Graph.family.counts(postId).document(uid).addSnapshotListener { [weak self] snap, _ in
                let row = snap.flatMap { $0.exists ? RsvpRow.from(id: $0.documentID, data: $0.data() ?? [:]) : nil }
                Task { @MainActor [weak self] in
                    guard let self = self else { return }
                    self.myRow = row
                    if self.firstSnap { self.firstSnap = false } else { await self.refresh(postId) }
                }
            }
        }
        pollTask = Task { [weak self] in
            guard let self = self else { return }
            await self.refresh(postId)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: ReadCache.jitterNs(35_000_000_000))
                if Task.isCancelled { return }
                await self.refresh(postId)
            }
        }
    }

    private func refresh(_ postId: String) async {
        if let remote = await Api304.eventSummary(postId) {
            self.count = remote
        } else if let r = myRow {
            self.count = Headcount.of([r])
        }
    }

    deinit {
        pollTask?.cancel()
        myReg?.remove()
    }
}

/// 2.1.1 on-device state for the profile ring: app opens and the one-time "Your profile finished."
final class ProfileLocal {
    private let sp = UserDefaults(suiteName: "nt_v211") ?? .standard
    var opens: Int { get { sp.integer(forKey: "opens") } set { sp.set(newValue, forKey: "opens") } }
    var celebrated: Bool { get { sp.bool(forKey: "celebrated") } set { sp.set(newValue, forKey: "celebrated") } }
    var emailIndexedFor: String { get { sp.string(forKey: "emailIdx") ?? "" } set { sp.set(newValue, forKey: "emailIdx") } }
}
