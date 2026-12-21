import SwiftUI
import FirebaseFirestore

// 2.8.7 (Mohamed 17 Dec 2026): Hidden Gems in the UAE, the 6th tile in Fun & Fitness. Port of Android ui/V287.kt.
// Weekly Gems: one real, sourced, lesser-known UAE place a week from Firestore config/hiddenGems {items:[...]}
// (config/* is readable by every signed-in member). Older gems stay below as an archive.
// Member Places: normal posts in category "gems" (always wait for an admin, live 365 days, never on Home).
// No new visual style: GradientCard, NtCard, Heading, Note, Pill and the existing PillTabs only. UI/AuthScreens.swift untouched.

struct GemSource: Hashable { let label: String; let url: String }

struct HiddenGem: Identifiable, Hashable {
    let id: String, week: String, name: String, what: String, why: String
    let emirate: String, area: String, mapsUrl: String, price: String, hours: String
    let bestTime: String, family: String, sources: [GemSource]
}

enum HiddenGems {
    private static func s(_ m: [String: Any], _ k: String) -> String { ((m[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Pure: Firestore items -> gems, newest week first; items without a name or a source are dropped (sourced only).
    static func parse(_ items: [Any]?) -> [HiddenGem] {
        (items ?? []).compactMap { $0 as? [String: Any] }.compactMap { m -> HiddenGem? in
            let src = ((m["sources"] as? [Any]) ?? []).compactMap { $0 as? [String: Any] }
                .map { GemSource(label: s($0, "label"), url: s($0, "url")) }.filter { $0.url.hasPrefix("http") }
            let name = s(m, "name")
            if name.isEmpty || src.isEmpty { return nil }
            let id = s(m, "id")
            return HiddenGem(id: id.isEmpty ? name : id, week: s(m, "week"), name: name, what: s(m, "what"), why: s(m, "why"),
                             emirate: s(m, "emirate"), area: s(m, "area"), mapsUrl: s(m, "mapsUrl"), price: s(m, "price"),
                             hours: s(m, "hours"), bestTime: s(m, "bestTime"), family: s(m, "family"), sources: src)
        }.sorted { $0.week > $1.week }
    }

    static func load() async -> [HiddenGem] {
        #if SCREENSHOTS
        return []
        #else
        guard let d = try? await Graph.db.document("config/hiddenGems").getDocument() else { return [] }
        return parse(d.data()?["items"] as? [Any])
        #endif
    }
}

struct WeeklyGemsBody: View {
    @EnvironmentObject var nav: Nav
    @State private var gems: [HiddenGem]? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GradientCard {
                Text("Hidden Gems in the UAE").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                Text("Fresh lesser-known UAE places added regularly, with real prices, timings and sources. Share your own good places under Member Places.")
                    .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            if let l = gems {
                if l.isEmpty { Empty("This week's gem is coming soon.") }
                else {
                    Heading("This week")
                    GemCard(g: l[0])
                    if l.count > 1 {
                        Heading("Earlier gems")
                        ForEach(l.dropFirst()) { GemCard(g: $0) }
                    }
                }
            } else {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            }
            Pill(text: "+ Post a place", filled: false, expand: true) { nav.go(Route.create(cat: "gems", share: false, edit: nil)) }
            Note("Prices and timings can change. Check the source before you go.")
        }
        .task { if gems == nil { gems = await HiddenGems.load() } }
    }
}

struct GemCard: View {
    let g: HiddenGem
    var body: some View {
        NtCard {
            Heading(g.name)
            Text([g.area, g.emirate].filter { !$0.isEmpty }.joined(separator: ", ")).font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo)
            if !g.what.isEmpty { Text(g.what).font(.system(size: 13)).foregroundColor(.ink) }
            if !g.why.isEmpty { Note("Why go: " + g.why) }
            ForEach([("Entry", g.price), ("Hours", g.hours), ("Best time", g.bestTime), ("Family", g.family)].filter { !$0.1.isEmpty }, id: \.0) { row in
                Text(row.0 + ": " + row.1).font(.system(size: 13)).foregroundColor(.ink)
            }
            HStack(spacing: 10) {
                if !g.mapsUrl.isEmpty { Pill(text: "Open in Maps", filled: false, expand: true) { Outbound.openUrl(g.mapsUrl) } }
                Pill(text: "Source", filled: false, expand: true) { Outbound.openUrl(g.sources[0].url) }
            }
            Note("Source: " + g.sources.map { $0.label.isEmpty ? $0.url : $0.label }.joined(separator: " · "))
        }
    }
}


// MARK: - 2.8.7 Knowledge hub (Mohamed 17 Dec: "Make tile category for each"). Port of Android KnowledgeHub.
// The 4 squeezed top pills are replaced by the same round-icon tiles as Help & Volunteer / Fun & Fitness, in one row of 4.
struct KnowledgeHub: View {
    let onPick: (Int) -> Void
    static let tiles: [Tile] = [Tile(label: "Quran", emoji: "📖", tint: .sky, route: "know/quran"),
                                Tile(label: "Hadith", emoji: "📚", tint: .sky, route: "know/hadith"),
                                Tile(label: "Tips", emoji: "💡", tint: .yellow, route: "know/tips"),
                                Tile(label: "Did you know", emoji: "❓", tint: .pink, route: "know/dyk")]
    static let labels = ["Quran", "Hadith", "Tips", "Did you know"]
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(Self.tiles.enumerated()), id: \.offset) { i, t in
                TileView(t: t) { onPick(i) }.frame(maxWidth: .infinity)
            }
        }.padding(.horizontal, -4).padding(.top, 8)
    }
}
