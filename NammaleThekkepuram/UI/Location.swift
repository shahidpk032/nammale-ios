import SwiftUI

// Port of ui/Location.kt (2.0.4): current location with a manual override.

let AUTO_LABEL = "📍 Current location (auto)"

/// Manual override chooser (Home chip). Same options as the Prayer screen dropdown.
private struct PlaceChooser: ViewModifier {
    @Binding var isPresented: Bool
    @ObservedObject private var loc = Loc.shared
    func body(content: Content) -> some View {
        content.confirmationDialog("Your location", isPresented: $isPresented, titleVisibility: .visible) {
            ForEach([AUTO_LABEL] + PRAYER_PLACES.map { $0.name }, id: \.self) { label in
                let on = label == AUTO_LABEL ? Loc.isAuto : (!Loc.isAuto && loc.place.name == label)
                Button(on ? "✓ \(label)" : label) {
                    if label == AUTO_LABEL { loc.useAuto() }
                    else if let p = PRAYER_PLACES.first(where: { $0.name == label }) {
                        loc.setManual(p.code); Task { await PrayerAlerts.reschedule() }
                    }
                }
            }
            Button("Close", role: .cancel) {}
        } message: {
            Text("Used for the location shown on Home and for prayer times. It stays on this phone.")
        }
    }
}

extension View {
    func placeChooser(isPresented: Binding<Bool>) -> some View { modifier(PlaceChooser(isPresented: isPresented)) }
}
