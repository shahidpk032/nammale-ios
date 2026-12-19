import SwiftUI
import FirebaseFirestore
import CoreImage.CIFilterBuiltins
import AVFoundation
import Combine

// =====================================================================================
// 2.4.0: #82 AI duplicate-post check (Worker /v240/duplicate), #29/#80 Digital Member Card + payment records.
// Port of Android ui/V240.kt. Styles copied from existing components (Screen, NtCard, GradientCard, TagChip, ChipRow, MoreRow).
// =====================================================================================
struct MemberCardInfo { let memberNo: String; let code: String; let since: Int64 }
struct Payment: Identifiable {
    let id: String; let uid: String; let memberNo: String; let memberName: String; let house: String; let amount: Double
    let purpose: String; let note: String; let at: Date; let byName: String; let month: String; let receiptNo: String
    let correctionOf: String; let scanned: Bool
    // 2.4.0 #83: event fee payments (linked to the event post; recorded by the organiser or an admin)
    var eventId: String = ""; var eventTitle: String = ""; var byRole: String = ""
}
// 2.4.0 #83 event fee collection (list from the Worker: organisers cannot read other members' payments or cards)
struct EventPaid: Identifiable { let uid: String; let name: String; let memberNo: String; let amount: Double; let at: Date; var id: String { uid } }
struct EventAttendee: Identifiable { let uid: String; let name: String; let memberNo: String; let people: Int; var id: String { uid }
    // 2.4.1 #84 #85 (from the Worker): due = fee x payers, small kids free, checked in by the event QR, unpaid / pending / received
    var due: Double = 0; var payers: Int = 0; var freeKids: Int = 0; var attended = false; var status = "unpaid" }
struct EventFees { let paidCount: Int; let total: Double; let paid: [EventPaid]; let attending: [EventAttendee] }

enum V240Api {
    /// #82: every category, last 30 days, AI decides the borderline cases. (isDuplicate, existingPostId, existingTitle, reason)
    static func duplicate(cat: String, title: String, description: String, area: String, fields: [String: String]) async -> (Bool, String, String, String)? {
        guard let o = await V230Api.call("/v240/duplicate", ["category": cat, "title": title, "description": description, "area": area, "fields": fields]) else { return nil }
        return ((o["isDuplicate"] as? Bool) == true, o["existingPostId"] as? String ?? "", o["existingTitle"] as? String ?? "", o["reason"] as? String ?? "")
    }
    static func card() async -> MemberCardInfo? {
        guard let o = await V230Api.call("/v240/card", [:]) else { return nil }
        return MemberCardInfo(memberNo: o["memberNo"] as? String ?? "", code: o["code"] as? String ?? "", since: (o["since"] as? NSNumber)?.int64Value ?? 0)
    }
    static func paymentNotify(_ id: String) async { await V230Api.call("/v240/payment-notify", ["paymentId": id]) }
    /// #83: the organiser (or an admin) checks a Member Card for an event: uid + code from the QR, or the typed Member ID.
    static func eventMember(eventId: String, uid: String, code: String?, memberNo: String) async -> FoundMember? {
        guard let o = await V230Api.call("/v240/event-member", ["eventId": eventId, "uid": uid, "code": code ?? "", "memberNo": memberNo]) else { return nil }
        return FoundMember(uid: o["uid"] as? String ?? "", name: o["name"] as? String ?? "", house: o["house"] as? String ?? "",
                           memberNo: o["memberNo"] as? String ?? "", scanned: code != nil)
    }
    /// #83: paid list + totals for an event, and the attending replies when there are any (organiser or admins).
    static func eventFees(_ eventId: String) async -> EventFees? {
        guard let o = await V230Api.call("/v240/event-fees", ["eventId": eventId]) else { return nil }
        let paid = (o["paid"] as? [[String: Any]] ?? []).map { EventPaid(uid: $0["uid"] as? String ?? "", name: $0["name"] as? String ?? "", memberNo: $0["memberNo"] as? String ?? "",
            amount: ($0["amount"] as? NSNumber)?.doubleValue ?? 0, at: Date(timeIntervalSince1970: (($0["at"] as? NSNumber)?.doubleValue ?? 0) / 1000)) }
        let att = (o["attending"] as? [[String: Any]] ?? []).map { EventAttendee(uid: $0["uid"] as? String ?? "", name: $0["name"] as? String ?? "", memberNo: $0["memberNo"] as? String ?? "",
            people: max(1, (($0["people"] as? NSNumber)?.intValue ?? 1)), due: ($0["due"] as? NSNumber)?.doubleValue ?? 0,
            payers: ($0["payers"] as? NSNumber)?.intValue ?? max(1, (($0["people"] as? NSNumber)?.intValue ?? 1)), freeKids: ($0["freeKids"] as? NSNumber)?.intValue ?? 0,
            attended: ($0["attended"] as? Bool) == true, status: ($0["status"] as? String) ?? "unpaid") }
        return EventFees(paidCount: (o["paidCount"] as? NSNumber)?.intValue ?? 0, total: (o["total"] as? NSNumber)?.doubleValue ?? 0, paid: paid, attending: att)
    }
}

enum Pay {
    static let purposes = ["Monthly fee", "Relief fund", "Event", "Other"]
    static func fmt(_ d: Date, _ p: String = "dd MMM yyyy, HH:mm") -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Asia/Dubai"); f.dateFormat = p; return f.string(from: d)
    }
    static func month(_ d: Date = Date()) -> String { fmt(d, "yyyy-MM") }
    static func monthLabel(_ m: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM"
        guard let d = f.date(from: m) else { return m }
        f.dateFormat = "MMMM yyyy"; return f.string(from: d)
    }
    static func aed(_ v: Double) -> String { v == v.rounded() ? "AED \(Int64(v))" : String(format: "AED %.2f", v) }
    static func num(_ v: Double) -> String { v == v.rounded() ? "\(Int64(v))" : String(format: "%.2f", v) }   // 2.4.0 #83
    /// 2.4.0 #83: the event QR opens the event post (smart link on the Worker host, already an app link on Android and iPhone)
    static func eventLink(_ postId: String) -> String { "https://nammale-live-rates.mshahid.workers.dev/p/" + postId }
    static func qrPayload(_ uid: String, _ code: String) -> String { "NTMC1|\(uid)|\(code)" }
    static func initials(_ n: String) -> String { n.split(separator: " ").compactMap { $0.first }.prefix(2).map(String.init).joined().uppercased() }
    static func from(_ d: DocumentSnapshot) -> Payment {
        let x = d.data() ?? [:]
        func s(_ k: String) -> String { x[k] as? String ?? "" }
        return Payment(id: d.documentID, uid: s("uid"), memberNo: s("memberNo"), memberName: s("memberName"), house: s("house"),
                       amount: (x["amount"] as? NSNumber)?.doubleValue ?? 0, purpose: s("purpose"), note: s("note"),
                       at: (x["at"] as? Timestamp)?.dateValue() ?? Date(timeIntervalSince1970: 0), byName: s("byName"), month: s("month"),
                       receiptNo: s("receiptNo"), correctionOf: s("correctionOf"), scanned: (x["scanned"] as? Bool) == true,
                       eventId: s("eventId"), eventTitle: s("eventTitle"), byRole: s("byRole"))
    }
    static func mine() async -> [Payment] {
        guard let uid = Graph.uid, let q = try? await Graph.db.collection("payments").whereField("uid", isEqualTo: uid).getDocuments() else { return [] }
        return q.documents.map { from($0) }.sorted { $0.at > $1.at }
    }
    static func ofMonth(_ m: String) async -> [Payment] {
        guard let q = try? await Graph.db.collection("payments").whereField("month", isEqualTo: m).getDocuments() else { return [] }
        return q.documents.map { from($0) }.sorted { $0.at > $1.at }
    }
    static func one(_ id: String) async -> Payment? {
        guard let d = try? await Graph.db.collection("payments").document(id).getDocument(), d.exists else { return nil }
        return from(d)
    }
    static func csv(_ rows: [Payment]) -> String {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var out = "Receipt,Date,Member,Member ID,House,Amount (AED),Purpose,Note,Collected by,Correction of\n"
        for p in rows { out += [p.receiptNo, fmt(p.at), p.memberName, p.memberNo, p.house, String(p.amount), p.purpose, p.note, p.byName, p.correctionOf].map(q).joined(separator: ",") + "\n" }
        return out
    }
}

/// QR drawn with Core Image on the phone (no network).
struct QrImage: View {
    let payload: String
    let size: CGFloat
    var body: some View {
        if let img = QrImage.make(payload) {
            Image(uiImage: img).interpolation(.none).resizable().frame(width: size, height: size)
        } else { Color.white.frame(width: size, height: size) }
    }
    static func make(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let tint = CIFilter.falseColor(); tint.inputImage = out
        tint.color0 = CIColor(red: 0x20 / 255.0, green: 0x02 / 255.0, blue: 0x5A / 255.0); tint.color1 = CIColor(red: 1, green: 1, blue: 1)
        guard let t = tint.outputImage, let cg = CIContext().createCGImage(t, from: t.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private struct CardLine: View {
    let k: String, v: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.system(size: 11)).foregroundColor(.white.opacity(0.7))
            Text(v).font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
        }
    }
}

struct MemberCardScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var card: MemberCardInfo? = nil
    @State private var failed = false
    @State private var flipped = false
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        let me = session.state.user ?? UserProfile()
        let active = me.status == "approved" && !me.blocked
        Screen("Member Card", onBack: { nav.back() }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image("LogoFull").resizable().scaledToFit().frame(height: 46).clipShape(RoundedRectangle(cornerRadius: 10))
                    Spacer()
                    Text(flipped ? "EMERGENCY" : "MEMBER CARD").font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.85))
                }
                Divider().overlay(Color.white.opacity(0.25))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(me.fullName).font(.system(size: 22, weight: .bold)).foregroundColor(.white)
                        if !me.houseName.isBlank { Text(me.houseName).font(.system(size: 14)).foregroundColor(.white.opacity(0.85)) }
                    }
                    Spacer()
                    if active { TagChip("✓ Verified Active", bg: .onlineGreen, fg: .white) } else { TagChip("Inactive", bg: .urgentRed, fg: .white) }
                }
                if !flipped {
                    HStack {
                        CardLine(k: "MEMBER ID", v: card?.memberNo ?? "…"); Spacer()
                        CardLine(k: "BLOOD GROUP", v: me.bloodGroup.isBlank ? "-" : me.bloodGroup); Spacer()
                        let ms = (card?.since ?? 0) > 0 ? card!.since : (me.approvedAt > 0 ? me.approvedAt : me.createdAt)
                        CardLine(k: "MEMBER SINCE", v: Pay.fmt(Date(timeIntervalSince1970: Double(ms) / 1000), "MMM yyyy"))
                    }
                    HStack {
                        Spacer()
                        Group {
                            if let c = card, active { QrImage(payload: Pay.qrPayload(me.uid.isBlank ? (Graph.uid ?? "") : me.uid, c.code), size: 170) }
                            else { Text(!active ? "Card inactive" : failed ? "Could not load. Check your connection." : "Loading…").font(.system(size: 13)).foregroundColor(.muted).multilineTextAlignment(.center).frame(width: 170, height: 170) }
                        }.padding(14).background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                        Spacer()
                    }
                    Text("Show this QR to an admin to record your payment or check in at an event.").font(.system(size: 12)).foregroundColor(.white.opacity(0.85)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                } else {
                    CardLine(k: "BLOOD GROUP", v: me.bloodGroup.isBlank ? "Not set in your profile" : me.bloodGroup)
                    CardLine(k: "MOBILE", v: me.phone.isBlank ? "-" : me.phone)
                    CardLine(k: "UAE EMERGENCY", v: "Police 999 · Ambulance 998 · Fire 997")
                    Text("Tap the card to flip back.").font(.system(size: 12)).foregroundColor(.white.opacity(0.85)).frame(maxWidth: .infinity)
                }
                Text("● Live  " + Pay.fmt(now, "dd MMM yyyy, HH:mm:ss") + " GST").font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity).background(Capsule().fill(Color.white.opacity(0.15)))
            }
            .padding(18).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [.indigo, .violet], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .onTapGesture { flipped.toggle() }
            HStack(spacing: 10) {
                SecondaryButton(flipped ? "Show QR side" : "Flip for Emergency") { flipped.toggle() }
                SecondaryButton("My payments") { nav.go(.payments) }
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                now = Date()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .task { if card == nil { if let c = await V240Api.card() { card = c } else { failed = true } } }
    }
}

struct PaymentCard: View {
    let p: Payment
    let onOpen: () -> Void
    var body: some View {
        NtCard(onClick: onOpen) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text((p.eventTitle.isBlank ? p.purpose : "Event: " + p.eventTitle) + (p.correctionOf.isBlank ? "" : " (correction)")).font(.system(size: 16, weight: .bold))
                    Text(Pay.fmt(p.at, "dd MMM yyyy") + " · Collected by " + p.byName).font(.system(size: 12)).foregroundColor(.muted)
                }
                Spacer()
                Text(Pay.aed(p.amount)).font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
            }
            HStack {
                TagChip("Receipt " + p.receiptNo)
                Spacer()
                Text("View receipt ›").font(.system(size: 13, weight: .semibold)).foregroundColor(.violet)
            }
        }
    }
}

struct MyPaymentsScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var rows: [Payment]? = nil
    var body: some View {
        Screen("My payments", onBack: { nav.back() }) {
            if let list = rows {
                let year = Pay.fmt(Date(), "yyyy")
                let inYear = list.filter { Pay.fmt($0.at, "yyyy") == year }
                let monthly = list.contains { $0.month == Pay.month() && $0.purpose == "Monthly fee" && $0.amount > 0 }
                GradientCard {
                    Text("Total paid in \(year)").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                    Text(Pay.aed(inYear.reduce(0) { $0 + $1.amount })).font(.system(size: 28, weight: .bold)).foregroundColor(.white)
                    Text("\(inYear.count) payments · " + (Pay.monthLabel(Pay.month()).components(separatedBy: " ").first ?? "") + " monthly fee: " + (monthly ? "Paid" : "Not recorded"))
                        .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                }
                if list.isEmpty { Empty("No payments recorded yet. When an admin scans your Member Card and records a payment, the receipt shows here.") }
                ForEach(list) { p in PaymentCard(p: p) { nav.go(.receipt(p.id)) } }
                Note("Only you and the FCB Dubai admins can see your payments.")
            } else { Empty("Loading…") }
        }
        .task { rows = await Pay.mine() }
    }
}

struct ReceiptScreen: View {
    @EnvironmentObject var nav: Nav
    let id: String
    @State private var p: Payment? = nil
    @State private var loaded = false
    var body: some View {
        Screen("Receipt", onBack: { nav.back() }) {
            if let r = p {
                NtCard {
                    VStack(spacing: 6) {
                        Image("LogoFull").resizable().scaledToFit().frame(height: 56)
                        Text("Payment receipt").font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
                        TagChip(r.correctionOf.isBlank ? "✓ Received" : "Correction", bg: .onlineGreen, fg: .white)
                    }.frame(maxWidth: .infinity)
                    Divider().overlay(Color.line)
                    KeyValue("Receipt no.", r.receiptNo)
                    KeyValue("Member", r.memberName)
                    KeyValue("Member ID", r.memberNo)
                    KeyValue("House", r.house)
                    KeyValue("Amount", Pay.aed(r.amount))
                    KeyValue("Purpose", r.purpose)
                    KeyValue("Event", r.eventTitle)   // 2.4.0 #83
                    KeyValue("Note", r.note)
                    KeyValue("Date", Pay.fmt(r.at) + " GST")
                    KeyValue("Collected by", r.byName + " (" + (r.byRole.isBlank ? "Admin" : r.byRole) + ")")
                    if !r.correctionOf.isBlank { KeyValue("Corrects receipt", r.correctionOf) }
                    Divider().overlay(Color.line)
                    Note("Recorded by the collector at the time of payment. Contact FCB Dubai admins for any correction.")
                }
                ShareLink(item: "NAMMALE THEKKEPURAM payment receipt \(r.receiptNo)\n\(r.memberName) (\(r.memberNo))\n\(Pay.aed(r.amount)) · \(r.purpose)\(r.eventTitle.isBlank ? "" : ": " + r.eventTitle)\n\(Pay.fmt(r.at)) GST · Collected by \(r.byName)") {
                    Text("Share receipt").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Capsule().stroke(Color.indigo, lineWidth: 1))
                }
            } else { Empty(loaded ? "Receipt not found." : "Loading…") }
        }
        .task { p = await Pay.one(id); loaded = true }
    }
}

// ---------------- QR scanner (AVFoundation) ----------------
struct QrScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerVC { let v = ScannerVC(); v.onCode = onCode; return v }
    func updateUIViewController(_ vc: ScannerVC, context: Context) {}
    final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCode: ((String) -> Void)?
        private let session = AVCaptureSession()
        private var done = false
        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = UIColor(red: 0x2A / 255.0, green: 0x25 / 255.0, blue: 0x40 / 255.0, alpha: 1)
            guard let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else { return }
            session.addInput(input)
            let out = AVCaptureMetadataOutput()
            guard session.canAddOutput(out) else { return }
            session.addOutput(out)
            out.setMetadataObjectsDelegate(self, queue: .main)
            out.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session); layer.videoGravity = .resizeAspectFill; layer.frame = view.bounds
            view.layer.addSublayer(layer)
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
        }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); view.layer.sublayers?.first?.frame = view.bounds }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); if session.isRunning { session.stopRunning() } }
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let s = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            done = true; session.stopRunning(); onCode?(s)
        }
    }
}

struct FoundMember { let uid: String; let name: String; let house: String; let memberNo: String; let scanned: Bool }

struct RecordPaymentScreen: View {
    @EnvironmentObject var nav: Nav
    // 2.4.0 #83: opened from an event's Collect: amount prefilled, linked to the event; the event's organiser may record too
    let eventId: String
    init(eventId: String = "") { self.eventId = eventId }
    @State private var ev: Post? = nil
    @State private var found: FoundMember? = nil
    @State private var error: String? = nil
    @State private var scanning = false
    @State private var manual = false
    @State private var idText = "NT-"
    @State private var amount = ""
    @State private var purpose = "Monthly fee"
    @State private var note = ""
    @State private var busy = false
    @State private var saved: String? = nil

    private var isEvent: Bool { !eventId.isEmpty }
    private var organiser: Bool { ev.map { $0.posterUid == Graph.uid && $0.collectsFee } ?? false }
    private func load(_ uid: String, scanned: Bool, code: String?) async {
        if isEvent {   // 2.4.0 #83: the Worker checks the card (organisers cannot read other members' cards)
            guard let m = await V240Api.eventMember(eventId: eventId, uid: uid, code: code, memberNo: "") else {
                error = "This QR is not a valid NAMMALE Member Card, or the card is inactive."; return
            }
            found = FoundMember(uid: m.uid, name: m.name, house: m.house, memberNo: m.memberNo, scanned: scanned); error = nil; return
        }
        guard let c = try? await Graph.db.collection("memberCards").document(uid).getDocument(), c.exists,
              code == nil || (c.data()?["code"] as? String) == code else { error = "This QR is not a valid NAMMALE Member Card."; return }
        guard let u = try? await Graph.db.collection("users").document(uid).getDocument(), let ud = u.data(),
              (ud["status"] as? String) == "approved", (ud["blocked"] as? Bool) != true else { error = "This member's card is inactive."; return }
        found = FoundMember(uid: uid, name: ud["fullName"] as? String ?? "", house: ud["houseName"] as? String ?? "",
                            memberNo: c.data()?["memberNo"] as? String ?? "", scanned: scanned)
        error = nil
    }
    private func onCode(_ s: String) {
        scanning = false
        let parts = s.components(separatedBy: "|")
        if parts.count == 3 && parts[0] == "NTMC1" { launch { await load(parts[1], scanned: true, code: parts[2]) } }
        else { error = "This QR is not a NAMMALE Member Card." }
    }
    var body: some View {
        Screen("Record payment", onBack: { nav.back() }) {
            if isEvent && ev == nil { Empty("Loading…") }
            else if !Graph.isAdmin && !organiser { Empty(isEvent ? "Only the organiser and FCB Dubai admins can collect for this event." : "Admins only.") }
            else if let sv = saved {
                NtCard(bg: .lavenderChip) { Text("✓ Payment saved. The member gets a notification and a receipt in the app.").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo) }
                HStack(spacing: 10) {
                    PrimaryButton("Record another") { saved = nil; found = nil; amount = isEvent ? Pay.num(ev?.feeAmount ?? 0) : ""; note = "" }
                    SecondaryButton("View receipt") { nav.go(.receipt(sv)) }
                }
            } else if let f = found {
                NtCard(bg: .lavenderChip) {
                    HStack {
                        Text(Pay.initials(f.name)).font(.system(size: 15, weight: .bold)).foregroundColor(.white).frame(width: 44, height: 44).background(Circle().fill(Color.indigo))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name).font(.system(size: 17, weight: .bold)).foregroundColor(.indigo)
                            Text(f.memberNo + (f.house.isBlank ? "" : " · " + f.house)).font(.system(size: 13)).foregroundColor(.muted)
                        }.padding(.leading, 12)
                        Spacer()
                        if f.scanned { TagChip("✓ QR verified", bg: .onlineGreen, fg: .white) } else { TagChip("ID entered") }
                    }
                }
                NtCard {
                    Field("Amount (AED)", $amount, keyboard: .decimalPad)
                    if isEvent { KeyValue("Event", ev?.title ?? "") }   // 2.4.0 #83: purpose is the event
                    else {
                        Text("Purpose").font(.system(size: 15, weight: .semibold))
                        ChipRow(options: Pay.purposes, selected: purpose) { purpose = $0 }
                    }
                    Field("Note (optional)", $note, singleLine: false, minLines: 2)
                    KeyValue("Date", Pay.fmt(Date()) + " GST")
                    KeyValue("Collected by", (Graph.me.fullName.isBlank ? "Admin" : Graph.me.fullName) + " (you)")
                }
                if let e = error { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
                PrimaryButton("Save payment", busy: busy) {
                    guard let amt = Double(amount.trimmingCharacters(in: .whitespaces)), amt > 0, amt <= 100000 else { error = "Enter the amount in AED."; return }
                    busy = true
                    launch {
                        let ref = Graph.db.collection("payments").document()
                        var data: [String: Any] = ["uid": f.uid, "memberNo": f.memberNo, "memberName": String((f.name.isBlank ? "Member" : f.name).prefix(80)),
                            "house": String(f.house.prefix(80)), "amount": amt, "purpose": purpose, "note": String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)),
                            "at": FieldValue.serverTimestamp(), "byUid": Graph.uid ?? "", "byName": String((Graph.me.fullName.isBlank ? "Admin" : Graph.me.fullName).prefix(80)),
                            "month": Pay.month(), "receiptNo": "R-" + String(ref.documentID.prefix(6)).uppercased(), "scanned": f.scanned]
                        if isEvent {   // 2.4.0 #83: linked to the event; rules let the event's organiser record it
                            data["purpose"] = "Event"; data["eventId"] = eventId; data["eventTitle"] = String((ev?.title ?? "").prefix(140))
                            data["byRole"] = Graph.isAdmin ? "Admin" : "Organiser"
                        }
                        do { try await ref.setData(data); await V240Api.paymentNotify(ref.documentID); saved = ref.documentID }
                        catch { self.error = "Could not save: " + error.localizedDescription }
                        busy = false
                    }
                }
                Note("The member gets a notification and a receipt in the app. The app records what you enter; it cannot check the cash.")
            } else {
                Note("Scan the member's QR code on their Member Card, or the QR printed on their collection envelope.")
                ZStack {
                    if scanning { QrScannerView(onCode: onCode) } else { Color(argb: 0xFF2A2540) }
                    RoundedRectangle(cornerRadius: 6).stroke(Color.white, lineWidth: 4).frame(width: 200, height: 200).opacity(0.9)
                    Rectangle().fill(Color(argb: 0xFFB79CFF)).frame(width: 200, height: 2)
                    if !scanning { VStack { Spacer(); Text("Tap to scan").font(.system(size: 13)).foregroundColor(.white.opacity(0.6)).padding(.bottom, 18) } }
                }
                .frame(height: 300).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 20))
                .onTapGesture { error = nil; scanning = true }
                PrimaryButton(scanning ? "Scanning…" : "Scan QR") { error = nil; scanning = true }
                if !manual { SecondaryButton("Enter Member ID instead") { manual = true } }
                else {
                    NtCard {
                        Field("Member ID (e.g. NT-0012)", $idText)
                        PrimaryButton("Find member", busy: busy) {
                            busy = true
                            launch {
                                let id = idText.trimmingCharacters(in: .whitespaces).uppercased()
                                if isEvent {   // 2.4.0 #83
                                    if let m = await V240Api.eventMember(eventId: eventId, uid: "", code: nil, memberNo: id) { found = m; error = nil }
                                    else { error = "No active member with ID \(id)." }
                                } else if let q = try? await Graph.db.collection("memberCards").whereField("memberNo", isEqualTo: id).limit(to: 1).getDocuments(), let d = q.documents.first {
                                    await load(d.documentID, scanned: false, code: nil)
                                } else { error = "No member with ID \(id)." }
                                busy = false
                            }
                        }
                    }
                }
                if let e = error { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
            }
        }
        .task {   // 2.4.0 #83
            if isEvent, ev == nil { ev = await Graph.posts.get(eventId); if let e = ev { amount = Pay.num(e.feeAmount); purpose = "Event" } }
        }
    }
}

// ---------------- 2.4.0 #83 Event fee collection by QR (cash, recorded in the app) ----------------
/// Paid count + total for the post line, kept by the Worker in eventFees/{postId} (numbers only, every approved member reads).
final class EventFeeStore: ObservableObject {
    @Published var paid = 0
    @Published var total = 0.0
    private var reg: ListenerRegistration? = nil
    init(postId: String) {
        reg = Graph.db.collection("eventFees").document(postId).addSnapshotListener { [weak self] s, _ in
            guard let d = s?.data() else { return }
            DispatchQueue.main.async {
                self?.paid = (d["paidCount"] as? NSNumber)?.intValue ?? 0
                self?.total = (d["total"] as? NSNumber)?.doubleValue ?? 0
            }
        }
    }
    deinit { reg?.remove() }
}

private struct EventQrBox: View {
    let postId: String
    var body: some View {
        VStack(spacing: 8) {
            QrImage(payload: V241.checkinLink(postId), size: 170).padding(14)   // 2.4.1 #85: scanning at the event checks the member in
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.line, lineWidth: 1))
            Note("At the event, members scan this with the phone camera (or Scan event QR in the app) to check in and see what they pay.")
        }.frame(maxWidth: .infinity)
    }
}

/// On an event post that collects a fee: "Fee · Paid · total", the event QR, and Collect for the organiser and admins.
struct EventFeeCard: View {
    let p: Post
    let canCollect: Bool
    let onCollect: () -> Void
    var previewMe: FeeMe? = nil   // 2.4.1
    @StateObject private var store: EventFeeStore
    @State private var showQr = false
    init(p: Post, canCollect: Bool, previewMe: FeeMe? = nil, onCollect: @escaping () -> Void) {
        self.p = p; self.canCollect = canCollect; self.onCollect = onCollect; self.previewMe = previewMe
        _store = StateObject(wrappedValue: EventFeeStore(postId: p.id))
    }
    private var feeLine: String {   // 2.4.1: split for the Swift type checker
        let fu = V241.freeUnder(p)
        let kids: String = fu > 0 ? " (kids under \(fu) free)" : ""
        let head: String = "Fee: " + Pay.aed(p.feeAmount) + " per person" + kids
        return head + " · Paid: \(store.paid) · " + Pay.aed(store.total) + " total"
    }
    var body: some View {
        NtCard {
            Heading("Event fee")
            Text(feeLine)
                .font(.system(size: 14, weight: .semibold)).foregroundColor(.violet)
            if showQr { EventQrBox(postId: p.id) }
            HStack(spacing: 10) {
                Pill(text: showQr ? "Hide event QR" : "Event QR", filled: false, expand: true) { showQr.toggle() }
                if canCollect { Pill(text: "Collect", filled: true, expand: true, onClick: onCollect) }
            }
            MemberFeeSection(p: p, preview: previewMe)   // 2.4.1 #84 #85
            Note("Pay in cash or by bank transfer, then tap I paid. The organiser confirms it and your receipt shows in My payments. No online payment.")
        }
    }
}

private struct FeeMemberRow: View {
    let name: String, sub: String, paid: Bool
    var status = "unpaid"   // 2.4.1
    var body: some View {
        HStack(spacing: 0) {
            Text(Pay.initials(name)).font(.system(size: 14, weight: .bold)).foregroundColor(.indigo).frame(width: 40, height: 40).background(Circle().fill(Color.lavenderChip))
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                Text(sub).font(.system(size: 12)).foregroundColor(.muted)
            }.padding(.horizontal, 12)
            Spacer()
            if paid { TagChip("✓ Paid", bg: .onlineGreen, fg: .white) } else { TagChip(status == "pending" ? "Pending" : "Unpaid", bg: Color(argb: 0x99FDD95E)) }
        }.padding(14).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
    }
}

/// Organiser / admin: scan attendees' Member Card QR (record payment flow, prefilled), paid and unpaid lists.
struct EventCollectScreen: View {
    @EnvironmentObject var nav: Nav
    let postId: String
    @State private var ev: Post? = nil
    @State private var fees: EventFees? = nil
    @State private var failed = false
    @State private var filter = "Paid"
    @State private var showQr = false
    @State private var reload = 0   // 2.4.1: after Received / Not received
    private func famLine(_ a: EventAttendee) -> String {
        (a.memberNo.isBlank ? "" : a.memberNo + " · ") + "\(a.people) " + (a.people == 1 ? "person" : "people") + (a.freeKids > 0 ? " (\(a.freeKids) free)" : "")
            + (a.due > 0 ? " · " + Pay.aed(a.due) : "") + (a.attended ? " · ✓ Attended" : "")
    }
    var body: some View {
        Screen("Collect", onBack: { nav.back() }) {
            if let e = ev {
                if !Graph.isAdmin && e.posterUid != Graph.uid {
                    Empty("Only the organiser and FCB Dubai admins can collect for this event.")
                } else {
                    Text(e.title).font(.system(size: 18, weight: .bold)).foregroundColor(.ink)
                    let paidUids = Set(fees?.paid.map { $0.uid } ?? [])
                    let unpaid = (fees?.attending ?? []).filter { !paidUids.contains($0.uid) && $0.status != "pending" }
                    let toConfirm = (fees?.attending ?? []).filter { !paidUids.contains($0.uid) && $0.status == "pending" }   // 2.4.1 #85
                    GradientCard {
                        Text("Fee " + Pay.aed(e.feeAmount) + " per person · cash").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                        Text(Pay.aed(fees?.total ?? 0)).font(.system(size: 28, weight: .bold)).foregroundColor(.white)
                        Text("Collected for this event · \(fees?.paidCount ?? 0) paid").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                        HStack(spacing: 10) {
                            FeeStat(label: "Paid", value: "\(fees?.paidCount ?? 0) members")
                            if !(fees?.attending ?? []).isEmpty { FeeStat(label: "Unpaid", value: "\(unpaid.count) attending") }
                            if !toConfirm.isEmpty { FeeStat(label: "To confirm", value: "\(toConfirm.count) paid?") }
                        }.padding(.top, 8)
                    }
                    HStack(spacing: 10) {
                        PrimaryButton("Scan member QR") { nav.go(.eventRecord(postId)) }
                        SecondaryButton(showQr ? "Hide event QR" : "Event QR") { showQr.toggle() }
                    }
                    if showQr { NtCard { EventQrBox(postId: postId) } }
                    if let f = fees {
                        ChipRow(options: f.attending.isEmpty ? ["Paid"] : ["Paid", "Unpaid", "To confirm"], selected: filter) { filter = $0 }
                        if filter == "To confirm" && !f.attending.isEmpty {   // 2.4.1 #85 Received / Not received per family
                            if toConfirm.isEmpty { Empty("No one is waiting. When a member taps I paid, they show here.") }
                            ForEach(toConfirm) { a in
                                FeeMemberRow(name: a.name, sub: famLine(a), paid: false, status: "pending")
                                FeeDecisionPills(eventId: postId, uid: a.uid, status: a.status) { reload += 1 }
                            }
                        } else if filter == "Unpaid" && !f.attending.isEmpty {
                            if unpaid.isEmpty { Empty("Everyone who said they are attending has paid.") }
                            ForEach(unpaid) { a in FeeMemberRow(name: a.name, sub: famLine(a), paid: false) }
                        } else {
                            if f.paid.isEmpty { Empty("No payments recorded for this event yet. Tap Scan member QR to record the first one.") }
                            ForEach(f.paid) { r in FeeMemberRow(name: r.name, sub: (r.memberNo.isBlank ? "" : r.memberNo + " · ") + Pay.aed(r.amount) + " · " + Pay.fmt(r.at, "dd MMM, HH:mm"), paid: true) }
                        }
                    } else { Empty(failed ? "Could not load the list. Check your connection." : "Loading…") }
                    Note("Members pay in cash or by transfer and tap I paid. Tap Received only when you have the money; the member gets a notification and a receipt in My payments.")
                }
            } else { Empty("Loading…") }
        }
        .task { ev = await Graph.posts.get(postId) }
        .task(id: reload) { if let f = await V240Api.eventFees(postId) { fees = f } else { failed = true } }
    }
}

private struct FeeStat: View {
    let label: String, value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundColor(.white.opacity(0.85))
            Text(value).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.14)))
    }
}

// ---------------- Admin: payments summary ----------------
private struct Stat: View {
    let label: String, value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 12)).foregroundColor(.white.opacity(0.85))
            Text(value).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.14)))
    }
}
struct PayMember: Identifiable { let id: String; let name: String; let memberNo: String }

struct AdminPaymentsScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var month = Pay.month()
    @State private var rows: [Payment]? = nil
    @State private var members: [PayMember] = []
    @State private var filter = "All"
    private var months: [String] { (0..<4).map { Pay.month(Date().addingTimeInterval(-Double($0) * 30 * 86400)) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } }
    var body: some View {
        let list = rows ?? []
        var paidBy: [String: Double] = [:]
        for p in list { paidBy[p.uid, default: 0] += p.amount }
        var fee: [String: Double] = [:]
        for p in list where p.purpose == "Monthly fee" { fee[p.uid, default: 0] += p.amount }
        let feePaid = Set(fee.filter { $0.value > 0 }.keys)
        let pending = members.filter { !feePaid.contains($0.id) }
        return Screen("Payments", onBack: { nav.back() }) {
            if !Graph.isAdmin { Empty("Admins only.") } else {
                GradientCard {
                    Text(Pay.monthLabel(month)).font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                    Text(Pay.aed(list.reduce(0) { $0 + $1.amount })).font(.system(size: 28, weight: .bold)).foregroundColor(.white)
                    Text("Collected this month · \(list.count) entries").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                    HStack(spacing: 10) { Stat(label: "Monthly fee paid", value: "\(feePaid.count) members"); Stat(label: "Pending", value: "\(pending.count) members") }
                }
                HStack(spacing: 10) {
                    PrimaryButton("Record payment") { nav.go(.adminRecordPayment) }
                    ShareLink(item: Pay.csv(list), subject: Text("NAMMALE payments " + month)) {
                        Text("Export").font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo).frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(Capsule().stroke(Color.indigo, lineWidth: 1))
                    }
                }
                ChipRow(options: months.map { Pay.monthLabel($0) }, selected: Pay.monthLabel(month)) { lbl in if let m = months.first(where: { Pay.monthLabel($0) == lbl }) { month = m } }
                ChipRow(options: ["All", "Paid", "Pending", "Entries"], selected: filter) { filter = $0 }
                if rows == nil { Empty("Loading…") }
                else if filter == "Entries" {
                    if list.isEmpty { Empty("No payments recorded in \(Pay.monthLabel(month)).") }
                    ForEach(list) { p in PaymentCard(p: p) { nav.go(.receipt(p.id)) } }
                } else {
                    let shown = filter == "Paid" ? members.filter { feePaid.contains($0.id) } : filter == "Pending" ? pending : members
                    ForEach(shown) { m in
                        let amt = paidBy[m.id] ?? 0
                        HStack(spacing: 0) {
                            Text(Pay.initials(m.name)).font(.system(size: 14, weight: .bold)).foregroundColor(.indigo).frame(width: 40, height: 40).background(Circle().fill(Color.lavenderChip))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                                Text(m.memberNo + (amt != 0 ? " · " + Pay.aed(amt) + " this month" : " · Monthly fee due")).font(.system(size: 12)).foregroundColor(.muted)
                            }.padding(.horizontal, 12)
                            Spacer()
                            if feePaid.contains(m.id) { TagChip("Paid", bg: .onlineGreen, fg: .white) } else { TagChip("Pending", bg: Color(argb: 0x99FDD95E)) }
                        }.padding(14).frame(maxWidth: .infinity).background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
                    }
                }
            }
        }
        .task(id: month) { rows = nil; rows = await Pay.ofMonth(month) }
        .task {
            let cards = (try? await Graph.db.collection("memberCards").getDocuments())?.documents.reduce(into: [String: String]()) { $0[$1.documentID] = $1.data()["memberNo"] as? String ?? "" } ?? [:]
            if let q = try? await Graph.db.collection("users").whereField("status", isEqualTo: "approved").getDocuments() {
                members = q.users().filter { !$0.blocked }.map { PayMember(id: $0.uid, name: $0.fullName, memberNo: cards[$0.uid] ?? "") }.sorted { $0.name.lowercased() < $1.name.lowercased() }
            }
        }
    }
}

// ---------------- Admin: possible duplicates (#82) ----------------
struct AdminDuplicatesScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var list: [Post] = []
    private func reload() async {
        if let q = try? await Graph.admin.postsByStatus("pending").getDocuments() { list = q.posts().filter { !$0.aiDuplicateOf.isBlank } }
    }
    var body: some View {
        Screen("Possible duplicates", onBack: { nav.back() }) {
            Note("AI held these posts because they look like a post that is already live. Approve to publish, or remove the duplicate (the poster can add details to the existing post).")
            if list.isEmpty { Empty("No possible duplicates waiting.") }
            ForEach(list, id: \.id) { p in
                NtCard {
                    Text(p.title).font(.system(size: 16, weight: .bold))
                    Text("By " + p.posterName).font(.system(size: 12)).foregroundColor(.muted)
                    Text("Looks like an existing post. Tap to compare ›").font(.system(size: 13, weight: .semibold)).foregroundColor(.violet)
                        .onTapGesture { nav.go("post/" + p.aiDuplicateOf) }
                    HStack(spacing: 10) {
                        PrimaryButton("Approve") { launch { try? await Graph.admin.approvePost(p); await reload() } }
                        SecondaryButton("Remove") { launch { try? await Graph.admin.rejectPost(p); await reload() } }
                    }
                    SecondaryButton("Open this post") { nav.go("post/" + p.id) }
                }
            }
        }
        .task { await reload() }
    }
}
