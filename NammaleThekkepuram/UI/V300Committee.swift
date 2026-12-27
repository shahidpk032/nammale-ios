import SwiftUI
import FirebaseFirestore

// =====================================================================================
// 3.0.0 Committee: notes between FCB Dubai admins. They live in "committeeNotes", which the rules let only admins read,
// so no member's phone (or an older app version) can ever load them. To tell all members, admins use Announce on Home.
// =====================================================================================
struct CommitteeNote: Identifiable {
    let id: String, title: String, body: String, by: String, byName: String
    let createdAt: Int64
}

enum Committee300 {
    static var col: CollectionReference { Graph.db.collection("committeeNotes") }

    /// UAE rule changes are saved by the server as committee posts with a link; members see them in UAE Govt.
    static func isRuleAlert(_ p: Post) -> Bool {
        guard p.category == Cat.committee.rawValue else { return false }
        let source = p.xs("source")
        let marked = (p.x["ruleAlert"] as? Bool) == true || (p.x["uaeRuleAlert"] as? Bool) == true
            || source == "rule_alert" || source == "uae_rule_alert" || p.xs("kind") == "rule_alert"
        return marked || !p.xs("link").isBlank
    }

    static func map(_ s: QuerySnapshot) -> [CommitteeNote] {
        s.documents.map { d in
            let m = d.data()
            return CommitteeNote(id: d.documentID, title: m.str("title"), body: m.str("body"), by: m.str("by"), byName: m.str("byName"), createdAt: m.ms("createdAt"))
        }
    }

    @MainActor
    static func add(title: String, body: String) async throws {
        let data: Doc = ["title": title.trimmed.take(140), "body": body.trimmed.take(4000), "by": Graph.uid ?? "",
                         "byName": Graph.me.fullName.take(60), "createdAt": FieldValue.serverTimestamp()]
        try await col.document().setData(data)
    }
}

struct CommitteeScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    var body: some View {
        if session.state.isAdmin { CommitteeNotes300() } else {
            Screen("Committee", onBack: { nav.back() }) {
                NtCard(bg: .soft) {
                    NtIcon("committee", 40)
                    Heading("This page is only for admins")
                    Text("For news and notices for members, open News.").font(.nt(size: 15)).foregroundColor(.muted)
                    PrimaryButton("Open News") { nav.swap("cat/news") }
                }
            }
            .fab(Route?.none)
        }
    }
}

private struct CommitteeNotes300: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var notes = LiveList<CommitteeNote>(Committee300.col.order(by: "createdAt", descending: true).limit(to: 100), map: Committee300.map)
    /// notices posted before 3.0.0 (still in "posts"); members of the new app no longer see them
    @StateObject private var old = FeedModel(cats: [Cat.committee.rawValue])
    @State private var writing = false
    @State private var title = ""
    @State private var text = ""
    @State private var busy = false
    @State private var spec: ConfirmSpec? = nil

    private func save() {
        busy = true
        launch {
            let ok = (try? await Committee300.add(title: title, body: text)) != nil
            busy = false
            if ok { title = ""; text = ""; writing = false; Toast.show("Saved for admins only") } else { Toast.show("Could not save. Please try again.") }
        }
    }

    var body: some View {
        let before = (old.posts ?? []).filter { !Committee300.isRuleAlert($0) }
        Screen("Committee", onBack: { nav.back() }, subtitle: "Private, between admins") {
            if writing { form } else { PrimaryButton("New note to admins") { writing = true } }
            Note("Only admins can open this page. To tell all members, use Announce on Home.")
            if !notes.loaded { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
            else if notes.items.isEmpty { Empty("No notes yet.") }
            else { ForEach(notes.items) { n in card(n) } }
            if !before.isEmpty {
                SectionHead("Older notices")
                Note("Posted before this version. Members with the old app can still see them until they end.")
                ForEach(before) { p in CompactHomeCard(p: p) { nav.go(.post(p.id)) } }
            }
        }
        .fab(Route?.none)
        .confirm($spec)
    }

    private var form: some View {
        NtCard {
            Heading("New note to admins")
            Field("Title", Binding(get: { title }, set: { title = $0.take(140) }))
            Field("Note", Binding(get: { text }, set: { text = $0.take(4000) }), singleLine: false, minLines: 4)
            PrimaryButton("Save note", enabled: title.trimmed.count >= 3, busy: busy) { save() }
            SecondaryButton("Cancel") { writing = false }
        }
    }

    private func card(_ n: CommitteeNote) -> some View {
        NtCard {
            HStack { TagChip("Admins only"); Spacer(); Text(timeAgo(n.createdAt)).font(.nt(size: 12)).foregroundColor(.muted) }
            Text(n.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            if !n.body.isBlank { Text(n.body).font(.nt(size: 15)).foregroundColor(.ink) }
            HStack {
                Text("By " + n.byName).font(.nt(size: 13)).foregroundColor(.muted)
                Spacer()
                Button("Delete") {
                    spec = ConfirmSpec(title: "Delete this note?", text: "This cannot be undone.", confirm: "Delete") {
                        launch { if (try? await Committee300.col.document(n.id).delete()) == nil { Toast.show("Could not delete. Please try again.") } }
                    }
                }
                .font(.nt(size: 14, weight: .semibold)).foregroundColor(.urgentRed).frame(minHeight: fit(44))
            }
        }
    }
}

/// UAE Govt: rule changes found by the server, newest first.
struct RuleAlerts300: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var feed = Feed300.shared
    var body: some View {
        let list = Array(feed.posts.filter { $0.status == "approved" && Committee300.isRuleAlert($0) }.sorted { $0.createdAt > $1.createdAt }.prefix(8))
        if !list.isEmpty {
            SectionHead("New rules and notices")
            ForEach(list) { p in
                NtCard(onClick: { nav.go(.post(p.id)) }) {
                    HStack { TagChip("Official", bg: Color(argb: 0xFFD3F3FE)); Spacer(); Text(timeAgo(p.approvedAt > 0 ? p.approvedAt : p.createdAt)).font(.nt(size: 12)).foregroundColor(.muted) }
                    Text(p.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    if !p.xs("link").isBlank {
                        Pill(text: ["Read more", p.xs("sourceName")].filter { !$0.isBlank }.joined(separator: " · "), filled: false) { Outbound.openUrl(p.xs("link")) }
                    }
                }
            }
        }
    }
}
