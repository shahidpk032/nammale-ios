import Foundation

/// 3.0.8: Global open-to-read "Seen by" view counter backed by Cloudflare Worker /v308/post-seen.
/// Records a view ONLY when a member actually opens and reads a post (never on passive feed scroll),
/// deduplicated per member globally across iPhone and Android.
@MainActor
final class SeenBy308: ObservableObject {
    static let shared = SeenBy308()

    @Published private(set) var counts: [String: Int] = [:]

    private let endpoint = "https://nammale-live-rates.mshahid.workers.dev/v308/post-seen"
    private let defaultsKey = "nt_seen308_recorded_ids"
    private var recorded: Set<String>
    private var lastFetched: [String: Date] = [:]
    private var inflightRecord: Set<String> = []

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        self.recorded = Set(saved)
    }

    func count(for postId: String, baseline: Int = 0) -> Int {
        max(counts[postId] ?? 0, baseline)
    }

    /// Call ONLY when a member opens and reads a post detail / episode / photo / announcement.
    func recordOpen(postId: String, baseline: Int = 0) async {
        let cleanId = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else { return }
        if baseline > (counts[cleanId] ?? 0) {
            counts[cleanId] = baseline
        }
        guard let uid = Graph.uid, !uid.isEmpty else { return }
        if recorded.contains(cleanId) {
            await prefetch(ids: [cleanId], force: false)
            return
        }
        guard !inflightRecord.contains(cleanId) else { return }
        inflightRecord.insert(cleanId)
        defer { inflightRecord.remove(cleanId) }

        guard let url = URL(string: endpoint) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["postId": cleanId, "uid": uid, "baseline": max(baseline, counts[cleanId] ?? 0)]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let seen = obj["seenCount"] as? Int {
                counts[cleanId] = max(counts[cleanId] ?? 0, seen, baseline)
                lastFetched[cleanId] = Date()
                recorded.insert(cleanId)
                let trimmed = Array(recorded.suffix(1500))
                UserDefaults.standard.set(trimmed, forKey: defaultsKey)
                ReadCache.recordFreshViews(postId: cleanId, views: counts[cleanId] ?? seen)
            }
        } catch {
            // Non-blocking: ignore transient network errors
        }
    }

    /// Batch-fetch global counts for visible feed posts (up to 60 per request).
    func prefetch(ids: [String], force: Bool = false) async {
        let now = Date()
        var wanted: [String] = []
        var seenSet = Set<String>()
        for raw in ids {
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, !seenSet.contains(id) else { continue }
            seenSet.insert(id)
            if !force, let ts = lastFetched[id], now.timeIntervalSince(ts) < 60 { continue }
            wanted.append(id)
        }
        guard !wanted.isEmpty else { return }

        var idx = 0
        while idx < wanted.count {
            let end = min(idx + 60, wanted.count)
            let batch = Array(wanted[idx..<end])
            idx = end
            for id in batch { lastFetched[id] = now }
            let joined = batch.joined(separator: ",")
            guard let encoded = joined.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "\(endpoint)?ids=\(encoded)") else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard (resp as? HTTPURLResponse)?.statusCode == 200 else { continue }
                if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let map = obj["counts"] as? [String: Int] {
                    for (k, v) in map where v > (counts[k] ?? 0) {
                        counts[k] = v
                    }
                }
            } catch {
                // Non-blocking
            }
        }
    }
}
