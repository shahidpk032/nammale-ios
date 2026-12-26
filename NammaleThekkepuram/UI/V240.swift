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
            Text(k).font(.nt(size: 11)).foregroundColor(.white.opacity(0.7))
            Text(v).font(.nt(size: 15, weight: .semibold)).foregroundColor(.white)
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
                    Text(flipped ? "EMERGENCY" : "MEMBER CARD").font(.nt(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.85))
                }
                Divider().overlay(Color.white.opacity(0.25))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(me.fullName).font(.nt(size: 22, weight: .bold)).foregroundColor(.white)
                        if !me.houseName.isBlank { Text(me.houseName).font(.nt(size: 14)).foregroundColor(.white.opacity(0.85)) }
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
                            else { Text(!active ? "Card inactive" : failed ? "Could not load. Check your connection." : "Loading…").font(.nt(size: 13)).foregroundColor(.muted).multilineTextAlignment(.center).frame(width: 170, height: 170) }
                        }.padding(14).background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                        Spacer()
                    }
                    Text("Show this card to an admin when you check in at an event.").font(.nt(size: 12)).foregroundColor(.white.opacity(0.85)).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                } else {
                    CardLine(k: "BLOOD GROUP", v: me.bloodGroup.isBlank ? "Not set in your profile" : me.bloodGroup)
                    CardLine(k: "MOBILE", v: me.phone.isBlank ? "-" : me.phone)
                    let ecLabel: String = {
                        let nameRel = [me.emergencyContactName, me.emergencyContactRelation.isBlank ? "" : "(\(me.emergencyContactRelation))"].filter { !$0.isBlank }.joined(separator: " ")
                        let all = [nameRel, me.emergencyContactPhone].filter { !$0.isBlank }.joined(separator: " · ")
                        return all.isBlank ? "Not set — add in My Profile" : all
                    }()
                    HStack(alignment: .center, spacing: 8) {
                        CardLine(k: "EMERGENCY CONTACT", v: ecLabel)
                        Spacer(minLength: 4)
                        if !me.emergencyContactPhone.isBlank {
                            Button { Outbound.call(me.emergencyContactPhone) } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "phone.fill").font(.system(size: 11, weight: .bold))
                                    Text("Call").font(.nt(size: 12, weight: .bold))
                                }
                                .foregroundColor(.brandText)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Capsule().fill(Color.white))
                            }.buttonStyle(.plain)
                        }
                    }
                    CardLine(k: "UAE EMERGENCY", v: "Police 999 · Ambulance 998 · Fire 997")
                    Text("Tap the card to flip back.").font(.nt(size: 12)).foregroundColor(.white.opacity(0.85)).frame(maxWidth: .infinity)
                }
                Text("● Live  " + Pay.fmt(now, "dd MMM yyyy, HH:mm:ss") + " GST").font(.nt(size: 12, weight: .semibold)).foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6).frame(maxWidth: .infinity).background(Capsule().fill(Color.white.opacity(0.15)))
            }
            .padding(18).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [.indigo, .violet], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .onTapGesture { flipped.toggle() }
            SecondaryButton(flipped ? "Show QR side" : "Flip for Emergency") { flipped.toggle() }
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
