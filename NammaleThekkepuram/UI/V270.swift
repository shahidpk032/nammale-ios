import SwiftUI
import PhotosUI
import CoreLocation
import FirebaseFirestore

// =====================================================================================
// 2.7.0 (port of android ui/V270.kt): #103 event auto-attendance, #104 AI moderation (admin list + soft warning),
// #105 suggestions, #109 Supermarket prices, #111 quiet AI lines + no ads on Demise News.
// Every Gemini call runs in the Cloudflare Worker nammale-gemini-automations (the app holds no key; it sends the
// member's Firebase ID token). Only existing components are used: Screen, NtCard, GradientCard, ChipRow, PillTabs,
// TagChip, Pill, Field, PrimaryButton, Heading, Note, KeyValue, SwitchRow, Empty.
// =====================================================================================

enum AiWorker {
    static let base = "https://nammale-gemini-automations.mshahid.workers.dev"
    static func get(_ path: String) async -> [String: Any]? { await call("GET", path, nil) }
    static func post(_ path: String, _ body: [String: Any]) async -> [String: Any]? { await call("POST", path, body) }
    private static func call(_ method: String, _ path: String, _ body: [String: Any]?) async -> [String: Any]? {
        guard let user = Graph.auth.currentUser, let token = try? await user.getIDToken(), let url = URL(string: base + path) else { return nil }
        var rq = URLRequest(url: url); rq.httpMethod = method; rq.timeoutInterval = 25
        rq.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        if let b = body {
            guard let data = try? JSONSerialization.data(withJSONObject: b) else { return nil }
            rq.httpBody = data; rq.setValue("application/json", forHTTPHeaderField: "content-type")
        }
        guard let (d, r) = try? await URLSession.shared.data(for: rq), let code = (r as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }
}

private func jNum(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap { Double($0) } ?? 0 }
private func jStr(_ v: Any?) -> String { (v as? String) ?? "" }

// ------------------------------------------------------------------ #111 no ads while a Demise News post is open
@MainActor
final class V270AdState: ObservableObject {
    static let shared = V270AdState()
    @Published var noAds = false
    /// 3.0.9: a Classifieds post is open
    @Published var classified = false
    /// Next build: category of the post being edited in the post form (set by CreatePostScreen once loaded).
    @Published var editCat: String? = nil
    /// 2.8.5: true while the Quran or Hadith tab of Knowledge is open (Mohamed 17 Dec: no ads on Quran / Hadith)
    @Published var quiet = false
}

/// 3.0.9: the advert shows while a Classifieds post is open.
struct ClassifiedWhileShown309: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content
            .onAppear { V270AdState.shared.classified = on }
            .onDisappear { V270AdState.shared.classified = false }
    }
}

struct NoAdsWhileShown: ViewModifier {
    func body(content: Content) -> some View {
        content
            .onAppear { V270AdState.shared.noAds = true }
            .onDisappear { V270AdState.shared.noAds = false }
    }
}

// ------------------------------------------------------------------ #109 Supermarket prices
struct SmOffer: Identifiable {
    let id: Int; let store: String, item: String; let was: Double, now: Double; let until: String
    // 2.8.0 flyers (kind == "flyer")
    var kind = "", title = "", image = "", url = "", source = ""
    var pages = 0
    var validTo: Double = 0   // ms, end of the flyer (0 = not given)
}
struct SmData {
    let prices: [SmPrice]
    let lastWeekMin: [String: Double]
    let offers: [SmOffer]
    let line: String?
    let bestDays: [String: String]
    let updatedAt: Int64
}

enum SmRepo {
    static var cache: SmData? = nil

    static func parse(_ o: [String: Any]) -> SmData {
        let prices: [SmPrice] = ((o["prices"] as? [[String: Any]]) ?? []).compactMap { p in
            let key = jStr(p["itemKey"]), price = jNum(p["price"])
            if key.isBlank || price <= 0 { return nil }
            return SmPrice(itemKey: key, store: jStr(p["store"]), price: price, size: jStr(p["size"]), branch: jStr(p["branch"]),
                           at: Int64(jNum(p["at"])), byName: jStr(p["byName"]), trusted: (p["trusted"] as? Bool) == true,
                           source: jStr(p["source"]).isBlank ? "member" : jStr(p["source"]), url: jStr(p["url"]), productName: jStr(p["item"]))
        }
        let lastWeek = ((o["lastWeekMin"] as? [String: Any]) ?? [:]).mapValues { jNum($0) }.filter { $0.value > 0 }
        let offers: [SmOffer] = ((o["offers"] as? [[String: Any]]) ?? []).enumerated().compactMap { i, p in
            jStr(p["item"]).isBlank && jStr(p["kind"]) != "flyer" ? nil : SmOffer(id: i, store: jStr(p["store"]), item: jStr(p["item"]), was: jNum(p["was"]), now: jNum(p["now"]), until: jStr(p["until"]),
                kind: jStr(p["kind"]), title: jStr(p["title"]), image: jStr(p["image"]), url: jStr(p["url"]), source: jStr(p["source"]), pages: Int(jNum(p["pages"])), validTo: jNum(p["validTo"]))
        }
        let line = jStr(o["line"])
        let bd = ((o["bestDays"] as? [String: Any]) ?? [:]).mapValues { jStr($0) }.filter { !$0.value.isBlank }
        return SmData(prices: prices, lastWeekMin: lastWeek, offers: offers, line: line.isBlank ? nil : line, bestDays: bd, updatedAt: Int64(jNum(o["updatedAt"])))
    }

    static func load() async -> SmData? {
        guard let o = await AiWorker.get("/v270/supermarket") else { return nil }
        let d = parse(o); cache = d; return d
    }
}

/// Member's own list (watched / opened / posted items, on the phone only) for the smart list and price-drop check.
enum SmLocal {
    private static var d: UserDefaults { .standard }
    private static func k(_ s: String) -> String { "nt_v270_sm." + s }
    static func watched() -> Set<String> { Set(d.stringArray(forKey: k("watch")) ?? []) }
    static func setWatch(_ key: String, _ on: Bool) {
        var w = watched(); if on { w.insert(key) } else { w.remove(key) }
        d.set(Array(w), forKey: k("watch"))
    }
    static func bump(_ key: String) { d.set(d.integer(forKey: k("n_" + key)) + 1, forKey: k("n_" + key)) }
    /// "usual" items: watched first, then the ones opened or posted 2+ times
    static func usual() -> [String] {
        let w = watched()
        return Array(w) + SmLogic.essentials.map { $0.key }.filter { !w.contains($0) && d.integer(forKey: k("n_" + $0)) >= 2 }
    }
    static func lastSeen(_ key: String) -> Double { d.double(forKey: k("seen_" + key)) }
    static func setSeen(_ key: String, _ v: Double) { d.set(v, forKey: k("seen_" + key)) }

    /// Price-drop check for watched items (when the page opens): remembers the cheapest price seen.
    @discardableResult
    static func drops(_ data: SmData) -> [(String, SmPrice)] {
        let latest = SmLogic.latest(data.prices)
        return watched().compactMap { key in
            guard let m = latest[key], let best = SmLogic.cheapest(m) else { return nil }
            let now = SmLogic.packPrice(best), seen = lastSeen(key)
            setSeen(key, now)
            return seen > 0 && now < seen - 0.01 ? (key, best) : nil
        }
    }
}

private func smIcon(_ key: String) -> String {
    switch key {
    case "rice": return "fork.knife"
    case "oil": return "drop.fill"
    case "milk": return "cup.and.saucer.fill"
    case "eggs": return "circle.hexagongrid.fill"
    case "sugar": return "cube.fill"
    case "atta": return "leaf.fill"
    case "onion": return "carrot.fill"
    case "tomato": return "leaf.circle.fill"
    case "chicken": return "flame.fill"
    case "dal": return "circle.grid.3x3.fill"
    case "tea": return "mug.fill"
    default: return "basket.fill"
    }
}
private func smTint(_ i: Int) -> Color { [Tint.pink, Tint.sky, Tint.yellow][i % 3].color }
func aed2(_ v: Double) -> String { String(format: "%.2f", v) }
private let SM_DAY: DateFormatter = {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "d MMM"; f.timeZone = TimeZone(identifier: "Asia/Dubai"); return f
}()
/// "Carrefour website · updated 15 Dec" for store-website prices, "Posted by Riyas · 2h ago" for member prices
func smSource(_ p: SmPrice) -> String {
    if p.fromWebsite { return p.store + " website · updated " + SM_DAY.string(from: Date(timeIntervalSince1970: Double(p.at) / 1000)) }
    return [p.byName.isBlank ? "Posted by a member" : "Posted by " + p.byName, p.at > 0 ? timeAgo(p.at) : ""].filter { !$0.isBlank }.joined(separator: " · ")
}

private struct SmUpdatedLine: View {
    let d: SmData?
    var body: some View {
        if let t = d?.updatedAt, t > 0 { Text("Prices from supermarket websites and members · updated " + timeAgo(t)).font(.nt(size: 12)).foregroundColor(.muted) }
        else { Text("Prices from supermarket websites and members").font(.nt(size: 12)).foregroundColor(.muted) }
    }
}

struct SupermarketScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var data: SmData? = SmRepo.cache
    @State private var failed = false
    @State private var store = "All stores"
    @State private var cat = "All"
    @State private var tab = 0
    @State private var q = ""   // 3.0.0 search
    @State private var searchOpen = false

    var body: some View {
        Screen("Supermarket", onBack: { nav.back() }, showGlobalSearch: false, actions: {
            HeaderSearchLensButton308(isOpen: $searchOpen, query: $q)
        }) {
            ExpandableSearchBar308(placeholder: "Search tomato, thakkali, തക്കാളി…", text: Binding(get: { q }, set: { q = $0.take(40) }), isOpen: $searchOpen)
            PillTabs(labels: ["Today's prices", "Weekly offers"], index: tab) { tab = $0 }
            SmUpdatedLine(d: data)
            if let d = data {
                if tab == 1 { SmOffers(d: d, q: q.trimmed) } else { prices(d) }
            } else if failed {
                Empty("Could not load prices right now. Please try again later.")
            } else {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
            }
        }
        .task {
            SmartEngine290.recordVisit("supermarket")
            if let d = await SmRepo.load() { data = d; SmLocal.drops(d) } else { failed = data == nil }
        }
    }

    @ViewBuilder
    private func prices(_ d: SmData) -> some View {
        let latest = SmLogic.latest(d.prices)
        if latest.isEmpty {
            Empty("No prices yet. Saw a price in a supermarket today? Post it and help the family save.")
            Pill(text: "Post a price you saw", filled: false, expand: true) { nav.go(.supermarketPost(nil)) }
        } else {
            if let l = d.line { Text(l).font(.nt(size: 12, weight: .semibold)).foregroundColor(.brandText) }   // AI daily line
            let stores = SmLogic.stores.filter { s in latest.values.contains { $0[s] != nil } }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(7)) {
                    ForEach(["All stores"] + stores, id: \.self) { st in
                        let on = st == store
                        Button { store = st } label: {
                            Text(st)
                                .font(.nt(size: 12.5, weight: .semibold))
                                .foregroundColor(on ? .white : .brandText)
                                .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                                .background(on ? Color.indigo : Color.lavenderChip)
                                .clipShape(Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            // 3.0.0: results in place of the basket; the store filter shows that store's own price
            if !q.isBlank { SmSearch300(q: q.trimmed, store: store, d: d, latest: latest) } else { basket(d, latest, stores) }
        }
    }

    @ViewBuilder
    private func basket(_ d: SmData, _ latest: [String: [String: SmPrice]], _ stores: [String]) -> some View {
            let (totals, n) = SmLogic.basket(latest, stores: stores)
            if totals.count >= 2, let best = totals.min(by: { $0.value < $1.value }) {
                GradientCard {
                    Text("Basket total · \(n)" + (n == 1 ? " essential" : " essentials")).font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                    Text("Cheapest: " + best.key).font(.nt(size: 24, weight: .bold)).foregroundColor(.white)
                    Text("AED " + aed2(best.value) + " for the basket").font(.nt(size: 14)).foregroundColor(.white)
                    Spacer().frame(height: fit(4))
                    ForEach(totals.sorted { $0.value < $1.value }, id: \.key) { kv in
                        let s = kv.key, v = kv.value
                        let on = s == best.key
                        HStack {
                            Text(s).font(.nt(size: 13, weight: on ? .bold : .regular)).foregroundColor(.white.opacity(on ? 1 : 0.85))
                            Spacer()
                            Text("AED " + aed2(v)).font(.nt(size: 13, weight: on ? .bold : .regular)).foregroundColor(.white.opacity(on ? 1 : 0.85))
                        }
                    }
                }
            }
            // smart shopping list (the member's usual items) + family budget line
            if let s = SmLogic.bestSplit(SmLocal.usual(), latest) {
                Note("For your usual items: " + s.stores.joined(separator: " + ") + " is cheapest, AED " + aed2(s.total) +
                     (s.missing.isEmpty ? "" : " (\(s.missing.count) without prices yet)"))
            }
            if let b = SmLogic.monthlyBudget(latest) {
                Note("Family budget: essentials for a 4-person home cost about AED " + aed2(b) + " a month at the cheapest store.")
            }
            ChipRow(options: SmLogic.categories, selected: cat) { cat = $0 }
            let liveDiscounts = d.offers.filter { o in
                guard o.kind != "flyer", o.was > o.now, o.now > 0 else { return false }
                let storeOk = store == "All stores" || o.store.caseInsensitiveCompare(store) == .orderedSame
                guard storeOk else { return false }
                if cat == "All" { return true }
                let u = o.until.lowercased(), nm = o.item.lowercased()
                switch cat {
                case "Vegetables": return u.contains("veg")
                case "Fruits": return u.contains("fruit")
                case "Dairy & Eggs": return u.contains("dairy") || nm.contains("milk") || nm.contains("egg") || nm.contains("cheese") || nm.contains("yogurt") || nm.contains("butter")
                case "Meat & Fish": return u.contains("meat") || nm.contains("chicken") || nm.contains("mutton") || nm.contains("beef") || nm.contains("fish") || nm.contains("prawn")
                case "Pulses": return nm.contains("dal") || nm.contains("lentil") || nm.contains("chickpea") || nm.contains("bean")
                default: return u.contains(cat.lowercased())
                }
            }.sorted { (($0.was - $0.now) / $0.was) > (($1.was - $1.now) / $1.was) }.prefix(12)
            if !liveDiscounts.isEmpty {
                Heading("Today's live discounts")
                ForEach(Array(liveDiscounts.enumerated()), id: \.offset) { _, o in
                    let pct = max(1, min(95, Int(((o.was - o.now) / o.was) * 100.0)))
                    NtCard(onClick: o.url.hasPrefix("https://") ? { Outbound.openUrl(o.url) } : nil) {
                        HStack(spacing: fit(8)) {
                            TagChip(o.store, bg: .lavenderChip)
                            TagChip("-\(pct)% OFF", bg: Color(argb: 0xFFDCFCE7))
                            Spacer()
                            Text("AED " + aed2(o.was)).font(.nt(size: 12)).foregroundColor(.muted).strikethrough()
                            Text("AED " + aed2(o.now)).font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
                        }
                        Text(o.item).font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
                        if !o.until.isBlank { Text(o.until).font(.nt(size: 11)).foregroundColor(.muted) }
                    }
                }
            }
            Heading("Daily essentials")
            ForEach(Array(SmLogic.essentials.filter { cat == "All" || $0.category == cat }.enumerated()), id: \.element.key) { i, e in
                if let m = latest[e.key] {
                    let shown = store == "All stores" ? m : m.filter { $0.key == store }
                    if !shown.isEmpty {
                        SmItemCard(key: e.key, i: i, byStore: shown, bestDay: d.bestDays[e.key]) { SmLocal.bump(e.key); nav.go(.supermarketItem(e.key)) }
                    }
                }
            }
            Pill(text: "Post a price you saw", filled: false, expand: true) { nav.go(.supermarketPost(nil)) }
            Note("Tap a line to open the store page. The cheapest store is compared per kg or litre. Prices can change in store.")
    }
}

/// 3.0.0: every typed word is in the item, store or note of the offer; also by the item's Malayalam or Manglish name.
func smOfferHit(_ o: SmOffer, _ q: String) -> Bool {
    if q.isBlank { return true }
    let hay = (o.item + " " + o.store + " " + o.until + " " + o.title).lowercased()
    if q.lowercased().split(whereSeparator: { $0.isWhitespace }).allSatisfy({ hay.contains($0) }) { return true }
    for e in GroceryFind.find(q, SmLogic.essentials).prefix(3) {
        var w = e.name.lowercased().components(separatedBy: CharacterSet(charactersIn: " (")).first ?? ""
        while w.hasSuffix("s") { w.removeLast() }
        if !w.isEmpty && hay.contains(w) { return true }
    }
    return false
}

private struct SmSearch300: View {
    let q: String
    let store: String
    let d: SmData
    let latest: [String: [String: SmPrice]]
    @EnvironmentObject var nav: Nav

    private func priceMap(_ key: String) -> [String: SmPrice] {
        let m = latest[key] ?? [:]
        return store == "All stores" ? m : m.filter { $0.key == store }
    }

    var body: some View {
        let found = GroceryFind.find(q, SmLogic.essentials)
        let priced = found.filter { !priceMap($0.key).isEmpty }
        let offers = Array(d.offers.filter { $0.kind != "flyer" && $0.now > 0 && (store == "All stores" || $0.store.caseInsensitiveCompare(store) == .orderedSame) && smOfferHit($0, q) }.prefix(12))
        ForEach(Array(priced.enumerated()), id: \.element.key) { i, e in
            SmItemCard(key: e.key, i: i, byStore: priceMap(e.key), bestDay: d.bestDays[e.key]) { SmLocal.bump(e.key); nav.go(.supermarketItem(e.key)) }
        }
        if !offers.isEmpty {
            Heading("Offers this week")
            ForEach(offers) { o in offer(o) }
        }
        if priced.isEmpty && offers.isEmpty { nothing(found.first) }
    }

    private func offer(_ o: SmOffer) -> some View {
        NtCard(onClick: o.url.hasPrefix("https://") ? { Outbound.openUrl(o.url) } : nil) {
            HStack { TagChip(o.store); Spacer(); Text("AED " + aed2(o.now)).font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText) }
            Text(o.item).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
        }
    }

    private func nothing(_ e: SmEssential?) -> some View {
        let found = e == nil
        let place: String = store == "All stores" ? "" : " at " + store
        let line: String = found ? "No item matches \u{201C}\(q)\u{201D}." : "No price for \(e?.name ?? "")\(place) yet."
        return NtCard(bg: .soft) {
            Text(line).font(.nt(size: 15)).foregroundColor(.ink)
            PrimaryButton("Post this price") { nav.go(.supermarketPost(e?.key)) }
        }
    }
}

private struct SmStoreRow: View {
    let store: String
    let price: Double
    let cheap: Bool
    let trusted: Bool
    var fontSize: CGFloat = 14
    var src: SmPrice? = nil
    var body: some View {
        let url = src?.url ?? ""
        let tappable = url.hasPrefix("https://")
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 0) {
            Text(store).font(.nt(size: fontSize, weight: cheap ? .semibold : .regular)).foregroundColor(cheap ? .brandText : .ink)
            Spacer()
            if cheap { TagChip("Cheapest"); Spacer().frame(width: fit(8)) }
            else if trusted { TagChip("Trusted"); Spacer().frame(width: fit(8)) }
            Text("AED " + aed2(price)).font(.nt(size: fontSize, weight: cheap ? .bold : .regular)).foregroundColor(cheap ? .brandText : .ink)
        }
        // 2.7.0 #109: where the price comes from (store website + date, or the member), tap opens the store page
        if let s = src { Text(smSource(s) + (s.size.isBlank ? "" : " · " + s.size)).font(.nt(size: 11)).foregroundColor(.muted) }
        }
        .padding(.horizontal, fit(8)).padding(.vertical, fit(4))
        .background(RoundedRectangle(cornerRadius: fit(10)).fill(cheap ? Color.lavenderChip : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { if tappable { Outbound.openUrl(url) } }
        .allowsHitTesting(tappable)
    }
}

private struct SmItemCard: View {
    let key: String
    let i: Int
    let byStore: [String: SmPrice]
    let bestDay: String?
    let onOpen: () -> Void
    var body: some View {
        if let e = SmLogic.essential(key), let best = SmLogic.cheapest(byStore) {
            NtCard(onClick: onOpen) {
                HStack(spacing: Compact.gap) {
                    ZStack {
                        Circle().fill(smTint(i)).frame(width: fit(44), height: fit(44))
                        Image(systemName: smIcon(key)).font(.system(size: fit(20))).foregroundColor(.brandText)
                    }.accessibilityLabel(e.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                        Text(e.unit).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("AED " + aed2(SmLogic.packPrice(best))).font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText)
                        Text("at " + best.store).font(.nt(size: 12, weight: .semibold)).foregroundColor(.onlineGreen)
                    }
                }
                ForEach(byStore.values.sorted { SmLogic.packPrice($0) < SmLogic.packPrice($1) }, id: \.store) { p in
                    SmStoreRow(store: p.store, price: SmLogic.packPrice(p), cheap: p.store == best.store && byStore.count > 1, trusted: p.trusted, src: p)
                }
                if let b = bestDay { Note("Usually cheapest on " + b) }
            }
        }
    }
}

struct SupermarketItemScreen: View {
    let key: String
    @EnvironmentObject var nav: Nav
    @State private var data: SmData? = SmRepo.cache
    @State private var watch: Bool

    init(key: String) {
        self.key = key
        _watch = State(initialValue: SmLocal.watched().contains(key))
    }

    var body: some View {
        let e = SmLogic.essential(key)
        let m = data.flatMap { SmLogic.latest($0.prices)[key] } ?? [:]
        let best = SmLogic.cheapest(m)
        Screen(e?.name ?? "Supermarket", onBack: { nav.back() }) {
            SmUpdatedLine(d: data)
            if let e = e, let best = best, let d = data {
                GradientCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name + " · " + e.unit).font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                            Text("AED " + aed2(SmLogic.packPrice(best))).font(.nt(size: 34, weight: .bold)).foregroundColor(.white)
                            Text("Cheapest today at " + best.store).font(.nt(size: 13)).foregroundColor(.white)
                            if let lw = d.lastWeekMin[key] {
                                let diff = SmLogic.packPrice(best) - lw
                                Text((diff > 0 ? "Up " : diff < 0 ? "Down " : "Same as ") + (diff != 0 ? "AED " + aed2(abs(diff)) + " since last week" : "last week"))
                                    .font(.nt(size: 12)).foregroundColor(.white.opacity(0.85))
                            }
                        }
                        Spacer()
                        ZStack {
                            Circle().fill(Color.white.opacity(0.18)).frame(width: fit(64), height: fit(64))
                            Image(systemName: smIcon(key)).font(.system(size: fit(28))).foregroundColor(.white)
                        }.accessibilityLabel(e.name)
                    }
                }
                NtCard {
                    Heading("Price by supermarket")
                    ForEach(m.values.sorted { SmLogic.packPrice($0) < SmLogic.packPrice($1) }, id: \.store) { p in
                        SmStoreRow(store: p.store, price: SmLogic.packPrice(p), cheap: p.store == best.store && m.count > 1, trusted: p.trusted, fontSize: 15, src: p)
                        if p.fromWebsite && !p.productName.isBlank { Text(p.productName).font(.nt(size: 12)).foregroundColor(.muted).padding(.leading, fit(8)) }
                        else if !p.branch.isBlank { Text(p.branch).font(.nt(size: 12)).foregroundColor(.muted).padding(.leading, fit(8)) }
                    }
                }
                if let b = d.bestDays[key] { Note("Best time to buy: usually cheapest on " + b + ".") }
                HStack(spacing: fit(8)) {
                    Pill(text: watch ? "Alert on" : "Price alert", icon: "bell", filled: true, expand: true) {
                        watch.toggle(); SmLocal.setWatch(key, watch); if watch { SmLocal.setSeen(key, SmLogic.packPrice(best)) }
                    }
                    Pill(text: "Post a price", filled: false, expand: true) { nav.go(.supermarketPost(key)) }
                }
                Note("The alert tells you when this item gets cheaper.")
            } else if data == nil && e != nil {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
            } else {
                Empty("No prices for this item yet.")
                Pill(text: "Post a price", filled: false, expand: true) { nav.go(.supermarketPost(key)) }
            }
        }
        .task { if data == nil { data = await SmRepo.load() } }
    }
}

private struct SmOffers: View {
    let d: SmData
    var q = ""
    @State private var flyerEm: String? = V280Emirate.code()   // 2.8.0: flyers for the member's emirate first (chip "All" shows every flyer)
    var body: some View {
        let allFlyers = d.offers.filter { $0.kind == "flyer" && !V280Flyers.expired($0) }   // 2.8.0: expired flyers disappear at once
        let items = d.offers.filter { $0.kind != "flyer" && smOfferHit($0, q) }
        let hits = allFlyers.filter { smOfferHit($0, q) }
        // 3.0.0: search in flyers (store and flyer name) and in the offers
        if !q.isBlank {
            ForEach(hits) { f in if f.image.isBlank && f.url.isBlank { SmFlyerCard(f: f) } else { V280FlyerBookCard(f: f) } }
            if hits.isEmpty { if items.isEmpty { Empty("No flyer or offer matches \"" + q + "\" this week.") } else { Note("No flyer has this name. Offers that match are below.") } }
        }
        // 2.8.0: this week's supermarket flyers by emirate and nearest first, grouped by store, shown like books
        if q.isBlank && !allFlyers.isEmpty {
            let flyers = V280Flyers.arrange(allFlyers, emirate: flyerEm)
            V280FlyerEmirateChips(selected: $flyerEm)
            if flyers.isEmpty { Empty("No flyers for this emirate this week. Tap All to see every flyer.") }
            let stores = flyers.reduce(into: [String]()) { if !$0.contains($1.store) { $0.append($1.store) } }
            ForEach(stores, id: \.self) { st in
                Heading(st.ifBlank("Supermarket"))
                ForEach(flyers.filter { $0.store == st }) { f in
                    if f.image.isBlank && f.url.isBlank { SmFlyerCard(f: f) } else { V280FlyerBookCard(f: f) }
                }
            }
            Note("Flyers via D4D Online and WowDeals")
        }
        if q.isBlank || !items.isEmpty { Heading("This week's offers") }
        if items.isEmpty {
            if q.isBlank { Empty("No supermarket offers this week yet. Offers posted in Offers & Deals show here automatically.") }
        } else {
            ForEach(items) { o in
                NtCard {
                    HStack(spacing: fit(6)) {
                        TagChip(o.store, bg: Tint.sky.color.opacity(0.45))
                        Spacer()
                        if !o.until.isBlank { Text(o.until).font(.nt(size: 12)).foregroundColor(.muted) }
                    }
                    Text(o.item).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    if o.now > 0 {
                        HStack(alignment: .lastTextBaseline, spacing: fit(8)) {
                            Text("AED " + aed2(o.now)).font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText)
                            if o.was > o.now { Text("was AED " + aed2(o.was)).font(.nt(size: 12)).foregroundColor(.muted) }
                        }
                    }
                }
            }
            Note("Offers are read automatically from posts in Offers & Deals.")
        }
    }
}

private struct SmFlyerCard: View {
    let f: SmOffer
    var body: some View {
        NtCard(onClick: f.url.isBlank ? nil : { Outbound.openUrl(f.url) }) {
            if let u = URL(string: f.image), !f.image.isBlank {
                AsyncImage(url: u) { img in img.resizable().scaledToFit() } placeholder: { Color.lavenderChip.frame(height: fit(160)) }
                    .frame(maxWidth: .infinity).frame(maxHeight: fit(260)).clipShape(RoundedRectangle(cornerRadius: fit(14)))
            }
            HStack(spacing: fit(6)) {
                TagChip(f.store, bg: Tint.sky.color.opacity(0.45))
                if f.pages > 0 { TagChip(f.pages == 1 ? "1 page" : "\(f.pages) pages") }
                Spacer()
                if !f.until.isBlank { Text(f.until).font(.nt(size: 12)).foregroundColor(.muted) }
            }
            Text(f.title.ifBlank("Weekly flyer")).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            if !f.url.isBlank { Text("Tap to open the flyer").font(.nt(size: 12)).foregroundColor(.accentText) }
        }
    }
}

struct SupermarketPostScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var item: String
    @State private var size: String
    @State private var store: String? = nil
    @State private var price = ""
    @State private var branch = ""
    @State private var busy = false
    @State private var reading = false
    @State private var msg: String? = nil
    @State private var pick: PhotosPickerItem? = nil

    init(startItem: String?) {
        let e = SmLogic.essential(startItem ?? "")
        _item = State(initialValue: e?.name ?? "")
        _size = State(initialValue: e?.unit ?? "")
    }

    var body: some View {
        let key = SmLogic.normalizeItem(item)
        let p = Double(price) ?? 0
        Screen("Post a price", onBack: { nav.back() }) {
            Note("Prices from store websites and members")
            NtCard(bg: .lavenderChip) {
                HStack(spacing: Compact.gap) {
                    ZStack {
                        Circle().fill(Tint.yellow.color).frame(width: fit(44), height: fit(44))
                        Image(systemName: "doc.text").font(.system(size: fit(20))).foregroundColor(.brandText)
                    }.accessibilityLabel("Receipt")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Photo of the price tag or receipt").font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                        Text("It fills in the form for you").font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    Spacer(minLength: 0)
                    PhotosPicker(selection: $pick, matching: .images) {
                        // same look as Pill(filled: false)
                        Text(reading ? "Reading..." : "Add").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).lineLimit(1)
                            .padding(.horizontal, Compact.card).padding(.vertical, fit(9)).frame(minHeight: fit(40))
                            .background(Capsule().fill(reading ? Color.line : Color.lavenderChip))
                    }.buttonStyle(.plain).disabled(reading)
                }
            }
            Field("Item (e.g. Rice, ari, velichenna)", Binding(get: { item }, set: { item = String($0.prefix(60)) }))
            Field("Size (e.g. 5 kg, 1.8 L, 30 pcs)", Binding(get: { size }, set: { size = String($0.prefix(20)) }))
            Text("Supermarket").font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
            ChipRow(options: SmLogic.stores + ["Other"], selected: store) { store = $0 }
            Field("Price (AED)", Binding(get: { price }, set: { v in price = String(v.filter { $0.isNumber || $0 == "." }.prefix(7)) }), keyboard: .decimalPad)
            Field("Branch / area", Binding(get: { branch }, set: { branch = String($0.prefix(40)) }))
            if let m = msg { Note(m) }
            if !item.isBlank && key == nil {
                Note("Only the daily essentials are compared for now (rice, oil, milk, eggs, sugar, atta, onion, tomato, chicken, bread, dal, tea).")
            }
            PrimaryButton("Send price", enabled: key != nil && store != nil && p > 0, busy: busy) { send(key: key, p: p) }
        }
        .onChange(of: pick) { it in
            guard let it = it else { return }
            pick = nil
            readPhoto(it)
        }
    }

    private func readPhoto(_ it: PhotosPickerItem) {
        reading = true; msg = nil
        launch {
            var r: [String: Any]? = nil
            if let data = try? await it.loadTransferable(type: Data.self), let img = UIImage(data: data),
               let jpg = DiaryImg.compress(img, maxSide: 1280, maxBytes: 600_000) {
                r = await AiWorker.post("/v270/supermarket/read", ["image": jpg.base64EncodedString(), "mime": "image/jpeg"])
            }
            if let r = r {   // AI reads the price tag / receipt and fills the form (member can still edit)
                if !jStr(r["item"]).isBlank { item = jStr(r["item"]) }
                if !jStr(r["size"]).isBlank { size = jStr(r["size"]) }
                if !jStr(r["store"]).isBlank { store = SmLogic.normalizeStore(jStr(r["store"])) }
                if jNum(r["price"]) > 0 { price = aed2(jNum(r["price"])) }
                if !jStr(r["branch"]).isBlank { branch = jStr(r["branch"]) }
                msg = "Filled from your photo. Please check before sending."
            } else { msg = "Could not read the photo. Please type the price." }
            reading = false
        }
    }

    private func send(key: String?, p: Double) {
        guard let key = key, let store = store else { return }
        busy = true; msg = nil
        launch {
            let r = await AiWorker.post("/v270/supermarket/post", ["itemKey": key, "item": item, "size": size, "store": store, "price": p, "branch": branch])
            busy = false
            switch jStr(r?["status"]) {
            case "ok": SmLocal.bump(key); SmRepo.cache = nil; Toast.show("Thank you. Your price is live."); nav.back()
            case "hidden": msg = "Thanks. This price looks different from other posts, so it is kept back for a check (" + jStr(r?["reason"]) + ")."
            default: msg = "Could not send right now. Please try again."
            }
        }
    }
}

// ------------------------------------------------------------------ #103 event auto-attendance (app open only)
@MainActor
final class EventAttendance: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = EventAttendance()
    /// (eventId, minutes at venue) from the last ping
    @Published var status: (String, Double)? = nil
    @Published var auth: CLAuthorizationStatus
    private let manager: CLLocationManager
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        let m = CLLocationManager()
        manager = m
        auth = m.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    private static func k(_ s: String) -> String { "nt_v270_att." + s }
    func done(_ id: String) -> Bool { UserDefaults.standard.bool(forKey: Self.k("done_" + id)) }
    func markDone(_ id: String) { UserDefaults.standard.set(true, forKey: Self.k("done_" + id)) }
    func asked(_ id: String) -> Bool { UserDefaults.standard.bool(forKey: Self.k("asked_" + id)) }
    func setAsked(_ id: String) { UserDefaults.standard.set(true, forKey: Self.k("asked_" + id)) }

    var hasPermission: Bool { auth == .authorizedWhenInUse || auth == .authorizedAlways }
    /// Asked only from an event with auto attendance on (the system shows the prompt once).
    func requestPermission() { if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } }

    /// Events with the admin toggle on, active now, with a venue pin, where this member said attending.
    func candidates(now: Int64 = nowMs()) async -> [Post] {
        guard let uid = Graph.uid else { return [] }
        guard let snap = try? await Graph.db.collection("posts").whereField("status", isEqualTo: "approved")
            .whereField("ladiesOnly", isEqualTo: false).whereField("autoAttendance", isEqualTo: true).limit(to: 20).getDocuments() else { return [] }
        var out: [Post] = []
        for doc in snap.documents {
            guard let p = Post.from(id: doc.documentID, data: doc.data()), p.cat == .events, !done(p.id), p.lat != nil, p.lng != nil,
                  AttRules.active(p.xs("eventDate"), status: p.status, closed: p.closed, now: now) else { continue }
            let reg = try? await Graph.events.regs(p.id).document(uid).getDocument()
            if (reg?.data()?["attending"] as? Bool) == true { out.append(p) }
        }
        return out
    }

    func tick() async {
        guard hasPermission else { return }
        let list = await candidates()
        if list.isEmpty { return }
        guard let loc = await oneFix() else { return }
        for p in list {
            let dist = AttRules.haversineM(loc.coordinate.latitude, loc.coordinate.longitude, p.lat!, p.lng!)
            if dist > 2_000 { continue }   // far away: no need to send the location at all
            guard let r = await AiWorker.post("/attendance/ping", ["eventId": p.id, "lat": loc.coordinate.latitude, "lng": loc.coordinate.longitude,
                                                                   "accuracy": loc.horizontalAccuracy >= 0 ? loc.horizontalAccuracy : 999.0]) else { continue }
            status = (p.id, jNum(r["minutesInZone"]))
            if (r["stop"] as? Bool) == true { markDone(p.id) }
            if jStr(r["status"]) == "attending" { Toast.show("You are marked as attending. Enjoy the event!") }
        }
    }

    private func oneFix() async -> CLLocation? {
        await withCheckedContinuation { c in
            waiting.append(c)
            if waiting.count == 1 { manager.requestLocation() }
        }
    }
    private func finish(_ l: CLLocation?) {
        let w = waiting; waiting = []
        w.forEach { $0.resume(returning: l) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let s = m.authorizationStatus
        Task { @MainActor in
            self.auth = s
            if s == .authorizedWhenInUse || s == .authorizedAlways { await self.tick() }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let l = locations.last
        Task { @MainActor in self.finish(l) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// Runs only while the app is open on screen (no background location): every 2.5 minutes.
struct EventAttendanceLoop: ViewModifier {
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content.task(id: phase == .active) {
            guard phase == .active else { return }
            #if SCREENSHOTS
            return
            #endif
            while !Task.isCancelled {
                await EventAttendance.shared.tick()
                try? await Task.sleep(nanoseconds: UInt64(AttRules.pingMin * 60 * 1_000_000_000))
            }
        }
    }
}

/// Inside the existing Event registration card: admin switch + member note; asks location only for events with it on.
struct AutoAttendanceRows: View {
    let p: Post
    let isAdmin: Bool
    let attending: Bool
    @ObservedObject private var att = EventAttendance.shared
    @State private var on: Bool
    /// 3.0.0 (build 46): on the post page the admin switch sits in the bottom Admin section; members still see their progress note here.
    var showAdminSwitch: Bool = true

    init(p: Post, isAdmin: Bool, attending: Bool, showAdminSwitch: Bool = true) {
        self.p = p; self.isAdmin = isAdmin; self.attending = attending; self.showAdminSwitch = showAdminSwitch
        _on = State(initialValue: p.autoAttendance)
    }

    var body: some View {
        Group {
            if isAdmin && showAdminSwitch {
                SwitchRow(label: "Auto attendance by location", checked: on,
                          sub: "Members who stay at the venue for 15 minutes are marked attending" + (p.lat == nil ? ". Add a map location to this event first." : "")) { v in
                    on = v
                    launch {
                        do { try await Graph.posts.doc(p.id).updateData(["autoAttendance": v]) }
                        catch { on = !v; Toast.show("Could not change it: " + error.localizedDescription) }
                    }
                }
            }
            if on && attending {
                let st = att.status.flatMap { $0.0 == p.id ? $0 : nil }
                if att.done(p.id) { Note("Auto attendance: you are marked as attending.") }
                else if !att.hasPermission { Note("Auto attendance is on for this event. Allow location to be marked attending automatically.") }
                else if let s = st, s.1 > 0 { Note("Auto attendance: at the venue for \(Int(s.1)) of 15 minutes. Keep the app open.") }
                else { Note("Auto attendance is on. Open the app at the venue and stay 15 minutes to be marked attending. Location is checked only during this event and is not stored.") }
            }
        }
        .onChange(of: p.autoAttendance) { on = $0 }
        .task(id: "\(p.id)|\(on)|\(attending)") {
            #if SCREENSHOTS
            return
            #endif
            if on && attending && !att.hasPermission && !att.asked(p.id) {
                att.setAsked(p.id); att.requestPermission()
            } else if on && attending && att.hasPermission {
                await att.tick()
            }
        }
    }
}

// ------------------------------------------------------------------ #105 suggestions (server writes, app shows a line)
@MainActor
final class Suggest: ObservableObject {
    static let shared = Suggest()
    @Published var reasons: [String: String] = [:]
    var welcome: String? = nil
    private var loadedAt: Int64 = 0
    func refresh() async {
        if nowMs() - loadedAt < 30 * 60_000 { return }
        guard let o = await AiWorker.get("/v270/suggestions") else { return }
        var m: [String: String] = [:]
        for k in ["jobs", "events", "carpool", "posts"] {
            for j in (o[k] as? [[String: Any]]) ?? [] where !jStr(j["id"]).isBlank { m[jStr(j["id"])] = jStr(j["reason"]) }
        }
        reasons = m
        let w = jStr(o["welcome"]); welcome = w.isBlank ? nil : w
        loadedAt = nowMs()
    }
}

/// Same small Indigo line as "Matches your skills", above a suggested post in a list.
struct SuggestLine: View {
    let p: Post
    let shownMatch: Bool
    @ObservedObject private var s = Suggest.shared
    var body: some View {
        if !shownMatch, let r = s.reasons[p.id] {
            Text("Suggested for you" + (r.isBlank ? "" : ": " + r))
                .font(.nt(size: 12, weight: .semibold)).foregroundColor(.brandText).lineLimit(2).padding(.leading, fit(4))
        }
    }
}

// ------------------------------------------------------------------ #111 quiet AI lines on a post + #104 soft warning
private let FLAG_TEXT: [String: String] = [
    "fee_asking": "this job asks for a fee. Genuine employers in the UAE do not charge for jobs.",
    "fake_job": "this job post looks unusual. Check the company before sharing documents.",
    "scam": "this post looks like a possible scam. Never pay in advance.",
    "duplicate": "a similar post was already shared.",
    "overpriced": "the price looks higher than similar posts.",
    "missing_details": "some details are missing (contact, place or date).",
    "disrespectful": "an admin will check the wording of this notice.",
]

struct PostAiLines: View {
    let p: Post
    let mine: Bool
    let isAdmin: Bool

    private func aiStr(_ k: String) -> String { ((p.ai[k] as? String) ?? "").trimmed }
    private func aiList(_ k: String) -> [String] { ((p.ai[k] as? [Any]) ?? []).compactMap { ($0 as? String)?.trimmed }.filter { !$0.isEmpty } }
    private func fv(_ k: String) -> String { (((p.ai["fields"] as? [String: Any]) ?? [:])[k] as? String ?? "").trimmed }

    @MainActor private var summary: String? {
        let ml = AppLang.code() == "ml" || Graph.me.language == "ml"
        let s = ml ? (aiStr("summaryMl").isBlank ? aiStr("summary") : aiStr("summaryMl")) : aiStr("summary")
        return s.isBlank || s == p.title ? nil : s
    }

    var body: some View {
        if !p.ai.isEmpty || !p.modStatus.isBlank {
            if (mine || isAdmin) && (p.modStatus == "blocked" || p.modStatus == "flagged" || p.modWarn) {
                Note((p.modStatus == "blocked" ? "This post is hidden from members: " : "Our automatic check found that this post may break the house rules: ") +
                     (p.modReason.isBlank ? "please keep posts respectful" : p.modReason) + ". An admin will review it.")
            }
            if let s = summary, [Cat.news, .committee, .support, .events, .help, .innovation, .demise].contains(p.cat) || p.cat.isSchool {
                Text("In short: " + s).font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText)
            }
            ForEach(Array(aiList("actions").prefix(4)), id: \.self) { Note("- " + $0) }
            facts
            ForEach(Array(aiList("flags").compactMap { FLAG_TEXT[$0] }.prefix(2)), id: \.self) { Note("Automatic check: " + $0) }
        }
    }

    @ViewBuilder private var facts: some View {
        switch p.cat {
        case .rooms:
            if p.xs("rent").isBlank { KeyValue("Rent", fv("rent")) }
            KeyValue("Area", p.area.isBlank ? fv("area") : "")
            KeyValue("Sharing", fv("sharing"))
        case .jobs:
            KeyValue("Salary", fv("salary"))
            KeyValue("Visa", fv("visa"))
            if p.xs("role").isBlank { KeyValue("Role", fv("role")) }
        case .events:
            KeyValue("Time", fv("time"))
            if p.xs("venue").isBlank { KeyValue("Place", fv("place")) }
        case .classifieds: KeyValue("Fair price", fv("fairPrice"))
        case .help: KeyValue("Help type", fv("type"))
        default: if p.cat.isSchool { KeyValue("Dates", fv("dates")) }
        }
    }
}

// ------------------------------------------------------------------ #104 admin list: AI moderation with learning loop
struct AdminAiModerationScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var list: [Post]? = nil
    @State private var reload = 0

    var body: some View {
        Screen("AI moderation", onBack: { nav.back() }) {
            Note("Posts the automatic check flagged or hid, with its reason and confidence. Mark each one Correct or Wrong: your answers teach the check (Malayalam, Manglish and the Thekkepuram dialect).")
            if let l = list {
                if l.isEmpty { Empty("Nothing flagged right now.") }
                ForEach(l) { p in
                    NtCard(onClick: { nav.go(.post(p.id)) }) {
                        HStack(spacing: fit(6)) {
                            TagChip(p.modStatus == "blocked" ? "Hidden" : "Flagged", bg: Color(argb: 0xFFFDD95E).opacity(0.5))
                            if !p.modKind.isBlank { TagChip(p.modKind) }
                            Spacer()
                            Text("\(Int(p.modConfidence * 100))% sure").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Text(p.title.isBlank ? String(p.description.prefix(80)) : p.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                        if !p.modReason.isBlank { Note("Reason: " + p.modReason) }
                        if !p.modVerdict.isBlank { Note("You marked this " + p.modVerdict) }
                        HStack(spacing: fit(8)) {
                            Pill(text: "Correct", filled: true, expand: true) { mark(p, "correct", "blocked") }
                            Pill(text: "Wrong", filled: false, expand: true) { mark(p, "wrong", "ok") }
                        }
                    }
                }
            } else {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
            }
        }
        .task(id: reload) {
            let col = Graph.db.collection("posts")
            let a = (try? await col.whereField("moderation.status", isEqualTo: "flagged").limit(to: 50).getDocuments())?.documents ?? []
            let b = (try? await col.whereField("moderation.status", isEqualTo: "blocked").limit(to: 50).getDocuments())?.documents ?? []
            list = (a + b).compactMap { Post.from(id: $0.documentID, data: $0.data()) }.sorted { $0.createdAt > $1.createdAt }
        }
    }

    private func mark(_ p: Post, _ verdict: String, _ status: String) {
        launch {
            do {
                try await Graph.posts.doc(p.id).updateData([
                    "moderation.adminVerdict": verdict, "moderation.status": status,
                    "moderation.reviewedBy": Graph.uid ?? "", "moderation.reviewedAt": FieldValue.serverTimestamp()])
                reload += 1
            } catch { Toast.show("Could not save: " + error.localizedDescription) }
        }
    }
}
