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
                Empty("Weather is not available right now. Check your internet connection and try again later.")
            } else {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            }
        }
        .task(id: loc.place.code + String(loc.place.lat)) {
            if Loc.isAuto && loc.hasPermission { _ = await Loc.shared.refresh() }
            let r = await Weather.load()
            report = r; failed = r == nil
        }
    }
}

/// 2.0.8 compact weather strip near the top of Home. Tapping it opens the Weather screen with the 7-day forecast.
struct HomeWeatherCard: View {
    let onOpen: () -> Void
    @ObservedObject private var loc = Loc.shared
    @State private var report: Weather.Report? = Weather.cached()

    var body: some View {
        Group {
            if let r = report {
                let (emoji, words) = Weather.describe(r.code)
                let today = r.days.first
                NtCard(onClick: onOpen) {
                    HStack(spacing: 12) {
                        Text(emoji).font(.system(size: 32))
                        VStack(alignment: .leading, spacing: 4) {
                            TagChip(r.placeName)
                            Text(words + (today.map { " · H \(Int($0.max.rounded()))° / L \(Int($0.min.rounded()))°" } ?? ""))
                                .font(.system(size: 13)).foregroundColor(.muted)
                        }
                        Spacer()
                        Text("\(Int(r.temp.rounded()))°C").font(.system(size: 24, weight: .bold)).foregroundColor(.ink)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .task(id: loc.place.code + String(loc.place.lat)) {
            if let c = Weather.cached() { report = c }      // show the cached copy at once (no spinner)
            if let r = await Weather.load() { report = r } // on failure keep the cached copy, or stay hidden
        }
    }
}
