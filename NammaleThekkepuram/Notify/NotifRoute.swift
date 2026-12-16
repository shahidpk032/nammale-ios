import Foundation

/// 2.8.2: where a tapped notification opens (same rules as Android NotifRoute).
/// - Sports game alerts (Worker: type smart, kind sports, route "walkers") open Sports. The Worker adds "kind" to the
///   iOS APNs payload from 2.8.2; older pushes without it keep the old behaviour.
/// - A real post id opens the post (post/<id>).
/// - Marker post ids used only to avoid duplicate alerts (podnew_, pod_, fog_, wx_, dg_, ann_, bm_, missed_) are not posts:
///   the payload route is used instead (podcast/<id>, rate/gold, home ...).
/// - Otherwise the payload route, or nil (stay where the app is).
enum NotifRoute {
    static let markers = ["podnew_", "pod_", "fog_", "wx_", "dg_", "ann_", "bm_", "missed_"]

    static func isMarker(_ postId: String) -> Bool { markers.contains { postId.hasPrefix($0) } }

    static func resolve(postId: String?, route: String?, kind: String? = nil, type: String? = nil) -> String? {
        let pid = (postId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let r = (route ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let k = (kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if k == "sports" || type == "sports" { return "sports" }
        if !pid.isEmpty && !isMarker(pid) { return "post/\(pid)" }
        if !r.isEmpty { return r == "welcome" ? "rules" : r }
        if pid.hasPrefix("podnew_") || pid.hasPrefix("pod_") {
            let id = String(pid.drop(while: { $0 != "_" }).dropFirst())
            return id.isEmpty ? "podcast" : "podcast/\(id)"
        }
        if pid.hasPrefix("dg_") { return "rate/gold" }
        return nil
    }
}
