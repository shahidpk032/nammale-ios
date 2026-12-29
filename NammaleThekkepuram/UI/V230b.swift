import SwiftUI
import UIKit
import GoogleMobileAds
import FirebaseFirestore

// 2.3.0 (5): #60 Frequent Visitor, #61 Ask AI long-term memory, #62 collapsible headings, #63 people steppers, #64 AdMob on 6 pages.

// =====================================================================================
// #64 Google AdMob bottom banner: ONLY Gold, Fuel Price (petrol), Exchange (INR), Flights, Jobs, UAE Govt Announcements
// =====================================================================================
enum AdPages {
    /// NAMMALE THEKKEPURAM live iOS AdMob banner unit (set in 2.3.1 (2)).
    static let bannerUnit = "ca-app-pub-7031239607366443/2554795851"
    /// Next build: the bottom banner shows on EVERY screen except Home, Prayer (and Dua inside Prayer) and Demise News.
    /// Create / edit forms, Emergency, profile, settings, admin tools etc. now keep the banner.
    static func shows(_ r: Route) -> Bool {
        switch r {
        case .home, .prayer, .dua, .zakat, .where2Live, .categories, .categoriesEdit, .find, .committee: return false
        // 2.8.5: no ads on the Quran surah reader or a hadith page (the Quran / Hadith tabs use V270AdState.quiet)
        case .knowledgeSurah, .knowledgeHadith: return false
        case .cat(let id) where id == "demise": return false   // 2.7.0 #111: no ads on Demise News
        case .catFocus(let id, _) where id == "demise": return false
        case .catSearch(let id, _) where id == "demise": return false
        case .create(let cat, _, _, _, _) where cat == "demise": return false   // Demise News post form
        // Mohamed 17 Dec: no banner on admin screens only (profile, house rules, blocked members keep it)
        case .admin, .adminApprovals, .adminPosts, .adminReports, .adminAdmins, .adminBulk, .adminFeedback, .adminRates, .adminInvites, .adminMembers, .adminSpam, .adminDuplicates, .adminTopMember, .adminAiMod: return false
        default: return true
        }
    }
    /// Demise News post form, including editing a demise post (opened as create with edit id and no category).
    static func isDemiseForm(_ r: Route, editCat: String?) -> Bool {
        if case .create(let cat, _, let edit, _, _) = r {
            if cat == "demise" { return true }
            if edit != nil && editCat == "demise" { return true }
        }
        return false
    }
    private static var started = false
    private(set) static var ready = false
    private static var waiting: [() -> Void] = []
    /// Called once at app launch (AppDelegate.didFinishLaunching). Banners load only after start completes.
    @MainActor static func startOnce() {
        if started { return }
        started = true
        MobileAds.shared.start { _ in
            Task { @MainActor in
                ready = true
                let w = waiting; waiting = []
                w.forEach { $0() }
            }
        }
    }
    /// Runs the block on the main actor once the Mobile Ads SDK has finished starting.
    @MainActor static func whenReady(_ block: @escaping () -> Void) {
        if ready { block() } else { waiting.append(block) }
    }
}

/// 3.0.4 (Build 68): full-width anchored adaptive banner in its own reserved row (between the screen and the bottom bar),
/// so nothing is overlapped. The row takes no space until an ad is loaded; the banner view itself always keeps its real
/// full-width adaptive size while loading (a 1 px tall banner is rejected by the SDK).
struct AdBannerRow: View {
    /// Current route, so an empty banner (no fill / failed load) tries again when the member opens another page.
    var route: Route? = nil
    @Binding var isLoaded: Bool
    /// Height of the adaptive banner on this phone, passed back so the floating nav bar sits above it.
    @Binding var adHeight: CGFloat

    /// Full screen width in points (portrait only).
    static var bannerWidth: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let w = scenes.first?.screen.bounds.width ?? UIScreen.main.bounds.width
        return w > 0 ? w : 320
    }
    /// Google Mobile Ads SDK 12: anchored adaptive size for the current orientation and width.
    static func adaptiveSize(width: CGFloat) -> AdSize {
        currentOrientationAnchoredAdaptiveBanner(width: width)
    }

    var body: some View {
        let width = AdBannerRow.bannerWidth
        let size = AdBannerRow.adaptiveSize(width: width)
        let h = max(size.size.height, 50)
        ZStack {
            if isLoaded { Color.lavenderChip }
            AdBannerContainer(route: route, adSize: size, onLoadedChange: { v in
                if isLoaded != v { isLoaded = v }
            })
            .frame(width: width, height: h)
            .opacity(isLoaded ? 1 : 0)
            .allowsHitTesting(isLoaded)
        }
        .frame(width: width, height: h)          // inner banner keeps its real adaptive frame while loading
        .frame(height: isLoaded ? h : 0)         // outer row collapses to 0 until an ad is received
        .frame(maxWidth: .infinity)
        .clipped()
        .onAppear { if adHeight != h { adHeight = h } }
    }
}

private struct AdBannerContainer: UIViewRepresentable {
    var route: Route? = nil
    var adSize: AdSize = AdSizeBanner
    var onLoadedChange: (Bool) -> Void = { _ in }
    func makeCoordinator() -> Loader { Loader() }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)   // Build 68: full-width anchored adaptive
        banner.frame = CGRect(origin: .zero, size: adSize.size)   // real adaptive size from the start
        banner.adUnitID = AdPages.bannerUnit
        banner.rootViewController = AdBannerContainer.rootVC()
        banner.delegate = context.coordinator
        context.coordinator.banner = banner
        context.coordinator.onLoadedChange = onLoadedChange
        context.coordinator.loadWhenReady()
        return banner
    }
    func updateUIView(_ uiView: BannerView, context: Context) {
        context.coordinator.onLoadedChange = onLoadedChange
        if uiView.rootViewController == nil { uiView.rootViewController = AdBannerContainer.rootVC() }
        context.coordinator.loadWhenReady()   // loads once the SDK is started and a root view controller is available
        context.coordinator.routeChanged(route)   // 2.7.1: retry an empty banner when the page changes
    }
    static func rootVC() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let win = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        return win?.rootViewController
    }

    /// Loads the banner once (after Mobile Ads start and with a root view controller).
    /// 2.7.1: a failed load (e.g. no fill) no longer stops after two retries. The same banner row stays on screen
    /// while the member moves between internal pages, so it keeps trying: after 5 s, 10 s, then every 30 s,
    /// and straight away when the page changes, until an ad is shown. Nothing retries once an ad has loaded.
    final class Loader: NSObject, BannerViewDelegate {
        weak var banner: BannerView?
        var onLoadedChange: (Bool) -> Void = { _ in }
        private var requested = false
        private var retries = 0
        private var loaded = false
        private var retryPending = false
        private var lastRoute: Route? = nil
        private var lastAttempt = Date.distantPast

        func loadWhenReady() {
            guard !requested, let banner = banner else { return }
            Task { @MainActor in
                AdPages.whenReady { [weak self] in self?.loadIfPossible() }
            }
        }
        private func loadIfPossible() {
            guard !requested, let banner = banner else { return }
            if banner.rootViewController == nil { banner.rootViewController = AdBannerContainer.rootVC() }
            guard banner.rootViewController != nil else { return }   // updateUIView tries again
            requested = true
            lastAttempt = Date()
            banner.load(Request())
        }
        /// Page changed: if the banner is still empty and no retry is already booked, ask again (at most once every 5 s).
        func routeChanged(_ r: Route?) {
            guard let r = r else { return }
            defer { lastRoute = r }
            guard let last = lastRoute, last != r else { return }
            guard requested, !loaded, !retryPending, let banner = banner else { return }
            guard Date().timeIntervalSince(lastAttempt) >= 5 else { return }
            if banner.rootViewController == nil { banner.rootViewController = AdBannerContainer.rootVC() }
            lastAttempt = Date()
            banner.load(Request())
        }
        private func scheduleRetry() {
            guard !loaded, !retryPending else { return }
            retryPending = true
            let delay: Double = retries < 2 ? 5 : (retries < 3 ? 10 : 30)
            retries += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self = self else { return }
                self.retryPending = false
                guard !self.loaded, let banner = self.banner else { return }
                if banner.rootViewController == nil { banner.rootViewController = AdBannerContainer.rootVC() }
                self.lastAttempt = Date()
                banner.load(Request())
            }
        }
        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            loaded = true
            DispatchQueue.main.async { [weak self] in self?.onLoadedChange(true) }
            print("NT AdMob banner loaded")
        }
        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            loaded = false
            DispatchQueue.main.async { [weak self] in self?.onLoadedChange(false) }
            print("NT AdMob banner failed (attempt \(retries + 1)): \(error.localizedDescription)")
            scheduleRetry()
        }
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

/// 2.8.3 compact More: slim Achievements card (one line, progress bar, next-tier line). Same data, colours and medal animation.
struct SlimAchievementsCard: View {
    @ObservedObject var v = Visits.shared
    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            HStack(spacing: 0) {
                Text("Achievements").font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
                Text(" · \(v.days) active \(v.days == 1 ? "day" : "days")").font(.nt(size: 12)).foregroundColor(.muted)
            }
            if let n = v.next {
                let prev = VISIT_TIERS.last { $0.days <= v.days }?.days ?? 0
                let frac = Double(v.days - prev) / Double(max(n.days - prev, 1))
                ProgressView(value: min(max(frac, 0), 1)).tint(.accentText)
                Text("\(n.days - v.days) more \(n.days - v.days == 1 ? "day" : "days") to \(n.name)").font(.nt(size: 12)).foregroundColor(.muted)
            } else {
                Text("Gold Frequent Visitor").font(.nt(size: 12)).foregroundColor(.muted)
            }
        }
        .padding(.horizontal, fit(16)).padding(.vertical, fit(12)).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Corner.card).fill(Color.cardBg)).overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(Color.line, lineWidth: 1))
        .background(MedalCelebrations(visitDays: v.days))   // medal animation once per newly earned achievement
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
            Text(title).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            Text("\(v.days) active \(v.days == 1 ? "day" : "days") in the app").font(.nt(size: 13)).foregroundColor(.accentText)
            progress
            HStack(spacing: fit(8)) { ForEach(VISIT_TIERS, id: \.name) { t in tierChip(t) } }
        }
        .background(MedalCelebrations(visitDays: v.days))   // 2.8.3: medal animation once per newly earned achievement (no layout change)
    }
    private var title: String {
        if let t = v.tier { return "\(t.emoji) Frequent Visitor · \(t.name)" }
        return "Frequent Visitor badge"
    }
    @ViewBuilder private var progress: some View {
        if let n = v.next {
            let prev = VISIT_TIERS.last { $0.days <= v.days }?.days ?? 0
            let frac = Double(v.days - prev) / Double(max(n.days - prev, 1))
            ProgressView(value: min(max(frac, 0), 1)).tint(.accentText)
            Note("\(n.days - v.days) more \(n.days - v.days == 1 ? "day" : "days") to \(n.emoji) \(n.name). Open the app on different days to earn it.")
        } else {
            Note("You reached the top Gold tier. Thank you for being with the community every day!")
        }
    }
    private func tierChip(_ t: VisitTier) -> some View {
        let on = v.days >= t.days
        return TagChip("\(t.emoji) \(t.days)d", bg: on ? .lavenderChip : Color.line.opacity(0.4), fg: on ? .brandText : .muted)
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
                    Image(systemName: "chevron.down").font(.system(size: fit(14), weight: .semibold)).foregroundColor(.accentText)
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
                    Text(title).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: fit(12))).foregroundColor(.muted)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open { Text(detail).font(.nt(size: 13)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true) }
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
            Text(label).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            Spacer()
            stepButton("minus", enabled: value > range.lowerBound) { value -= 1 }
            Text("\(value)").font(.nt(size: 17, weight: .bold)).foregroundColor(.brandText).frame(minWidth: fit(34))
            stepButton("plus", enabled: value < range.upperBound) { value += 1 }
        }
    }
    private func stepButton(_ icon: String, enabled: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            Image(systemName: icon).font(.system(size: fit(14), weight: .bold)).foregroundColor(enabled ? .brandText : .muted)
                .frame(width: fit(36), height: fit(36)).background(Circle().fill(Color.lavenderChip))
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
        VStack(alignment: .leading, spacing: fit(8)) {
            Text("Number of people coming").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            CountStepper(label: "Adults", value: Binding(get: { adults ?? baseAdults }, set: { adults = $0; if kids == nil { kids = fam.childKids } }), range: 1...30)
            CountStepper(label: "Kids", value: Binding(get: { kids ?? fam.childKids }, set: { kids = $0; if adults == nil { adults = baseAdults } }), range: 0...30)
            Note("Total: \((adults ?? baseAdults) + (kids ?? fam.childKids)) people. Change the numbers if not everyone is coming.")
        }
    }
}
