import Foundation
import CryptoKit

// Port of util/Util.kt. Foundation only (no UIKit), so it can be checked on any Swift toolchain.

// ---------------------------------------------------------------------------------------------
// Prayer times: the 1.1.1 calculation, ported line for line (UAE: Fajr & Isha 18.2°, Asr Shafi'i).
// ---------------------------------------------------------------------------------------------
struct PrayerDay {
    let fajr: Double, sunrise: Double, dhuhr: Double, asr: Double, maghrib: Double, isha: Double
    func list() -> [(String, Double)] {
        [("Fajr", fajr), ("Sunrise", sunrise), ("Dhuhr", dhuhr), ("Asr", asr), ("Maghrib", maghrib), ("Isha", isha)]
    }
}

enum Prayer {
    private static let RAD = Double.pi / 180.0
    private static let DEG = 180.0 / Double.pi
    private static func mod(_ a: Double, _ n: Double) -> Double { a - n * (a / n).rounded(.down) }

    /// UAE time (Asia/Dubai); prayer day and clock are always read in UAE time on both platforms.
    static let dubai: TimeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
    static var dubaiCalendar: Calendar {
        var c = Calendar(identifier: .gregorian); c.timeZone = dubai; return c
    }

    // UAE (IACAD / Awqaf) minute adjustments, identical on Android and iPhone:
    // Fajr 0, Sunrise -3, Dhuhr +3, Asr +2 (Shafi'i), Maghrib +4, Isha +1.
    private static let adjSunrise = -3.0 / 60.0
    private static let adjDhuhr = 3.0 / 60.0
    private static let adjAsr = 2.0 / 60.0
    private static let adjMaghrib = 4.0 / 60.0
    private static let adjIsha = 1.0 / 60.0

    /// [date]'s calendar day is read in UAE time (Asia/Dubai), like Android Prayer.times. [calendar] is kept for callers.
    static func times(_ date: Date, lat: Double, lng: Double, tz: Double = 4.0, calendar: Calendar = dubaiCalendar) -> PrayerDay {
        let c = dubaiCalendar.dateComponents([.year, .month, .day], from: date)
        let y = c.year ?? 2026, m = c.month ?? 1, d = c.day ?? 1
        let a = (14 - m) / 12
        let yy = y + 4800 - a
        let mm = m + 12 * a - 3
        let jdInt = d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045
        let jd = Double(jdInt) - 0.5 - lng / 360.0
        let dd = jd - 2451545.0
        let g = mod(357.529 + 0.98560028 * dd, 360.0)
        let q = mod(280.459 + 0.98564736 * dd, 360.0)
        let lm = mod(q + 1.915 * sin(g * RAD) + 0.020 * sin(2 * g * RAD), 360.0)
        let e = 23.439 - 0.00000036 * dd
        var ra = atan2(cos(e * RAD) * sin(lm * RAD), cos(lm * RAD)) * DEG / 15.0
        ra = mod(ra, 24.0)
        let decl = asin(sin(e * RAD) * sin(lm * RAD)) * DEG
        var eqt = q / 15.0 - ra
        eqt = mod(eqt + 12.0, 24.0) - 12.0
        let noon = 12 + tz - lng / 15.0 - eqt
        func t(_ angle: Double) -> Double {
            acos((-sin(angle * RAD) - sin(decl * RAD) * sin(lat * RAD)) / (cos(decl * RAD) * cos(lat * RAD))) * DEG / 15.0
        }
        let asrAlt = -atan(1.0 / (1.0 + tan(abs(lat - decl) * RAD))) * DEG
        return PrayerDay(fajr: noon - t(18.2), sunrise: noon - t(0.833) + adjSunrise, dhuhr: noon + adjDhuhr,
                         asr: noon + t(asrAlt) + adjAsr, maghrib: noon + t(0.833) + adjMaghrib, isha: noon + t(18.2) + adjIsha)
    }

    static func hm(_ h: Double) -> String {
        let tm = Int((h * 60).rounded())
        let hh = (tm / 60) % 24
        let mi = tm % 60
        let h12 = hh % 12 == 0 ? 12 : hh % 12
        return "\(h12):\(String(format: "%02d", mi)) \(hh >= 12 ? "PM" : "AM")"
    }

    /// Minute of day (0...1439) exactly as shown by hm (nearest minute), so "next" changes when the displayed minute arrives.
    static func minuteOf(_ h: Double) -> Int {
        let m = Int((h * 60).rounded()) % 1440
        return (m + 1440) % 1440
    }

    /// name and hour of the next prayer (tomorrow's Fajr after Isha). UAE clock; advances at the displayed prayer minute.
    static func next(lat: Double, lng: Double, now: Date = Date()) -> (String, Double) {
        let cal = dubaiCalendar
        let c = cal.dateComponents([.hour, .minute], from: now)
        let cur = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let p = times(now, lat: lat, lng: lng)
        for (name, v) in p.list() where name != "Sunrise" && minuteOf(v) > cur { return (name, v) }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        return ("Fajr", times(tomorrow, lat: lat, lng: lng).fajr)
    }

    /// Hijri date shown on the Prayer screen: Umm al-Qura (the UAE / Saudi published calendar), UAE day.
    /// Same result as Android Prayer.hijriToday (ICU ISLAMIC_UMALQURA, Asia/Dubai). Changes at midnight, not at Maghrib.
    static func hijriToday(_ now: Date = Date()) -> String {
        let months = ["Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani", "Jumada al-Ula", "Jumada al-Akhirah",
                      "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah"]
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = dubai
        let d = c.dateComponents([.day, .month, .year], from: now)
        guard let day = d.day, let m = d.month, let y = d.year, (1...12).contains(m) else { return "" }
        return "\(day) \(months[m - 1]) \(y) AH"
    }
}

// ---------------------------------------------------------------------------------------------
// Geo + school pick-up & drop matching (on device)
// ---------------------------------------------------------------------------------------------
typealias LatLng = (lat: Double, lng: Double)

enum Geo {
    static func km(_ lat1: Double, _ lng1: Double, _ lat2: Double, _ lng2: Double) -> Double {
        let dLat = (lat2 - lat1) * .pi / 180, dLng = (lng2 - lng1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLng / 2) * sin(dLng / 2)
        return 6371.0 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    /// Pulls lat,lng out of a pasted Google Maps link or a plain "25.2,55.3" text.
    static func parseLatLng(_ text: String) -> LatLng? {
        let patterns = [
            #"@(-?\d{1,2}\.\d+),(-?\d{1,3}\.\d+)"#,
            #"[?&](?:q|query|ll|destination)=(?:loc:)?(-?\d{1,2}\.\d+)(?:,|%2C)(-?\d{1,3}\.\d+)"#,
            #"!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)"#,
            #"^\s*(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)\s*$"#,
        ]
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r1 = Range(m.range(at: 1), in: text), let r2 = Range(m.range(at: 2), in: text),
                  let lat = Double(text[r1]), let lng = Double(text[r2]) else { continue }
            if abs(lat) <= 90 && abs(lng) <= 180 { return (lat, lng) }
        }
        return nil
    }

    static func mapsUrl(_ lat: Double, _ lng: Double) -> String {
        "https://www.google.com/maps/dir/?api=1&destination=\(lat),\(lng)"
    }
}

enum RideMatch {
    private static func norm(_ s: String) -> String {
        let lowered = s.lowercased().filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }
        return String(lowered).replacingOccurrences(of: "school", with: "").replacingOccurrences(of: "the", with: "")
    }

    private static func loc(_ p: Post, _ key: String) -> LatLng? {
        let m = p.x.sub(key)
        guard let lat = m.num("lat"), let lng = m.num("lng") else { return nil }
        return (lat, lng)
    }

    private static func minutes(_ hhmm: String) -> Int? {
        let parts = hhmm.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1].prefix(2)) else { return nil }
        return h * 60 + m
    }

    /// Same school (name, or pins within 500 m), homes within about 3 km, times within 20 minutes.
    /// Returns the home distance in km (0 when only area names could be compared), or nil for no match.
    static func distanceKm(_ a: Post, _ b: Post) -> Double? {
        if !a.cat.isRide || !b.cat.isRide || a.cat == b.cat { return nil }
        if a.posterUid == b.posterUid { return nil }
        let sa = loc(a, "schoolLocation"), sb = loc(b, "schoolLocation")
        let na = norm(a.xs("school")), nb = norm(b.xs("school"))
        var sameSchool = !na.isEmpty && na == nb
        if !sameSchool, let sa = sa, let sb = sb { sameSchool = Geo.km(sa.lat, sa.lng, sb.lat, sb.lng) <= 0.5 }
        if !sameSchool { return nil }

        let ta = a.x.sub("timing"), tb = b.x.sub("timing")
        let ka = ta.str("kind"), kb = tb.str("kind")
        if !ka.isEmpty && !kb.isEmpty && ka != "both" && kb != "both" && ka != kb { return nil }
        if let ma = minutes(ta.str("time")), let mb = minutes(tb.str("time")), abs(ma - mb) > 20 { return nil }

        if let ha = loc(a, "homeLocation"), let hb = loc(b, "homeLocation") {
            let d = Geo.km(ha.lat, ha.lng, hb.lat, hb.lng)
            return d <= 3.0 ? d : nil
        }
        let areaA = norm(a.xs("homeArea").ifBlank(a.xs("routeArea")).ifBlank(a.area))
        let areaB = norm(b.xs("homeArea").ifBlank(b.xs("routeArea")).ifBlank(b.area))
        return (!areaA.isEmpty && (areaB.contains(areaA) || areaA.contains(areaB))) ? 0.0 : nil
    }

    static func matchesFor(mine: [Post], others: [Post]) -> [(Post, Double)] {
        others.compactMap { o -> (Post, Double)? in
            guard let best = mine.compactMap({ distanceKm($0, o) }).min() else { return nil }
            return (o, best)
        }.sorted { $0.1 < $1.1 }
    }
}

// ---------------------------------------------------------------------------------------------
// Hashing, text and date helpers
// ---------------------------------------------------------------------------------------------
func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
func dateOf(_ ms: Int64) -> Date { Date(timeIntervalSince1970: TimeInterval(ms) / 1000) }

private func fmt(_ pattern: String, _ ms: Int64) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = pattern
    return f.string(from: dateOf(ms))
}

func timeAgo(_ ms: Int64) -> String {
    if ms <= 0 { return "just now" }
    let min = (nowMs() - ms) / 60_000
    switch min {
    case ..<1: return "just now"
    case ..<60: return "\(min)m ago"
    case ..<1440: return "\(min / 60)h ago"
    case ..<43200: return "\(min / 1440)d ago"
    default: return fmt("d MMM yyyy", ms)
    }
}

func fmtDate(_ ms: Int64) -> String { ms <= 0 ? "" : fmt("d MMM yyyy", ms) }
func fmtDateTime(_ ms: Int64) -> String { ms <= 0 ? "" : fmt("d MMM, h:mm a", ms) }
func fmt2(_ d: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), d) }

/// yyyy-MM-dd -> epoch ms at local midnight, or nil
func parseDate(_ s: String) -> Int64? {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    f.isLenient = false
    let t = s.trimmingCharacters(in: .whitespaces)
    guard t.count == 10, let d = f.date(from: t) else { return nil }
    return Int64(d.timeIntervalSince1970 * 1000)
}

enum Phone {
    /// 2.8.2: one shared normaliser for every WhatsApp / phone number (saving AND opening wa.me / tel links).
    /// People type local numbers with the trunk 0 (050 123 4567), or with +971 / 00971, spaces, dashes or brackets.
    /// Result: E.164 with "+", e.g. +971501234567. Blank in -> blank out. Short service numbers (999, 800 46342, 1800...) stay unchanged.
    static let trunkZero: Set<String> = ["971", "91", "966", "44"]
    static let codes = ["971", "966", "968", "974", "965", "973", "91", "44", "1"]

    static func nationalOk(_ cc: String, _ n: String) -> Bool {
        switch cc {
        case "971": return n.count == 8 || n.count == 9
        case "91": return n.count == 10
        case "966": return n.count == 8 || n.count == 9
        case "968", "974", "965", "973": return n.count == 8
        case "44": return (9...10).contains(n.count)
        case "1": return n.count == 10
        default: return (4...14).contains(n.count)
        }
    }

    static func stripTrunk(_ cc: String, _ n: String) -> String {
        trunkZero.contains(cc) && n.hasPrefix("0") ? String(n.dropFirst()) : n
    }

    static func isService(_ d: String) -> Bool {
        d.count <= 6 || d.hasPrefix("800") || d.hasPrefix("600") || d.hasPrefix("1800")
    }

    static func onlyDigits(_ s: String) -> String { String(s.unicodeScalars.filter { $0.value >= 48 && $0.value <= 57 }.map { Character($0) }) }

    /// Digits in international form without "+" (e.g. 971501234567), or a short service number as is.
    static func intlDigits(_ raw: String, defaultCode: String = "971") -> String {
        let def = onlyDigits(defaultCode)
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).filter { !" -()./\t".contains($0) }
        if s.isEmpty { return "" }
        var explicit = false
        if s.hasPrefix("+") { explicit = true; s = String(s.dropFirst()) }
        else if s.hasPrefix("00") { explicit = true; s = String(s.dropFirst(2)) }
        s = onlyDigits(s)
        if s.isEmpty { return "" }
        if !explicit && isService(s) { return s }

        // Typed with + or 00: the number already carries its own country code.
        if explicit {
            let cc = codes.first { s.hasPrefix($0) && nationalOk($0, stripTrunk($0, String(s.dropFirst($0.count)))) }
                ?? codes.first { s.hasPrefix($0) }
            if let cc = cc { return cc + stripTrunk(cc, String(s.dropFirst(cc.count))) }
            return s
        }

        // Stored / typed with a known country code in front but no + (e.g. 9710501234567, 919876543210).
        for cc in codes where s.hasPrefix(cc) && s.count > cc.count {
            let rest = String(s.dropFirst(cc.count))
            let nat = stripTrunk(cc, rest)
            if nat != rest || nationalOk(cc, rest) {
                if nationalOk(cc, nat) || !trunkZero.contains(cc) { return cc + nat }
            }
        }

        // Local number: strip one trunk 0 and add the country code.
        if def.isEmpty { let t = String(s.drop { $0 == "0" }); return t.isEmpty ? s : t }
        var nat = s
        // Local number that repeats the country code without + (e.g. 971 50 123 4567 typed in the number box)
        if nat.hasPrefix(def) && nat.count > def.count && nationalOk(def, stripTrunk(def, String(nat.dropFirst(def.count)))) {
            nat = String(nat.dropFirst(def.count))
        }
        nat = stripTrunk(def, nat)
        // A bare Indian local number (0 + 10 digits starting 6-9) saved without its code
        if def == "971" && s.hasPrefix("0") && nat.count == 10, let f = nat.first, ("6"..."9").contains(f) { return "91" + nat }
        return def + nat
    }

    /// Normalises to E.164 (+971501234567). defaultCode is the picked country code, e.g. "+971" or "+91".
    static func normalise(_ raw: String, defaultCode: String = "+971") -> String {
        let d = intlDigits(raw, defaultCode: defaultCode)
        if d.isEmpty { return "" }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if isService(d) && !t.hasPrefix("+") && !t.hasPrefix("00") { return d }
        return "+" + d
    }

    static func isValid(_ e164: String) -> Bool {
        guard e164.range(of: #"^\+\d{8,15}$"#, options: .regularExpression) != nil else { return false }
        if e164.hasPrefix("+971") { return e164.count == 13 || e164.count == 12 }
        if e164.hasPrefix("+91") { return e164.count == 13 }
        return true
    }

    /// 2.8.2: digits for wa.me. Also repairs numbers stored earlier as 0501234567 or 9710501234567.
    static func digits(_ p: String) -> String { intlDigits(p) }

    /// 2.8.2: number for tel: links; keeps short service numbers, otherwise +E.164.
    static func forDial(_ p: String) -> String {
        let d = intlDigits(p)
        if d.isEmpty { return p.filter { $0.isNumber || $0 == "+" } }
        return isService(d) ? d : "+" + d
    }

    /// Placeholder in the local form, with the trunk 0 where the country uses one.
    static func placeholder(_ dial: String) -> String? {
        switch onlyDigits(dial) {
        case "971": return "050 123 4567"
        case "91": return "098765 43210"
        case "966": return "050 123 4567"
        case "968": return "9123 4567"
        case "974": return "3312 3456"
        case "965": return "5123 4567"
        case "973": return "3612 3456"
        case "44": return "07700 900123"
        case "1": return "202 555 0123"
        default: return nil
        }
    }

    /// 2.8.2: readable local form for display, starting with 0 where the country uses one (050 123 4567, 098765 43210).
    static func display(_ p: String) -> String {
        let d = intlDigits(p)
        if d.isEmpty || isService(d) { return p }
        guard let cc = codes.first(where: { d.hasPrefix($0) && nationalOk($0, String(d.dropFirst($0.count))) }) else { return "+" + d }
        let n = String(d.dropFirst(cc.count))
        let local = trunkZero.contains(cc) ? "0" + n : n
        switch cc {
        case "971", "966":
            if local.count == 10 { return "\(local.prefix(3)) \(local.dropFirst(3).prefix(3)) \(local.dropFirst(6))" }
            return local
        case "91":
            if local.count == 11 { return "\(local.prefix(6)) \(local.dropFirst(6))" }
            return local
        default: return local
        }
    }
}

/// Character-trigram similarity (0..1), used by the local duplicate check.
func trigramSimilarity(_ a: String, _ b: String) -> Double {
    func grams(_ s: String) -> Set<String> {
        let cleaned = s.lowercased().replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        let t = Array("  " + cleaned + " ")
        if t.count < 3 { return [String(t)] }
        return Set((0...(t.count - 3)).map { String(t[$0..<($0 + 3)]) })
    }
    let ga = grams(a), gb = grams(b)
    if ga.isEmpty || gb.isEmpty { return 0 }
    let inter = Double(ga.intersection(gb).count)
    return inter / (Double(ga.count + gb.count) - inter)
}

extension String {
    func ifBlank(_ other: @autoclosure () -> String) -> String {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? other() : self
    }
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func take(_ n: Int) -> String { String(prefix(n)) }
    /// "female" -> "Female"
    var capitalizedFirst: String { isEmpty ? self : prefix(1).uppercased() + dropFirst() }
}

/// 3.0.8: Deduplicate repeated comma-separated segments case-insensitively
/// (e.g. "Al Manhal, Abu Dhabi, Abu Dhabi" -> "Al Manhal, Abu Dhabi", "Dubai, Dubai" -> "Dubai").
func dedupPlace(_ area: String, _ emirate: String) -> String {
    let rawParts = (area.split(separator: ",").map(String.init) + emirateName(emirate).split(separator: ",").map(String.init))
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    var seen: [String] = []
    var out: [String] = []
    for part in rawParts {
        let key = part.lowercased()
        if !seen.contains(key) {
            seen.append(key)
            out.append(part)
        }
    }
    return out.joined(separator: ", ")
}
