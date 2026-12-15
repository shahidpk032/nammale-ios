import SwiftUI
import FirebaseFirestore

// 2.6.0 (15 Dec 2026): port of ui/V260.kt. Ideas #100, #101 and #102 (display side). UI is locked: every new element
// reuses an existing style (TagChip, the Indigo semibold text link used by "View all", the muted note text, body text).
//  - Server fields written by the Cloudflare Worker: suggested_category, extracted_skills, cleaned_text (all optional;
//    a missing field shows nothing).
//  - "See in English" style translate link under a post (Gemini only on an explicit tap, cached 30 days).
//  - Job matching against the member's skills / profession inside the existing Jobs list (on the phone, no AI call).
//  - Quiet Gemini lines: empty-state text (one per section per language per member) and a welcome-back line in the
//    existing Home header text after 3+ days away (one per return). Smart search in the existing search field.
// Every Gemini call goes through AI.call (aiUsage caps + 30-day aiCache); on a cap or a failure the content stays as is.

private let bodyColor = Color(argb: 0xFF3A3350)

enum V260Lang {
    /// Main script of a text: Malayalam, Arabic or English (Latin / anything else).
    static func detect(_ text: String) -> String {
        var ml = 0, ar = 0, la = 0
        for u in text.unicodeScalars {
            switch u.value {
            case 0x0D00...0x0D7F: ml += 1
            case 0x0600...0x06FF, 0x0750...0x077F: ar += 1
            default: if CharacterSet.letters.contains(u) { la += 1 }
            }
        }
        if ml > 0 && ml >= ar && ml >= la { return "Malayalam" }
        if ar > 0 && ar >= la { return "Arabic" }
        return "English"
    }

    /// Translate into the member's language; when the post is already in it, offer English (or Malayalam for English posts).
    @MainActor static func target(_ source: String) -> String {
        let m = AI.memberLang()
        if m != source { return m }
        return source == "English" ? "Malayalam" : "English"
    }
}

// ------------------------------------------------------------------ #102 server fields
/// Subtle label on post / listing detail when the server suggests a different category. Nothing when missing or equal.
struct SuggestedCategoryLabel: View {
    let p: Post
    var body: some View {
        if let s = Cat.allCases.first(where: { $0.rawValue == p.suggestedCategory }), s != p.cat, s != .blood {   // 2.7.0 #110
            Text("Suggested category: \(s.label)").font(.system(size: 12)).foregroundColor(.muted)
        }
    }
}

/// Skill chips on job posts (existing TagChip style). A tap opens Jobs searched by that skill.
struct SkillChips: View {
    let p: Post
    let onSkill: (String) -> Void
    var body: some View {
        if p.cat == .jobs && !p.extractedSkills.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(p.extractedSkills, id: \.self) { s in
                        Button { onSkill(s) } label: { TagChip(s) }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Post body on the detail screen: cleaned_text for voice posts with an inline "Original" toggle, then the translate link.
struct PostBody260: View {
    let p: Post
    @State private var original = false
    var body: some View {
        let cleaned: String? = (p.xs("source") == "voice" && !p.cleanedText.isBlank && p.cleanedText != p.description.trimmed) ? p.cleanedText : nil
        let text = (cleaned != nil && !original) ? cleaned! : p.description
        if !text.isBlank { LinkText(text: text) }   // 2.3.1 #66 live links
        if cleaned != nil && !p.description.isBlank {
            Button(original ? "Cleaned text" : "Original") { original.toggle() }
                .font(.system(size: 13, weight: .semibold)).foregroundColor(.indigo).buttonStyle(.plain)
        }
        TranslateLink(key: p.id, text: [p.title, text].filter { !$0.isBlank }.joined(separator: "\n"))
    }
}

/// "See in English" style link. Gemini runs only when tapped; failure or a cap hides the link quietly.
struct TranslateLink: View {
    let key: String
    let text: String
    @State private var translated: String? = nil
    @State private var showing = false
    @State private var busy = false
    @State private var failed = false
    var body: some View {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        if letters >= 12 && !failed {
            let target = V260Lang.target(V260Lang.detect(text))
            if showing, let t = translated { Text(t).font(.system(size: 15)).foregroundColor(bodyColor) }
            Button(showing ? "See original" : "See in \(target)") {
                if translated != nil { showing.toggle(); return }
                if busy { return }
                busy = true
                Task { @MainActor in
                    let r = await AI.translate(text, to: target)
                    busy = false
                    if let r = r { translated = r; showing = true } else { failed = true }
                }
            }
            .font(.system(size: 13, weight: .semibold)).foregroundColor(.indigo).buttonStyle(.plain)
            .onChange(of: text) { _ in translated = nil; showing = false; failed = false }
        }
    }
}

// ------------------------------------------------------------------ #100 job matching (on the phone, no AI call)
enum JobMatch {
    static func terms(_ u: UserProfile) -> [String] {
        let prof = u.profession.replacingOccurrences(of: " and ", with: ",")
            .components(separatedBy: CharacterSet(charactersIn: ",/&;"))
        var seen = Set<String>(), out: [String] = []
        for t in (u.skills + prof).map({ $0.trimmed.lowercased() }) where t.count >= 3 && !seen.contains(t) { seen.insert(t); out.append(t) }
        return out
    }

    private static func jobSkills(_ p: Post) -> [String] {
        var own: [String] = []
        if let a = p.x["skills"] as? [Any] { own = a.compactMap { $0 as? String } }
        else if let s = p.x["skills"] as? String { own = s.components(separatedBy: ",") }
        var seen = Set<String>(), out: [String] = []
        for s in (p.extractedSkills + own).map({ $0.trimmed }) where s.count >= 2 && !seen.contains(s.lowercased()) { seen.insert(s.lowercased()); out.append(s) }
        return out
    }

    /// Skills of this job that match the member (empty = no match, or not a job).
    static func matches(_ p: Post, _ terms: [String]) -> [String] {
        if p.cat != .jobs || terms.isEmpty { return [] }
        let hit = jobSkills(p).filter { s in
            let l = s.lowercased()
            return terms.contains { t in l.contains(t) || (l.count >= 3 && t.contains(l)) }
        }
        if !hit.isEmpty { return Array(hit.prefix(3)) }
        let role = (p.xs("role") + " " + p.title).lowercased()
        return Array(terms.filter { $0.count >= 4 && role.contains($0) }.prefix(2))
    }
}

/// Small line above a matching job card inside the Jobs list (same Indigo semibold 12 pt text style).
struct JobMatchLine: View {
    let skills: [String]
    var body: some View {
        if !skills.isEmpty {
            Text("Matches your skills: " + skills.joined(separator: ", "))
                .font(.system(size: 12, weight: .semibold)).foregroundColor(.indigo).padding(.leading, 4)
        }
    }
}

/// 2.6.0: the app / phone language code ("ml", "en", "ar"), written to users/{uid}.lang on launch when it changed.
enum AppLang {
    static func code() -> String {
        let l = Locale.preferredLanguages.first.map { String($0.prefix(2)) } ?? "en"
        return l == "ml" || l == "ar" ? l : "en"
    }
    static func sync(_ p: UserProfile) async {
        let c = code()
        if p.uid.isEmpty || p.lang == c { return }
        try? await Graph.db.collection("users").document(p.uid).updateData(["lang": c])
    }
}

// ------------------------------------------------------------------ #101 quiet lines
@MainActor
enum V260Lines { static var empty: [String: String] = [:] }

/// Existing empty-state card; the text becomes one warm Gemini line (once per section, language and member).
struct SmartEmpty: View {
    let section: String
    let fallback: String
    @State private var line: String? = nil
    var body: some View {
        Empty(line ?? V260Lines.empty[section] ?? fallback)
            .task(id: section) {
                if V260Lines.empty[section] != nil { return }
                let first = Graph.me.firstName
                let l = await AI.oneLine("empty|\(section)|\(Graph.uid ?? "")|\(first)",
                    prompt: "The '\(section)' section of the app has no posts right now. Member's first name: \(first.ifBlank("friend")). " +
                        "Gently suggest what they could do next (for example share something here, or check back soon).")
                if let l = l { V260Lines.empty[section] = l; line = l }
            }
    }
}

/// Welcome-back line for the existing Home header text: only after 3+ days away, one Gemini line per return.
@MainActor
enum WelcomeBack {
    private static let awaySec: Double = 3 * 86_400
    private static let showSec: Double = 24 * 3_600
    private static var checked = false
    private static var d: UserDefaults { .standard }
    private static func k(_ n: String) -> String { "v260_\(n)_\(Graph.uid ?? "")" }

    /// Once per app start: returns the previous visit time when this open is a return after 3+ days (0 otherwise).
    static func check() -> Double {
        guard Graph.uid != nil else { return 0 }
        let now = Date().timeIntervalSince1970
        if !checked {
            checked = true
            let last = d.double(forKey: k("lastSeen"))
            d.set(now, forKey: k("lastSeen"))
            if last > 0 && now - last >= awaySec {
                d.set(now, forKey: k("returnAt")); d.set(last, forKey: k("awayFrom")); d.removeObject(forKey: k("line"))
            }
        }
        let ret = d.double(forKey: k("returnAt"))
        return ret > 0 && now - ret < showSec ? d.double(forKey: k("awayFrom")) : 0
    }
    static func saved() -> String? { d.string(forKey: k("line")).flatMap { $0.isBlank ? nil : $0 } }
    static func save(_ l: String) { d.set(l, forKey: k("line")) }
    static func returnAt() -> Double { d.double(forKey: k("returnAt")) }

    /// Makes the line once per return (cached), using the Home feed already loaded. nil = keep the normal header text.
    static func line(posts: [Post]) async -> String? {
        let since = check()
        if since <= 0 { return nil }
        if let s = saved() { return s }
        let me = Graph.me
        let sinceMs = Int64(since * 1000)
        let fresh = posts.filter { ($0.approvedAt > 0 ? $0.approvedAt : $0.createdAt) > sinceMs && $0.posterUid != Graph.uid }
        let terms = JobMatch.terms(me)
        let jobs = fresh.filter { !JobMatch.matches($0, terms).isEmpty }.count
        let days = max(3, Int((Date().timeIntervalSince1970 - since) / 86_400))
        let l = await AI.oneLine("welcome|\(Graph.uid ?? "")|\(Int64(returnAt()))",
            prompt: "Welcome a member back after \(days) days away. First name: \(me.firstName.ifBlank("friend")). " +
                "New community posts since then: \(fresh.count). New jobs matching their skills: \(jobs). " +
                "Mention the most useful of these in one line." + (Suggest.shared.welcome.map { " Also suggested for them: " + $0 + "." } ?? ""))   // 2.7.0 #105
        if let l = l { save(l) }
        return l
    }
}
