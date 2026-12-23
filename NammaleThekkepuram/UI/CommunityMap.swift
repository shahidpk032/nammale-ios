import SwiftUI
import WebKit

// =====================================================================================
// 2.9.7 Community Map inside Our Businesses (free OpenStreetMap tiles via Leaflet)
// Shows Our Businesses (purple), live 2-hour Traffic Warnings (red), and Member Spots (teal).
// =====================================================================================

struct MapPinItem: Identifiable, Equatable {
    let id: String
    let kind: String // "business" | "traffic" | "spot"
    let title: String
    let description: String
    let area: String
    let emirate: String
    let category: String
    let icon: String
    let lat: Double
    let lng: Double
    var byUid: String = ""
    var byName: String = ""
    var createdAt: Int64 = 0
    var expiresAt: Int64 = 0
    var stillThereCount: Int = 0
    var business: BusinessEntry? = nil
    static func == (lhs: MapPinItem, rhs: MapPinItem) -> Bool { lhs.id == rhs.id && lhs.expiresAt == rhs.expiresAt && lhs.stillThereCount == rhs.stillThereCount }
}

private let uaeAreaCoords: [(String, Double, Double)] = [
    ("karama", 25.2426, 55.3047), ("bur dubai", 25.2582, 55.2972), ("deira", 25.2712, 55.3273),
    ("al nahda", 25.2966, 55.3712), ("nahda", 25.2966, 55.3712), ("al qusais", 25.2804, 55.3988),
    ("qusais", 25.2804, 55.3988), ("muhaisnah", 25.2869, 55.4143), ("sonapur", 25.2869, 55.4143),
    ("al quoz", 25.1462, 55.2266), ("quoz", 25.1462, 55.2266), ("jumeirah", 25.2048, 55.2442),
    ("satwa", 25.2275, 55.2713), ("barsha", 25.1134, 55.1972), ("marina", 25.0805, 55.1403),
    ("business bay", 25.1851, 55.2662), ("downtown", 25.1972, 55.2744), ("international city", 25.1667, 55.4119),
    ("silicon oasis", 25.1212, 55.3773), ("mirdif", 25.2194, 55.4191), ("rashidiya", 25.2300, 55.3924),
    ("garhoud", 25.2465, 55.3490), ("rigga", 25.2640, 55.3220), ("naif", 25.2750, 55.3080),
    ("rolla", 25.3575, 55.3883), ("al majaz", 25.3257, 55.3853), ("majaz", 25.3257, 55.3853),
    ("muwaileh", 25.3045, 55.4526), ("al taawun", 25.3168, 55.3714), ("taawun", 25.3168, 55.3714),
    ("sharjah", 25.3463, 55.4209), ("ajman", 25.4052, 55.5136), ("abu dhabi", 24.4539, 54.3773),
    ("mussafah", 24.3710, 54.5130), ("al ain", 24.2075, 55.7447), ("ras al khaimah", 25.7895, 55.9432),
    ("rak", 25.7895, 55.9432), ("fujairah", 25.1288, 56.3265), ("umm al quwain", 25.5647, 55.5552),
    ("uaq", 25.5647, 55.5552), ("dubai", 25.2520, 55.3100),
]

private let uaePinAreas: [(String, Double, Double)] = [
    ("Karama, Dubai", 25.2426, 55.3047), ("Deira, Dubai", 25.2712, 55.3273), ("Bur Dubai, Dubai", 25.2582, 55.2972),
    ("Al Nahda, Dubai", 25.2966, 55.3712), ("Al Qusais, Dubai", 25.2804, 55.3988), ("Al Quoz, Dubai", 25.1462, 55.2266),
    ("Al Barsha, Dubai", 25.1134, 55.1972), ("International City, Dubai", 25.1667, 55.4119),
    ("Al Majaz, Sharjah", 25.3257, 55.3853), ("Rolla, Sharjah", 25.3575, 55.3883), ("Muwaileh, Sharjah", 25.3045, 55.4526),
    ("Ajman", 25.4052, 55.5136), ("Abu Dhabi", 24.4539, 54.3773), ("Al Ain", 24.2075, 55.7447),
    ("Ras Al Khaimah", 25.7895, 55.9432), ("Fujairah", 25.1288, 56.3265),
]

private func emirateFallback(_ em: String) -> (Double, Double) {
    switch em.uppercased() {
    case "SHJ": return (25.3463, 55.4209)
    case "AJM": return (25.4052, 55.5136)
    case "AUH": return (24.4539, 54.3773)
    case "RAK": return (25.7895, 55.9432)
    case "FUJ": return (25.1288, 56.3265)
    case "UAQ": return (25.5647, 55.5552)
    default: return (25.2520, 55.3100)
    }
}

private func businessToPin(_ b: BusinessEntry) -> MapPinItem {
    let hay = (b.area + " " + emirateName(b.emirate)).lowercased()
    let found = uaeAreaCoords.first { hay.contains($0.0) }
    let base = found.map { ($0.1, $0.2) } ?? emirateFallback(b.emirate)
    var h = 0
    for c in (b.uid + b.businessName).unicodeScalars { h = (h &* 31 &+ Int(c.value)) & 0x7fffffff }
    let dLat = Double((h % 19) - 9) * 0.0014
    let dLng = Double(((h / 19) % 19) - 9) * 0.0014
    return MapPinItem(
        id: "biz_" + b.uid,
        kind: "business",
        title: b.businessName.ifBlank("Member Business"),
        description: b.businessType.ifBlank("Member business"),
        area: [b.area, emirateName(b.emirate)].filter { !$0.isBlank }.joined(separator: ", "),
        emirate: b.emirate,
        category: b.businessType.ifBlank("Our Business"),
        icon: "🏢",
        lat: base.0 + dLat,
        lng: base.1 + dLng,
        byUid: b.uid,
        byName: b.displayName,
        business: b
    )
}

enum CommunityMapApi {
    static func fetchPins() async -> [MapPinItem] {
        let res = await V250Api.get("/v297/map/pins")
        guard (res["ok"] as? Bool) == true, let arr = res["pins"] as? [[String: Any]] else { return [] }
        return arr.compactMap { o in
            guard let id = o["id"] as? String, let title = o["title"] as? String else { return nil }
            let kind = (o["kind"] as? String) ?? "spot"
            return MapPinItem(
                id: id,
                kind: kind,
                title: title,
                description: (o["description"] as? String) ?? "",
                area: (o["area"] as? String) ?? "",
                emirate: (o["emirate"] as? String) ?? "",
                category: (o["category"] as? String) ?? "",
                icon: (o["icon"] as? String) ?? (kind == "traffic" ? "⚠️" : "📍"),
                lat: (o["lat"] as? Double) ?? 25.252,
                lng: (o["lng"] as? Double) ?? 55.310,
                byUid: (o["byUid"] as? String) ?? "",
                byName: (o["byName"] as? String) ?? "",
                createdAt: (o["createdAt"] as? Int64) ?? Int64((o["createdAt"] as? Double) ?? 0),
                expiresAt: (o["expiresAt"] as? Int64) ?? Int64((o["expiresAt"] as? Double) ?? 0),
                stillThereCount: (o["stillThereCount"] as? Int) ?? 0
            )
        }
    }

    static func addPin(kind: String, title: String, desc: String, area: String, icon: String, category: String, lat: Double, lng: Double) async -> [String: Any] {
        await V250Api.post("/v297/map/pin", [
            "kind": kind, "title": title, "description": desc, "area": area,
            "icon": icon, "category": category, "byName": Graph.me.fullName,
            "lat": lat, "lng": lng,
        ])
    }

    static func vote(id: String, action: String) async -> [String: Any] {
        await V250Api.post("/v297/map/vote", ["id": id, "action": action])
    }
}

private func mapRemainingLabel(_ expiresAt: Int64) -> String {
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let rem = max(0, expiresAt - now)
    let mins = Int(rem / 60_000)
    let h = mins / 60, m = mins % 60
    return h > 0 ? "Auto-clears in \(h)h \(m)m" : "Auto-clears in \(max(1, m))m"
}

private func mapPinnedAgoLabel(_ createdAt: Int64) -> String {
    if createdAt <= 0 { return "Pinned just now" }
    let now = Int64(Date().timeIntervalSince1970 * 1000)
    let mins = max(0, Int((now - createdAt) / 60_000))
    if mins < 1 { return "Pinned just now" }
    if mins < 60 { return "Pinned \(mins)m ago" }
    return "Pinned \(mins / 60)h \(mins % 60)m ago"
}

private func buildLeafletHTML(_ pinsJson: String) -> String {
    """
    <!doctype html>
    <html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
    <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css"/>
    <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
    <style>
    html,body,#map{margin:0;padding:0;width:100%;height:100%;background:#eef2f7;font-family:-apple-system,sans-serif}
    .nt-pin{display:inline-flex;align-items:center;gap:4px;padding:5px 10px;border-radius:999px;color:#fff;font-size:12px;font-weight:700;white-space:nowrap;box-shadow:0 3px 10px rgba(0,0,0,.28);border:2px solid #fff;transform:translate(-50%,-100%)}
    .nt-biz{background:#5b21b6}.nt-trf{background:#dc2626}.nt-spt{background:#0f766e}
    </style></head><body><div id="map"></div><script>
    var map = L.map('map', { zoomControl: false }).setView([25.252, 55.310], 11);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 18, attribution: '&copy; OpenStreetMap' }).addTo(map);
    var layer = L.layerGroup().addTo(map);
    function renderPins(list){
      layer.clearLayers();
      var bounds = [];
      (list || []).forEach(function(p){
        var cls = p.kind === 'traffic' ? 'nt-trf' : (p.kind === 'spot' ? 'nt-spt' : 'nt-biz');
        var label = (p.icon ? p.icon + ' ' : '') + String(p.title || '').slice(0, 22);
        var div = L.divIcon({ className: '', html: '<div class="nt-pin ' + cls + '">' + label.replace(/</g,'&lt;') + '</div>', iconSize: [0,0], iconAnchor: [0,0] });
        var m = L.marker([p.lat, p.lng], { icon: div }).addTo(layer);
        m.on('click', function(){ window.webkit && window.webkit.messageHandlers.nammaleMap.postMessage({ type: 'select', id: p.id }); });
        bounds.push([p.lat, p.lng]);
      });
      if(bounds.length === 1) map.setView(bounds[0], 13);
      else if(bounds.length > 1) map.fitBounds(bounds, { padding: [36, 36], maxZoom: 13 });
    }
    map.on('click', function(e){
      window.webkit && window.webkit.messageHandlers.nammaleMap.postMessage({ type: 'tap', lat: e.latlng.lat, lng: e.latlng.lng });
    });
    renderPins(\(pinsJson));
    </script></body></html>
    """
}

private struct LeafletMapView: UIViewRepresentable {
    let pinsJson: String
    let onSelect: (String) -> Void
    let onTap: (Double, Double) -> Void

    func makeCoordinator() -> Coord { Coord(onSelect: onSelect, onTap: onTap) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(context.coordinator, name: "nammaleMap")
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.93, green: 0.95, blue: 0.97, alpha: 1)
        wv.scrollView.isScrollEnabled = false
        wv.loadHTMLString(buildLeafletHTML(pinsJson), baseURL: URL(string: "https://tile.openstreetmap.org/"))
        context.coordinator.lastJson = pinsJson
        return wv
    }

    func updateUIView(_ wv: WKWebView, context: Context) {
        context.coordinator.onSelect = onSelect
        context.coordinator.onTap = onTap
        if context.coordinator.lastJson != pinsJson {
            context.coordinator.lastJson = pinsJson
            wv.evaluateJavaScript("if(typeof renderPins==='function')renderPins(\(pinsJson));", completionHandler: nil)
        }
    }

    final class Coord: NSObject, WKScriptMessageHandler {
        var onSelect: (String) -> Void
        var onTap: (Double, Double) -> Void
        var lastJson = ""
        init(onSelect: @escaping (String) -> Void, onTap: @escaping (Double, Double) -> Void) {
            self.onSelect = onSelect; self.onTap = onTap
        }
        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
            if type == "select", let id = body["id"] as? String { DispatchQueue.main.async { self.onSelect(id) } }
            if type == "tap", let lat = body["lat"] as? Double, let lng = body["lng"] as? Double { DispatchQueue.main.async { self.onTap(lat, lng) } }
        }
    }
}

struct CommunityMapSection: View {
    let businesses: [BusinessEntry]
    let onCallBusiness: (BusinessEntry) -> Void
    let onWhatsAppBusiness: (BusinessEntry) -> Void

    @State private var filter = "all"
    @State private var communityPins: [MapPinItem] = []
    @State private var loading = true
    @State private var selected: MapPinItem? = nil
    @State private var showAdd = false
    @State private var tappedCoords: (Double, Double)? = nil

    private var bizPins: [MapPinItem] { businesses.map(businessToPin) }
    private var trafficPins: [MapPinItem] { communityPins.filter { $0.kind == "traffic" } }
    private var spotPins: [MapPinItem] { communityPins.filter { $0.kind == "spot" } }
    private var allPins: [MapPinItem] { trafficPins + bizPins + spotPins }
    private var visiblePins: [MapPinItem] {
        switch filter {
        case "business": return bizPins
        case "traffic": return trafficPins
        case "spot": return spotPins
        default: return allPins
        }
    }

    private var pinsJson: String {
        let arr: [[String: Any]] = visiblePins.map {
            ["id": $0.id, "kind": $0.kind, "title": $0.title, "icon": $0.icon, "lat": $0.lat, "lng": $0.lng]
        }
        guard let d = try? JSONSerialization.data(withJSONObject: arr), let s = String(data: d, encoding: .utf8) else { return "[]" }
        return s
    }

    private func reload() {
        Task {
            loading = true
            communityPins = await CommunityMapApi.fetchPins()
            loading = false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    mapChip("All (\(allPins.count))", active: filter == "all", accent: Color(argb: 0xFF5B21B6)) { filter = "all" }
                    mapChip("• Businesses (\(bizPins.count))", active: filter == "business", accent: Color(argb: 0xFF5B21B6)) { filter = "business" }
                    mapChip("• Traffic (\(trafficPins.count))", active: filter == "traffic", accent: Color(argb: 0xFFDC2626)) { filter = "traffic" }
                    mapChip("• Spots (\(spotPins.count))", active: filter == "spot", accent: Color(argb: 0xFF0F766E)) { filter = "spot" }
                }
            }

            if let top = trafficPins.first {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text("⚠️").font(.system(size: 18))
                            .frame(width: 36, height: 36)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFFEF3C7)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text([top.title, top.area].filter { !$0.isBlank }.joined(separator: " · "))
                                .font(.system(size: 13, weight: .bold)).foregroundColor(.ink).lineLimit(1)
                            Text(mapPinnedAgoLabel(top.createdAt) + " · " + mapRemainingLabel(top.expiresAt))
                                .font(.system(size: 11)).foregroundColor(.muted)
                        }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        Button("Still there") {
                            Task {
                                _ = await CommunityMapApi.vote(id: top.id, action: "still_there")
                                Toast.show("Thanks! Traffic warning extended.")
                                reload()
                            }
                        }
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(argb: 0xFFB91C1C))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFFEE2E2)))
                        Button("Cleared") {
                            Task {
                                _ = await CommunityMapApi.vote(id: top.id, action: "cleared")
                                if selected?.id == top.id { selected = nil }
                                Toast.show("Marked as cleared.")
                                reload()
                            }
                        }
                        .font(.system(size: 12, weight: .semibold)).foregroundColor(Color(argb: 0xFF15803D))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFDCFCE7)))
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.white).overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(argb: 0xFFFECACA), lineWidth: 1)))
            }

            ZStack(alignment: .bottomTrailing) {
                LeafletMapView(
                    pinsJson: pinsJson,
                    onSelect: { id in selected = allPins.first { $0.id == id } },
                    onTap: { lat, lng in tappedCoords = (lat, lng) }
                )
                .frame(height: 390)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.line, lineWidth: 1))

                if loading {
                    ProgressView().tint(.violet).frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Button(action: { showAdd = true }) {
                    Text("+ Pin / Report")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Capsule().fill(Color(argb: 0xFF5B21B6)).shadow(radius: 4))
                }
                .padding(12)
            }

            if let pin = selected {
                NtCard {
                    HStack(spacing: 8) {
                        let badge: (String, Color) = pin.kind == "traffic"
                            ? ("Traffic Warning", Color(argb: 0xFFFEE2E2))
                            : (pin.kind == "spot" ? (pin.category.ifBlank("Member Spot"), Color(argb: 0xFFCCFBF1)) : ("Our Business", .lavenderChip))
                        TagChip(badge.0, bg: badge.1)
                        if pin.kind == "traffic" && pin.expiresAt > 0 {
                            Text(mapRemainingLabel(pin.expiresAt)).font(.system(size: 11)).foregroundColor(.muted)
                        }
                        Spacer()
                        Button("✕") { selected = nil }.foregroundColor(.muted)
                    }
                    Text(pin.title).font(.system(size: 17, weight: .bold)).foregroundColor(.ink)
                    let sub = [pin.area, pin.byName.isBlank ? "" : (pin.kind == "business" ? "Run by \(pin.byName)" : "Pinned by \(pin.byName)")]
                        .filter { !$0.isBlank }.joined(separator: " · ")
                    if !sub.isBlank { Text(sub).font(.system(size: 12)).foregroundColor(.muted) }
                    if !pin.description.isBlank {
                        Text(pin.description).font(.system(size: 13)).foregroundColor(.ink)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(argb: 0xFFF8FAFC)))
                    }
                    if pin.kind == "business" {
                        HStack(spacing: 6) {
                            if let b = pin.business {
                                Pill(text: "Call", icon: "phone.fill", filled: false, expand: false, compact: true) { onCallBusiness(b) }.fixedSize(horizontal: true, vertical: false)
                                Pill(text: "WhatsApp", icon: "paperplane.fill", filled: false, expand: true, compact: true) { onWhatsAppBusiness(b) }.layoutPriority(1)
                            }
                            Pill(text: "Directions", icon: "location.fill", filled: true, expand: false, compact: true) {
                                Outbound.openMaps(pin.lat, pin.lng, label: pin.title)
                            }.fixedSize(horizontal: true, vertical: false)
                        }
                    } else if pin.kind == "traffic" {
                        HStack(spacing: 8) {
                            Pill(text: "Still there", filled: false, expand: true) {
                                Task { _ = await CommunityMapApi.vote(id: pin.id, action: "still_there"); Toast.show("Traffic warning extended."); reload() }
                            }
                            Pill(text: "Cleared", filled: true, expand: true) {
                                Task { _ = await CommunityMapApi.vote(id: pin.id, action: "cleared"); selected = nil; Toast.show("Marked as cleared."); reload() }
                            }
                        }
                    } else {
                        HStack(spacing: 8) {
                            Pill(text: "Directions", icon: "location.fill", filled: true, expand: true) {
                                Outbound.openMaps(pin.lat, pin.lng, label: pin.title)
                            }
                            if pin.byUid == Graph.uid || Graph.isAdmin {
                                Pill(text: "Remove", filled: false) {
                                    Task { _ = await CommunityMapApi.vote(id: pin.id, action: "delete"); selected = nil; Toast.show("Pin removed."); reload() }
                                }
                            }
                        }
                    }
                }
            }
        }
        .task { reload() }
        .sheet(isPresented: $showAdd) {
            AddMapPinSheet(initialCoords: tappedCoords, onSaved: { showAdd = false; reload() }, onCancel: { showAdd = false })
        }
    }

    private func mapChip(_ title: String, active: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? .white : accent)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(active ? accent : Color.white)
                    .overlay(Capsule().stroke(active ? accent : accent.opacity(0.25), lineWidth: 1)))
        }.buttonStyle(.plain)
    }
}

private struct AddMapPinSheet: View {
    let initialCoords: (Double, Double)?
    let onSaved: () -> Void
    let onCancel: () -> Void

    @State private var tab = 0 // 0 = traffic, 1 = spot
    @State private var title = ""
    @State private var desc = ""
    @State private var areaIdx = 0
    @State private var spotCat = "Chai & Food"
    @State private var busy = false
    @State private var err: String? = nil

    private let spotCats: [(String, String)] = [
        ("Chai & Food", "☕"), ("Shop & Tailor", "🛍️"), ("Grocery", "🛒"),
        ("Masjid", "🕌"), ("Park & Family", "🌳"), ("Useful Spot", "📍"),
    ]
    private let trafficPresets = ["Heavy Jam", "Roadwork", "Accident", "Waterlogging"]

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    PillTabs(labels: ["⚠️ Traffic Warning", "📍 Interesting Spot"], index: tab) { tab = $0 }
                    if tab == 0 {
                        Note("Traffic warnings stay live for 2 hours and auto-clear automatically.")
                        ChipRow(options: trafficPresets, selected: title) { title = $0 }
                        Field("Warning title (e.g. Heavy Jam · E11 Exit)", $title)
                    } else {
                        ChipRow(options: spotCats.map { $0.0 }, selected: spotCat) { spotCat = $0 }
                        Field("Spot or shop name", $title)
                    }
                    Dropdown(label: "Area", value: uaePinAreas[areaIdx].0, options: uaePinAreas.map { $0.0 }) { chosen in
                        if let i = uaePinAreas.firstIndex(where: { $0.0 == chosen }) { areaIdx = i }
                    }
                    Field(tab == 0 ? "Short note (optional)" : "Why members will like this spot", $desc, singleLine: false, minLines: 2)
                    if let e = err { Text(e).font(.system(size: 12)).foregroundColor(.urgentRed) }
                    PrimaryButton(busy ? "Saving…" : "Pin on map", enabled: !title.isBlank && !busy, busy: busy) {
                        busy = true; err = nil
                        Task {
                            let kind = tab == 0 ? "traffic" : "spot"
                            let area = uaePinAreas[areaIdx]
                            let coords = initialCoords ?? (area.1, area.2)
                            let icon = tab == 0 ? "⚠️" : (spotCats.first { $0.0 == spotCat }?.1 ?? "📍")
                            let res = await CommunityMapApi.addPin(kind: kind, title: title.trimmed, desc: desc.trimmed, area: area.0, icon: icon, category: tab == 0 ? "Traffic" : spotCat, lat: coords.0, lng: coords.1)
                            busy = false
                            if (res["ok"] as? Bool) == true {
                                Toast.show(tab == 0 ? "Traffic warning pinned!" : "Spot added to the map!")
                                onSaved()
                            } else {
                                err = (res["error"] as? String) ?? "Could not save pin right now."
                            }
                        }
                    }
                }.padding(16)
            }
            .navigationTitle("Add to Community Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) } }
        }
    }
}
