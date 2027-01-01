import Foundation

// =====================================================================================
// 2.7.0 pure logic (port of android data/V270Logic.kt; no UI, no Firebase).
// #109 supermarket prices, #103 event auto-attendance window + geofence dwell,
// #110 Blood removal, #104 moderation visibility.
// =====================================================================================

/// #109: one essential item and its standard pack used for the basket.
struct SmEssential { let key: String, name: String, unit: String, qty: Double, kind: String, category: String }

/// A member-posted price for one item at one store.
struct SmPrice {
    var itemKey: String, store: String, price: Double
    var size = "", branch = ""
    var at: Int64 = 0
    var byName = ""
    var trusted = false
    /// "member" (posted in the app) or "website" (fetched daily from the store's own public website)
    var source = "member", url = "", productName = ""
    var fromWebsite: Bool { source == "website" }
    /// price per kg / litre / piece, nil when the size can't be read
    var unitPrice: Double? { SmLogic.unitPrice(price, size.isBlank ? (SmLogic.essential(itemKey)?.unit ?? "") : size) }
}

enum SmLogic {
    static let stores = ["Carrefour", "LuLu", "Union Coop", "Nesto", "Grandiose", "Spinneys", "Choithrams"]

    static let categories = ["All", "Vegetables", "Fruits", "Dairy & Eggs", "Meat & Fish", "Pulses", "Pantry"]

    static let essentials: [SmEssential] = [
        SmEssential(key: "rice", name: "Rice", unit: "5 kg", qty: 5, kind: "kg", category: "Pantry"),
        SmEssential(key: "atta", name: "Atta (wheat flour)", unit: "5 kg", qty: 5, kind: "kg", category: "Pantry"),
        SmEssential(key: "oil", name: "Sunflower oil", unit: "1.8 L", qty: 1.8, kind: "L", category: "Pantry"),
        SmEssential(key: "coconut_oil", name: "Coconut oil", unit: "1 L", qty: 1, kind: "L", category: "Pantry"),
        SmEssential(key: "sugar", name: "Sugar", unit: "2 kg", qty: 2, kind: "kg", category: "Pantry"),
        SmEssential(key: "bread", name: "Bread (sliced)", unit: "1 loaf", qty: 1, kind: "pcs", category: "Pantry"),
        SmEssential(key: "tea", name: "Tea powder", unit: "450 g", qty: 0.45, kind: "kg", category: "Pantry"),
        SmEssential(key: "coffee", name: "Coffee powder", unit: "200 g", qty: 0.2, kind: "kg", category: "Pantry"),
        SmEssential(key: "dal", name: "Toor dal", unit: "1 kg", qty: 1, kind: "kg", category: "Pulses"),
        SmEssential(key: "moong_dal", name: "Moong dal", unit: "1 kg", qty: 1, kind: "kg", category: "Pulses"),
        SmEssential(key: "masoor_dal", name: "Masoor dal", unit: "1 kg", qty: 1, kind: "kg", category: "Pulses"),
        SmEssential(key: "chana_dal", name: "Chana dal", unit: "1 kg", qty: 1, kind: "kg", category: "Pulses"),
        SmEssential(key: "chickpeas", name: "Chickpeas (Kadala)", unit: "1 kg", qty: 1, kind: "kg", category: "Pulses"),
        SmEssential(key: "chicken", name: "Chicken (fresh)", unit: "1 kg", qty: 1, kind: "kg", category: "Meat & Fish"),
        SmEssential(key: "mutton", name: "Mutton / Lamb", unit: "1 kg", qty: 1, kind: "kg", category: "Meat & Fish"),
        SmEssential(key: "beef", name: "Beef", unit: "1 kg", qty: 1, kind: "kg", category: "Meat & Fish"),
        SmEssential(key: "fish", name: "Fresh fish", unit: "1 kg", qty: 1, kind: "kg", category: "Meat & Fish"),
        SmEssential(key: "prawns", name: "Prawns", unit: "1 kg", qty: 1, kind: "kg", category: "Meat & Fish"),
        SmEssential(key: "milk", name: "Milk", unit: "1 L", qty: 1, kind: "L", category: "Dairy & Eggs"),
        SmEssential(key: "eggs", name: "Eggs", unit: "30 pcs", qty: 30, kind: "pcs", category: "Dairy & Eggs"),
        SmEssential(key: "yogurt", name: "Yogurt / Curd", unit: "1 kg", qty: 1, kind: "kg", category: "Dairy & Eggs"),
        SmEssential(key: "butter", name: "Butter", unit: "200 g", qty: 0.2, kind: "kg", category: "Dairy & Eggs"),
        SmEssential(key: "cheese", name: "Cheese", unit: "200 g", qty: 0.2, kind: "kg", category: "Dairy & Eggs"),
        SmEssential(key: "ghee", name: "Ghee", unit: "500 ml", qty: 0.5, kind: "L", category: "Dairy & Eggs"),
        SmEssential(key: "laban", name: "Laban", unit: "1 L", qty: 1, kind: "L", category: "Dairy & Eggs"),
        SmEssential(key: "onion", name: "Onion", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "tomato", name: "Tomato", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "potato", name: "Potato", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "carrot", name: "Carrot", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "cucumber", name: "Cucumber", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "green_chilli", name: "Green chilli", unit: "500 g", qty: 0.5, kind: "kg", category: "Vegetables"),
        SmEssential(key: "ginger", name: "Ginger", unit: "500 g", qty: 0.5, kind: "kg", category: "Vegetables"),
        SmEssential(key: "garlic", name: "Garlic", unit: "500 g", qty: 0.5, kind: "kg", category: "Vegetables"),
        SmEssential(key: "cabbage", name: "Cabbage", unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables"),
        SmEssential(key: "okra", name: "Okra (Ladies finger)", unit: "500 g", qty: 0.5, kind: "kg", category: "Vegetables"),
        SmEssential(key: "banana", name: "Banana", unit: "1 kg", qty: 1, kind: "kg", category: "Fruits"),
        SmEssential(key: "apple", name: "Apple", unit: "1 kg", qty: 1, kind: "kg", category: "Fruits"),
        SmEssential(key: "orange", name: "Orange", unit: "1 kg", qty: 1, kind: "kg", category: "Fruits"),
        SmEssential(key: "grapes", name: "Grapes", unit: "1 kg", qty: 1, kind: "kg", category: "Fruits"),
        SmEssential(key: "lemon", name: "Lemon", unit: "500 g", qty: 0.5, kind: "kg", category: "Fruits"),
    ]

    static func essential(_ key: String) -> SmEssential? { essentials.first { $0.key == key } }

    /// English, Malayalam script and Manglish words -> item key (members post "ari", "velichenna", "mutta" ...).
    private static let synonyms: [(String, [String])] = [
        ("oil", ["sunflower", " oil", "velichenna", "enna", "എണ്ണ", "വെളിച്ചെണ്ണ"]),
        ("rice", ["rice", "basmati", "matta", " ari ", "choru", "kaima", "jeerakasala", "അരി"]),
        ("milk", ["milk", "paal", " pal ", "laban", "പാൽ"]),
        ("eggs", ["egg", "mutta", "motta", "മുട്ട"]),
        ("sugar", ["sugar", "panjasara", "panchasara", "പഞ്ചസാര"]),
        ("atta", ["atta", "wheat", "gothambu", "chakki", "ഗോതമ്പ്", "ആട്ട"]),
        ("onion", ["onion", "ulli", "savala", "ഉള്ളി", "സവാള"]),
        ("tomato", ["tomato", "thakkali", "തക്കാളി"]),
        ("chicken", ["chicken", "kozhi", "broiler", "കോഴി", "ചിക്കൻ"]),
        ("bread", ["bread", "rotti", "loaf", "ബ്രെഡ്"]),
        ("dal", ["dal", "dhal", "parippu", "തുവര", "പരിപ്പ്"]),
        ("tea", ["tea", "chaya", "chai", "ചായ"]),
    ]

    /// Item key for free text, or nil when it is not one of the essentials.
    static func normalizeItem(_ text: String) -> String? {
        let trimmed = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let t = " " + trimmed + " "
        return synonyms.first { $0.1.contains { t.contains($0) } }?.0
    }

    static func normalizeStore(_ text: String) -> String {
        let t = text.lowercased()
        if t.contains("carrefour") { return "Carrefour" }
        if t.contains("lulu") { return "LuLu" }
        if t.contains("union") || t.contains("coop") || t.contains("co-op") { return "Union Coop" }
        if t.contains("nesto") { return "Nesto" }
        if t.contains("grandiose") { return "Grandiose" }
        if t.contains("spinneys") { return "Spinneys" }
        if t.contains("choithram") { return "Choithrams" }
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? "Other" : s
    }

    private static let sizeRegex = try! NSRegularExpression(
        pattern: "(\\d+(?:[.,]\\d+)?)\\s*(kg|kilo|grams|gram|gm|g|ltr|litre|liter|ml|l|pcs|pc|pieces|nos|eggs|loaf)?", options: [.caseInsensitive])

    /// "5 kg" -> (5, kg); "500 g" -> (0.5, kg); "1.8 L" -> (1.8, L); "750ml" -> (0.75, L); "30 pcs" / "30" -> (30, pcs).
    static func parseSize(_ size: String) -> (Double, String)? {
        let s = size.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = s as NSString
        guard let m = sizeRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        guard let n = Double(ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: ".")), n > 0 else { return nil }
        let unit = m.range(at: 2).location == NSNotFound ? "" : ns.substring(with: m.range(at: 2)).lowercased()
        switch unit {
        case "kg", "kilo": return (n, "kg")
        case "g", "gm", "gram", "grams": return (n / 1000, "kg")
        case "l", "ltr", "litre", "liter": return (n, "L")
        case "ml": return (n / 1000, "L")
        default: return (n, "pcs")
        }
    }

    /// Price per kg / litre / piece, so a 2 kg pack and a 5 kg pack compare fairly.
    static func unitPrice(_ price: Double, _ size: String) -> Double? {
        if price <= 0 { return nil }
        guard let (q, _) = parseSize(size) else { return nil }
        return price / q
    }

    /// Price scaled to the item's standard basket pack (e.g. a 2 kg rice price counted as the 5 kg price).
    static func packPrice(_ p: SmPrice) -> Double {
        guard let e = essential(p.itemKey) else { return p.price }
        guard let sz = parseSize(p.size.isBlank ? e.unit : p.size) else { return p.price }
        return sz.1 == e.kind ? p.price / sz.0 * e.qty : p.price
    }

    /// Latest price per item and store (newest post wins).
    static func latest(_ prices: [SmPrice]) -> [String: [String: SmPrice]] {
        Dictionary(grouping: prices, by: { $0.itemKey }).mapValues { l in
            Dictionary(grouping: l, by: { $0.store }).compactMapValues { s in s.max { $0.at < $1.at } }
        }
    }

    /// Cheapest store for one item, compared per kg / litre / piece.
    static func cheapest(_ byStore: [String: SmPrice]) -> SmPrice? { byStore.values.min { packPrice($0) < packPrice($1) } }

    /// Basket total per store over the items that EVERY store with data has (so totals are comparable), plus that item count.
    static func basket(_ latest: [String: [String: SmPrice]], stores: [String] = stores) -> ([String: Double], Int) {
        let have = stores.filter { s in latest.values.contains { $0[s] != nil } }
        if have.isEmpty { return ([:], 0) }
        let common = latest.filter { (_, m) in have.allSatisfy { m[$0] != nil } }
        if common.isEmpty { return ([:], 0) }
        var out: [String: Double] = [:]
        for s in have { out[s] = common.values.reduce(0) { $0 + packPrice($1[s]!) } }
        return (out, common.count)
    }

    struct Split { let stores: [String]; let total: Double; let missing: [String] }

    /// Smart shopping list: cheapest single store, or the best 2-store split, for the member's own items.
    static func bestSplit(_ items: [String], _ latest: [String: [String: SmPrice]]) -> Split? {
        var seen = Set<String>()
        let want = items.filter { (latest[$0]?.isEmpty == false) && seen.insert($0).inserted }
        if want.isEmpty { return nil }
        var stores: [String] = []
        for (k, m) in latest where want.contains(k) { for s in m.keys where !stores.contains(s) { stores.append(s) } }
        stores.sort()
        func cost(_ set: [String]) -> (Double, [String]) {
            var t = 0.0; var miss: [String] = []
            for i in want {
                let best = set.compactMap { latest[i]?[$0] }.map { packPrice($0) }.min()
                if let b = best { t += b } else { miss.append(i) }
            }
            return (t, miss)
        }
        var options: [[String]] = stores.map { [$0] }
        for (i, a) in stores.enumerated() { for b in stores.dropFirst(i + 1) { options.append([a, b]) } }
        let all = options.map { o -> Split in let (t, m) = cost(o); return Split(stores: o, total: t, missing: m) }
        func better(_ a: Split, _ b: Split) -> Bool { a.missing.count != b.missing.count ? a.missing.count < b.missing.count : a.total < b.total }
        let single = all.filter { $0.stores.count == 1 }.sorted(by: better).first
        let pair = all.filter { $0.stores.count == 2 }.sorted(by: better).first
        // a 2-store split is suggested only when it covers more items or saves at least AED 2
        if let p = pair, let s = single, p.missing.count < s.missing.count || (p.missing.count == s.missing.count && s.total - p.total >= 2) { return p }
        return single
    }

    /// Family budget line: monthly essentials for a typical 4-person home = cheapest full basket x 4.3 weeks.
    static func monthlyBudget(_ latest: [String: [String: SmPrice]]) -> Double? {
        let (tot, n) = basket(latest)
        if n < essentials.count / 2 { return nil }
        return tot.values.min().map { $0 * 4.3 }
    }
}

// ------------------------------------------------------------------ #103 auto-attendance window + dwell
enum AttRules {
    static let radiusM = 150.0
    static let dwellMin = 15.0
    static let pingMin = 2.5
    static let maxAccuracyM = 100.0
    private static let earlyMin: Int64 = 60

    static func dubaiMidnight(_ date: String) -> Int64? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        f.timeZone = TimeZone(identifier: "Asia/Dubai")
        guard let d = f.date(from: date.trimmingCharacters(in: .whitespaces)) else { return nil }
        return Int64(d.timeIntervalSince1970 * 1000)
    }

    /// Same window as the server: from 60 min before the event day starts (Dubai) until that day ends.
    static func window(_ eventDate: String) -> (Int64, Int64)? {
        guard let m = dubaiMidnight(eventDate) else { return nil }
        return (m - earlyMin * 60_000, m + 86_400_000)
    }

    static func active(_ eventDate: String, status: String, closed: Bool, now: Int64) -> Bool {
        if status != "approved" || closed { return false }
        guard let w = window(eventDate) else { return false }
        return now >= w.0 && now < w.1
    }

    static func haversineM(_ lat1: Double, _ lng1: Double, _ lat2: Double, _ lng2: Double) -> Double {
        let r = 6371008.8, rad = Double.pi / 180
        let s1 = sin((lat2 - lat1) * rad / 2), s2 = sin((lng2 - lng1) * rad / 2)
        let a = s1 * s1 + cos(lat1 * rad) * cos(lat2 * rad) * s2 * s2
        return 2 * r * asin(min(1, a.squareRoot()))
    }
}

// ------------------------------------------------------------------ #110 Blood removed, #104 moderation
enum V270Rules {
    /// Mirrors Session's admin flag for non-UI code (set when the session state changes).
    static var adminCache = false
    /// #110: Blood is no longer a Home tile or a post category; old blood posts stay in Firestore but are hidden from feeds.
    static func hiddenCategory(_ category: String) -> Bool { false }   // 3.0.0: blood requests are back, so no category is hidden
    /// #104 blocked posts and #111 expired offers are hidden from everyone but the poster and admins.
    static func hiddenByAi(_ modStatus: String, _ aiExpired: Bool, mine: Bool, admin: Bool) -> Bool {
        !mine && !admin && (modStatus == "blocked" || aiExpired)
    }
    static func visible(_ p: Post, me: String?, admin: Bool) -> Bool {
        !hiddenCategory(p.category) && !hiddenByAi(p.modStatus, p.aiExpired, mine: me != nil && p.posterUid == me, admin: admin)
    }
}
