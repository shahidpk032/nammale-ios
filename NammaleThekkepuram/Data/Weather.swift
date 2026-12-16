import Foundation
import os

/// 2.0.8 / 2.8.0 weather (Open-Meteo forecast + air quality, free, no API key). Place = the device location fix when there
/// is one, otherwise the member's chosen emirate (Home chip / Prayer chooser), otherwise the profile emirate. Never Kozhikode.
/// Coordinates are rounded to 2 decimals; answers are cached for 60 minutes on this device; nothing is stored on a server.
enum Weather {
    struct Day { let date: String; let code: Int; let max: Double; let min: Double; let rain: Int; var sunrise = ""; var sunset = ""; var uvMax: Double = 0 }
    struct Hour { let time: String; let temp: Double; let code: Int; let rain: Int; let visibility: Double }
    struct Air { let aqi: Int; let pm25: Double; let pm10: Double; let dust: Double }
    struct Report {
        let placeName: String; let usingFallback: Bool; let temp: Double; let feels: Double; let humidity: Int
        let wind: Double; let code: Int; let days: [Day]; let fetchedAt: Int64
        var uv: Double = 0; var visibility: Double = -1; var hours: [Hour] = []; var air: Air? = nil
    }
    struct Place { let name: String; let lat: Double; let lng: Double; let fallback: Bool }
    struct Alert: Identifiable { let id: String; let title: String; let text: String }

    private static let log = Logger(subsystem: "com.mythekkepuram.app", category: "weather")
    private static let ttlMs: Int64 = 60 * 60_000
    private static let K = (json: "nt_weather2_json", key: "nt_weather2_key", at: "nt_weather2_at")
    private static let A = (json: "nt_air2_json", key: "nt_air2_key", at: "nt_air2_at")

    static func place() -> Place {
        if Loc.isAuto, let a = Loc.autoPlace() { return Place(name: "Near \(a.name)", lat: a.lat, lng: a.lng, fallback: false) }
        if !Loc.isAuto, let m = PRAYER_PLACES.first(where: { $0.code == Graph.local.prayerPlace }) {
            return Place(name: m.name, lat: m.lat, lng: m.lng, fallback: false)
        }
        let e = EMIRATES.first { $0.code == V280Emirate.code() } ?? EMIRATES[1]
        return Place(name: e.name, lat: e.lat, lng: e.lng, fallback: false)
    }
    /// true when the forecast is for the chosen / profile emirate because location is off
    static var fromEmirate: Bool { !(Loc.isAuto && Loc.autoPlace() != nil) }

    private static func r2(_ d: Double) -> Double { (d * 100).rounded() / 100 }
    private static func keyOf(_ p: Place) -> String { "\(r2(p.lat)),\(r2(p.lng))" }

    /// The cached report for the current place, read instantly (no network); nil when there is none yet.
    static func cached(_ p: Place = place()) -> Report? {
        let sp = UserDefaults.standard
        let key = keyOf(p)
        guard sp.string(forKey: K.key) == key, let data = sp.data(forKey: K.json) else { return nil }
        return parse(data, p, Int64(sp.double(forKey: K.at))).map { withAir($0, key) }
    }

    private static func withAir(_ r: Report, _ key: String) -> Report {
        var r = r
        let sp = UserDefaults.standard
        if sp.string(forKey: A.key) == key, let d = sp.data(forKey: A.json) { r.air = parseAir(d) }
        return r
    }

    private static func get(_ url: String) async -> Data? {
        guard let u = URL(string: url) else { return nil }
        var req = URLRequest(url: u); req.timeoutInterval = 10
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
            if status == 200 { return data }
            log.error("weather HTTP \(status)")
        } catch { log.error("weather fetch failed: \(error.localizedDescription)") }
        return nil
    }

    static func load(_ p: Place = place(), force: Bool = false) async -> Report? {
        let sp = UserDefaults.standard
        let key = keyOf(p)
        var cached: Report? = nil
        if sp.string(forKey: K.key) == key, let data = sp.data(forKey: K.json) { cached = parse(data, p, Int64(sp.double(forKey: K.at))) }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        if !force, let c = cached, now - c.fetchedAt < ttlMs { return withAir(c, key) }
        let ll = "latitude=\(r2(p.lat))&longitude=\(r2(p.lng))"
        let url = "https://api.open-meteo.com/v1/forecast?\(ll)" +
            "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,uv_index,visibility" +
            "&hourly=temperature_2m,weather_code,precipitation_probability,visibility" +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset,uv_index_max" +
            "&timezone=auto&forecast_days=7"
        let airUrl = "https://air-quality-api.open-meteo.com/v1/air-quality?\(ll)&current=us_aqi,pm10,pm2_5,dust&timezone=auto"
        async let fData = get(url)
        async let aData = get(airUrl)
        let (f, a) = await (fData, aData)
        if let a = a, parseAir(a) != nil { sp.set(a, forKey: A.json); sp.set(key, forKey: A.key); sp.set(Double(now), forKey: A.at) }
        if let f = f {
            if let rep = parse(f, p, now) {
                sp.set(f, forKey: K.json); sp.set(key, forKey: K.key); sp.set(Double(now), forKey: K.at)
                return withAir(rep, key)
            }
            log.error("weather parse failed (\(f.count) bytes)")
        }
        return cached.map { withAir($0, key) }
    }

    private static func nums(_ a: Any?) -> [Double] { (a as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? -1 } }
    private static func num(_ a: Any?) -> Double? { (a as? NSNumber)?.doubleValue }

    private static func parseAir(_ data: Data) -> Air? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let c = o["current"] as? [String: Any] else { return nil }
        return Air(aqi: Int(num(c["us_aqi"]) ?? -1), pm25: num(c["pm2_5"]) ?? -1, pm10: num(c["pm10"]) ?? -1, dust: num(c["dust"]) ?? -1)
    }

    private static func parse(_ data: Data, _ p: Place, _ at: Int64) -> Report? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = o["current"] as? [String: Any], let d = o["daily"] as? [String: Any],
              let t = d["time"] as? [String],
              let temp = num(cur["temperature_2m"]) else { return nil }
        let code = nums(d["weather_code"]).map { Int($0) }
        let mx = nums(d["temperature_2m_max"]), mn = nums(d["temperature_2m_min"])
        let rain = nums(d["precipitation_probability_max"]).map { Int($0) }
        let sr = (d["sunrise"] as? [String]) ?? [], ss = (d["sunset"] as? [String]) ?? []
        let uvm = nums(d["uv_index_max"])
        let days = t.indices.compactMap { i -> Day? in
            guard i < code.count, i < mx.count, i < mn.count else { return nil }
            return Day(date: t[i], code: code[i], max: mx[i], min: mn[i], rain: i < rain.count ? max(rain[i], 0) : 0,
                       sunrise: i < sr.count ? sr[i] : "", sunset: i < ss.count ? ss[i] : "", uvMax: i < uvm.count ? uvm[i] : 0)
        }
        var hours: [Hour] = []
        if let h = o["hourly"] as? [String: Any], let ht = h["time"] as? [String] {
            let hT = nums(h["temperature_2m"]), hC = nums(h["weather_code"]), hR = nums(h["precipitation_probability"]), hV = nums(h["visibility"])
            let nowKey = String(((cur["time"] as? String) ?? "").prefix(13))
            let start = ht.firstIndex { String($0.prefix(13)) >= nowKey } ?? 0
            for i in start..<min(ht.count, start + 24) where i < hT.count && i < hC.count {
                hours.append(Hour(time: ht[i], temp: hT[i], code: Int(hC[i]), rain: i < hR.count ? max(Int(hR[i]), 0) : 0, visibility: i < hV.count ? hV[i] : -1))
            }
        }
        var r = Report(placeName: p.name, usingFallback: p.fallback, temp: temp, feels: num(cur["apparent_temperature"]) ?? temp,
                       humidity: Int(num(cur["relative_humidity_2m"]) ?? 0), wind: num(cur["wind_speed_10m"]) ?? 0,
                       code: Int(num(cur["weather_code"]) ?? 0), days: days, fetchedAt: at)
        r.uv = num(cur["uv_index"]) ?? 0
        r.visibility = num(cur["visibility"]) ?? -1
        r.hours = hours
        return r
    }

    private static func hm(_ iso: String) -> String {
        guard let t = iso.split(separator: "T").last else { return iso }
        let parts = t.split(separator: ":"); guard parts.count >= 2, let h = Int(parts[0]) else { return String(t) }
        let h12 = h % 12 == 0 ? 12 : h % 12
        return "\(h12):\(parts[1]) \(h < 12 ? "am" : "pm")"
    }
    static func timeOf(_ iso: String) -> String { hm(iso) }
    static func hourOf(_ iso: String) -> String {
        guard let t = iso.split(separator: "T").last, let h = Int(t.prefix(2)) else { return iso }
        return "\(h % 12 == 0 ? 12 : h % 12) \(h < 12 ? "am" : "pm")"
    }

    private static let rainCodes: Set<Int> = [61, 63, 65, 66, 67, 80, 81, 82, 95, 96, 99]
    private static func foggy(_ code: Int, _ vis: Double) -> Bool { code == 45 || code == 48 || (vis >= 0 && vis < 1000) }

    /// Fog, heat, rain and dust banners for the next hours (shown only when they apply).
    static func alerts(_ r: Report) -> [Alert] {
        var out: [Alert] = []
        let next12 = Array(r.hours.prefix(12))
        let fogNow = foggy(r.code, r.visibility)
        if fogNow || next12.contains(where: { foggy($0.code, $0.visibility) }) {
            let when = fogNow ? "now" : next12.first { foggy($0.code, $0.visibility) }.map { "around " + hourOf($0.time) } ?? "soon"
            out.append(Alert(id: "fog", title: "Fog alert (\(when))", text: "Low visibility on the roads. Drive slowly, use low-beam lights, keep a long gap and never use hazard lights while moving."))
        }
        let today = r.days.first
        if (today?.max ?? 0) >= 42 || r.feels >= 45 {
            out.append(Alert(id: "heat", title: "Heat alert (up to \(Int((today?.max ?? r.temp).rounded()))°C)", text: "Drink water often, avoid the midday sun and never leave children in a parked car."))
        }
        if (today?.rain ?? 0) >= 50 || rainCodes.contains(r.code) || next12.contains(where: { $0.rain >= 60 }) {
            out.append(Alert(id: "rain", title: "Rain alert", text: "Roads get slippery. Slow down, keep a safe distance and stay away from wadis and flooded underpasses."))
        }
        if let a = r.air, a.dust >= 150 || a.pm10 >= 250 {
            out.append(Alert(id: "dust", title: "Dust alert", text: "Dusty air today. Keep windows closed and wear a mask outside, especially with asthma or allergies."))
        }
        return out
    }

    /// One quiet, useful tip for today.
    static func tip(_ r: Report) -> String {
        if r.uv >= 8 || (r.days.first?.uvMax ?? 0) >= 9 { return "UV is very high around midday: shade, sunglasses and water help." }
        if let a = r.air, a.aqi > 100 { return "Air quality is not great today: keep long outdoor exercise short." }
        if r.humidity >= 80 && r.temp >= 30 { return "Hot and humid: take breaks in the shade and drink water." }
        if r.temp <= 18 { return "Cool weather: a light jacket helps, especially for the children in the morning." }
        if let t = r.days.dropFirst().first, t.rain >= 40 { return "Rain is possible tomorrow: plan your drive a little earlier." }
        return "Pleasant weather for a walk after Maghrib."
    }

    static func aqiWords(_ v: Int) -> String {
        switch v {
        case ..<0: return ""
        case 0...50: return "Good"
        case 51...100: return "Moderate"
        case 101...150: return "Unhealthy for sensitive groups"
        case 151...200: return "Unhealthy"
        default: return "Very unhealthy"
        }
    }
    static func uvWords(_ v: Double) -> String { v < 3 ? "Low" : v < 6 ? "Moderate" : v < 8 ? "High" : v < 11 ? "Very high" : "Extreme" }

    /// WMO weather code -> (emoji, words)
    static func describe(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("☀️", "Clear sky")
        case 1: return ("🌤️", "Mostly clear")
        case 2: return ("⛅", "Partly cloudy")
        case 3: return ("☁️", "Cloudy")
        case 45, 48: return ("🌫️", "Fog")
        case 51, 53, 55, 56, 57: return ("🌦️", "Drizzle")
        case 61, 63, 65, 66, 67: return ("🌧️", "Rain")
        case 71, 73, 75, 77, 85, 86: return ("🌨️", "Snow")
        case 80, 81, 82: return ("🌧️", "Rain showers")
        case 95, 96, 99: return ("⛈️", "Thunderstorm")
        default: return ("🌡️", "Weather")
        }
    }
}
