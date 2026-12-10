import Foundation
import FirebaseFirestore

/// 2.0.4 Flights. Port of data/Flights.kt. Fares are cached in Firestore flights/{FROM}_{TO} by the Cloudflare worker
/// nammale-live-rates (Travelpayouts Data API; the token is only a worker secret). The app never holds the API token.
struct FlightFare: Equatable {
    let price: Double, departAt: String, airline: String, transfers: Int, link: String
}

struct FlightRoute: Identifiable {
    let from: String, to: String
    var currency = "AED"
    var best: FlightFare? = nil
    var top: [FlightFare] = []
    var updatedAt: Int64 = 0
    var source = ""
    /// false = no document yet (worker not deployed / no data) or not readable yet (rules not deployed)
    var available = false
    var id: String { FlightRoute.id(from, to) }

    static func id(_ from: String, _ to: String) -> String { "\(from)_\(to)" }

    private static func fare(_ m: Doc) -> FlightFare? {
        guard let p = m.num("price"), p > 0 else { return nil }
        return FlightFare(price: p, departAt: m.str("departAt"), airline: m.str("airline"),
                          transfers: Int(m.num("transfers") ?? 0), link: m.str("link"))
    }

    static func from(_ d: Doc?, from: String, to: String) -> FlightRoute {
        guard let d = d else { return FlightRoute(from: from, to: to) }
        let top = ((d["top"] as? [Any]) ?? []).compactMap { ($0 as? Doc).flatMap(fare) }
        let best = fare(d) ?? top.min { $0.price < $1.price }
        return FlightRoute(from: from, to: to, currency: d.strOrNil("currency") ?? "AED", best: best, top: top,
                           updatedAt: d.ms("updatedAt"), source: d.str("source"), available: best != nil)
    }
}

/// users/{uid}/settings/flightAlerts -> { alerts: [ FlightAlert ... ] } (owner read/write is already allowed by the 2.0.3 rules).
struct FlightAlert: Identifiable, Equatable {
    var id: String = String(UUID().uuidString.lowercased().prefix(12))
    var from = "DXB", to = "CCJ"
    /// "drop" = any price drop; "target" = at or below `target` AED
    var mode = "drop"
    var target: Double = 0
    var on = true
    var createdAt: Int64 = nowMs()

    func toMap() -> Doc {
        ["id": id, "from": from, "to": to, "mode": mode, "target": target, "on": on, "createdAt": NSNumber(value: createdAt)]
    }

    static func from(_ m: Doc) -> FlightAlert? {
        guard let id = m.strOrNil("id") else { return nil }
        return FlightAlert(id: id, from: m.str("from"), to: m.str("to"), mode: m.strOrNil("mode") ?? "drop",
                           target: m.num("target") ?? 0, on: m.bool("on", true), createdAt: Int64(m.num("createdAt") ?? 0))
    }
}

enum Airlines {
    private static let NAMES: [String: String] = [
        "6E": "IndiGo", "IX": "Air India Express", "AI": "Air India", "EK": "Emirates", "FZ": "flydubai",
        "G9": "Air Arabia", "3L": "Air Arabia Abu Dhabi", "EY": "Etihad", "SG": "SpiceJet", "WY": "Oman Air",
        "QR": "Qatar Airways", "GF": "Gulf Air", "SV": "Saudia", "J9": "Jazeera Airways", "KU": "Kuwait Airways",
        "QP": "Akasa Air", "UK": "Vistara", "OV": "SalamAir", "XY": "flynas", "UL": "SriLankan", "DP": "Pobeda",
    ]
    static func name(_ code: String) -> String { NAMES[code] ?? code }
}

final class FlightsRepo {
    private var db: Firestore { Graph.db }

    func doc(_ from: String, _ to: String) -> DocumentReference { db.collection("flights").document(FlightRoute.id(from, to)) }

    func routeOnce(_ from: String, _ to: String) async -> FlightRoute {
        let s = try? await doc(from, to).getDocument()
        return FlightRoute.from(s?.data(), from: from, to: to)
    }

    func alertsDoc() -> DocumentReference? {
        Graph.uid.map { db.collection("users").document($0).collection("settings").document("flightAlerts") }
    }

    static func parse(_ d: Doc?) -> [FlightAlert] {
        ((d?["alerts"] as? [Any]) ?? []).compactMap { ($0 as? Doc).flatMap(FlightAlert.from) }
    }

    func alertsOnce() async -> [FlightAlert] {
        guard let ref = alertsDoc() else { return [] }
        return FlightsRepo.parse(try? await ref.getDocument().data())
    }

    private func write(_ list: [FlightAlert]) async throws {
        guard let ref = alertsDoc() else { return }
        try await ref.setData(["alerts": list.map { $0.toMap() }, "updatedAt": FieldValue.serverTimestamp()], merge: true)
    }

    func saveAlert(_ a: FlightAlert, currentPrice: Double?) async throws {
        let list = (await alertsOnce()).filter { $0.id != a.id } + [a]
        try await write(list)
        Graph.local.setFlightAlertFired(a.id, false)
        if let p = currentPrice, p > 0 { Graph.local.setFlightAlertBase(a.id, p) }
    }

    func deleteAlert(_ id: String) async throws { try await write((await alertsOnce()).filter { $0.id != id }) }

    func deleteAllAlerts() async { try? await alertsDoc()?.delete() }

    // ---------- helpers ----------
    private static let dubai = TimeZone(identifier: "Asia/Dubai")!

    static func city(_ code: String) -> String { (FLIGHT_ORIGINS + FLIGHT_DESTS).first { $0.code == code }?.city ?? code }

    /// Aviasales booking link with the affiliate marker. Falls back to a dated search when there is no cached link.
    static func bookUrl(_ from: String, _ to: String, _ fare: FlightFare?) -> String {
        let link = fare?.link ?? ""
        if link.hasPrefix("/") {
            let sep = link.contains("?") ? "&" : "?"
            return "https://www.aviasales.com\(link)\(sep)marker=\(TP_MARKER)"
        }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = dubai
        var day = cal.date(byAdding: .day, value: 14, to: Date()) ?? Date()
        if let f = fare, let d = parseDay(f.departAt) { day = d }
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.timeZone = dubai; df.dateFormat = "ddMM"
        return "https://www.aviasales.com/search/\(from)\(df.string(from: day))\(to)1?marker=\(TP_MARKER)"
    }

    /// "2027-02-08T05:15:00+04:00" -> the date part, Dubai
    static func parseDay(_ iso: String) -> Date? {
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.timeZone = dubai; df.dateFormat = "yyyy-MM-dd"
        return df.date(from: String(iso.prefix(10)))
    }

    static func fmtDay(_ iso: String) -> String {
        guard let d = parseDay(iso) else { return "" }
        let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.timeZone = dubai; df.dateFormat = "d MMM yyyy"
        return df.string(from: d)
    }

    static func stops(_ n: Int) -> String { n == 0 ? "Direct" : n == 1 ? "1 stop" : "\(n) stops" }

    /// Default origin from the member's current place.
    static func originFor(_ placeCode: String) -> String {
        switch placeCode {
        case "AUH", "AIN": return "AUH"
        case "RAK": return "RKT"
        case "SHJ", "AJM", "UAQ", "FUJ": return "SHJ"
        default: return "DXB"
        }
    }

    /// 2.0.4 flight price alerts, checked on the device (Poller, about every 3 hours).
    ///  - "target": notify once when the cheapest fare is at or below the target; re-arm when it goes back above.
    ///  - "drop":   notify when the fare falls at least 3% and 20 AED under the reference fare; the reference follows the fare up.
    func checkAlerts() async {
        let l = Graph.local
        guard Graph.uid != nil, l.approved else { return }
        for a in await alertsOnce() where a.on {
            let r = await routeOnce(a.from, a.to)
            guard let best = r.best else { continue }
            let price = best.price
            let name = "\(FlightsRepo.city(a.from)) → \(FlightsRepo.city(a.to))"
            let day = FlightsRepo.fmtDay(best.departAt)
            if a.mode == "target" {
                let hit = price <= a.target
                if hit && !l.flightAlertFired(a.id) {
                    l.setFlightAlertFired(a.id, true)
                    Notifier.show(.flights, title: "Fare alert: \(name)",
                                  body: "AED \(Int(price)) on \(day) (your target AED \(Int(a.target)))", route: "flights?from=\(a.from)", tag: "fa_\(a.id)")
                } else if !hit { l.setFlightAlertFired(a.id, false) }
            } else {
                let base = l.flightAlertBase(a.id)
                if base.isNaN || price > base { l.setFlightAlertBase(a.id, price); continue }
                if base - price >= 20 && (base - price) / base >= 0.03 {
                    l.setFlightAlertBase(a.id, price)
                    Notifier.show(.flights, title: "Fare drop: \(name)",
                                  body: "AED \(Int(price)) on \(day) (was AED \(Int(base)))", route: "flights?from=\(a.from)", tag: "fa_\(a.id)")
                }
            }
        }
    }
}

// =====================================================================================
// 2.0.5: date-range search (one way / return) through the worker's /flights endpoint.
// The worker checks the member's Firebase ID token, calls Travelpayouts with caching, keeps only fares from the
// chosen origin airport, and returns the cheapest fare per destination. The app holds no API token.
// =====================================================================================
struct RangeFare: Equatable {
    var to = "", currency = "AED", departAt = "", returnAt = "", airline = ""
    var price: Double = 0
    var transfers = 0
}

enum FlightSearch {
    static func iso(_ ms: Int64) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "Asia/Dubai"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: dateOf(ms))
    }

    static func search(from: String, departFrom: Int64, departTo: Int64, returnFrom: Int64?, returnTo: Int64?) async throws -> [String: RangeFare] {
        guard let user = Graph.auth.currentUser else { throw AppError("Not signed in") }
        let token = try await user.getIDToken()
        var q = "origin=\(from)&dest=\(FLIGHT_DESTS.map { $0.code }.joined(separator: ","))&depart_from=\(iso(departFrom))&depart_to=\(iso(departTo))"
        if let a = returnFrom, let b = returnTo { q += "&return_from=\(iso(a))&return_to=\(iso(b))" }
        guard let url = URL(string: "\(Links.worker)/flights?\(q)") else { throw AppError("Bad search") }
        var req = URLRequest(url: url, timeoutInterval: 25)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw AppError("Search failed (\(code))") }
        let o = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        var out: [String: RangeFare] = [:]
        for r in (o["results"] as? [[String: Any]]) ?? [] {
            let price = (r["price"] as? NSNumber)?.doubleValue ?? 0
            if price <= 0 { continue }
            let f = RangeFare(to: r["to"] as? String ?? "", currency: r["currency"] as? String ?? "AED",
                              departAt: r["departAt"] as? String ?? "", returnAt: r["returnAt"] as? String ?? "",
                              airline: r["airline"] as? String ?? "", price: price, transfers: (r["transfers"] as? NSNumber)?.intValue ?? 0)
            out[f.to] = f
        }
        return out
    }

    /// Aviasales search link with the chosen dates and the affiliate marker.
    static func bookUrl(_ from: String, _ to: String, departIso: String, returnIso: String?) -> String {
        func ddmm(_ iso: String) -> String {
            let s = Array(iso.prefix(10)); guard s.count == 10 else { return "" }
            return String(s[8...9]) + String(s[5...6])
        }
        let ret = (returnIso?.count ?? 0) >= 10 ? ddmm(returnIso!) : ""
        return "https://www.aviasales.com/search/\(from)\(ddmm(departIso))\(to)\(ret)1?marker=\(TP_MARKER)"
    }
}
