import SwiftUI

/// 2.0.8 / 2.8.0 Weather: now, next 24 hours, 7 days, sun times, air quality and dust, alert banners and one quiet tip,
/// for the member's location or chosen emirate. Built only from existing components (Screen, NtCard, Heading, Note, TagChip, Pill, KeyValue, Empty).
struct WeatherScreen: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var loc = Loc.shared
    @State private var report: Weather.Report? = nil
    @State private var failed = false
    @State private var choosePlace = false

    private func dayName(_ s: String) -> String {
        let inF = DateFormatter(); inF.dateFormat = "yyyy-MM-dd"; inF.locale = Locale(identifier: "en_US_POSIX")
        let outF = DateFormatter(); outF.dateFormat = "EEE d MMM"
        return inF.date(from: s).map { outF.string(from: $0) } ?? s
    }

    var body: some View {
        Screen("Weather", onBack: { nav.back() }) {
            if let r = report {
                let (emoji, words) = Weather.describe(r.code)
                ForEach(Weather.alerts(r)) { a in
                    NtCard(bg: Tint.pink.color.opacity(0.35)) {
                        TagChip(a.title, bg: .urgentRed, fg: .white)
                        Text(a.text).font(.system(size: 14)).foregroundColor(.ink)
                    }
                }
                NtCard {
                    HStack {
                        TagChip(r.placeName)
                        Spacer()
                        Button { choosePlace = true } label: {
                            Text("Change").font(.system(size: 13, weight: .semibold)).foregroundColor(.indigo)
                        }.buttonStyle(.plain)
                    }
                    HStack(spacing: 12) {
                        Text(emoji).font(.system(size: 40))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Int(r.temp.rounded()))°C").font(.system(size: 28, weight: .bold)).foregroundColor(.ink)
                            Text(words).font(.system(size: 14)).foregroundColor(.muted)
                        }
                        Spacer()
                    }
                    Text("Feels like \(Int(r.feels.rounded()))°C · Humidity \(r.humidity)% · Wind \(Int(r.wind.rounded())) km/h")
                        .font(.system(size: 13)).foregroundColor(.muted)
                    Text("UV \(Int(r.uv.rounded())) (\(Weather.uvWords(r.uv)))" + (r.visibility >= 0 ? " · Visibility \(visText(r.visibility))" : ""))
                        .font(.system(size: 13)).foregroundColor(.muted)
                    Text("✦ " + Weather.tip(r)).font(.system(size: 13)).foregroundColor(.indigo)
                }
                if !r.hours.isEmpty {
                    NtCard {
                        Heading("Next 24 hours")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                ForEach(r.hours, id: \.time) { h in
                                    VStack(spacing: 4) {
                                        Text(Weather.hourOf(h.time)).font(.system(size: 12)).foregroundColor(.muted)
                                        Text(Weather.describe(h.code).0).font(.system(size: 20))
                                        Text("\(Int(h.temp.rounded()))°").font(.system(size: 14, weight: .semibold)).foregroundColor(.ink)
                                        Text(h.rain >= 20 ? "\(h.rain)%" : " ").font(.system(size: 11)).foregroundColor(.violet)
                                    }
                                }
                            }
                        }
                    }
                }
                NtCard {
                    Heading("Next days")
                    ForEach(r.days, id: \.date) { d in
                        let (e, w) = Weather.describe(d.code)
                        HStack(spacing: 8) {
                            Text(dayName(d.date)).font(.system(size: 14, weight: .semibold)).foregroundColor(.ink).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(e) \(w)").font(.system(size: 14)).foregroundColor(.ink).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(Int(d.max.rounded()))° / \(Int(d.min.rounded()))°" + (d.rain >= 30 ? " · \(d.rain)%" : ""))
                                .font(.system(size: 13)).foregroundColor(.muted)
                        }
                    }
                }
                if let d = r.days.first, !d.sunrise.isEmpty {
                    NtCard {
                        Heading("Sun")
                        KeyValue("Sunrise", Weather.timeOf(d.sunrise))
                        KeyValue("Sunset", Weather.timeOf(d.sunset))
                    }
                }
                if let a = r.air {
                    NtCard {
                        Heading("Air quality and dust")
                        if a.aqi >= 0 { KeyValue("Air quality", "\(a.aqi) · \(Weather.aqiWords(a.aqi)) (US AQI)") }
                        if a.pm25 >= 0 { KeyValue("PM2.5", "\(Int(a.pm25.rounded())) µg/m³") }
                        if a.pm10 >= 0 { KeyValue("PM10", "\(Int(a.pm10.rounded())) µg/m³") }
                        if a.dust >= 0 { KeyValue("Dust", "\(Int(a.dust.rounded())) µg/m³" + (a.dust >= 150 ? " · high" : a.dust >= 50 ? " · moderate" : " · low")) }
                    }
                }
                if Weather.fromEmirate {
                    Note("Location is off, so this is the forecast for \(r.placeName). Turn on your location to see the forecast where you are. Weather data by Open-Meteo.")
                    Pill(text: "Use my location", filled: false, expand: true) { Loc.shared.useAuto() }
                } else {
                    Note("Forecast for your current location. Weather data by Open-Meteo.")
                }
            } else if failed {
                Empty("Weather is not available right now. Check your internet connection and try again.")
                Pill(text: "Try again", icon: "arrow.clockwise", filled: false, expand: true) { Task { await reload(force: true) } }
            } else {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            }
        }
        .placeChooser(isPresented: $choosePlace)
        .task(id: loc.place.code + String(loc.place.lat)) { await reload() }
    }

    private func visText(_ m: Double) -> String { m >= 10_000 ? "\(Int((m / 1000).rounded())) km" : m >= 1000 ? String(format: "%.1f km", m / 1000) : "\(Int(m)) m" }

    private func reload(force: Bool = false) async {
        failed = false
        report = Weather.cached() ?? report
        if Loc.isAuto && loc.hasPermission { _ = await Loc.shared.refresh() }
        let r = await Weather.load(force: force)
        if let r = r { report = r }
        failed = report == nil
    }
}

/// 2.0.8 small weather pill on Home, right of "Ask AI", in the same pill style. Tapping it opens the Weather screen.
/// Always visible: shows a placeholder ("--°C") while loading or when the forecast could not be fetched.
struct HomeWeatherPill: View {
    let onOpen: () -> Void
    @ObservedObject private var loc = Loc.shared
    @State private var report: Weather.Report? = Weather.cached()

    var body: some View {
        let emoji = report.map { Weather.describe($0.code).0 } ?? "🌡️"
        let label: String = {
            guard let r = report else { return " --°C · Weather" }
            let place = r.usingFallback ? "Thekkepuram" : r.placeName.replacingOccurrences(of: "Near ", with: "")
            return " \(Int(r.temp.rounded()))°C · \(place)"
        }()
        Button(action: onOpen) {
            HStack(spacing: 0) {
                Text(emoji).font(.system(size: 14))
                Text(label).font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo).lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)   // 2.2.2: full place name ("Dubai", "Abu Dhabi")
            }
            .padding(.horizontal, 10).padding(.vertical, 8).background(Capsule().fill(Color.white))
        }
        .buttonStyle(.plain)
        .task(id: loc.place.code + String(loc.place.lat)) {
            if let c = Weather.cached() { report = c }      // show the cached copy at once
            if let r = await Weather.load() { report = r }  // on failure keep the cached copy or the placeholder
        }
    }
}
