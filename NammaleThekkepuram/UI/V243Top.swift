import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// =====================================================================================
// 2.4.2 #90 Weekly top member picked by AI. The Worker scores the week every Friday 06:00 (UAE) and writes
// weeklyTop/pending; an admin previews / overrides / publishes (or it publishes itself 6 h later);
// weeklyTop/live is shown on Home as a small NtCard and the winner gets the "Top Member" badge.
// =====================================================================================
struct TopPick {
    let weekId: String, uid: String, name: String, reason: String, status: String
    let publishedAt: Date?
    let candidates: [(uid: String, name: String)]
    let stats: String

    static func from(_ d: [String: Any]?) -> TopPick? {
        guard let d = d, let uid = d["uid"] as? String, !uid.isEmpty else { return nil }
        func n(_ k: String) -> Int? { (d[k] as? NSNumber)?.intValue }
        let cands = (d["candidates"] as? [[String: Any]] ?? []).map { (uid: ($0["uid"] as? String) ?? "", name: ($0["name"] as? String) ?? "") }
        var parts: [String] = []
        if let v = n("posts") { parts.append("\(v) posts") }
        if let v = n("helps") { parts.append("\(v) helps") }
        if let v = n("checkins") { parts.append("\(v) check-ins") }
        if let v = n("quiz") { parts.append("\(v) quiz pts") }
        var pub = (d["publishedAt"] as? Timestamp)?.dateValue()
        if pub == nil, let ms = (d["publishedAtMs"] as? NSNumber)?.doubleValue { pub = Date(timeIntervalSince1970: ms / 1000) }
        return TopPick(weekId: (d["weekId"] as? String) ?? "", uid: uid, name: (d["name"] as? String) ?? "", reason: (d["reason"] as? String) ?? "",
                       status: (d["status"] as? String) ?? "", publishedAt: pub, candidates: cands, stats: parts.joined(separator: " · "))
    }
}

enum TopMemberApi {
    static func call(_ path: String, body: [String: Any]? = nil) async -> [String: Any]? {
        guard let user = Auth.auth().currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: V221Api.base + "/v243/" + path) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 40
        req.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        if let body = body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "content-type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
}

/// Home: small card above "Latest posts", shown for 2 days after the pick goes live (hidden when there is none).
struct TopMemberCard: View {
    @StateObject private var doc = LiveDoc<TopPick>(Graph.db.document("weeklyTop/live")) { TopPick.from($0.data()) }
    var body: some View {
        if let t = doc.value, t.status == "live", Date().timeIntervalSince(t.publishedAt ?? Date()) < 2 * 86400 {
            TopMemberCardBody(t: t).padding(.horizontal, 16)
        }
    }
}

struct TopMemberCardBody: View {
    let t: TopPick
    var body: some View {
        NtCard {
            HStack(spacing: 12) {
                Text("🏆").font(.system(size: 18)).frame(width: 40, height: 40).background(Circle().fill(Color.lavenderChip))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Top member this week").font(.system(size: 12)).foregroundColor(.muted)
                    NameWithBadge(prefix: "", name: t.name, uid: t.uid, size: 16)
                    Text(t.reason).font(.system(size: 13)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Admin panel > Weekly top member: preview, choose another candidate, edit the reason, publish.
struct AdminTopMemberScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var pending: TopPick? = nil
    @State private var live: TopPick? = nil
    @State private var loaded = false
    @State private var busy = false
    @State private var msg: String? = nil
    @State private var pick: String? = nil
    @State private var reason = ""

    private func load() async {
        let o = await TopMemberApi.call("top-pending")
        pending = TopPick.from(o?["pending"] as? [String: Any]); live = TopPick.from(o?["live"] as? [String: Any])
        pick = pending?.uid; reason = pending?.reason ?? ""; loaded = true
        if o == nil { msg = "Could not load. Check your connection." }
    }

    var body: some View {
        Screen("Weekly top member", onBack: { nav.back() }) {
            if !loaded {
                ProgressView().tint(Color.violet).frame(maxWidth: .infinity)
            } else {
                if let p = pending, p.status == "pending" {
                    NtCard {
                        Text("Week from " + p.weekId).font(.system(size: 12)).foregroundColor(.muted)
                        Text(p.name).font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
                        if !p.stats.isEmpty { Text(p.stats).font(.system(size: 12)).foregroundColor(.muted) }
                    }
                    if p.candidates.count > 1 {
                        Heading("Choose the member")
                        ChipRow(options: p.candidates.map { $0.name }, selected: p.candidates.first { $0.uid == pick }?.name) { n in
                            pick = p.candidates.first { $0.name == n }?.uid
                        }
                    }
                    Field("Reason shown to everyone", $reason, singleLine: false, minLines: 2)
                    Note("Publishing shows the card on Home, adds the Top Member badge and sends a notification to everyone. If nobody publishes, it goes live by itself 6 hours after the pick.")
                    PrimaryButton("Publish", busy: busy) {
                        busy = true
                        launch {
                            var b: [String: Any] = ["reason": String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))]
                            if let k = pick, k != p.uid { b["uid"] = k }
                            let r = await TopMemberApi.call("top-publish", body: b)
                            msg = (r?["ok"] as? Bool) == true ? "Published." : ((r?["error"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Could not publish.")
                            await load(); busy = false
                        }
                    }
                } else {
                    Empty("No pick is waiting for review. The next one is made on Friday at 6 AM (UAE time).")
                }
                SecondaryButton("Pick again with AI", enabled: !busy) {
                    busy = true
                    launch {
                        let r = await TopMemberApi.call("top-recompute", body: [:])
                        msg = (r?["ok"] as? Bool) == true ? "Picked again." : "Could not pick again."
                        await load(); busy = false
                    }
                }
                if let m = msg { Note(m) }
                if let l = live {
                    Heading("Live now")
                    NtCard {
                        Text(l.name).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                        Text(l.reason).font(.system(size: 13))
                    }
                }
            }
        }
        .task { await load() }
    }
}
