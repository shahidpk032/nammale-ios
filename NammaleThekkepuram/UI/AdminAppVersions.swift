import SwiftUI
import FirebaseFirestore

// Next update: "App versions" breakdown for admins. Reads the members' recent-activity records once,
// only when an admin opens the Admin panel (no reads for regular members).

struct AppVersionRow: Identifiable {
    let version: String
    let total: Int
    let android: Int
    let ios: Int
    var id: String { version }
}

enum AppVersions {
    static let notReported = "Earlier version"

    private static func parts(_ v: String) -> [Int] {
        v.split(separator: ".").map { Int($0.filter { $0.isNumber }) ?? 0 }
    }

    /// newest version first; "Earlier version" last
    static func ordered(_ a: AppVersionRow, _ b: AppVersionRow) -> Bool {
        if a.version == notReported { return false }
        if b.version == notReported { return true }
        let x = parts(a.version), y = parts(b.version)
        for i in 0..<max(x.count, y.count) {
            let xi = i < x.count ? x[i] : 0, yi = i < y.count ? y[i] : 0
            if xi != yi { return xi > yi }
        }
        return false
    }

    /// newest version among this app's own version and every reported member version
    static func latest(_ rows: [AppVersionRow]) -> String {
        var best = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
        for r in rows where r.version != notReported {
            if ordered(AppVersionRow(version: r.version, total: 0, android: 0, ios: 0),
                       AppVersionRow(version: best, total: 0, android: 0, ios: 0)) { best = r.version }
        }
        return best
    }

    /// one read of the recent-activity records; nil if it could not be loaded
    static func load() async -> [AppVersionRow]? {
        guard let snap = try? await Graph.db.collection("presence").getDocuments(source: .server) else { return nil }
        var totals: [String: (Int, Int, Int)] = [:]
        for d in snap.documents {
            let raw = ((d.get("appVersion") as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let v = raw.isEmpty ? notReported : raw
            var c = totals[v] ?? (0, 0, 0)
            c.0 += 1
            switch (d.get("platform") as? String) ?? "" {
            case "android": c.1 += 1
            case "ios": c.2 += 1
            default: break
            }
            totals[v] = c
        }
        return totals.map { AppVersionRow(version: $0.key, total: $0.value.0, android: $0.value.1, ios: $0.value.2) }.sorted(by: ordered)
    }
}

struct AdminAppVersionsSection: View {
    @State private var rows: [AppVersionRow]? = nil
    @State private var loading = true
    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            Heading("App versions")
            NtCard {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    if loading {
                        Text("Loading…").font(.nt(size: 13)).foregroundColor(.muted)
                    } else if let list = rows {
                        if list.isEmpty {
                            Text("No members to show yet.").font(.nt(size: 13)).foregroundColor(.muted)
                        } else {
                            let all = list.reduce(0) { $0 + $1.total }
                            let known = list.filter { $0.version != AppVersions.notReported }
                            let top4 = Array(known.prefix(4))
                            let olderRows = Array(known.dropFirst(4)) + list.filter { $0.version == AppVersions.notReported }
                            let displayRows: [AppVersionRow] = olderRows.isEmpty ? top4 : top4 + [
                                AppVersionRow(
                                    version: "Older versions",
                                    total: olderRows.reduce(0) { $0 + $1.total },
                                    android: olderRows.reduce(0) { $0 + $1.android },
                                    ios: olderRows.reduce(0) { $0 + $1.ios }
                                )
                            ]
                            Text("\(all) members").font(.nt(size: 12)).foregroundColor(.muted)
                            ForEach(displayRows) { r in
                                let pct = all > 0 ? Int((Double(r.total) * 100.0 / Double(all)).rounded()) : 0
                                VStack(alignment: .leading, spacing: fit(3)) {
                                    HStack {
                                        Text(r.version).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                                        Spacer()
                                        Text("\(r.total) \(r.total == 1 ? "member" : "members") (\(pct)%)")
                                            .font(.nt(size: 14, weight: .bold)).foregroundColor(.brandText)
                                    }
                                    ProgressView(value: all > 0 ? Double(r.total) / Double(all) : 0)
                                        .tint(.brandText)
                                    if r.android + r.ios > 0 {
                                        Text("Android \(r.android) · iPhone \(r.ios)").font(.nt(size: 12)).foregroundColor(.muted)
                                    }
                                }
                            }
                            if !olderRows.isEmpty {
                                Note("\"Older versions\" groups earlier app versions together.")
                            }
                            NudgeOlderVersions(list: list)
                        }
                    } else {
                        Text("Could not load right now. Please try again later.").font(.nt(size: 13)).foregroundColor(.muted)
                    }
                }
                .padding(.vertical, fit(12)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task { rows = await AppVersions.load(); loading = false }
    }
}

// Next update (Mohamed: "put option to nudge users to update"): friendly reminder to members on older versions.
private struct NudgeOlderVersions: View {
    let list: [AppVersionRow]
    @State private var confirm = false
    @State private var sending = false
    @State private var result: String? = nil
    private var latest: String { AppVersions.latest(list) }
    private var older: Int {
        let top = AppVersionRow(version: latest, total: 0, android: 0, ios: 0)
        return list.filter { r in
            r.version == AppVersions.notReported || AppVersions.ordered(top, AppVersionRow(version: r.version, total: 0, android: 0, ios: 0))
        }.reduce(0) { $0 + $1.total }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            Button {
                confirm = true
            } label: {
                Text(sending ? "Sending…" : "Nudge older versions")
                    .font(.nt(size: 15, weight: .semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, fit(11))
                    .background(RoundedRectangle(cornerRadius: fit(14)).fill(older > 0 && !sending ? Color.indigo : Color.muted))
            }
            .buttonStyle(.plain)
            .disabled(older == 0 || sending)
            if older == 0 { Note("Everyone is on the latest version (\(latest)).") }
            if let r = result { Note(r) }
        }
        .alert("Nudge older versions?", isPresented: $confirm) {
            Button("Send reminder") { send() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(older) \(older == 1 ? "member" : "members") on a version older than \(latest) will get a friendly reminder to update NAMMALE THEKKEPURAM.")
        }
    }
    private func send() {
        sending = true; result = nil
        let v = latest
        Task {
            let res = await V250Api.post("/v297/nudge-update", ["latestVersion": v])
            await MainActor.run {
                if (res["ok"] as? Bool) == true {
                    let n = (res["nudged"] as? NSNumber)?.intValue ?? 0
                    let none = (res["noNotifications"] as? NSNumber)?.intValue ?? 0
                    var msg = "Reminder sent to \(n) \(n == 1 ? "member" : "members")."
                    if none > 0 { msg += " \(none) could not be reached because notifications are off for them." }
                    result = msg
                } else if (res["cooldown"] as? Bool) == true {
                    result = "A reminder was already sent in the last 12 hours. Please wait before sending another one."
                } else {
                    let e = (res["error"] as? String) ?? ""
                    result = e.isEmpty ? "Could not send the reminder right now. Please try again later." : e
                }
                sending = false
            }
        }
    }
}
