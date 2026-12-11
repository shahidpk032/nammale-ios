import Foundation
import os

/// 2.0.8 weather forecast (Open-Meteo, free, no API key). Place = the app's own location fix when there is one,
/// otherwise Thekkepuram, Kozhikode. Coordinates are rounded to 2 decimals, the answer is cached for 60 minutes
/// on this device (an older copy is shown when the network fails), nothing is stored on a server.
enum Weather {
    struct Day { let date: String; let code: Int; let max: Double; let min: Double; let rain: Int }
    struct Report {
        let placeName: String; let usingFallback: Bool; let temp: Double; let feels: Double; let humidity: Int
        let wind: Double; let code: Int; let days: [Day]; let fetchedAt: Int64
    }
    struct Place { let name: String; let lat: Double; let lng: Double; let fallback: Bool }

    private static let log = Logger(subsystem: "com.mythekkepuram.app", category: "weather")
    private static let ttlMs: Int64 = 60 * 60_000
    private static let fallback = Place(name: "Thekkepuram, Kozhikode", lat: 11.2476, lng: 75.7766, fallback: true)

    static func place() -> Place {
        if Loc.isAuto, let a = Loc.autoPlace() { return Place(name: "Near \(a.name)", lat: a.lat, lng: a.lng, fallback: false) }
        return fallback
    }
    /// The cached report for the current place, read instantly (no network); nil when there is none yet.
    static func cached(_ p: Place = place()) -> Report? {
        let sp = UserDefaults.standard
        let key = "\(r2(p.lat)),\(r2(p.lng))"
        guard sp.string(forKey: "nt_weather_key") == key, let data = sp.data(forKey: "nt_weather_json") else { return nil }
        return parse(data, p, Int64(sp.double(forKey: "nt_weather_at")))
    }

    private static func r2(_ d: Double) -> Double { (d * 100).rounded() / 100 }

    static func load(_ p: Place = place(), force: Bool = false) async -> Report? {
        let sp = UserDefaults.standard
        let key = "\(r2(p.lat)),\(r2(p.lng))"
        var cached: Report? = nil
        if sp.string(forKey: "nt_weather_key") == key, let data = sp.data(forKey: "nt_weather_json") {
            cached = parse(data, p, Int64(sp.double(forKey: "nt_weather_at")))
        }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        if !force, let c = cached, now - c.fetchedAt < ttlMs { return c }
        let url = "https://api.open-meteo.com/v1/forecast?latitude=\(r2(p.lat))&longitude=\(r2(p.lng))" +
            "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code" +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto&forecast_days=7"
        if let u = URL(string: url) {
            var req = URLRequest(url: u); req.timeoutInterval = 10
            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
                if status == 200 {
                    if let rep = parse(data, p, now) {
                        sp.set(data, forKey: "nt_weather_json"); sp.set(key, forKey: "nt_weather_key"); sp.set(Double(now), forKey: "nt_weather_at")
                        return rep
                    }
                    log.error("weather parse failed (\(data.count) bytes)")
                } else { log.error("weather HTTP \(status)") }
            } catch { log.error("weather fetch failed: \(error.localizedDescription)") }
        }
        return cached
    }

    private static func parse(_ data: Data, _ p: Place, _ at: Int64) -> Report? {
        func nums(_ a: Any?) -> [Double] { (a as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? 0 } }
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = o["current"] as? [String: Any], let d = o["daily"] as? [String: Any],
              let t = d["time"] as? [String],
              let temp = (cur["temperature_2m"] as? NSNumber)?.doubleValue else { return nil }
        let code = nums(d["weather_code"]).map { Int($0) }
        let mx = nums(d["temperature_2m_max"]), mn = nums(d["temperature_2m_min"])
        let rain = nums(d["precipitation_probability_max"]).map { Int($0) }
        let days = t.indices.compactMap { i -> Day? in
            guard i < code.count, i < mx.count, i < mn.count else { return nil }
            return Day(date: t[i], code: code[i], max: mx[i], min: mn[i], rain: i < rain.count ? rain[i] : 0)
        }
        return Report(placeName: p.name, usingFallback: p.fallback, temp: temp, feels: (cur["apparent_temperature"] as? NSNumber)?.doubleValue ?? temp,
                      humidity: (cur["relative_humidity_2m"] as? NSNumber)?.intValue ?? 0, wind: (cur["wind_speed_10m"] as? NSNumber)?.doubleValue ?? 0,
                      code: (cur["weather_code"] as? NSNumber)?.intValue ?? 0, days: days, fetchedAt: at)
    }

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
