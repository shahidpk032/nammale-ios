import SwiftUI
import MapKit
import CoreLocation
import UserNotifications
import FirebaseAuth

// 2.8.0 (owner request 16 Dec 8:53): Prayer tab additions, same components and styles as the Prayer tab (NtCard, SwitchRow, Heading, Note).

/// Friday Jumu'ah reminder: a repeating local notification every Friday at 12:00 (device time). On by default.
enum V280Jumuah {
    static let id = "jumuah_weekly"
    static var on: Bool {
        get { UserDefaults.standard.object(forKey: "v280_jumuah") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "v280_jumuah") }
    }
    static func sync() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard on, Graph.auth.currentUser != nil else { return }
        let c = UNMutableNotificationContent()
        c.title = "Jumu'ah Mubarak"
        c.body = "Time to get ready for Friday prayer."
        c.sound = .default
        c.threadIdentifier = "prayer"
        c.userInfo = ["route": "prayer"]
        var comps = DateComponents(); comps.weekday = 6; comps.hour = 12; comps.minute = 0
        let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trig))
    }
}

struct V280JumuahCard: View {
    @State private var on = V280Jumuah.on
    var body: some View {
        NtCard {
            SwitchRow(label: "Jumu'ah reminder", checked: on, sub: "Every Friday at 12:00 pm") { v in
                on = v; V280Jumuah.on = v
                Task { if v { _ = await Notifier.requestPermission() }; await V280Jumuah.sync() }
            }
        }
    }
}

/// Nearby masjids: OpenStreetMap Overpass search (as on Android) around the member's location (or the emirate centre when location is off), nearest first.
struct V280NearbyMasjids: View {
    @ObservedObject private var loc = Loc.shared
    @State private var items: [(MKMapItem, Double)] = []
    @State private var loading = true
    @State private var usingEmirate = false
    @State private var chooser: V280MapChoice? = nil

    var body: some View {
        NtCard {
            Heading("Nearby masjids")
            if loading {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(8))
            } else if items.isEmpty {
                Text("No masjids found nearby right now.").font(.nt(size: 14)).foregroundColor(.muted)
            } else {
                ForEach(items.indices, id: \.self) { i in
                    let it = items[i]
                    Button { chooser = V280MapChoice(item: it.0) } label: {   // 16 Dec 11:21: choose Google Maps, Waze or Apple Maps
                        HStack(spacing: Compact.gap) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(it.0.name ?? "Masjid").font(.nt(size: 15)).foregroundColor(.ink).lineLimit(2).multilineTextAlignment(.leading)
                                Text(String(format: "%.1f km", it.1)).font(.nt(size: 12)).foregroundColor(.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundColor(.muted)
                        }.padding(.vertical, fit(4)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            Note(usingEmirate ? "Location is off, so these are near the centre of \(emirateName(V280Emirate.code())). Turn on location to see the masjids nearest to you. Tap one for directions."
                 : "Nearest first. Tap a masjid for directions.")
        }
        .task(id: loc.place.code + String(loc.place.lat)) { await search() }
        // 16 Dec 2026 11:21 (owner): people choose Google Maps, Waze or Apple Maps for directions to the masjid
        .confirmationDialog(chooser?.item.name ?? "Directions", isPresented: Binding(get: { chooser != nil }, set: { if !$0 { chooser = nil } }),
                            titleVisibility: .visible, presenting: chooser) { c in
            Button("Google Maps") { V280MapChoice.google(c.item) }
            Button("Waze") { V280MapChoice.waze(c.item) }
            Button("Apple Maps") { c.item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Directions with which app?") }
    }

    /// results kept only for this app session (nothing stored, nothing shown outside the Prayer tab)
    @MainActor private static var cache: [String: ([(MKMapItem, Double)], Bool)] = [:]

    private func search() async {
        loading = true
        if Loc.isAuto && loc.hasPermission { _ = await Loc.shared.refresh() }
        let here: CLLocation
        if let a = Loc.autoPlace(), loc.hasPermission {
            here = CLLocation(latitude: a.lat, longitude: a.lng); usingEmirate = false
        } else {
            let e = EMIRATES.first { $0.code == V280Emirate.code() } ?? EMIRATES[1]
            here = CLLocation(latitude: e.lat, longitude: e.lng); usingEmirate = true
        }
        let key = String(format: "%.2f,%.2f", here.coordinate.latitude, here.coordinate.longitude)
        if let c = V280NearbyMasjids.cache[key] { items = c.0; loading = false; return }
        // 16 Dec 2026: Apple Maps text search ("mosque"/"masjid") only returned well-known mosques 10+ km away and
        // skipped the small neighbourhood masjids. Use the same OpenStreetMap Overpass lookup as Android, nearest first.
        var list: [(MKMapItem, Double)] = []
        let lat = here.coordinate.latitude, lng = here.coordinate.longitude
        let q = "[out:json][timeout:15];(node[\"amenity\"=\"place_of_worship\"][\"religion\"=\"muslim\"](around:10000,\(lat),\(lng));" +
            "way[\"amenity\"=\"place_of_worship\"][\"religion\"=\"muslim\"](around:10000,\(lat),\(lng));" +
            "relation[\"amenity\"=\"place_of_worship\"][\"religion\"=\"muslim\"](around:10000,\(lat),\(lng)););out center;"
        // no "out ... N" cap: Overpass returns elements in id order, so a cap can drop the nearest masjids
        // mail.ru mirror first: on 16 Dec 2026 23:45 Dubai it answered in ~17 s while overpass-api.de gave 502 and private.coffee failed
        let hosts = ["https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass-api.de/api/interpreter",
                     "https://overpass.private.coffee/api/interpreter"]
        var elements: [[String: Any]] = []
        for h in hosts {
            guard var comps = URLComponents(string: h) else { continue }
            comps.queryItems = [URLQueryItem(name: "data", value: q)]
            guard let url = comps.url else { continue }
            var req = URLRequest(url: url, timeoutInterval: 25)
            req.setValue("NammaleThekkepuram/2.8.4 (iOS)", forHTTPHeaderField: "User-Agent")
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let els = obj["elements"] as? [[String: Any]] else { continue }
            elements = els
            break
        }
        var seen = Set<String>()
        for e in elements {
            let c = e["center"] as? [String: Any]
            guard let la = (e["lat"] as? Double) ?? (c?["lat"] as? Double),
                  let ln = (e["lon"] as? Double) ?? (c?["lon"] as? Double) else { continue }
            let tags = e["tags"] as? [String: Any] ?? [:]
            let en = (tags["name:en"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let nm = (tags["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let name = !en.isEmpty ? en : (!nm.isEmpty ? nm : "Masjid")
            let k = name + String(format: "%.4f,%.4f", la, ln)
            if seen.contains(k) { continue }
            seen.insert(k)
            let coord = CLLocationCoordinate2D(latitude: la, longitude: ln)
            let item = MKMapItem(placemark: MKPlacemark(coordinate: coord))
            item.name = name
            list.append((item, here.distance(from: CLLocation(latitude: la, longitude: ln)) / 1000))
        }
        list.sort { $0.1 < $1.1 }
        items = Array(list.prefix(12))
        if !items.isEmpty { V280NearbyMasjids.cache[key] = (items, usingEmirate) }
        loading = false
    }
}

/// Masjid directions: Google Maps app if installed, else the Google Maps web directions; Waze link opens the app or its web page.
struct V280MapChoice: Identifiable {
    let id = UUID()
    let item: MKMapItem
    static func coord(_ m: MKMapItem) -> String { "\(m.placemark.coordinate.latitude),\(m.placemark.coordinate.longitude)" }
    static func google(_ m: MKMapItem) {
        let ll = coord(m)
        if let app = URL(string: "comgooglemaps://?daddr=\(ll)&directionsmode=driving"), UIApplication.shared.canOpenURL(app) {
            UIApplication.shared.open(app)
        } else if let web = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(ll)&travelmode=driving") {
            UIApplication.shared.open(web)
        }
    }
    static func waze(_ m: MKMapItem) {
        if let u = URL(string: "https://waze.com/ul?ll=\(coord(m))&navigate=yes") { UIApplication.shared.open(u) }
    }
}
