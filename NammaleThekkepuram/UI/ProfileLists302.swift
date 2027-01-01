import Foundation
import FirebaseFirestore

/// 3.0.2: shared member-added Professions and Skills, stored in ONE document config/profileLists
/// {professions: [String], skills: [String]}. Read once per app session (1 read for both lists, like Tharavads),
/// built-in picks always shown first. New entries are appended with arrayUnion (no extra read).
@MainActor
enum ProfileLists302 {
    private static var professionsCache: [String]? = nil
    private static var skillsCache: [String]? = nil
    private static var loaded = false

    static let builtinProfessions = ["Engineer", "IT / Software", "Accounts / Finance", "Sales / Marketing", "Healthcare", "Business Owner", "Teacher", "Driver / Logistics"]

    static var professions: [String] { professionsCache ?? [] }
    static var skills: [String] { skillsCache ?? [] }

    private static func clean(_ raw: String, min: Int, max: Int) -> String? {
        let t = raw.trimmed.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard t.count >= min && t.count <= max, t.contains(where: { $0.isLetter }) else { return nil }
        // Build 68 (Mohamed 29 Dec: "Dont add mistaken words"): never add emails, links or phone numbers to the shared list.
        guard !ProfileLists302.looksLikeContactOrLink(t) else { return nil }
        return t
    }
    /// True for emails (contains @), URLs (http://, https://, www. or a domain ending like .com/.net/.org/.ae/.in/.co)
    /// and phone numbers (5 or more digits).
    static func looksLikeContactOrLink(_ t: String) -> Bool {
        let l = t.lowercased()
        if l.contains("@") { return true }
        if l.contains("http://") || l.contains("https://") || l.contains("www.") || l.contains("://") { return true }
        for suffix in [".com", ".net", ".org", ".ae", ".in", ".co", ".io", ".me", ".uk", ".pk", ".info", ".xyz", ".edu", ".gov"] where l.contains(suffix) { return true }
        let digits = t.unicodeScalars.filter { CharacterSet.decimalDigits.contains($0) }.count
        if digits >= 5 { return true }
        let letters = l.filter { $0.isLetter }
        if letters.count < 2 { return true }
        if letters.count >= 4 && Set(letters).count == 1 { return true }
        let allowed = CharacterSet.letters.union(.whitespaces).union(CharacterSet(charactersIn: "/-&().+'"))
        let junk = t.unicodeScalars.filter { !allowed.contains($0) && !CharacterSet.decimalDigits.contains($0) }.count
        if junk > 0 && Double(junk) / Double(max(t.count, 1)) > 0.25 { return true }
        return false
    }
    static func cleanProfession(_ raw: String) -> String? { clean(raw, min: 2, max: 60) }
    static func cleanSkill(_ raw: String) -> String? { clean(raw, min: 2, max: 40) }

    /// Case-insensitive merge keeping first spelling.
    static func merge(_ lists: [String]...) -> [String] {
        var seen = Set<String>()
        return lists.flatMap { $0 }.map { $0.trimmed }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// Loads the shared lists once per session. Returns (professions, skills); cached / empty if offline.
    static func load() async -> (professions: [String], skills: [String]) {
        if loaded { return (professions, skills) }
        #if SCREENSHOTS
        loaded = true
        return ([], [])
        #else
        if let d = try? await Graph.db.document("config/profileLists").getDocument() {
            let m = d.data() ?? [:]
            professionsCache = merge((m["professions"] as? [String]) ?? [])
            skillsCache = merge((m["skills"] as? [String]) ?? [])
            loaded = true
        }
        return (professions, skills)
        #endif
    }

    /// After a successful registration / profile save: add any new custom profession or skills to the shared list.
    static func saveNewIfMissing(profession: String, skills: [String]) async {
        var data: [String: Any] = [:]
        if let p = cleanProfession(profession) {
            let known = merge(builtinProfessions, professions).map { $0.lowercased() }
            if !known.contains(p.lowercased()) {
                professionsCache = merge(professions, [p])
                data["professions"] = FieldValue.arrayUnion([p])
            }
        }
        let knownSkills = Set(merge(SKILL_SUGGESTIONS, skillsCache ?? []).map { $0.lowercased() })
        var newSkills: [String] = []
        for s in skills.compactMap({ cleanSkill($0) }) where !knownSkills.contains(s.lowercased()) && !newSkills.contains(where: { $0.lowercased() == s.lowercased() }) {
            newSkills.append(s)
        }
        if !newSkills.isEmpty {
            skillsCache = merge(skillsCache ?? [], newSkills)
            data["skills"] = FieldValue.arrayUnion(newSkills)
        }
        guard !data.isEmpty else { return }
        try? await Graph.db.document("config/profileLists").setData(data, merge: true)
    }
}
