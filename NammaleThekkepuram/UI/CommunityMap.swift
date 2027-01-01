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
    let exactLat = b.lat
    let exactLng = b.lng
    let hay = (b.area + " " + emirateName(b.emirate)).lowercased()
    let found = uaeAreaCoords.first { hay.contains($0.0) }
    let base = found.map { ($0.1, $0.2) } ?? emirateFallback(b.emirate)
    var h = 0
    for c in (b.uid + b.businessName).unicodeScalars { h = (h &* 31 &+ Int(c.value)) & 0x7fffffff }
    let dLat = exactLat == nil ? Double((h % 19) - 9) * 0.0014 : 0
    let dLng = exactLng == nil ? Double(((h / 19) % 19) - 9) * 0.0014 : 0
    let finalLat = exactLat ?? (base.0 + dLat)
    let finalLng = exactLng ?? (base.1 + dLng)
    return MapPinItem(
        id: "biz_" + b.uid,
        kind: "business",
        title: b.businessName.ifBlank("Member Business"),
        description: b.businessType.ifBlank("Member business"),
        area: [b.area, emirateName(b.emirate)].filter { !$0.isBlank }.joined(separator: ", "),
        emirate: b.emirate,
        category: b.businessType.ifBlank("Our Business"),
        icon: "🏢",
        lat: finalLat,
        lng: finalLng,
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
    html,body,#map{margin:0;padding:0;width:100%;height:100%;background:#eef2f7;font-family:-apple-system,Roboto,sans-serif}
    .nt-ico{background:transparent;border:none}
    .nt-dot{position:absolute;left:0;top:0;width:36px;height:36px;border-radius:50%;border:2.5px solid #fff;box-sizing:border-box;box-shadow:0 3px 8px rgba(0,0,0,.32);display:flex;align-items:center;justify-content:center;transform:translate(-50%,-50%);transition:transform .15s ease}
    .nt-biz{background:#5B21B6}.nt-trf{background:#DC2626}.nt-spt{background:#059669}
    .nt-dot.nt-sel{transform:translate(-50%,-50%) scale(1.18);box-shadow:0 0 0 4px #fff,0 0 0 9px rgba(91,33,182,.38),0 4px 10px rgba(0,0,0,.35)}
    .nt-trf.nt-sel{box-shadow:0 0 0 4px #fff,0 0 0 9px rgba(220,38,38,.38),0 4px 10px rgba(0,0,0,.35)}
    .nt-spt.nt-sel{box-shadow:0 0 0 4px #fff,0 0 0 9px rgba(5,150,105,.38),0 4px 10px rgba(0,0,0,.35)}
    .nt-cluster{position:absolute;left:0;top:0;border-radius:50%;background:#5B21B6;color:#fff;font-weight:800;font-size:15px;border:2.5px solid #fff;box-sizing:border-box;box-shadow:0 0 0 5px rgba(91,33,182,.22),0 3px 8px rgba(0,0,0,.28);display:flex;align-items:center;justify-content:center;transform:translate(-50%,-50%)}
    .nt-sel-cluster{box-shadow:0 0 0 5px rgba(91,33,182,.45),0 3px 8px rgba(0,0,0,.28)}
    .nt-cdot{position:absolute;top:-3px;right:-3px;width:11px;height:11px;border-radius:50%;background:#DC2626;border:2px solid #fff;box-sizing:content-box}
    </style></head><body><div id="map"></div><script>
    function notifySelect(id){ window.webkit && window.webkit.messageHandlers.nammaleMap.postMessage({ type: 'select', id: id }); }
    function notifyTap(lat, lng){ window.webkit && window.webkit.messageHandlers.nammaleMap.postMessage({ type: 'tap', lat: lat, lng: lng }); }
    var map = L.map('map', { zoomControl: false }).setView([25.252, 55.310], 11);
    L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 18, attribution: '&copy; OpenStreetMap' }).addTo(map);
    var layer = L.layerGroup().addTo(map);
    var currentPins = [];
    var selectedId = null;
    var forcedSpider = {};
    var spiderZoom = null;
    var CLUSTER_PX = 44;
    var SVG_BIZ = '<svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true"><path fill="#fff" d="M4 21V4.8c0-.4.3-.8.8-.8h8.4c.4 0 .8.4.8.8V9h5.2c.4 0 .8.3.8.8V21h-5v-3.2h-2V21H4zm2.6-13.2h2v-2h-2v2zm4 0h2v-2h-2v2zm-4 4h2v-2h-2v2zm4 0h2v-2h-2v2zm-4 4h2v-2h-2v2zm4 0h2v-2h-2v2zm5.4 0h2v-2h-2v2zm0-4h2v-2h-2v2z"/></svg>';
    var SVG_TRF = '<svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true"><path fill="#fff" d="M12 3.1 22.4 20.6c.3.5-.1 1.1-.7 1.1H2.3c-.6 0-1-.6-.7-1.1L12 3.1zm-1 6.2v5.2c0 .6.4 1 1 1s1-.4 1-1V9.3c0-.6-.4-1-1-1s-1 .4-1 1zm1 9.3a1.2 1.2 0 1 0 0-2.4 1.2 1.2 0 0 0 0 2.4z"/></svg>';
    var SVG_SPT = '<svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true"><path fill="#fff" d="M12 2.2a6.9 6.9 0 0 0-6.9 6.9c0 5.1 6.1 12 6.4 12.3.3.3.7.3 1 0 .3-.3 6.4-7.2 6.4-12.3A6.9 6.9 0 0 0 12 2.2zm0 9.6a2.7 2.7 0 1 1 0-5.4 2.7 2.7 0 0 1 0 5.4z"/></svg>';
    function kindClass(k){ return k === 'traffic' ? 'nt-trf' : (k === 'spot' ? 'nt-spt' : 'nt-biz'); }
    function kindSvg(k){ return k === 'traffic' ? SVG_TRF : (k === 'spot' ? SVG_SPT : SVG_BIZ); }
    function dist(a, b){ var dx = a.x - b.x, dy = a.y - b.y; return Math.sqrt(dx * dx + dy * dy); }
    function groupKey(g){ return g.map(function(it){ return String(it.p.id); }).sort().join('|'); }
    function diameter(g){ var d = 0; for (var i = 0; i < g.length; i++) for (var j = i + 1; j < g.length; j++) d = Math.max(d, dist(g[i], g[j])); return d; }
    function buildGroups(){
      var items = [];
      currentPins.forEach(function(p){
    var lat = Number(p.lat), lng = Number(p.lng);
    if (!isFinite(lat) || !isFinite(lng)) return;
    var pt = map.latLngToLayerPoint(L.latLng(lat, lng));
    items.push({ p: p, x: pt.x, y: pt.y });
      });
      var used = [], groups = [];
      for (var i = 0; i < items.length; i++) {
    if (used[i]) continue;
    var g = [items[i]]; used[i] = true;
    var grew = true;
    while (grew) {
      grew = false;
      for (var j = 0; j < items.length; j++) {
        if (used[j]) continue;
        for (var k = 0; k < g.length; k++) {
          if (dist(items[j], g[k]) <= CLUSTER_PX) { used[j] = true; g.push(items[j]); grew = true; break; }
        }
      }
    }
    groups.push(g);
      }
      return groups;
    }
    function shouldSpider(g){
      if (g.length < 2) return false;
      var z = map.getZoom();
      if (forcedSpider[groupKey(g)]) return true;
      if (z >= 16 && diameter(g) < 50) return true;
      if (z >= 17.5) return true;
      return false;
    }
    function addPinMarker(it, latlng, spidered){
      var p = it.p;
      var sel = selectedId !== null && String(p.id) === String(selectedId);
      var html = '<div class="nt-dot ' + kindClass(p.kind) + (sel ? ' nt-sel' : '') + (spidered ? ' nt-spider' : '') + '">' + kindSvg(p.kind) + '</div>';
      var icon = L.divIcon({ className: 'nt-ico', html: html, iconSize: [0, 0], iconAnchor: [0, 0] });
      var m = L.marker(latlng, { icon: icon, zIndexOffset: sel ? 1000 : (p.kind === 'traffic' ? 200 : 0), keyboard: false }).addTo(layer);
      m.on('click', function(){ selectedId = String(p.id); drawPins(); notifySelect(String(p.id)); });
    }
    function addClusterMarker(g){
      var cx = 0, cy = 0, hasTraffic = false;
      g.forEach(function(it){ cx += it.x; cy += it.y; if (it.p.kind === 'traffic') hasTraffic = true; });
      cx /= g.length; cy /= g.length;
      var ll = map.layerPointToLatLng(L.point(cx, cy));
      var hasSel = selectedId !== null && g.some(function(it){ return String(it.p.id) === String(selectedId); });
      var size = g.length >= 25 ? 46 : (g.length >= 10 ? 42 : 38);
      var html = '<div class="nt-cluster' + (hasSel ? ' nt-sel-cluster' : '') + '" style="width:' + size + 'px;height:' + size + 'px">' + g.length + (hasTraffic ? '<span class="nt-cdot"></span>' : '') + '</div>';
      var icon = L.divIcon({ className: 'nt-ico', html: html, iconSize: [0, 0], iconAnchor: [0, 0] });
      var m = L.marker(ll, { icon: icon, zIndexOffset: 400, keyboard: false }).addTo(layer);
      m.on('click', function(){ onClusterTap(g); });
    }
    function onClusterTap(g){
      var z = map.getZoom();
      var b = L.latLngBounds(g.map(function(it){ return [Number(it.p.lat), Number(it.p.lng)]; }));
      if (z >= 16 || diameter(g) < 3) {
    if (z >= 16) { forcedSpider[groupKey(g)] = true; spiderZoom = z; drawPins(); return; }
    map.setView(b.getCenter(), Math.min(z + 2, 17), { animate: true });
    return;
      }
      var before = z;
      map.fitBounds(b, { padding: [50, 50], maxZoom: 16, animate: true });
      setTimeout(function(){ if (Math.abs(map.getZoom() - before) < 0.01 && map.getZoom() >= 15) { forcedSpider[groupKey(g)] = true; spiderZoom = map.getZoom(); drawPins(); } }, 450);
    }
    function drawPins(){
      layer.clearLayers();
      var groups = buildGroups();
      groups.forEach(function(g){
    if (g.length === 1) { addPinMarker(g[0], [Number(g[0].p.lat), Number(g[0].p.lng)], false); return; }
    if (shouldSpider(g)) {
      var cx = 0, cy = 0;
      g.forEach(function(it){ cx += it.x; cy += it.y; });
      cx /= g.length; cy /= g.length;
      var n = g.length;
      var radius = Math.max(34, (n * 44) / (2 * Math.PI));
      var legs = [];
      g.forEach(function(it, idx){
        var ang = -Math.PI / 2 + (2 * Math.PI * idx) / n;
        var x = cx + radius * Math.cos(ang), y = cy + radius * Math.sin(ang);
        var ll = map.layerPointToLatLng(L.point(x, y));
        legs.push([ll.lat, ll.lng]);
        addPinMarker(it, ll, true);
      });
      var c = map.layerPointToLatLng(L.point(cx, cy));
      legs.forEach(function(e){ L.polyline([[c.lat, c.lng], e], { color: '#5B21B6', weight: 1.5, opacity: 0.45, interactive: false }).addTo(layer); });
      L.circleMarker(c, { radius: 3.5, color: '#fff', weight: 1.5, fillColor: '#5B21B6', fillOpacity: 1, interactive: false }).addTo(layer);
      return;
    }
    addClusterMarker(g);
      });
    }
    function renderPins(list){
      currentPins = (list || []).filter(function(p){ return p && p.id !== undefined; });
      forcedSpider = {};
      var bounds = currentPins.map(function(p){ return [Number(p.lat), Number(p.lng)]; }).filter(function(b){ return isFinite(b[0]) && isFinite(b[1]); });
      if (bounds.length === 1) map.setView(bounds[0], 13, { animate: false });
      else if (bounds.length > 1) map.fitBounds(bounds, { padding: [36, 36], maxZoom: 13, animate: false });
      drawPins();
    }
    function setSelected(id){
      selectedId = (id === null || id === undefined || id === '') ? null : String(id);
      if (selectedId) {
        var hit = currentPins.find(function(p){ return String(p.id) === selectedId; });
        if (hit && isFinite(Number(hit.lat)) && isFinite(Number(hit.lng))) {
          map.flyTo([Number(hit.lat), Number(hit.lng)], Math.max(map.getZoom(), 15), { duration: 0.45 });
        }
      }
      drawPins();
    }
    map.on('zoomend moveend', function(){
      if (spiderZoom !== null && Math.abs(map.getZoom() - spiderZoom) > 0.01) { forcedSpider = {}; spiderZoom = null; }
      drawPins();
    });
    map.on('click', function(e){ notifyTap(e.latlng.lat, e.latlng.lng); });
    renderPins(\(pinsJson));
    </script></body></html>
    """
}

private struct LeafletMapView: UIViewRepresentable {
    let pinsJson: String
    let selectedId: String?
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
        wv.scrollView.showsVerticalScrollIndicator = false
        wv.scrollView.showsHorizontalScrollIndicator = false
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
        if context.coordinator.lastSelected != selectedId || !context.coordinator.selectedSynced {
            context.coordinator.lastSelected = selectedId
            context.coordinator.selectedSynced = true
            let arg: String
            if let sid = selectedId, let d = try? JSONSerialization.data(withJSONObject: [sid]), let js = String(data: d, encoding: .utf8) {
                arg = String(js.dropFirst().dropLast())
            } else {
                arg = "null"
            }
            wv.evaluateJavaScript("if(typeof setSelected==='function')setSelected(\(arg));", completionHandler: nil)
        }
    }

    final class Coord: NSObject, WKScriptMessageHandler {
        var onSelect: (String) -> Void
        var onTap: (Double, Double) -> Void
        var lastJson = ""
        var lastSelected: String? = nil
        var selectedSynced = false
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
    @State private var bizSearch = ""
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
        VStack(alignment: .leading, spacing: Compact.gap) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(8)) {
                    mapChip("All (\(allPins.count))", active: filter == "all", accent: Color(argb: 0xFF5B21B6)) { filter = "all" }
                    mapChip("• Businesses (\(bizPins.count))", active: filter == "business", accent: Color(argb: 0xFF5B21B6)) { filter = "business" }
                    mapChip("• Traffic (\(trafficPins.count))", active: filter == "traffic", accent: Color(argb: 0xFFDC2626)) { filter = "traffic" }
                    mapChip("• Spots (\(spotPins.count))", active: filter == "spot", accent: Color(argb: 0xFF0F766E)) { filter = "spot" }
                }
            }

            if let top = trafficPins.first {
                VStack(alignment: .leading, spacing: fit(8)) {
                    HStack(spacing: Compact.gap) {
                        Text("⚠️").font(.nt(size: 18))
                            .frame(width: fit(36), height: fit(36))
                            .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color(argb: 0xFFFEF3C7)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text([top.title, top.area].filter { !$0.isBlank }.joined(separator: " · "))
                                .font(.nt(size: 13, weight: .bold)).foregroundColor(.ink).lineLimit(1)
                            Text(mapPinnedAgoLabel(top.createdAt) + " · " + mapRemainingLabel(top.expiresAt))
                                .font(.nt(size: 11)).foregroundColor(.muted)
                        }
                        Spacer()
                    }
                    HStack(spacing: fit(8)) {
                        Button("Still there") {
                            Task {
                                _ = await CommunityMapApi.vote(id: top.id, action: "still_there")
                                Toast.show("Thanks! Traffic warning extended.")
                                reload()
                            }
                        }
                        .font(.nt(size: 12, weight: .semibold)).foregroundColor(Color(argb: 0xFFB91C1C))
                        .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                        .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color(argb: 0xFFFEE2E2)))
                        Button("Cleared") {
                            Task {
                                _ = await CommunityMapApi.vote(id: top.id, action: "cleared")
                                if selected?.id == top.id { selected = nil }
                                Toast.show("Marked as cleared.")
                                reload()
                            }
                        }
                        .font(.nt(size: 12, weight: .semibold)).foregroundColor(Color(argb: 0xFF15803D))
                        .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                        .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color(argb: 0xFFDCFCE7)))
                    }
                }
                .padding(fit(12))
                .background(RoundedRectangle(cornerRadius: fit(16)).fill(Color.cardBg).overlay(RoundedRectangle(cornerRadius: fit(16)).stroke(Color(argb: 0xFFFECACA), lineWidth: 1)))
            }

            ZStack(alignment: .bottomLeading) {
                LeafletMapView(
                    pinsJson: pinsJson,
                    selectedId: selected?.id,
                    onSelect: { id in selected = allPins.first { $0.id == id } },
                    onTap: { lat, lng in tappedCoords = (lat, lng) }
                )
                .frame(height: fit(390))
                .clipShape(RoundedRectangle(cornerRadius: Corner.card))
                .overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(Color.line, lineWidth: 1))

                if loading {
                    ProgressView().tint(.accentText).frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Button(action: { showAdd = true }) {
                    Text("+ Pin / Report")
                        .font(.nt(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, Compact.card).padding(.vertical, fit(8))
                        .background(Capsule().fill(Color(argb: 0xFF5B21B6)).shadow(radius: 4))
                }
                .padding(fit(12))
            }

            if let pin = selected {
                NtCard {
                    HStack(spacing: fit(8)) {
                        let badge: (String, Color) = pin.kind == "traffic"
                            ? ("Traffic Warning", Color(argb: 0xFFFEE2E2))
                            : (pin.kind == "spot" ? (pin.category.ifBlank("Member Spot"), Color(argb: 0xFFCCFBF1)) : ("Our Business", .lavenderChip))
                        TagChip(badge.0, bg: badge.1)
                        if pin.kind == "traffic" && pin.expiresAt > 0 {
                            Text(mapRemainingLabel(pin.expiresAt)).font(.nt(size: 11)).foregroundColor(.muted)
                        }
                        Spacer()
                        Button("✕") { selected = nil }.foregroundColor(.muted)
                    }
                    Text(pin.title).font(.nt(size: 17, weight: .bold)).foregroundColor(.ink)
                    let sub = [pin.area, pin.byName.isBlank ? "" : (pin.kind == "business" ? "Run by \(pin.byName)" : "Pinned by \(pin.byName)")]
                        .filter { !$0.isBlank }.joined(separator: " · ")
                    if !sub.isBlank { Text(sub).font(.nt(size: 12)).foregroundColor(.muted) }
                    if !pin.description.isBlank {
                        Text(pin.description).font(.nt(size: 13)).foregroundColor(.ink)
                            .padding(fit(10)).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color(argb: 0xFFF8FAFC)))
                    }
                    if pin.kind == "business" {
                        HStack(spacing: fit(6)) {
                            if let b = pin.business {
                                Pill(text: "Call", icon: "phone", filled: false, expand: false, compact: true) { onCallBusiness(b) }.fixedSize(horizontal: true, vertical: false)
                                Pill(text: "WhatsApp", icon: "paperplane", filled: false, expand: true, compact: true) { onWhatsAppBusiness(b) }.layoutPriority(1)
                            }
                            Pill(text: "Directions", icon: "location.fill", filled: true, expand: false, compact: true) {
                                Outbound.openMaps(pin.lat, pin.lng, label: pin.title)
                            }.fixedSize(horizontal: true, vertical: false)
                        }
                    } else if pin.kind == "traffic" {
                        HStack(spacing: fit(8)) {
                            Pill(text: "Still there", filled: false, expand: true) {
                                Task { _ = await CommunityMapApi.vote(id: pin.id, action: "still_there"); Toast.show("Traffic warning extended."); reload() }
                            }
                            Pill(text: "Cleared", filled: true, expand: true) {
                                Task { _ = await CommunityMapApi.vote(id: pin.id, action: "cleared"); selected = nil; Toast.show("Marked as cleared."); reload() }
                            }
                        }
                    } else {
                        HStack(spacing: fit(8)) {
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
            // 3.0.0: Search bar + all businesses below the map; tapping zooms to the pin & opens its detail card
            let listedBizPins = allPins.filter { $0.kind == "business" }.filter { p in
                bizSearch.isBlank || [p.title, p.category, p.area, p.byName].contains { $0.localizedCaseInsensitiveContains(bizSearch.trimmed) }
            }
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading("Our Businesses on Map (\(listedBizPins.count))")
                Field("Search businesses by name, type or area", $bizSearch)
                if listedBizPins.isEmpty {
                    Note("No businesses match your search.")
                } else {
                    LazyVStack(spacing: fit(8)) {
                        ForEach(listedBizPins) { bp in
                            let isSel = selected?.id == bp.id
                            Button {
                                selected = bp
                            } label: {
                                HStack(spacing: Compact.gap) {
                                    Text("🏢").font(.system(size: fit(20)))
                                        .frame(width: fit(38), height: fit(38))
                                        .background(RoundedRectangle(cornerRadius: fit(10)).fill(isSel ? Color.indigo : Color.lavenderChip))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(bp.title).font(.nt(size: 14.5, weight: .bold)).foregroundColor(.ink).lineLimit(1)
                                        Text([bp.category, bp.area].filter { !$0.isBlank }.joined(separator: " · "))
                                            .font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "mappin.and.ellipse")
                                        .font(.system(size: fit(14), weight: .semibold))
                                        .foregroundColor(isSel ? .brandText : .accentText)
                                }
                                .padding(fit(10))
                                .background(RoundedRectangle(cornerRadius: fit(14)).fill(isSel ? Color.lavenderChip.opacity(0.45) : Color.white))
                                .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(isSel ? Color.indigo : Color.line, lineWidth: isSel ? 1.5 : 1))
                            }
                            .buttonStyle(.plain)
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
                .font(.nt(size: 12, weight: .semibold))
                .foregroundColor(active ? .white : accent)
                .padding(.horizontal, fit(12)).padding(.vertical, fit(7))
                .background(Capsule().fill(active ? accent : Color.cardBg)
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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    PillTabs(labels: ["Traffic warning", "Interesting spot"], index: tab) { tab = $0 }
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
                    if let e = err { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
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
                }.padding(Compact.card)
            }
            .navigationTitle("Add to Community Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) } }
        }
    }
}
