import Foundation

// =====================================================================================
// 3.0.3: Spouse's Name + Spouse's Tharavad Name (Family Roots) -> auto-link to the spouse
// Pure matching rules, same behaviour as Android data/SpouseRoots303.kt.
// =====================================================================================

/// One member returned by the existing shared spouse-suggestion list (uid, name, Tharavad, email).
struct SpouseCandidate303: Equatable {
    var uid: String
    var fullName: String
    var houseName: String
    var email: String
    var addedYou: Bool = false
}

enum SpouseMatchKind303: Equatable { case none, one, ambiguous, incomplete }

struct SpouseMatchResult303 {
    var kind: SpouseMatchKind303
    var match: SpouseCandidate303? = nil
    var count: Int = 0
}

enum SpouseRootsLogic303 {
    /// The suggestion list returns at most this many members; a full page may hide more matches.
    static let page = 5

    static let stateNone = ""
    static let stateLinked = "linked"
    static let stateNotFound = "notFound"
    static let stateAmbiguous = "ambiguous"
    static let stateRetry = "retry"

    /// Case-insensitive, trimmed, collapsed spaces, punctuation ignored ("A. Rahman" == "a rahman").
    static func normalize(_ s: String) -> String {
        let n = s.precomposedStringWithCompatibilityMapping.lowercased()
        var out = ""
        for ch in n {
            if ch.isLetter || ch.isNumber { out.append(ch) } else { out.append(" ") }
        }
        return out.split(whereSeparator: { $0 == " " }).joined(separator: " ")
    }

    /// Tharavad names: same as names, and spaces ignored too ("Puthan Veettil" == "Puthanveettil").
    static func normalizeHouse(_ s: String) -> String { normalize(s).replacingOccurrences(of: " ", with: "") }

    static func namesMatch(_ a: String, _ b: String) -> Bool {
        let x = normalize(a)
        return !x.isEmpty && x == normalize(b)
    }

    static func housesMatch(_ a: String, _ b: String) -> Bool {
        let x = normalizeHouse(a)
        return !x.isEmpty && x == normalizeHouse(b)
    }

    /// Picks the spouse from the suggestion lists.
    /// - byName / byHouse: results of searching the shared list by the spouse's name and by the spouse's Tharavad; nil = lookup failed.
    /// - A list shorter than `page` is complete for its search, so exact matches inside it are all the matches there are.
    /// - Auto-link only when exactly one approved member has exactly this name AND this Tharavad and the complete list was visible.
    static func decide(selfUid: String, selfEmail: String, spouseName: String, spouseHouse: String,
                       byName: [SpouseCandidate303]?, byHouse: [SpouseCandidate303]?) -> SpouseMatchResult303 {
        if normalize(spouseName).isEmpty || normalizeHouse(spouseHouse).isEmpty { return SpouseMatchResult303(kind: .none) }
        if byName == nil && byHouse == nil { return SpouseMatchResult303(kind: .incomplete) }
        let complete = (byName != nil && byName!.count < page) || (byHouse != nil && byHouse!.count < page)
        var seen = Set<String>()
        var pool: [SpouseCandidate303] = []
        for c in (byName ?? []) + (byHouse ?? []) where !seen.contains(c.uid) {
            seen.insert(c.uid)
            pool.append(c)
        }
        let me = selfEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exact = pool.filter { c in
            !c.uid.isEmpty && c.uid != selfUid && !c.email.isEmpty &&
            (me.isEmpty || c.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != me) &&
            namesMatch(c.fullName, spouseName) && housesMatch(c.houseName, spouseHouse)
        }
        if !complete {
            return exact.count > 1 ? SpouseMatchResult303(kind: .ambiguous, count: exact.count)
                                   : SpouseMatchResult303(kind: .incomplete, count: exact.count)
        }
        switch exact.count {
        case 0: return SpouseMatchResult303(kind: .none)
        case 1: return SpouseMatchResult303(kind: .one, match: exact[0], count: 1)
        default: return SpouseMatchResult303(kind: .ambiguous, count: exact.count)
        }
    }

    /// Never change a spouse email the member linked (or typed) themselves; only an empty one or one filled earlier by this auto-link.
    static func mayAutoLink(currentSpouseEmail: String, autoEmail: String) -> Bool {
        let cur = currentSpouseEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return cur.isEmpty || cur == autoEmail.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Member-friendly status line under Family Roots ("" = nothing to show).
    static func statusText(state: String, spouseName: String, matchedName: String, bothSides: Bool) -> String {
        let m = matchedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = m.isEmpty ? spouseName.trimmingCharacters(in: .whitespacesAndNewlines) : m
        switch state {
        case stateLinked: return bothSides ? "✓ Linked to \(name)" : "✓ Linked to \(name) on your side. It completes when they add you too."
        case stateNotFound: return "Saved — we'll link automatically once they join"
        case stateAmbiguous: return "More than one member matches this name and Tharavad. Please link your spouse with their email above."
        case stateRetry: return "Saved. We'll try linking again next time you open your profile."
        default: return ""
        }
    }
}
