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
        VStack(alignment: .leading, spacing: 8) {
            Heading("📱 App versions")
            NtCard {
                VStack(alignment: .leading, spacing: 10) {
                    if loading {
                        Text("Loading…").font(.system(size: 13)).foregroundColor(.muted)
                    } else if let list = rows {
                        if list.isEmpty {
                            Text("No members to show yet.").font(.system(size: 13)).foregroundColor(.muted)
                        } else {
                            let all = list.reduce(0) { $0 + $1.total }
                            Text("\(all) members").font(.system(size: 12)).foregroundColor(.muted)
                            ForEach(list) { r in
                                let pct = all > 0 ? Int((Double(r.total) * 100.0 / Double(all)).rounded()) : 0
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(r.version).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                                        Spacer()
                                        Text("\(r.total) \(r.total == 1 ? "member" : "members") (\(pct)%)")
                                            .font(.system(size: 14, weight: .bold)).foregroundColor(.indigo)
                                    }
                                    ProgressView(value: all > 0 ? Double(r.total) / Double(all) : 0)
                                        .tint(.indigo)
                                    if r.android + r.ios > 0 {
                                        Text("Android \(r.android) · iPhone \(r.ios)").font(.system(size: 12)).foregroundColor(.muted)
                                    }
                                }
                            }
                            if list.contains(where: { $0.version == AppVersions.notReported }) {
                                Note("\"Earlier version\" means members whose app has not yet reported its version.")
                            }
                        }
                    } else {
                        Text("Could not load right now. Please try again later.").font(.system(size: 13)).foregroundColor(.muted)
                    }
                }
                .padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task { rows = await AppVersions.load(); loading = false }
    }
}
