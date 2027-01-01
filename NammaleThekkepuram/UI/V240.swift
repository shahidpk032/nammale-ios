import SwiftUI
import FirebaseFirestore
import CoreImage.CIFilterBuiltins
import AVFoundation
import Combine

// =====================================================================================
// 2.4.0: #82 AI duplicate-post check (Worker /v240/duplicate), #29/#80 Digital Member Card (3.0.0: money collection removed).
// Port of Android ui/V240.kt. Styles copied from existing components (Screen, NtCard, GradientCard, TagChip, ChipRow, MoreRow).
// =====================================================================================
struct MemberCardInfo { let memberNo: String; let code: String; let since: Int64 }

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
}

enum Pay {
    static func fmt(_ d: Date, _ p: String = "dd MMM yyyy, HH:mm") -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Asia/Dubai"); f.dateFormat = p; return f.string(from: d)
    }
    static func qrPayload(_ uid: String, _ code: String) -> String { "NTMC1|\(uid)|\(code)" }
    static func initials(_ n: String) -> String { n.split(separator: " ").compactMap { $0.first }.prefix(2).map(String.init).joined().uppercased() }
}

/// QR drawn with Core Image off the main thread and cached (zero UI freeze on Member Card / coupons).
private enum QrCache303 {
    static let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    static let cache: NSCache<NSString, UIImage> = QrCache303.makeCache()
    static func makeCache() -> NSCache<NSString, UIImage> {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 40
        return c
    }
    static func cached(_ s: String) -> UIImage? {
        s.isEmpty ? nil : cache.object(forKey: s as NSString)
    }
    static func makeSync(_ s: String) -> UIImage? {
        guard !s.isEmpty else { return nil }
        if let hit = cache.object(forKey: s as NSString) { return hit }
        let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let tint = CIFilter.falseColor(); tint.inputImage = out
        tint.color0 = CIColor(red: 0x20 / 255.0, green: 0x02 / 255.0, blue: 0x5A / 255.0); tint.color1 = CIColor(red: 1, green: 1, blue: 1)
        guard let t = tint.outputImage, let cg = ciContext.createCGImage(t, from: t.extent) else { return nil }
        let img = UIImage(cgImage: cg)
        cache.setObject(img, forKey: s as NSString)
        return img
    }
    static func load(_ s: String) async -> UIImage? {
        guard !s.isEmpty else { return nil }
        if let hit = cache.object(forKey: s as NSString) { return hit }
        return await Task.detached(priority: .userInitiated) { makeSync(s) }.value
    }
}

struct QrImage: View {
    let payload: String
    let size: CGFloat
    @State private var img: UIImage? = nil
    var body: some View {
        Group {
            if let shown = img ?? QrCache303.cached(payload) {
                Image(uiImage: shown).interpolation(.none).resizable().frame(width: size, height: size)
            } else {
                Color.white.frame(width: size, height: size)
            }
        }
        .task(id: payload) {
            if let hit = QrCache303.cached(payload) { img = hit; return }
            img = await QrCache303.load(payload)
        }
    }
    static func make(_ s: String) -> UIImage? { QrCache303.makeSync(s) }
}

private struct CardLine: View {
    let k: String, v: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.nt(size: 11)).foregroundColor(.white.opacity(0.7))
            Text(v).font(.nt(size: 15, weight: .semibold)).foregroundColor(.white)
        }
    }
}

struct MemberCardScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var offersTick = 0
    var body: some View {
        // 3.0.3: horizontal glossy purple Member Card on top, Exclusive Member Offers directly below it (moved here from the More tab)
        Screen("Member Card", onBack: { nav.back() }) {
            MemberCardCreditView303()
            ExclusiveOffersSection303(refreshTrigger: offersTick)
        }
        .refreshable { offersTick += 1 }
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
                    Text(p.title).font(.nt(size: 16, weight: .bold))
                    Text("By " + p.posterName).font(.nt(size: 12)).foregroundColor(.muted)
                    Text("Looks like an existing post. Tap to compare ›").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
                        .onTapGesture { nav.go("post/" + p.aiDuplicateOf) }
                    HStack(spacing: Compact.gap) {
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
