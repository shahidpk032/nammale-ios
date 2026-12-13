import SwiftUI
import UIKit
import GoogleMobileAds
import FirebaseFirestore

// 2.3.0 (5): #60 Frequent Visitor, #61 Ask AI long-term memory, #62 collapsible headings, #63 people steppers, #64 AdMob on 6 pages.

// =====================================================================================
// #64 Google AdMob bottom banner: ONLY Gold, Fuel Price (petrol), Exchange (INR), Flights, Jobs, UAE Govt Announcements
// =====================================================================================
enum AdPages {
    /// Google's official iOS test banner unit (no NAMMALE iOS AdMob unit exists yet).
    static let bannerUnit = "ca-app-pub-3940256099942544/2934735716"
    /// 2.3.1 #68: every internal page; never Home, Emergency, forms (composer, profile) or admin tools
    static func shows(_ r: Route) -> Bool {
        switch r {
        case .home, .emergency, .create, .profile, .blocked, .rules: return false
        case .admin, .adminApprovals, .adminPosts, .adminReports, .adminAdmins, .adminBulk, .adminFeedback, .adminRates, .adminInvites, .adminMembers, .adminSpam: return false
        default: return true
        }
    }
    private static var started = false
    @MainActor static func startOnce() {
        if started { return }
        started = true
        MobileAds.shared.start(completionHandler: nil)
    }
}

/// Fixed 320x50 banner in its own reserved row (between the screen and the bottom bar), so nothing is overlapped.
struct AdBannerRow: View {
    var body: some View {
        ZStack {
            Color.lavenderChip
            AdBannerContainer().frame(width: 320, height: 50)
        }
        .frame(height: 50).frame(maxWidth: .infinity)
        .onAppear { AdPages.startOnce() }
    }
}

private struct AdBannerContainer: UIViewRepresentable {
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = AdPages.bannerUnit
        banner.rootViewController = AdBannerContainer.rootVC()
        banner.load(Request())
        return banner
    }
    func updateUIView(_ uiView: BannerView, context: Context) {
        if uiView.rootViewController == nil { uiView.rootViewController = AdBannerContainer.rootVC() }
    }
    static func rootVC() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return win?.rootViewController
    }
}

// =====================================================================================
// #60 Frequent Visitor: unique active days (local first, one small write per new day to users/{uid}/settings/visits)
// =====================================================================================
struct VisitTier { let name: String; let emoji: String; let days: Int }
let VISIT_TIERS: [VisitTier] = [VisitTier(name: "Bronze", emoji: "🥉", days: 7), VisitTier(name: "Silver", emoji: "🥈", days: 30), VisitTier(name: "Gold", emoji: "🥇", days: 100)]

@MainActor
final class Visits: ObservableObject {
    static let shared = Visits()
    @Published private(set) var days: Int = UserDefaults.standard.integer(forKey: "ntVisitDays")
    private var lastDay: String {
        get { UserDefaults.standard.string(forKey: "ntVisitLastDay") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "ntVisitLastDay") }
    }
    private var merged: Bool {
        get { UserDefaults.standard.bool(forKey: "ntVisitMerged") }
        set { UserDefaults.standard.set(newValue, forKey: "ntVisitMerged") }
    }

    private static func today() -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Asia/Dubai"); f.dateFormat = "yyyyMMdd"
        return f.string(from: Date())
    }
    private func ref() -> DocumentReference? {
        guard let uid = Graph.uid else { return nil }
        return Graph.db.collection("users").document(uid).collection("settings").document("visits")
    }

    /// Called when the app opens / becomes active. At most one read (first time after install) and one write per day.
    func record() async {
        guard let r = ref() else { return }
        if !merged, let s = try? await r.getDocument(), let d = s.data() {
            let remote = Int((d["days"] as? NSNumber)?.intValue ?? 0)
            if remote > days { days = remote }
            if let ld = d["lastDay"] as? String, ld > lastDay { lastDay = ld }
            merged = true
        } else if !merged { merged = true }
        let t = Visits.today()
        if t == lastDay { UserDefaults.standard.set(days, forKey: "ntVisitDays"); return }
        days += 1; lastDay = t
        UserDefaults.standard.set(days, forKey: "ntVisitDays")
        try? await r.setData(["days": NSNumber(value: days), "lastDay": t, "updatedAt": FieldValue.serverTimestamp()], merge: true)
    }

    var tier: VisitTier? { VISIT_TIERS.last { days >= $0.days } }
    var next: VisitTier? { VISIT_TIERS.first { days < $0.days } }
}

/// Small chip beside the member's name once a tier is reached.
struct VisitorChip: View {
    @ObservedObject var v = Visits.shared
    var body: some View {
        if let t = v.tier { TagChip("\(t.emoji) \(t.name) Frequent Visitor") }
    }
}

/// Achievements card (More and Settings): tier, active-day count and progress to the next tier.
struct FrequentVisitorCard: View {
    @ObservedObject var v = Visits.shared
    var body: some View {
        NtCard {
            HStack {
                Heading("Achievements")
                Spacer()
                VisitorChip()
            }
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
            Text("\(v.days) active \(v.days == 1 ? "day" : "days") in the app").font(.system(size: 13)).foregroundColor(.violet)
            progress
            HStack(spacing: 8) { ForEach(VISIT_TIERS, id: \.name) { t in tierChip(t) } }
        }
    }
    private var title: String {
        if let t = v.tier { return "\(t.emoji) Frequent Visitor · \(t.name)" }
        return "Frequent Visitor badge"
    }
    @ViewBuilder private var progress: some View {
        if let n = v.next {
            let prev = VISIT_TIERS.last { $0.days <= v.days }?.days ?? 0
            let frac = Double(v.days - prev) / Double(max(n.days - prev, 1))
            ProgressView(value: min(max(frac, 0), 1)).tint(.violet)
            Note("\(n.days - v.days) more \(n.days - v.days == 1 ? "day" : "days") to \(n.emoji) \(n.name). Open the app on different days to earn it.")
        } else {
            Note("You reached the top Gold tier. Thank you for being with the community every day!")
        }
    }
    private func tierChip(_ t: VisitTier) -> some View {
        let on = v.days >= t.days
        return TagChip("\(t.emoji) \(t.days)d", bg: on ? .lavenderChip : Color.line.opacity(0.4), fg: on ? .indigo : .muted)
    }
}

// =====================================================================================
// #62 Collapsible section (History of Thekkepuram): heading only by default, tap to expand
// =====================================================================================
struct CollapsibleCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    @State private var open = false
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        NtCard {
            Button { withAnimation(.easeInOut(duration: 0.25)) { open.toggle() } } label: {
                HStack {
                    Heading(title)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundColor(.violet)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open { content() }
        }
    }
}

/// One landmark / timeline entry: the heading only, tap to show its details.
struct CollapsibleItem: View {
    let title: String
    let detail: String
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { withAnimation(.easeInOut(duration: 0.2)) { open.toggle() } } label: {
                HStack(alignment: .top) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 12)).foregroundColor(.muted)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open { Text(detail).font(.system(size: 13)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// =====================================================================================
// #63 Adults / Kids stepper for event registration
// =====================================================================================
struct CountStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var body: some View {
        HStack {
            Text(label).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
            Spacer()
            stepButton("minus", enabled: value > range.lowerBound) { value -= 1 }
            Text("\(value)").font(.system(size: 17, weight: .bold)).foregroundColor(.indigo).frame(minWidth: 34)
            stepButton("plus", enabled: value < range.upperBound) { value += 1 }
        }
    }
    private func stepButton(_ icon: String, enabled: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold)).foregroundColor(enabled ? .indigo : .muted)
                .frame(width: 36, height: 36).background(Circle().fill(Color.lavenderChip))
        }.buttonStyle(.plain).disabled(!enabled)
    }
}

// =====================================================================================
// #61 Ask AI long-term memory: older / expired posts with their age (Worker /v221/memory)
// =====================================================================================
func agoText(_ ms: Int64) -> String {
    if ms <= 0 { return "" }
    let d = max(0, (nowMs() - ms) / 86_400_000)
    if d == 0 { return "today" }
    if d == 1 { return "yesterday" }
    if d < 14 { return "\(d) days ago" }
    if d < 60 { return "\(d / 7) weeks ago" }
    return "\(d / 30) months ago"
}

func memoryCandidates(_ q: String) async -> [Candidate] {
    guard let o = await V221Api.get("/v221/memory?q=" + V221Api.enc(q)) else { return [] }
    var out: [Candidate] = []
    for p in (o["posts"] as? [[String: Any]] ?? []) {
        let id = p["id"] as? String ?? ""
        if id.isEmpty { continue }
        let t = (p["postedAt"] as? NSNumber)?.int64Value ?? 0
        let who = p["poster"] as? String ?? ""
        let expired = p["expired"] as? Bool ?? false
        var when = "Posted " + agoText(t)
        if !who.isEmpty { when += " by " + who }
        if expired { when += " (expired, no longer in the feed)" }
        let snippet = [when, p["snippet"] as? String ?? "", p["area"] as? String ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        out.append(Candidate(id: id, isBusiness: false, title: p["title"] as? String ?? "", snippet: snippet))
    }
    return out
}

/// "Posted 4 days ago by Name · description area" (live posts in Ask AI)
func postAgeSnippet(_ p: Post) -> String {
    let t: Int64 = p.createdAt > 0 ? p.createdAt : p.approvedAt
    var head: String = "Posted " + agoText(t)
    if !p.posterName.isEmpty { head += " by " + p.posterName }
    let body: String = p.description + " " + p.area
    return (head + " · " + body).trimmed
}

/// #63 editable Adults / Kids under "Yes, my family is coming" (starts from the profile's family numbers)
struct FamilyCountsEditor: View {
    let fam: FamilyInfo
    @Binding var adults: Int?
    @Binding var kids: Int?
    private var baseAdults: Int { 1 + (fam.hasSpouse ? 1 : 0) + fam.adultKids }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Number of people coming").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
            CountStepper(label: "Adults", value: Binding(get: { adults ?? baseAdults }, set: { adults = $0; if kids == nil { kids = fam.childKids } }), range: 1...30)
            CountStepper(label: "Kids", value: Binding(get: { kids ?? fam.childKids }, set: { kids = $0; if adults == nil { adults = baseAdults } }), range: 0...30)
            Note("Total: \((adults ?? baseAdults) + (kids ?? fam.childKids)) people. Change the numbers if not everyone is coming.")
        }
    }
}
