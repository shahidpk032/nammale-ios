import Foundation
import FirebaseAuth

/// 3.0.1: photo upload, saved posts list, and a small change check so the list opens quickly.
enum V301 {
    static let root = "https://nammale-live-rates.mshahid.workers.dev"
    static let pageSize = 15

    static let photoSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.urlCache = URLCache(memoryCapacity: 24_000_000, diskCapacity: 120_000_000, diskPath: "nt301photos")
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: cfg)
    }()

    static func idToken() async -> String? {
        guard let user = Auth.auth().currentUser else { return nil }
        return try? await user.getIDToken()
    }

    /// Upload a post photo. Returns an https link, or nil so the caller keeps the earlier save.
    static func uploadPhoto(_ data: Data) async -> String? {
        guard !data.isEmpty, data.count <= 2_000_000, let token = await idToken(),
              let url = URL(string: root + "/v301/photo/upload") else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        req.httpBody = data
        guard let (body, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let o = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let link = o["url"] as? String, link.hasPrefix("https://"), link.count <= 600 else { return nil }
        return link
    }

    static func refreshShared() {
        Task.detached(priority: .utility) {
            guard let token = await idToken(), let url = URL(string: root + "/v301/cache/refresh") else { return }
            var req = URLRequest(url: url, timeoutInterval: 12)
            req.httpMethod = "POST"
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data("{}".utf8)
            _ = try? await URLSession.shared.data(for: req)
        }
    }

    static func feedVersion() async -> String? {
        guard let url = URL(string: root + "/v301/feed-version") else { return nil }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 3.5)
        req.httpMethod = "GET"
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        if let s = o["rev"] as? String, !s.isEmpty { return s }
        if let n = o["rev"] as? NSNumber { return n.stringValue }
        return nil
    }

    static func photoData(from url: URL) async -> Data? {
        var req = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
        guard let (data, resp) = try? await photoSession.data(for: req) else { return nil }
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) { return nil }
        return data
    }

    private static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let d = base.appendingPathComponent("nt301", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    static var postsFile: URL { dir.appendingPathComponent("posts.json") }
    static var revFile: URL { dir.appendingPathComponent("posts.rev") }

    static func savePostsJSON(_ data: Data, rev: String?) {
        try? data.write(to: postsFile, options: .atomic)
        if let rev = rev { try? rev.write(to: revFile, atomically: true, encoding: .utf8) }
    }
    static func loadPostsJSON() -> Data? { try? Data(contentsOf: postsFile) }
    static func loadRev() -> String? {
        guard let s = try? String(contentsOf: revFile, encoding: .utf8) else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
