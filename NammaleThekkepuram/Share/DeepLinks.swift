import Foundation
import FirebaseAuth

/// Port of deeplink/DeepLinks.kt.
enum DeepLink: Equatable {
    /// https://my-thekkepuram.web.app/p/<postId>
    case openPost(String)
    /// 2.4.1 #85: the event QR at the venue (/p/<id>?checkin=1): open the event and check the member in
    case checkinPost(String)
    /// https://my-thekkepuram.web.app/invite?e=<email>&by=<uid> (WhatsApp fallback invite)
    case inviteInfo(email: String, by: String, refUid: String)
    /// Firebase email sign-in link (https://my-thekkepuram.firebaseapp.com/__/auth/links?...)
    case emailSignIn(link: String, email: String)
    /// 3.0.2: shared food coupon https://my-thekkepuram.web.app/coupon/<code>
    case coupon(String)
    case none
}

enum DeepLinks {
    static func parse(_ url: URL?) -> DeepLink {
        guard let url = url else { return .none }
        let link = url.absoluteString
        if Graph.auth.isSignIn(withEmailLink: link) {
            return .emailSignIn(link: link, email: (findParam(url, "e", 4) ?? "").lowercased())
        }
        let segs = url.pathComponents.filter { $0 != "/" }
        let q = query(url)
        if segs.count >= 2 && segs[0] == "p" && !segs[1].isBlank { return q["checkin"] == "1" ? .checkinPost(segs[1]) : .openPost(segs[1]) }
        if segs.first == "p", let id = q["id"], !id.isBlank { return .openPost(id) }
        if segs.count >= 2 && segs[0] == "coupon" && !segs[1].isBlank { return .coupon(segs[1].uppercased()) }
        if url.scheme == "mythekkepuram", url.host == "coupon", let c = segs.first, !c.isBlank { return .coupon(c.uppercased()) }
        if segs.first == "invite" { return .inviteInfo(email: (q["e"] ?? "").lowercased(), by: q["by"] ?? "", refUid: q["ref"] ?? "") }
        // custom scheme mythekkepuram://p/<id>
        if url.scheme == "mythekkepuram", url.host == "p", let id = segs.first { return .openPost(id) }
        return .none
    }

    private static func query(_ url: URL) -> [String: String] {
        var m: [String: String] = [:]
        for i in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] { m[i.name] = i.value ?? "" }
        return m
    }

    /// The invitee's email travels inside the nested continueUrl / link parameters of the sign-in link.
    private static func findParam(_ url: URL, _ name: String, _ depth: Int) -> String? {
        let q = query(url)
        if let v = q[name], !v.isBlank { return v }
        if depth <= 0 { return nil }
        for k in ["continueUrl", "link", "deep_link_id"] {
            guard let inner = q[k], let u = URL(string: inner) else { continue }
            if let v = findParam(u, name, depth - 1) { return v }
        }
        return nil
    }
}
