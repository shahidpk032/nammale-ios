import Foundation
import FirebaseFirestore

// 3.0.3: Spouse's Name + Spouse's Tharavad Name are kept in the member's own private settings document
// users/{uid}/settings/spouseRoots (owner-only by the existing rules). They are not added to users/{uid},
// because that profile document is limited to 60 fields by the rules and older profiles can already be close to it.

struct SpouseRootsSaved303: Equatable {
    var spouseName = ""
    var spouseHouseName = ""
    var state = ""
    var matchedUid = ""
    var matchedName = ""
    /// email filled in by the name auto-link ("" = the spouse email, if any, was entered by the member)
    var autoEmail = ""
    var checkedAt: Double = 0
}

enum SpouseRootsStore303 {
    private static func ref(_ uid: String) -> DocumentReference {
        Graph.db.collection("users").document(uid).collection("settings").document("spouseRoots")
    }

    static func load() async -> SpouseRootsSaved303 {
        guard let uid = Graph.uid, let d = try? await ref(uid).getDocument(), d.exists, let m = d.data() else { return SpouseRootsSaved303() }
        var s = SpouseRootsSaved303()
        s.spouseName = m["spouseName"] as? String ?? ""
        s.spouseHouseName = m["spouseHouseName"] as? String ?? ""
        s.state = m["state"] as? String ?? ""
        s.matchedUid = m["matchedUid"] as? String ?? ""
        s.matchedName = m["matchedName"] as? String ?? ""
        s.autoEmail = m["autoEmail"] as? String ?? ""
        s.checkedAt = (m["checkedAt"] as? NSNumber)?.doubleValue ?? 0
        return s
    }

    static func save(_ s: SpouseRootsSaved303) async {
        guard let uid = Graph.uid else { return }
        try? await ref(uid).setData([
            "spouseName": String(s.spouseName.trimmed.prefix(60)),
            "spouseHouseName": String(s.spouseHouseName.trimmed.prefix(60)),
            "state": s.state,
            "matchedUid": s.matchedUid,
            "matchedName": s.matchedName,
            "autoEmail": s.autoEmail,
            "checkedAt": Date().timeIntervalSince1970 * 1000,
            "updatedAt": FieldValue.serverTimestamp(),
        ])
    }

    static func deleteMine() async {
        guard let uid = Graph.uid else { return }
        try? await ref(uid).delete()
    }

    /// Writes the spouse link through the existing email mechanism (spouseEmail + linkedSpouseUid + spouseLinks/{uid}).
    static func writeSpouseEmail(_ email: String, linkedUid: String, keepFamily: FamilyInfo?) async {
        guard let uid = Graph.uid else { return }
        var fam = keepFamily ?? FamilyInfo()
        if !email.isEmpty { fam.hasSpouse = true }
        try? await Graph.db.collection("users").document(uid).updateData([
            "family": fam.toMap(),
            "spouseEmail": email,
            "linkedSpouseUid": email.isEmpty ? "" : linkedUid,
        ])
        await Graph.family.saveLink(email.isEmpty ? "" : linkedUid)
    }
}

// 3.0.3: auto-link the spouse from Spouse's Name + Spouse's Tharavad Name (Family Roots).
// Uses the existing shared spouse-suggestion list (/v295/spouse-suggestions, kept on the server for 30 min),
// so a lookup adds no per-member reads, and links through the existing spouse email link.
enum SpouseAutoLink303 {
    static let recheckMs: Double = 6 * 60 * 60 * 1000

    /// nil = the lookup failed (offline, or not approved yet).
    static func search(_ q: String) async -> [SpouseCandidate303]? {
        let enc = String(q.trimmed.prefix(60)).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+?"))) ?? ""
        guard let obj = await V221Api.get("/v295/spouse-suggestions?q=\(enc)") else { return nil }
        guard let arr = obj["suggestions"] as? [[String: Any]] else { return [] }
        return arr.map { o in
            SpouseCandidate303(uid: o["uid"] as? String ?? "", fullName: o["fullName"] as? String ?? "",
                               houseName: o["houseName"] as? String ?? "",
                               email: (o["email"] as? String ?? "").trimmed.lowercased(),
                               addedYou: o["addedYou"] as? Bool ?? false)
        }
    }

    static func currentProfile() async -> UserProfile? {
        guard let uid = Graph.uid, let s = try? await Graph.db.collection("users").document(uid).getDocument(), s.exists else { return nil }
        return UserProfile.from(id: s.documentID, data: s.data())
    }

    /// Saves the spouse roots and, when allowed, links the spouse.
    /// force = the member just saved; otherwise a quiet re-check when the profile opens (throttled).
    /// Returns the status line to show ("" = nothing).
    static func apply(spouseName: String, spouseHouse: String, force: Bool) async -> String {
        let name = String(spouseName.trimmed.prefix(60))
        let house = String(spouseHouse.trimmed.prefix(60))
        let saved = await load()
        let fallback = await MainActor.run { Graph.me }
        let me = await currentProfile() ?? fallback
        let changed = SpouseRootsLogic303.normalize(saved.spouseName) != SpouseRootsLogic303.normalize(name) ||
            SpouseRootsLogic303.normalizeHouse(saved.spouseHouseName) != SpouseRootsLogic303.normalizeHouse(house)
        let myEmail = me.spouseEmail.trimmed.lowercased()

        if name.isEmpty && house.isEmpty {
            if !saved.autoEmail.isEmpty && myEmail == saved.autoEmail {
                await SpouseRootsStore303.writeSpouseEmail("", linkedUid: "", keepFamily: me.family)
            }
            if !saved.spouseName.isEmpty || !saved.spouseHouseName.isEmpty || !saved.state.isEmpty {
                await SpouseRootsStore303.save(SpouseRootsSaved303())
            }
            return ""
        }

        if !SpouseRootsLogic303.mayAutoLink(currentSpouseEmail: me.spouseEmail, autoEmail: saved.autoEmail) {
            var s = saved
            s.spouseName = name; s.spouseHouseName = house; s.autoEmail = ""
            if changed { s.state = "" } else if !me.linkedSpouseUid.isEmpty { s.state = SpouseRootsLogic303.stateLinked }
            await SpouseRootsStore303.save(s)
            return ""
        }

        if name.isEmpty || house.isEmpty {
            var s = saved
            s.spouseName = name; s.spouseHouseName = house; s.state = ""; s.matchedUid = ""; s.matchedName = ""
            await SpouseRootsStore303.save(s)
            return ""
        }

        let alreadyLinked = !saved.autoEmail.isEmpty && myEmail == saved.autoEmail && !me.linkedSpouseUid.isEmpty
        if !force && !changed && alreadyLinked {
            var s = saved; s.state = SpouseRootsLogic303.stateLinked
            return await statusFor(s, me)
        }
        if !force && !changed && saved.state == SpouseRootsLogic303.stateAmbiguous {
            return SpouseRootsLogic303.statusText(state: saved.state, spouseName: name, matchedName: "", bothSides: false)
        }
        let now = Date().timeIntervalSince1970 * 1000
        if !force && !changed && now - saved.checkedAt < recheckMs && saved.state != SpouseRootsLogic303.stateRetry {
            return await statusFor(saved, me)
        }

        let byName = await search(name)
        var byHouse: [SpouseCandidate303]? = nil
        var result = SpouseRootsLogic303.decide(selfUid: Graph.uid ?? "", selfEmail: me.email, spouseName: name, spouseHouse: house, byName: byName, byHouse: nil)
        if result.kind == .incomplete || (byName?.count ?? 0) >= SpouseRootsLogic303.page {
            byHouse = await search(house)
            result = SpouseRootsLogic303.decide(selfUid: Graph.uid ?? "", selfEmail: me.email, spouseName: name, spouseHouse: house, byName: byName, byHouse: byHouse)
        }

        var next = saved
        next.spouseName = name; next.spouseHouseName = house
        switch result.kind {
        case .one:
            let m = result.match!
            let email = m.email.trimmed.lowercased()
            let found = await Graph.family.findUid(email)
            let linkedUid = found.isEmpty ? m.uid : found
            if linkedUid.isEmpty || linkedUid == Graph.uid {
                next.state = SpouseRootsLogic303.stateRetry
            } else {
                await SpouseRootsStore303.writeSpouseEmail(email, linkedUid: linkedUid, keepFamily: me.family)
                next.state = SpouseRootsLogic303.stateLinked
                next.matchedUid = linkedUid
                next.matchedName = m.fullName.trimmed
                next.autoEmail = email
            }
        case .none:
            if changed && !saved.autoEmail.isEmpty && myEmail == saved.autoEmail {
                await SpouseRootsStore303.writeSpouseEmail("", linkedUid: "", keepFamily: me.family)
            }
            next.state = SpouseRootsLogic303.stateNotFound
            next.matchedUid = ""; next.matchedName = ""
            if changed { next.autoEmail = "" }
        case .ambiguous:
            next.state = SpouseRootsLogic303.stateAmbiguous
            next.matchedUid = ""; next.matchedName = ""
        case .incomplete:
            next.state = (byName == nil && byHouse == nil) ? SpouseRootsLogic303.stateRetry : SpouseRootsLogic303.stateAmbiguous
        }
        await SpouseRootsStore303.save(next)
        let after = await currentProfile() ?? me
        return await statusFor(next, after)
    }

    private static func load() async -> SpouseRootsSaved303 { await SpouseRootsStore303.load() }

    private static func statusFor(_ s: SpouseRootsSaved303, _ me: UserProfile) async -> String {
        if s.state != SpouseRootsLogic303.stateLinked {
            return SpouseRootsLogic303.statusText(state: s.state, spouseName: s.spouseName, matchedName: s.matchedName, bothSides: false)
        }
        let both = await Graph.family.status(me) == .linked
        return SpouseRootsLogic303.statusText(state: s.state, spouseName: s.spouseName, matchedName: s.matchedName, bothSides: both)
    }
}
