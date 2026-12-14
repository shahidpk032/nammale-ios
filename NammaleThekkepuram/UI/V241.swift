import SwiftUI

// =====================================================================================
// 2.4.1 #84 + #85 (simple version), port of Android ui/V241.kt: fee per person x (adults + paying kids), small kids under the
// organiser's age free; at the event the member scans the organiser's event QR -> Attended -> "Pay AED X" -> pays cash / transfer
// -> "I paid" (Pending); the organiser taps Received / Not received. Due amounts and totals come from the Worker.
// Styles copied from existing components (NtCard, TagChip, ChipRow, Pill, PrimaryButton, Note); no new style.
// =====================================================================================
struct FeeMe {
    var registered = false, attended = false, status = "unpaid", fee = 0.0, people = 0, freeKids = 0, payers = 0, due = 0.0
    var kidsFreeUnder = 0, receiptNo = "", paymentId = "", method = ""
}

@MainActor
final class V241State: ObservableObject {
    static let shared = V241State()
    /// Event id from a scanned event QR (opened from the camera as a link, or scanned in the app).
    @Published var pendingCheckin: String? = nil
}

enum V241 {
    static let defaultFreeUnder = 5
    static func freeUnder(_ p: Post) -> Int { min(max((p.x["kidsFreeUnder"] as? NSNumber)?.intValue ?? defaultFreeUnder, 0), 17) }
    static func checkinLink(_ postId: String) -> String { Pay.eventLink(postId) + "?checkin=1" }
    static func eventIdOf(_ payload: String) -> String? {
        guard let r = payload.range(of: "/p/[A-Za-z0-9_-]{4,128}", options: .regularExpression) else { return nil }
        return String(payload[r].dropFirst(3))
    }
    static func payWords(_ payers: Int, _ freeKids: Int) -> String {
        "\(payers) " + (payers == 1 ? "person" : "people") + (freeKids > 0 ? " (\(freeKids) small " + (freeKids == 1 ? "kid" : "kids") + " free)" : "")
    }
    static func clampFree(_ people: Int, _ free: Int) -> Int { min(max(free, 0), max(people - 1, 0)) }
    static func due(_ fee: Double, _ people: Int, _ free: Int) -> Double { fee * Double(max(people - clampFree(people, free), 0)) }
    private static func fee(_ o: [String: Any]?) -> FeeMe? {
        guard let o = o else { return nil }
        func i(_ k: String) -> Int { (o[k] as? NSNumber)?.intValue ?? 0 }
        func d(_ k: String) -> Double { (o[k] as? NSNumber)?.doubleValue ?? 0 }
        func s(_ k: String) -> String { o[k] as? String ?? "" }
        return FeeMe(registered: (o["registered"] as? Bool) == true, attended: (o["attended"] as? Bool) == true, status: s("status").ifBlank("unpaid"),
                     fee: d("fee"), people: i("people"), freeKids: i("freeKids"), payers: i("payers"), due: d("due"), kidsFreeUnder: i("kidsFreeUnder"),
                     receiptNo: s("receiptNo"), paymentId: s("paymentId"), method: s("method"))
    }
    static func me(_ eventId: String) async -> FeeMe? { fee(await V230Api.call("/v241/fee-me", ["eventId": eventId])) }
    static func checkIn(_ eventId: String) async -> FeeMe? { fee(await V230Api.call("/v241/checkin", ["eventId": eventId])) }
    static func iPaid(_ eventId: String, _ method: String) async -> FeeMe? { fee(await V230Api.call("/v241/i-paid", ["eventId": eventId, "method": method])) }
    static func decide(_ eventId: String, _ uid: String, received: Bool) async -> FeeMe? { fee(await V230Api.call("/v241/fee-decide", ["eventId": eventId, "uid": uid, "received": received])) }
}

/// Member's part of the Event fee card: what I pay, check in by the event QR, Pay + "I paid", Pending / Paid + receipt.
struct MemberFeeSection: View {
    let p: Post
    var preview: FeeMe? = nil
    @EnvironmentObject var nav: Nav
    @ObservedObject private var st = V241State.shared
    @State private var me: FeeMe? = nil
    @State private var busy = false
    @State private var method = "Cash"
    @State private var msg: String? = nil
    @State private var scanning = false
    var body: some View {
        Group {
            if let m = me ?? preview, m.registered || m.attended {
                Text("You pay " + Pay.aed(m.due) + " for " + V241.payWords(m.payers, m.freeKids)).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                if m.status == "received" {
                    HStack(spacing: 8) {
                        TagChip("✓ Attended", bg: .onlineGreen, fg: .white)
                        TagChip("✓ Paid", bg: .onlineGreen, fg: .white)
                        if !m.receiptNo.isBlank { TagChip("Receipt " + m.receiptNo) }
                    }
                    if !m.paymentId.isBlank { Pill(text: "View receipt", filled: false, expand: true) { nav.go(.receipt(m.paymentId)) } }
                } else if m.status == "pending" {
                    HStack(spacing: 8) {
                        if m.attended { TagChip("✓ Attended", bg: .onlineGreen, fg: .white) }
                        TagChip("Pending", bg: Color(argb: 0x99FDD95E))
                    }
                    Note("You said you paid " + Pay.aed(m.due) + (m.method.isBlank ? "" : " (" + m.method + ")") + ". Waiting for the organiser to confirm.")
                } else if m.attended {
                    TagChip("✓ Attended", bg: .onlineGreen, fg: .white)
                    Text("Pay " + Pay.aed(m.due)).font(.system(size: 22, weight: .bold)).foregroundColor(.violet)
                    Note("Pay the organiser in cash or by bank transfer, then tap I paid.")
                    ChipRow(options: ["Cash", "Transfer"], selected: method) { method = $0 }
                    PrimaryButton("I paid", busy: busy) {
                        busy = true
                        launch {
                            if let r = await V241.iPaid(p.id, method.lowercased()) { me = r; msg = nil } else { msg = "Could not send. Check your connection and try again." }
                            busy = false
                        }
                    }
                } else {
                    Note("At the event, scan the organiser's event QR to check in. Then pay and tap I paid.")
                    Pill(text: scanning ? "Close scanner" : "Scan event QR", filled: false, expand: true) { scanning.toggle() }
                    if scanning {
                        QrScannerView { code in
                            scanning = false
                            if V241.eventIdOf(code) == p.id { st.pendingCheckin = p.id } else { msg = "This is not the QR of this event." }
                        }.frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 20))
                    }
                }
            }
            if let e = msg { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
        }
        .task(id: st.pendingCheckin ?? "") { await refresh() }
    }
    private func refresh() async {
        if preview != nil { return }
        if st.pendingCheckin == p.id {
            st.pendingCheckin = nil
            if let r = await V241.checkIn(p.id) { me = r; msg = nil } else { msg = "Could not check you in. Register for this event first, then scan the event QR again." }
        } else if me == nil { me = await V241.me(p.id) }
    }
}

/// Organiser / admin: Received / Not received for a family that tapped "I paid" (same Pill style as Attended / Paid).
struct FeeDecisionPills: View {
    let eventId: String, uid: String, status: String
    let onDone: () -> Void
    @State private var busy = false
    @State private var err: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if status == "pending" {
                HStack(spacing: 10) {
                    Pill(text: "✓ Received", filled: true, expand: true) { go(true) }
                    Pill(text: "Not received", filled: false, expand: true) { go(false) }
                }
            }
            if let e = err { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
        }
    }
    private func go(_ received: Bool) {
        if busy { return }
        busy = true; err = nil
        launch {
            if await V241.decide(eventId, uid, received: received) != nil { onDone() } else { err = "Could not save. Check your connection." }
            busy = false
        }
    }
}

/// 2.4.1 #84: FamilyCountsEditor for fee events: adults, kids who pay, small kids who are free (same CountStepper rows).
struct FeeFamilyCountsEditor: View {
    let fam: FamilyInfo
    let freeUnder: Int
    @Binding var adults: Int?
    @Binding var kids: Int?
    @Binding var free: Int
    private var baseAdults: Int { 1 + (fam.hasSpouse ? 1 : 0) + fam.adultKids }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Number of people coming").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
            CountStepper(label: "Adults", value: Binding(get: { adults ?? baseAdults }, set: { adults = $0; if kids == nil { kids = fam.childKids } }), range: 1...30)
            CountStepper(label: "Kids (\(freeUnder) years and over)", value: Binding(get: { kids ?? fam.childKids }, set: { kids = $0; if adults == nil { adults = baseAdults } }), range: 0...30)
            CountStepper(label: "Small kids (under \(freeUnder), free)", value: Binding(get: { free }, set: { free = $0; if adults == nil { adults = baseAdults }; if kids == nil { kids = fam.childKids } }), range: 0...30)
            Note("Total: \((adults ?? baseAdults) + (kids ?? fam.childKids) + free) people. Change the numbers if not everyone is coming.")
        }
    }
}
