import Foundation
import UIKit
import MessageUI

/// Port of share/Outbound.kt: calls, WhatsApp chats, WhatsApp group sharing, maps, links.
@MainActor
enum Outbound {
    private static func open(_ s: String, fail: String? = nil) {
        guard let u = URL(string: s) else { if let f = fail { Toast.show(f) }; return }
        UIApplication.shared.open(u, options: [:]) { ok in if !ok, let f = fail { Toast.show(f) } }
    }

    // 2.5.0: job "Apply by email". Opens the email app (Gmail if installed, else mailto) with the recipient, subject and a cover letter from the
    // member's profile; the member edits it and sends it from the email app. Nothing is sent automatically.
    nonisolated static func isEmail(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count <= 120 && t.range(of: #"^[A-Za-z0-9._%+'-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$"#, options: .regularExpression) != nil
    }
    static func jobEmailSubject(_ p: Post) -> String { "Application for " + p.title.trimmed }   // next build: no app mention in job applications
    static func jobCoverLetter(_ p: Post, _ me: UserProfile) -> String {
        let company = p.xs("company").trimmed, name = me.fullName.trimmed, prof = me.profession.trimmed, phone = me.phone.trimmed
        var s = company.isBlank ? "Dear Hiring Manager,\n\n" : "Dear " + company + " Hiring Team,\n\n"
        s += "I am writing to apply for the position of " + p.title.trimmed + (company.isBlank ? "" : " at " + company) + ".\n\n"   // next build: no app mention in job applications
        if !prof.isBlank { s += "I currently work as " + ("aeiou".contains(prof.lowercased().first ?? "x") ? "an " : "a ") + prof + ". " }
        s += "I believe my experience and skills make me a good fit for this role, and I would welcome the chance to discuss how I can contribute to your team.\n\n"
        s += "I would be happy to share my CV and any further details you need.\n\n"
        s += "Thank you for your time and consideration.\n\nKind regards,\n"
        for line in [name, prof, phone] where !line.isBlank { s += line + "\n" }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func applyByEmail(_ p: Post, attachment: URL? = nil) {
        let to = p.xs("contactEmail").trimmed
        guard isEmail(to) else { Toast.show("No email on this post"); return }
        if let file = attachment {
            // 2.8.5: with a CV attached. Gmail's link cannot carry a file, so: Gmail installed -> iOS share sheet (pick Gmail;
            // the address is copied to paste in To); otherwise Apple Mail with everything filled in; otherwise the share sheet.
            // The file goes straight from the phone to the email app; nothing is uploaded to our server.
            let subject = jobEmailSubject(p), body = jobCoverLetter(p, Graph.me)
            let hasGmail = URL(string: "googlegmail://").map { UIApplication.shared.canOpenURL($0) } ?? false
            if !hasGmail && MFMailComposeViewController.canSendMail(), let vc = Presenter.top() {
                let m = MFMailComposeViewController()
                m.mailComposeDelegate = MailDelegate.shared
                m.setToRecipients([to]); m.setSubject(subject); m.setMessageBody(body, isHTML: false)
                if let data = try? Data(contentsOf: file) {
                    let ext = file.pathExtension.lowercased()
                    let mime = ext == "pdf" ? "application/pdf" : ext == "docx" ? "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                        : ext == "doc" ? "application/msword" : ext == "png" ? "image/png" : "image/jpeg"
                    m.addAttachmentData(data, mimeType: mime, fileName: file.lastPathComponent)
                }
                vc.present(m, animated: true)
                return
            }
            UIPasteboard.general.string = to
            Toast.show(hasGmail ? "Choose Gmail. The email address is copied: paste it in To." : "The email address is copied: paste it in To.")
            Presenter.share([EmailItem(body: body, subject: subject), file])
            return
        }
        var allowed = CharacterSet.alphanumerics; allowed.insert(charactersIn: "-._~")
        func q(_ v: String) -> String { v.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        let query = "?subject=" + q(jobEmailSubject(p)) + "&body=" + q(jobCoverLetter(p, Graph.me))
        guard let mail = URL(string: "mailto:" + to + query) else { Toast.show("No email app found"); return }
        // next build: open the Gmail app first when it is installed; otherwise fall back to the default mail app (mailto)
        if let gmailScheme = URL(string: "googlegmail://"), UIApplication.shared.canOpenURL(gmailScheme),
           let gmail = URL(string: "googlegmail:///co?to=" + q(to) + "&subject=" + q(jobEmailSubject(p)) + "&body=" + q(jobCoverLetter(p, Graph.me))) {
            UIApplication.shared.open(gmail, options: [:]) { ok in
                if !ok { UIApplication.shared.open(mail, options: [:]) { ok2 in if !ok2 { Toast.show("No email app found") } } }
            }
            return
        }
        UIApplication.shared.open(mail, options: [:]) { ok in if !ok { Toast.show("No email app found") } }
    }

    static func call(_ phone: String) {
        if phone.isBlank { Toast.show("No phone number on this post"); return }
        open("tel:" + Phone.forDial(phone), fail: "No phone app found")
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

    /// 2.9.4: Share message for News & Job posts via WhatsApp, with title, location, details, link and app store links.
    static func whatsAppShareText(_ p: Post) -> String {
        var lines: [String] = []
        let icon = p.cat == .jobs ? "💼" : "📰"
        lines.append("\(icon) *\(p.title.trimmed)*")
        if p.cat == .jobs {
            let co = p.xs("company").trimmed
            if !co.isBlank { lines.append("🏢 \(co)") }
        }
        let place = [p.area, emirateName(p.emirate)].filter { !$0.isBlank }.joined(separator: ", ")
        if !place.isBlank { lines.append("📍 \(place)") }
        let body = p.description.trimmed
        if !body.isBlank {
            lines.append("")
            lines.append(body.count > 600 ? String(body.prefix(597)).trimmed + "..." : body)
        }
        let email = p.xs("contactEmail").trimmed
        if p.cat == .jobs && !email.isBlank { lines.append("Email: \(email)") }
        let link = p.xs("link").trimmed
        if !link.isBlank {
            lines.append("")
            let src = p.xs("sourceName").trimmed
            lines.append(src.isBlank ? "More details: \(link)" : "More details (\(src)): \(link)")
        }
        lines.append("")
        lines.append("Shared from NAMMALE THEKKEPURAM")
        lines.append("Android: \(Links.play)")
        lines.append("iPhone: \(Graph.config.appStoreUrl.ifBlank(Links.appStore))")
        return lines.joined(separator: "\n")
    }

    /// 2.9.4: Opens WhatsApp to share a News or Job post with a friend or group (always active, even without poster phone).
    static func shareToWhatsApp(_ p: Post) { whatsAppGroup(whatsAppShareText(p)) }

    /// Post summary for a WhatsApp group, with the app link.
    static func summaryFor(_ p: Post) -> String {
        var lines = ["*\(p.cat.label)\(p.cat == .demise ? " · IMPORTANT" : (p.isUrgent ? " · URGENT" : ""))*", p.title]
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

    /// 2.3.2 #78: the member chooses the maps app (Apple Maps, Google Maps, Waze) for exact coordinates
    static func openMaps(_ lat: Double, _ lng: Double, label: String = "") {
        let ll = "\(lat),\(lng)"
        let q = Links.enc(label.trimmed.isBlank ? ll : label.trimmed)
        chooseMap([
            ("Apple Maps", "http://maps.apple.com/?ll=\(ll)&q=\(q)", nil),
            ("Google Maps", "comgooglemaps://?q=\(ll)&center=\(ll)", Geo.mapsUrl(lat, lng)),
            ("Waze", "waze://?ll=\(ll)&navigate=yes", "https://waze.com/ul?ll=\(ll)&navigate=yes"),
        ])
    }

    /// 2.3.2 #78: search a written place (venue / area) in the maps app the member chooses
    static func openAddress(_ address: String) {
        let a = address.trimmed
        if a.isBlank { return }
        let q = Links.enc(a)
        chooseMap([
            ("Apple Maps", "http://maps.apple.com/?q=\(q)", nil),
            ("Google Maps", "comgooglemaps://?q=\(q)", "https://www.google.com/maps/search/?api=1&query=\(q)"),
            ("Waze", "waze://?q=\(q)", "https://waze.com/ul?q=\(q)"),
        ])
    }

    /// System action sheet (no in-app UI change). Google Maps / Waze open their app when installed, otherwise the web page.
    private static func chooseMap(_ options: [(String, String, String?)]) {
        let sheet = UIAlertController(title: "Open with", message: nil, preferredStyle: .actionSheet)
        for (name, app, web) in options {
            sheet.addAction(UIAlertAction(title: name, style: .default) { _ in
                if let u = URL(string: app), web == nil || UIApplication.shared.canOpenURL(u) { open(app, fail: "No maps app found") }
                else if let w = web { open(w, fail: "No maps app found") }
            })
        }
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController else { open(options[0].1); return }
        while let p = top.presentedViewController { top = p }
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            pop.permittedArrowDirections = []
        }
        top.present(sheet, animated: true)
    }
    static func openUrl(_ url: String) { open(url) }
}
