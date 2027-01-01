import Foundation
import Combine
import FirebaseAuth

/// 3.0.5: Owner-only Ads On/Off setting backed by Cloudflare KV (zero Firebase reads).
@MainActor
final class AdsConfig305: ObservableObject {
    static let shared = AdsConfig305()
    static let ownerUid = "X4GCL7wU3pWBYIBwkL0M5qCimNf1"
    private static let endpoint = "https://nammale-live-rates.mshahid.workers.dev/v305/ads-config"
    private static let prefKey = "nt_ads_enabled_305"

    @Published var enabled: Bool

    private init() {
        if UserDefaults.standard.object(forKey: Self.prefKey) != nil {
            self.enabled = UserDefaults.standard.bool(forKey: Self.prefKey)
        } else {
            self.enabled = true
        }
    }

    static func isOwner(_ uid: String?) -> Bool {
        guard let u = uid, !u.isEmpty else { return false }
        return u == ownerUid
    }

    func refresh() async {
        guard let url = URL(string: Self.endpoint) else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let val = obj["adsEnabled"] as? Bool else { return }
        self.enabled = val
        UserDefaults.standard.set(val, forKey: Self.prefKey)
    }

    func setEnabled(_ on: Bool) async -> Bool {
        guard let user = Auth.auth().currentUser, Self.isOwner(user.uid) else { return false }
        guard let token = try? await user.getIDToken(), !token.isEmpty else { return false }
        guard let url = URL(string: Self.endpoint) else { return false }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["adsEnabled": on])
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ok = obj["ok"] as? Bool, ok,
              let val = obj["adsEnabled"] as? Bool else { return false }
        self.enabled = val
        UserDefaults.standard.set(val, forKey: Self.prefKey)
        return true
    }
}
