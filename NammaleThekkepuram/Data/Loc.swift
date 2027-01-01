import Foundation
import CoreLocation
import Combine

/// 2.0.4 current-location finder (Home location chip + prayer times). Port of util/Loc.kt.
/// - Coarse location only (reduced accuracy is fine), read on demand while the app is open. No background location.
/// - The fix is kept in UserDefaults on this device. It is never written to Firestore or sent anywhere.
/// - The profile emirate in Firestore is NOT changed, so post targeting stays as the member set it.
/// - Effective place: manual choice -> auto fix (inside the UAE) -> place picked earlier -> profile emirate -> Dubai.
@MainActor
final class Loc: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = Loc()
    private static let REFRESH_MS: Int64 = 30 * 60_000   // 3.0.0: 30 minutes (was 3 hours)
    /// a fix further than this from every UAE place (e.g. the member is in Kerala) is ignored
    private static let MAX_KM = 150.0

    /// the effective place; SwiftUI views observe it
    @Published private(set) var place: Emirate = Loc.current() {
        didSet { V280Emirate.placeChanged() }   // 2.8.0: re-follow the emirate topics when the emirate changes
    }

    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<CLLocation?, Never>] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    nonisolated static var isAuto: Bool { Graph.local.locMode != "manual" }

    var hasPermission: Bool {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return true
        default: return false
        }
    }
    var canAsk: Bool { manager.authorizationStatus == .notDetermined }

    /// nearest of the 8 prayer places, with the distance in km
    nonisolated static func nearest(_ lat: Double, _ lng: Double) -> (Emirate, Double) {
        PRAYER_PLACES.map { ($0, Geo.km(lat, lng, $0.lat, $0.lng)) }.min { $0.1 < $1.1 }!
    }

    /// The auto fix as a place (named after the nearest emirate / Al Ain, real coordinates), or nil.
    nonisolated static func autoPlace() -> Emirate? {
        let l = Graph.local
        let lat = l.autoLat, lng = l.autoLng
        if lat.isNaN || lng.isNaN { return nil }
        let near = PRAYER_PLACES.first { $0.code == l.autoPlace } ?? nearest(lat, lng).0
        return Emirate(code: near.code, name: near.name, nameMl: near.nameMl, lat: lat, lng: lng)
    }

    /// The place used by the Home chip, the Prayer screen and background prayer alerts.
    nonisolated static func current() -> Emirate {
        let l = Graph.local
        let manual = PRAYER_PLACES.first { $0.code == l.prayerPlace }
        if !isAuto, let m = manual { return m }
        if let a = autoPlace() { return a }
        return manual
            ?? PRAYER_PLACES.first { $0.code == l.prayerPlaceResolved }
            ?? EMIRATES.first { $0.code == l.emirate }
            ?? PRAYER_PLACES[2]
    }

    func setManual(_ code: String) {
        Graph.local.prayerPlace = code
        Graph.local.locMode = "manual"
        place = Loc.current()
    }

    func setAuto() {
        Graph.local.locMode = "auto"
        place = Loc.current()
    }

    func bump() { place = Loc.current() }

    /// Asks for location once (only in auto mode), then reads a fix. Called when the main app opens.
    func maybeAsk() async {
        if hasPermission { if await refresh() { await PrayerAlerts.reschedule() }; return }
        if !Graph.local.locAsked && Loc.isAuto && canAsk {
            Graph.local.locAsked = true
            if await refresh(force: true) { await PrayerAlerts.reschedule() }
        }
    }

    /// Picks auto mode: asks for location if needed, then reads a fresh fix.
    func useAuto() {
        setAuto()
        if !hasPermission && !canAsk {
            Toast.show("Location permission was not given. You can pick your emirate instead.")
            return
        }
        Task {
            let ok = await refresh(force: true)
            if !ok && Loc.autoPlace() == nil { Toast.show("Location not available. Using your saved place for now.") }
            await PrayerAlerts.reschedule()
        }
    }

    /// Reads a coarse fix when permitted (asking if not yet decided) and due (or `force`). True when a new UAE fix was stored.
    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        let l = Graph.local
        if !force && nowMs() - l.autoAtMs < Loc.REFRESH_MS && !l.autoLat.isNaN { return false }
        guard let loc = await oneFix() else { return false }
        let (near, km) = Loc.nearest(loc.coordinate.latitude, loc.coordinate.longitude)
        l.autoAtMs = nowMs()
        if km > Loc.MAX_KM { bump(); return false }        // outside the UAE: keep the previous place
        l.autoLat = loc.coordinate.latitude; l.autoLng = loc.coordinate.longitude; l.autoPlace = near.code
        bump()
        return true
    }

    private func oneFix() async -> CLLocation? {
        switch manager.authorizationStatus {
        case .denied, .restricted: return nil
        default: break
        }
        return await withCheckedContinuation { c in
            waiting.append(c)
            if waiting.count > 1 { return }
            if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
            else { manager.requestLocation() }
        }
    }

    private func finish(_ l: CLLocation?) {
        let w = waiting; waiting = []
        w.forEach { $0.resume(returning: l) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in
            guard !self.waiting.isEmpty else { return }
            switch m.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: m.requestLocation()
            case .denied, .restricted: self.finish(nil)
            default: break
            }
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.finish(locations.last) }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}
