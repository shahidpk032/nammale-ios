import Foundation
import UIKit

/// Port of share/Outbound.kt: calls, WhatsApp chats, WhatsApp group sharing, maps, links.
@MainActor
enum Outbound {
    private static func open(_ s: String, fail: String? = nil) {
        guard let u = URL(string: s) else { if let f = fail { Toast.show(f) }; return }
        UIApplication.shared.open(u, options: [:]) { ok in if !ok, let f = fail { Toast.show(f) } }
    }

    static func call(_ phone: String) {
        if phone.isBlank { Toast.show("No phone number on this post"); return }
        open("tel:" + phone.filter { $0.isNumber || $0 == "+" }, fail: "No phone app found")
    }

    /// Opens a WhatsApp chat with `phone` and a prefilled message.
    static func whatsApp(_ phone: String, _ text: String) {
        if phone.isBlank { Toast.show("No WhatsApp number on this post"); return }
        open("https://wa.me/\(Phone.digits(phone))?text=\(Links.enc(text))", fail: "WhatsApp is not installed")
    }

    /// "Send to a WhatsApp group": WhatsApp only (the chat picker opens), never a system share sheet.
    /// The text always carries the app link so the post opens in the app.
    static func whatsAppGroup(_ text: String) {
        guard let u = URL(string: "whatsapp://send?text=\(Links.enc(text))"), UIApplication.shared.canOpenURL(u) else {
            Toast.show("WhatsApp is not installed"); return
        }
        UIApplication.shared.open(u)
    }

    /// Post summary for a WhatsApp group, with the app link.
    static func summaryFor(_ p: Post) -> String {
        var lines = ["*\(p.cat.label)\(p.isUrgent ? " · URGENT" : "")*", p.title]
        if !p.description.isBlank { lines.append(p.description.take(300)) }
        let place = [p.area, emirateName(p.emirate)].filter { !$0.isBlank }.joined(separator: ", ")
        if !place.isBlank { lines.append(place) }
        lines.append("")
        if p.cat == .demise {
            // 2.0.5: Demise News to a group carries the download links (App Store only once it is configured)
            lines += downloadLines(Graph.config.appStoreUrl.ifBlank(Links.appStore))
        } else {
            lines.append("Open in the Nammale Thekkepuram app: \(Links.post(p.id))")
        }
        return lines.joined(separator: "\n")
    }

    static func downloadLines(_ appStore: String) -> [String] {
        var l = ["Get the Nammale Thekkepuram app:", "Android: \(Links.play)"]
        if !appStore.isBlank { l.append("iPhone: \(appStore)") }
        return l
    }

    static func openMaps(_ lat: Double, _ lng: Double) { open(Geo.mapsUrl(lat, lng), fail: "No maps app found") }
    static func openUrl(_ url: String) { open(url) }
}
