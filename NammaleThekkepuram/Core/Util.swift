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

    /// [date] is read as a calendar day in the device time zone, like java.util.Calendar on Android.
    static func times(_ date: Date, lat: Double, lng: Double, tz: Double = 4.0, calendar: Calendar = .current) -> PrayerDay {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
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
        let mn = 2.0 / 60.0
        return PrayerDay(fajr: noon - t(18.2), sunrise: noon - t(0.833), dhuhr: noon + mn,
                         asr: noon + t(asrAlt) + mn, maghrib: noon + t(0.833) + mn, isha: noon + t(18.2) + mn)
    }

    static func hm(_ h: Double) -> String {
        let tm = Int((h * 60).rounded())
        let hh = (tm / 60) % 24
        let mi = tm % 60
        let h12 = hh % 12 == 0 ? 12 : hh % 12
        return "\(h12):\(String(format: "%02d", mi)) \(hh >= 12 ? "PM" : "AM")"
    }

    /// name and hour of the next prayer (tomorrow's Fajr after Isha)
    static func next(lat: Double, lng: Double, now: Date = Date()) -> (String, Double) {
        let cal = Calendar.current
        let c = cal.dateComponents([.hour, .minute], from: now)
        let h = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60.0
        let p = times(now, lat: lat, lng: lng)
        for (name, v) in p.list() where name != "Sunrise" && v > h { return (name, v) }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        return ("Fajr", times(tomorrow, lat: lat, lng: lng).fajr)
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
    /// Normalises to E.164. Accepts +971 / +91 numbers; a bare UAE mobile (05x...) gets +971.
    static func normalise(_ raw: String, defaultCode: String = "+971") -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).filter { !" -()\t".contains($0) }
        if s.hasPrefix("00") { s = "+" + s.dropFirst(2) }
        if !s.hasPrefix("+") { s = defaultCode + String(s.drop { $0 == "0" }) }
        return s
    }

    static func isValid(_ e164: String) -> Bool {
        guard e164.range(of: #"^\+\d{8,15}$"#, options: .regularExpression) != nil else { return false }
        if e164.hasPrefix("+971") { return e164.count == 13 || e164.count == 12 }
        if e164.hasPrefix("+91") { return e164.count == 13 }
        return true
    }

    static func digits(_ p: String) -> String { p.filter { $0.isNumber } }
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
