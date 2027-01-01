import Foundation
import AVFoundation
import SwiftUI
import UIKit
import FirebaseFirestore

// =====================================================================================
// 3.0.2 Shared event food coupons (QR code / WhatsApp).
// A shared coupon leaves the sender: it can no longer be scratched on the sender's phone.
// Once another member claims it, it belongs only to that member. There is no take-back.
// =====================================================================================

struct SharedCoupon302: Identifiable, Equatable {
    var code: String
    var postId: String
    var eventTitle: String
    var regUid: String
    var regName: String
    var regNumber: String
    var couponId: String
    var label: String
    var claimedByUid: String
    var claimedByName: String
    var redeemedAt: Int64
    var cancelled: Bool
    var id: String { code }
    var claimed: Bool { !claimedByUid.isEmpty }

    static func from(_ code: String, _ m: [String: Any]) -> SharedCoupon302 {
        func s(_ k: String) -> String { (m[k] as? String) ?? "" }
        let red: Int64 = (m["redeemedAt"] as? NSNumber)?.int64Value ?? (m["redeemedAt"] as? Timestamp).map { Int64($0.dateValue().timeIntervalSince1970 * 1000) } ?? 0
        return SharedCoupon302(code: code, postId: s("postId"), eventTitle: s("eventTitle"), regUid: s("regUid"), regName: s("regName"),
                               regNumber: s("regNumber"), couponId: s("couponId"), label: s("label"), claimedByUid: s("claimedByUid"),
                               claimedByName: s("claimedByName"), redeemedAt: red, cancelled: (m["cancelled"] as? Bool) ?? false)
    }
}

@MainActor
final class SharedCoupons302: ObservableObject {
    static let shared = SharedCoupons302()
    /// postId -> coupons this member shared away
    @Published var sent: [String: [SharedCoupon302]] = [:]
    /// postId -> coupons other members shared with this member
    @Published var received: [String: [SharedCoupon302]] = [:]
    @Published var pendingCode: String? = nil

    private var db: Firestore { Graph.db }
    private var col: CollectionReference { db.collection("sharedCoupons") }
    private let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func link(_ code: String) -> String { "https://my-thekkepuram.web.app/coupon/" + code }

    static func codeFrom(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if let r = t.range(of: "/COUPON/") {
            let rest = t[r.upperBound...].prefix { $0.isLetter || $0.isNumber }
            return rest.count == 8 ? String(rest) : nil
        }
        let bare = t.filter { $0.isLetter || $0.isNumber }
        return bare.count == 8 && !t.contains(" ") ? bare : (t.count == 8 ? t : nil)
    }

    func refresh(postId: String) async {
        guard let uid = Graph.uid else { return }
        if let snap = try? await col.whereField("regUid", isEqualTo: uid).whereField("postId", isEqualTo: postId).getDocuments() {
            sent[postId] = snap.documents.map { SharedCoupon302.from($0.documentID, $0.data()) }.filter { !$0.cancelled }
        }
        if let snap = try? await col.whereField("claimedByUid", isEqualTo: uid).whereField("postId", isEqualTo: postId).getDocuments() {
            received[postId] = snap.documents.map { SharedCoupon302.from($0.documentID, $0.data()) }
        }
    }

    func sentFor(postId: String, couponId: String) -> SharedCoupon302? {
        (sent[postId] ?? []).first { $0.couponId == couponId }
    }

    /// Creates (or reuses) the share for one coupon. Returns nil on failure.
    func share(postId: String, eventTitle: String, regName: String, regNumber: String, coupon: EventFoodCoupon) async -> SharedCoupon302? {
        guard let uid = Graph.uid else { return nil }
        await refresh(postId: postId)
        if let existing = sentFor(postId: postId, couponId: coupon.id) { return existing }
        for _ in 0..<5 {
            let code = String((0..<8).map { _ in alphabet.randomElement()! })
            let ref = col.document(code)
            if let d = try? await ref.getDocument(), d.exists { continue }
            let data: [String: Any] = [
                "code": code, "postId": postId, "eventTitle": eventTitle, "regUid": uid, "regName": regName,
                "regNumber": regNumber, "couponId": coupon.id, "label": coupon.holderLabel,
                "sharedAt": FieldValue.serverTimestamp(), "claimedByUid": "", "claimedByName": "", "redeemedAt": 0, "cancelled": false,
            ]
            do {
                try await ref.setData(data)
                let sc = SharedCoupon302.from(code, data.merging(["sharedAt": 0]) { a, _ in a })
                sent[postId, default: []].append(sc)
                return sc
            } catch { return nil }
        }
        return nil
    }

    func load(_ code: String) async -> SharedCoupon302? {
        guard let d = try? await col.document(code).getDocument(), d.exists, let m = d.data() else { return nil }
        return SharedCoupon302.from(code, m)
    }

    /// Claims a shared coupon for the signed-in member. Returns a message for the member.
    func claim(_ code: String, myName: String) async -> (SharedCoupon302?, String) {
        guard let uid = Graph.uid else { return (nil, "Please sign in first.") }
        guard let sc = await load(code) else { return (nil, "This food coupon code was not found.") }
        if sc.cancelled { return (nil, "This food coupon is no longer available.") }
        if sc.claimedByUid == uid { return (sc, "This food coupon is already in your Food Coupons.") }
        if sc.claimed { return (nil, "This food coupon was already claimed by another member.") }
        if sc.regUid == uid { return (nil, "This is your own shared food coupon.") }
        do {
            try await col.document(code).updateData(["claimedByUid": uid, "claimedByName": myName, "claimedAt": FieldValue.serverTimestamp()])
        } catch { return (nil, "Could not claim this food coupon. Please try again.") }
        var c = sc; c.claimedByUid = uid; c.claimedByName = myName
        received[sc.postId, default: []].append(c)
        return (c, "Food coupon added to your Food Coupons.")
    }

    func markRedeemed(_ sc: SharedCoupon302) async -> Int64 {
        let ts = nowMs()
        try? await col.document(sc.code).updateData(["redeemedAt": ts])
        return ts
    }
}

/// Sender: Share Food Coupon sheet with QR code, WhatsApp and QR image sharing.
struct ShareCouponSheet302: View {
    let sc: SharedCoupon302
    @Environment(\.dismiss) private var dismiss
    @State private var shareImage: UIImage? = nil

    private var link: String { SharedCoupons302.link(sc.code) }
    private var message: String {
        "Assalamu Alaikum, I am sharing my food coupon for \(sc.eventTitle) with you.\nOpen this link in the NAMMALE THEKKEPURAM app to claim it:\n\(link)\nCoupon code: \(sc.code)"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: fit(14)) {
                Text("Share Food Coupon").font(.head(20)).foregroundColor(.brandText).padding(.top, fit(18))
                Text(sc.eventTitle).font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink).multilineTextAlignment(.center)
                Text(sc.label).font(.nt(size: 13)).foregroundColor(.muted)
                QrImage(payload: link, size: 220)
                    .padding(fit(12)).background(RoundedRectangle(cornerRadius: fit(16)).fill(Color.white))
                Text(sc.code).font(.head(26)).tracking(6).foregroundColor(.brandText)
                Note("Show this QR code to the other member, or send it on WhatsApp. Once you share it, this coupon can no longer be used on your phone.")
                PrimaryButton("Send on WhatsApp") { Outbound.whatsAppGroup(message) }
                SecondaryButton("Share QR image") {
                    shareImage = CouponQrCard302.render(sc: sc)
                }
                SecondaryButton("Close") { dismiss() }
            }
            .padding(.horizontal, fit(20)).padding(.bottom, fit(24))
        }
        .background(Color.pageBg)
        .sheet(isPresented: Binding(get: { shareImage != nil }, set: { if !$0 { shareImage = nil } })) {
            if let img = shareImage { ActivityShare302(items: [img, message]) }
        }
    }
}

enum CouponQrCard302 {
    @MainActor static func render(sc: SharedCoupon302) -> UIImage? {
        let card = VStack(spacing: fit(10)) {
            Text("NAMMALE THEKKEPURAM").font(.head(16)).foregroundColor(Color(argb: 0xFF20025A))
            Text("Food Coupon").font(.system(size: fit(14), weight: .semibold)).foregroundColor(Color(argb: 0xFF50139E))
            Text(sc.eventTitle).font(.system(size: fit(15), weight: .bold)).foregroundColor(Color(argb: 0xFF1C1530)).multilineTextAlignment(.center)
            if let img = QrImage.make(SharedCoupons302.link(sc.code)) {
                Image(uiImage: img).interpolation(.none).resizable().frame(width: fit(240), height: fit(240))
            }
            Text(sc.code).font(.head(24)).tracking(6).foregroundColor(Color(argb: 0xFF20025A))
            Text("Scan with the NAMMALE app to claim").font(.system(size: fit(12))).foregroundColor(Color(argb: 0xFF625B78))
        }
        .padding(fit(24)).frame(width: fit(340)).background(Color.white)
        let r = ImageRenderer(content: card)
        r.scale = 3
        return r.uiImage
    }
}

struct ActivityShare302: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Recipient: claim a shared food coupon by code (typed, or read from a QR photo / the camera scanner).
struct ClaimCouponSheet302: View {
    let postId: String?
    let myName: String
    var initialCode: String = ""
    let onClaimed: (SharedCoupon302) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var busy = false
    @State private var message: String? = nil
    @State private var showScanner = false

    var body: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            Text("Claim Food Coupon").font(.head(20)).foregroundColor(.brandText).padding(.top, fit(18))
            Note("Scan the QR code the other member shows you, or type the coupon code they sent.")
            SecondaryButton("Scan QR") { showScanner = true }
            Field("Coupon code", $code)
            PrimaryButton("Claim", enabled: SharedCoupons302.codeFrom(code) != nil, busy: busy) {
                guard let c = SharedCoupons302.codeFrom(code) else { return }
                busy = true
                Task {
                    let (sc, msg) = await SharedCoupons302.shared.claim(c, myName: myName)
                    busy = false
                    message = msg
                    if let sc = sc { onClaimed(sc) }
                }
            }
            if let m = message { Text(m).font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText) }
            SecondaryButton("Close") { dismiss() }
            Spacer()
        }
        .padding(.horizontal, fit(20))
        .background(Color.pageBg)
        .onAppear { if code.isEmpty { code = initialCode } }
        .sheet(isPresented: $showScanner) {
            CouponQrScanner302 { text in
                showScanner = false
                if let c = SharedCoupons302.codeFrom(text) { code = c } else { message = "That QR code is not a food coupon." }
            }
        }
    }
}

/// Camera QR scanner (built-in camera reader).
struct CouponQrScanner302: UIViewControllerRepresentable {
    let onFound: (String) -> Void
    func makeUIViewController(context: Context) -> CouponScannerVC302 {
        let vc = CouponScannerVC302(); vc.onFound = onFound; return vc
    }
    func updateUIViewController(_ vc: CouponScannerVC302, context: Context) {}
}

final class CouponScannerVC302: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onFound: ((String) -> Void)?
    private let session = AVCaptureSession()
    private var done = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        if output.availableMetadataObjectTypes.contains(.qr) { output.metadataObjectTypes = [.qr] }
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        DispatchQueue.global(qos: .userInitiated).async { [session] in session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        (view.layer.sublayers?.first { $0 is AVCaptureVideoPreviewLayer })?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        session.stopRunning()
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard !done, let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject, let s = obj.stringValue else { return }
        done = true
        session.stopRunning()
        onFound?(s)
    }
}

/// A food coupon another member shared with this member.
struct ReceivedCouponCard302: View {
    let sc: SharedCoupon302
    let locked: Bool
    let unlockLabel: String
    @State private var localRedeemed: Int64 = 0
    @State private var scratch: CGFloat = 0

    private var redeemed: Int64 { max(sc.redeemedAt, localRedeemed) }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            HStack {
                Text(sc.label.isEmpty ? "Food coupon" : sc.label).font(.nt(size: 13.5, weight: .bold)).foregroundColor(.ink)
                Spacer()
                Text("FOOD COUPON").font(.nt(size: 11.5, weight: .bold)).foregroundColor(.accentText)
                    .padding(.horizontal, fit(9)).padding(.vertical, fit(3)).background(RoundedRectangle(cornerRadius: fit(8)).fill(Color.lavenderChip))
            }
            Text("Shared by \(sc.regName.isEmpty ? "a member" : sc.regName)\(sc.regNumber.isEmpty ? "" : " · " + sc.regNumber)")
                .font(.nt(size: 12)).foregroundColor(.muted)
            if redeemed > 0 {
                Text("Redeemed ✓").font(.nt(size: 13.5, weight: .bold)).foregroundColor(Color(argb: 0xFF15803D))
                    .padding(.horizontal, fit(12)).padding(.vertical, fit(10)).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color(argb: 0xFFF0FDF4)))
            } else if locked {
                Text("🔒 Unlocks on \(unlockLabel.isEmpty ? "event day" : unlockLabel)").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                    .padding(.horizontal, fit(12)).padding(.vertical, fit(10)).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.soft))
            } else {
                Text(scratch > 0 ? "Keep scratching…" : "Scratch here at food counter")
                    .font(.nt(size: 12.5, weight: .bold)).foregroundColor(.brandText)
                    .frame(maxWidth: .infinity, minHeight: fit(44))
                    .background(RoundedRectangle(cornerRadius: fit(10)).fill(LinearGradient(colors: [Color(argb: 0xFFD6CBE8), Color(argb: 0xFFB8A6D9)], startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 2).onChanged { v in
                        scratch += abs(v.translation.width) > 0 ? 3 : 0
                        if scratch >= 110 && localRedeemed == 0 {
                            localRedeemed = nowMs()
                            Task { localRedeemed = await SharedCoupons302.shared.markRedeemed(sc) }
                        }
                    })
            }
        }
        .padding(fit(11))
        .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.cardBg))
        .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(Color.line, lineWidth: 1))
    }
}
