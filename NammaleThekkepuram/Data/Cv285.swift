import Foundation

/// 2.8.5 AI CV maker: pure logic (port of Android data/Cv285.kt). The CV lives only on the phone; nothing is saved on our server.
struct CvData: Codable, Equatable {
    var name = ""
    var role = ""
    var phone = ""
    var email = ""
    var location = ""
    var summary = ""
    var experience = ""
    var bullets: [String] = []
    var skills: [String] = []
    var education = ""
    var languages = ""
}

enum CvLogic {
    /// words that must never appear in a job application made from the app
    private static let BANNED = ["thekkepuram", "nammale"]

    private static func re(_ p: String, _ s: String, _ with: String) -> String {
        guard let r = try? NSRegularExpression(pattern: p) else { return s }
        return r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }

    static func clean(_ s: String) -> String {
        var t = s
        for b in BANNED { t = re("(?i)\\b" + b + "\\w*\\b", t, "") }
        t = re("[ \\t]{2,}", t, " ")
        t = re(" +([,.])", t, "$1")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func fileName(_ name: String) -> String {
        var n = re("[^A-Za-z0-9]+", name.trimmingCharacters(in: .whitespacesAndNewlines), "_")
        n = n.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        n = String(n.prefix(40))
        return (n.isEmpty ? "My" : n) + "_CV.pdf"
    }

    static func splitList(_ s: String) -> [String] {
        var out: [String] = []
        for part in re("[,\\n;•]+", s, "\u{1}").components(separatedBy: "\u{1}") {
            var t = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.hasPrefix("-") { t = String(t.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) }
            if !t.isEmpty && !out.contains(t) { out.append(t) }
        }
        return out
    }

    static func contactLine(_ d: CvData) -> String {
        [d.phone, d.email, d.location].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "  |  ")
    }

    private static func noDash(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("-") ? String(t.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) : t
    }

    /// the CV as titled sections, in print order (empty sections are left out)
    static func sections(_ d: CvData) -> [(String, [String])] {
        let exp = (d.bullets.isEmpty ? d.experience.components(separatedBy: "\n").map(noDash) : d.bullets).map(clean).filter { !$0.isEmpty }
        let skills = d.skills.map(clean).filter { !$0.isEmpty }.prefix(12).joined(separator: "  •  ")
        let all: [(String, [String])] = [
            ("Profile", [clean(d.summary)].filter { !$0.isEmpty }),
            ("Experience", Array(exp.prefix(8))),
            ("Skills", [skills].filter { !$0.isEmpty }),
            ("Education", d.education.components(separatedBy: "\n").map(clean).filter { !$0.isEmpty }),
            ("Languages", [clean(d.languages)].filter { !$0.isEmpty }),
        ]
        return all.filter { !$0.1.isEmpty }
    }

    static func error(_ d: CvData) -> String? {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if blank(d.name) { return "Add your name" }
        if blank(d.role) { return "Add the job you are looking for" }
        if blank(d.phone) && blank(d.email) { return "Add a phone number or email" }
        if blank(d.experience) && d.bullets.isEmpty { return "Add a few lines about your experience" }
        return nil
    }
}
