import Foundation

// 3.0.3 Build 64: "Update Available" popup rules. The popup only appears when the version live on the App Store
// (never TestFlight or In Review) is newer than the installed version. Pure logic, tested by ci/AppUpdate303Tests.swift.

struct AppUpdateInfo303: Equatable {
    var liveVersion: String
    var storeUrl: String
}

enum AppUpdateLogic303 {
    static let endpoint = "https://nammale-live-rates.mshahid.workers.dev/v303/app-update"
    static let defaultStoreUrl = "https://apps.apple.com/ae/app/id6845664119"
    static let checkEvery: TimeInterval = 6 * 3600
    static let laterCooldown: TimeInterval = 24 * 3600

    /// "3.0.2" -> [3, 0, 2]. nil when the text is not a clean version like 3.0 or 3.0.2.
    static func parts(_ v: String) -> [Int]? {
        let t = v.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t.count > 20 { return nil }
        let bits = t.split(separator: ".", omittingEmptySubsequences: false)
        if bits.count < 2 || bits.count > 4 { return nil }
        var out: [Int] = []
        for b in bits {
            if b.isEmpty || b.count > 6 || !b.allSatisfy({ $0.isASCII && $0.isNumber }) { return nil }
            guard let n = Int(b) else { return nil }
            out.append(n)
        }
        return out
    }

    /// -1 if a < b, 0 if equal, 1 if a > b. nil if either is not a clean version.
    static func compare(_ a: String, _ b: String) -> Int? {
        guard let x = parts(a), let y = parts(b) else { return nil }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0
            let q = i < y.count ? y[i] : 0
            if p != q { return p < q ? -1 : 1 }
        }
        return 0
    }

    /// True only when liveVersion is a clean version and installed is strictly older.
    static func isUpdateAvailable(installed: String, liveVersion: String) -> Bool {
        guard let c = compare(installed, liveVersion) else { return false }
        return c < 0
    }

    /// After "Later": hide for 24 hours, unless an even newer live version has come out since.
    static func isLaterSuppressed(liveVersion: String, dismissedVersion: String?, dismissedAt: Date?, now: Date) -> Bool {
        guard let dv = dismissedVersion, let at = dismissedAt, !dv.isEmpty else { return false }
        if let c = compare(dv, liveVersion), c < 0 { return false }   // newer live version -> ask again straight away
        let age = now.timeIntervalSince(at)
        return age >= 0 && age < laterCooldown
    }

    static func shouldShow(installed: String, liveVersion: String, dismissedVersion: String?, dismissedAt: Date?, now: Date) -> Bool {
        guard isUpdateAvailable(installed: installed, liveVersion: liveVersion) else { return false }
        return !isLaterSuppressed(liveVersion: liveVersion, dismissedVersion: dismissedVersion, dismissedAt: dismissedAt, now: now)
    }

    /// Ask the update check at most once every 6 hours.
    static func shouldCheck(lastCheck: Date?, now: Date) -> Bool {
        guard let l = lastCheck else { return true }
        let age = now.timeIntervalSince(l)
        return age < 0 || age >= checkEvery
    }

    /// Reads the iPhone part of the worker answer. nil when the answer is not usable.
    static func parse(_ data: Data) -> AppUpdateInfo303? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ios = obj["ios"] as? [String: Any] else { return nil }
        let live = ((ios["liveVersion"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var url = ((ios["storeUrl"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !url.hasPrefix("https://apps.apple.com/") && !url.hasPrefix("itms-apps://") { url = defaultStoreUrl }
        return AppUpdateInfo303(liveVersion: parts(live) == nil ? "" : live, storeUrl: url)
    }
}
