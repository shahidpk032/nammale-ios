import Foundation

// =====================================================================================
// 2.8.3 Achievement medal animation (owner: "if memeber achived in app, achivment section, give a medal animation depends on achivement").
// Every achievement maps to a Bronze / Silver / Gold medal; a newly earned one plays once (remembered on this device per member).
// Pure rules (Foundation only, tested in CI). Same mapping as Android data/Medals.kt.
// =====================================================================================
enum MedalTier: Int { case bronze = 0, silver = 1, gold = 2
    var label: String { switch self { case .bronze: return "Bronze"; case .silver: return "Silver"; case .gold: return "Gold" } }
    var emoji: String { switch self { case .bronze: return "🥉"; case .silver: return "🥈"; case .gold: return "🥇" } }
}

struct Medal: Equatable { let key: String; let tier: MedalTier; let emoji: String; let label: String; let how: String }

enum MedalLogic {
    /// Server badge key -> medal tier (harder / rarer achievements get a better medal).
    static func tierOf(badgeKey k: String) -> MedalTier {
        switch k {
        case "creator", "founder", "top_member", "one_year", "admin": return .gold
        case "walker", "first_post", "verified": return .bronze
        default: return .silver   // volunteer, helper, carpool, reporter, events, connector, helpful, business
        }
    }

    static func fromBadge(key: String, emoji: String, label: String, how: String) -> Medal {
        Medal(key: "badge_" + key, tier: tierOf(badgeKey: key), emoji: emoji, label: label, how: how)
    }

    /// Frequent Visitor tiers (7 / 30 / 100 active days) are their own medals.
    static func visitMedals(days: Int, tiers: [(name: String, emoji: String, days: Int)]) -> [Medal] {
        tiers.filter { days >= $0.days }.map { t in
            let tier: MedalTier = t.name.lowercased() == "gold" ? .gold : (t.name.lowercased() == "silver" ? .silver : .bronze)
            return Medal(key: "visit_" + t.name.lowercased(), tier: tier, emoji: t.emoji, label: "\(t.name) Frequent Visitor", how: "\(t.days) active days in the app")
        }
    }

    /// Medals not yet celebrated, best first. First run: at most firstRunMax play; everything earned is marked as seen.
    static func toCelebrate(earned: [Medal], seen: Set<String>, firstRun: Bool, firstRunMax: Int = 3) -> (play: [Medal], seen: Set<String>) {
        var keys = Set<String>(); var fresh: [Medal] = []
        for m in earned where !seen.contains(m.key) && !keys.contains(m.key) { keys.insert(m.key); fresh.append(m) }
        // stable sort, best tier first
        fresh = fresh.enumerated().sorted { a, b in a.element.tier.rawValue != b.element.tier.rawValue ? a.element.tier.rawValue > b.element.tier.rawValue : a.offset < b.offset }.map { $0.element }
        let play = firstRun ? Array(fresh.prefix(firstRunMax)) : fresh
        return (play, seen.union(earned.map { $0.key }))
    }
}
