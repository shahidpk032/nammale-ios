import SwiftUI
import UIKit
import MessageUI
import UniformTypeIdentifiers

// =====================================================================================
// 2.8.5 AI CV maker (Jobs). Port of Android ui/Cv285.kt. The CV is kept ONLY on this phone (UserDefaults + Caches);
// nothing goes to our server (no Firestore, no Storage, no R2, no AI cache). The PDF never mentions the community or the app.
// =====================================================================================

@MainActor
enum CvLocal {
    private static let ud = UserDefaults.standard
    static func load(_ me: UserProfile?) -> CvData {
        if let s = ud.data(forKey: "cv285"), let d = try? JSONDecoder().decode(CvData.self, from: s) { return d }
        var d = CvData()
        if let me = me {
            d.name = me.fullName; d.role = me.profession; d.phone = me.phone; d.email = me.email
            d.location = [me.area, emirateName(me.emirate)].filter { !$0.isBlank }.joined(separator: ", ") + ", UAE"
            d.skills = me.skills
        }
        return d
    }
    static func save(_ d: CvData) { if let s = try? JSONEncoder().encode(d) { ud.set(s, forKey: "cv285") } }
    static var dir: URL {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("cv")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    static func pdf() -> URL? {
        let name = ud.string(forKey: "cv285_pdf") ?? ""
        if name.isEmpty { return nil }
        let u = dir.appendingPathComponent(name)
        let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.intValue ?? 0
        return size > 0 ? u : nil
    }
    static func setPdf(_ u: URL) { ud.set(u.lastPathComponent, forKey: "cv285_pdf") }
}

@MainActor
enum CvPdf {
    /// one A4 page; text that does not fit is cut so the CV always stays one page
    static func make(_ d: CvData) -> URL? {
        let dir = CvLocal.dir
        // only ever one CV file on the phone (our own cache folder)
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
        let url = dir.appendingPathComponent(CvLogic.fileName(d.name))
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let left: CGFloat = 44, width: CGFloat = 595 - 88, bottom: CGFloat = 842 - 40
        let indigo = UIColor(red: 0x20/255, green: 0x02/255, blue: 0x5A/255, alpha: 1)
        let ink = UIColor(red: 0x1C/255, green: 0x15/255, blue: 0x30/255, alpha: 1)
        let muted = UIColor(red: 0x6B/255, green: 0x64/255, blue: 0x80/255, alpha: 1)
        do {
            try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { ctx in
                ctx.beginPage()
                var y: CGFloat = 48
                func draw(_ text: String, size: CGFloat, color: UIColor, bold: Bool = false, indent: CGFloat = 0, gapAfter: CGFloat = 4) -> Bool {
                    let ps = NSMutableParagraphStyle(); ps.lineSpacing = 1.5
                    let s = NSAttributedString(string: text, attributes: [.font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size),
                                                                          .foregroundColor: color, .paragraphStyle: ps])
                    let h = ceil(s.boundingRect(with: CGSize(width: width - indent, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
                    if y + h > bottom { return false }
                    s.draw(with: CGRect(x: left + indent, y: y, width: width - indent, height: h), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                    y += h + gapAfter
                    return true
                }
                _ = draw(CvLogic.clean(d.name).ifBlank("Curriculum Vitae"), size: 24, color: indigo, bold: true, gapAfter: 2)
                if !d.role.isBlank { _ = draw(CvLogic.clean(d.role), size: 13, color: ink, bold: true, gapAfter: 2) }
                let contact = CvLogic.contactLine(d)
                if !contact.isBlank { _ = draw(contact, size: 10, color: muted, gapAfter: 8) }
                let line = UIBezierPath(); line.move(to: CGPoint(x: left, y: y)); line.addLine(to: CGPoint(x: left + width, y: y))
                UIColor(red: 0xE6/255, green: 0xDF/255, blue: 0xF3/255, alpha: 1).setStroke(); line.lineWidth = 1.2; line.stroke()
                y += 12
                outer: for (title, items) in CvLogic.sections(d) {
                    if !draw(title.uppercased(), size: 11, color: indigo, bold: true, gapAfter: 4) { break }
                    for it in items {
                        let bullet = title == "Experience" || title == "Education"
                        if !draw((bullet ? "•  " : "") + it, size: 10.5, color: ink, indent: bullet ? 6 : 0, gapAfter: 3) { break outer }
                    }
                    y += 8
                }
            }
            CvLocal.setPdf(url)
            return url
        } catch { return nil }
    }
}

/// Presents UIKit sheets (share sheet, Mail composer) over the current screen.
@MainActor
enum Presenter {
    static func top() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
    static func share(_ items: [Any]) {
        guard let vc = top() else { return }
        let a = UIActivityViewController(activityItems: items, applicationActivities: nil)
        a.popoverPresentationController?.sourceView = vc.view
        vc.present(a, animated: true)
    }
}

/// Email subject for the share sheet (Gmail and Mail fill the subject from it).
final class EmailItem: NSObject, UIActivityItemSource {
    let body: String
    let subject: String
    init(body: String, subject: String) { self.body = body; self.subject = subject }
    func activityViewControllerPlaceholderItem(_ c: UIActivityViewController) -> Any { body }
    func activityViewController(_ c: UIActivityViewController, itemForActivityType t: UIActivity.ActivityType?) -> Any? { body }
    func activityViewController(_ c: UIActivityViewController, subjectForActivityType t: UIActivity.ActivityType?) -> String { subject }
}

final class MailDelegate: NSObject, MFMailComposeViewControllerDelegate {
    static let shared = MailDelegate()
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
    }
}

struct CvMakerScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var d = CvLocal.load(Graph.me)
    @State private var skills = ""
    @State private var bulletsText = ""
    @State private var busy = false
    @State private var msg: String? = nil
    @State private var made: URL? = CvLocal.pdf()
    @State private var started = false

    private func current() -> CvData {
        var c = d; c.skills = CvLogic.splitList(skills)
        c.bullets = bulletsText.components(separatedBy: "\n").prefix(8).map { $0 }.filter { !$0.isBlank }
        return c
    }

    var body: some View {
        Screen("Make my CV", onBack: { CvLocal.save(current()); nav.back() }) {
            GradientCard {
                Text("A one-page CV with Smart CV Helper").font(.nt(size: 17, weight: .bold)).foregroundColor(.white)
                Text("Your CV stays on this phone only. We do not keep a copy.").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
            }
            NtCard {
                Field("Full name", Binding(get: { d.name }, set: { d.name = $0.take(60) }))
                Field("Job you are looking for", Binding(get: { d.role }, set: { d.role = $0.take(80) }))
                Field("Phone", Binding(get: { d.phone }, set: { d.phone = $0.take(25) }), keyboard: .phonePad)
                Field("Email", Binding(get: { d.email }, set: { d.email = $0.take(80) }), keyboard: .emailAddress)
                Field("Location (e.g. Al Nahda, Dubai, UAE)", Binding(get: { d.location }, set: { d.location = $0.take(60) }))
            }
            NtCard {
                Field("Experience (one line each: job, company, years, what you did)", Binding(get: { d.experience }, set: { d.experience = $0.take(1500); bulletsText = "" }), singleLine: false, minLines: 4)
                Field("Skills (comma separated)", Binding(get: { skills }, set: { skills = $0.take(400) }))
                Field("Education (one per line)", Binding(get: { d.education }, set: { d.education = $0.take(300) }), singleLine: false, minLines: 2)
                Field("Languages (e.g. English, Malayalam, Hindi, Arabic)", Binding(get: { d.languages }, set: { d.languages = $0.take(120) }))
            }
            PrimaryButton("Improve with Smart Helper", busy: busy) {
                if let e = CvLogic.error(current()) { msg = e; return }
                busy = true; msg = nil
                launch {
                    switch await AI.cvPolish(role: d.role, experience: d.experience, skills: skills, education: d.education) {
                    case let .ok(v, _):
                        d.summary = v.summary; bulletsText = v.bullets.joined(separator: "\n")
                        if !v.skills.isEmpty { skills = v.skills.joined(separator: ", ") }
                        msg = "Smart Helper wrote a draft below. Check every line and edit anything that is not right."
                    case let .limit(m): msg = m
                    case let .error(m): msg = m
                    }
                    busy = false
                }
            }
            if let m = msg { Note(m) }
            if !d.summary.isBlank || !bulletsText.isBlank {
                NtCard {
                    Heading("Smart draft (edit freely)")
                    Field("Profile summary", Binding(get: { d.summary }, set: { d.summary = $0.take(600) }), singleLine: false, minLines: 3)
                    Field("Experience points (one per line)", $bulletsText, singleLine: false, minLines: 4)
                }
            }
            PrimaryButton("Make my CV PDF") {
                let cur = current()
                if let e = CvLogic.error(cur) { msg = e; return }
                CvLocal.save(cur)
                let f = CvPdf.make(cur)
                made = f
                msg = f != nil ? "Your CV is ready: \(f!.lastPathComponent). Use Apply by email on any job to attach it." : "Could not make the PDF. Please try again."
            }
            if let f = made {
                SecondaryButton("Open or share my CV") { Presenter.share([f]) }
            }
            Note("Smart Helper only polishes your own words. Never add jobs, dates or qualifications you do not have.")
        }
        .onAppear {
            if !started { started = true; skills = d.skills.joined(separator: ", "); bulletsText = d.bullets.joined(separator: "\n") }
        }
        .onDisappear { CvLocal.save(current()) }
    }
}

/// Apply by email with a choice: attach the CV made in the app, choose a file from the phone, or send without
struct ApplyByEmailButton: View {
    let p: Post
    @State private var open = false
    @State private var pick = false
    @State private var cv: URL? = nil
    var body: some View {
        Pill(text: "Apply by email", icon: "envelope.fill", filled: false, expand: true) { cv = CvLocal.pdf(); open = true }
            .confirmationDialog("Apply by email", isPresented: $open, titleVisibility: .visible) {
                if let c = cv { Button("Attach my CV (\(c.lastPathComponent))") { Outbound.applyByEmail(p, attachment: c) } }
                Button("Choose a file from my phone") { pick = true }
                Button("Send without a CV") { Outbound.applyByEmail(p) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Attach your CV? Your email app opens with the cover letter; you check it and press send.")
            }
            .fileImporter(isPresented: $pick, allowedContentTypes: [.pdf, .image, UTType("com.microsoft.word.doc") ?? .data,
                                                                   UTType("org.openxmlformats.wordprocessingml.document") ?? .data]) { r in
                guard case let .success(u) = r else { return }
                // copy into our own temporary folder (the file goes straight from the phone to the email app)
                let ok = u.startAccessingSecurityScopedResource()
                defer { if ok { u.stopAccessingSecurityScopedResource() } }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("apply")
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(u.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                if (try? FileManager.default.copyItem(at: u, to: dest)) != nil { Outbound.applyByEmail(p, attachment: dest) }
                else { Toast.show("Could not open that file") }
            }
    }
}
