import Foundation
import Security

// 2.8.2 build 24: share-in from WhatsApp (or any app) on iPhone, like Android's share/ShareIn.kt.
// The share extension keeps what was shared in a keychain group that both the extension and the app can read
// (no App Group is needed). The app picks it up, opens New Post ("Review AI draft") and runs the quiet AI draft.
// Used by both targets: NammaleShare (the extension) and NammaleThekkepuram (the app). Foundation + Security only.

struct SharedPayload {
    var text: String
    /// JPEG, already made small in the extension (the app compresses it again like any post photo)
    var image: Data?
    var audio: Data?
    var audioMime: String
    var at: Double

    var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && image == nil && audio == nil }
}

enum ShareStore {
    static let accessGroup = "J35LR8WZ6W.com.mythekkepuram.shared"
    static let service = "com.mythekkepuram.share"
    /// The extension opens the app with this link; the app also checks for a pending share every time it comes to the front.
    static let openURL = URL(string: "mythekkepuram://share")!
    static let maxAudioBytes = 3 * 1024 * 1024      // same as Android
    static let maxTextChars = 4000                   // same as Android
    /// a share that was never opened in the app is dropped after a day
    static let maxAgeSeconds: Double = 24 * 3600

    // ---------- keychain ----------
    @discardableResult
    static func save(_ p: SharedPayload) -> Bool {
        clear()
        let meta: [String: Any] = [
            "text": String(p.text.prefix(maxTextChars)), "mime": p.audioMime, "at": p.at,
            "img": p.image != nil, "aud": p.audio != nil,
        ]
        guard let m = try? JSONSerialization.data(withJSONObject: meta) else { return false }
        if let i = p.image, !writeItem("image", i) { clear(); return false }
        if let a = p.audio, !writeItem("audio", a) { clear(); return false }
        if !writeItem("meta", m) { clear(); return false }     // written last: the app only ever sees a complete share
        return true
    }

    static var hasPending: Bool { readItem("meta") != nil }

    /// Reads the pending share and removes it (it is used once).
    static func take(now: Double = Date().timeIntervalSince1970) -> SharedPayload? {
        defer { clear() }
        guard let m = readItem("meta"), let o = (try? JSONSerialization.jsonObject(with: m)) as? [String: Any] else { return nil }
        let at = (o["at"] as? NSNumber)?.doubleValue ?? 0
        if now - at > maxAgeSeconds { return nil }
        let p = SharedPayload(
            text: o["text"] as? String ?? "",
            image: (o["img"] as? Bool) == true ? readItem("image") : nil,
            audio: (o["aud"] as? Bool) == true ? readItem("audio") : nil,
            audioMime: o["mime"] as? String ?? "",
            at: at
        )
        return p.isEmpty ? nil : p
    }

    static func clear() {
        for a in ["meta", "image", "audio"] { SecItemDelete(query(a) as CFDictionary) }
    }

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: accessGroup,
        ]
    }

    private static func writeItem(_ account: String, _ data: Data) -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        var q = query(account)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    private static func readItem(_ account: String) -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    // ---------- pure helpers (unit tested in CI: ci/ShareStoreTests.swift) ----------
    /// MIME type sent to the AI for a shared audio file, from its file extension. nil = not audio.
    /// WhatsApp voice notes are .opus (Ogg Opus), forwarded audio is often .m4a / .mp3.
    static func audioMime(forExtension ext: String) -> String? {
        switch ext.lowercased() {
        case "opus", "ogg", "oga": return "audio/ogg"
        case "m4a", "mp4": return "audio/mp4"
        case "aac": return "audio/aac"
        case "mp3", "mpeg", "mpga": return "audio/mpeg"
        case "wav", "wave": return "audio/wav"
        case "flac": return "audio/flac"
        case "amr": return "audio/amr"
        case "aif", "aiff": return "audio/aiff"
        default: return nil
        }
    }

    /// MIME for an audio type identifier when the file has no usable extension.
    static func audioMime(forTypeIdentifier id: String) -> String {
        let s = id.lowercased()
        if s.contains("opus") || s.contains("ogg") { return "audio/ogg" }
        if s.contains("mpeg-4") || s.contains("m4a") || s.contains("mp4") { return "audio/mp4" }
        if s.contains("mp3") || s.contains("mpeg") { return "audio/mpeg" }
        if s.contains("wav") { return "audio/wav" }
        if s.contains("aac") { return "audio/aac" }
        if s.contains("amr") { return "audio/amr" }
        return "audio/ogg"
    }

    static func isImageExtension(_ ext: String) -> Bool {
        ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "bmp", "tif", "tiff"].contains(ext.lowercased())
    }

    static func isTextExtension(_ ext: String) -> Bool { ["txt", "text"].contains(ext.lowercased()) }

    /// Joins the text pieces of one share: trimmed, empty and repeated pieces dropped (WhatsApp often sends the same
    /// message as both the item text and a text attachment), at most 4000 characters.
    static func joinText(_ parts: [String]) -> String {
        var out: [String] = []
        for raw in parts {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty { continue }
            if out.contains(where: { $0 == t || $0.contains(t) }) { continue }
            out.removeAll { t.contains($0) }
            out.append(t)
        }
        return String(out.joined(separator: "\n").prefix(maxTextChars))
    }
}
