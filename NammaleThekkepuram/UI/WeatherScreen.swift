import SwiftUI

/// 2.0.8 Weather: current conditions and a 7-day forecast for the member's location (or Thekkepuram, Kozhikode).
/// Built only from existing components (Screen, NtCard, Heading, Note, TagChip, Pill, Empty).
struct WeatherScreen: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var loc = Loc.shared
    @State private var report: Weather.Report? = nil
    @State private var failed = false

    private func dayName(_ s: String) -> String {
        let inF = DateFormatter(); inF.dateFormat = "yyyy-MM-dd"; inF.locale = Locale(identifier: "en_US_POSIX")
        let outF = DateFormatter(); outF.dateFormat = "EEE d MMM"
        return inF.date(from: s).map { outF.string(from: $0) } ?? s
    }

    var body: some View {
        Screen("Weather", onBack: { nav.back() }) {
            if let r = report {
                let (emoji, words) = Weather.describe(r.code)
                NtCard {
                    TagChip(r.placeName)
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
                if r.usingFallback {
                    Note("Location is off, so this is the forecast for Thekkepuram, Kozhikode. Turn on your location to see the forecast where you are.")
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
        .task(id: loc.place.code + String(loc.place.lat)) { await reload() }
    }

    private func reload(force: Bool = false) async {
        failed = false
        if report == nil { report = Weather.cached() }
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
