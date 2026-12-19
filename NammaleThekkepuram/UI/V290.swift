import SwiftUI
import UIKit

/// Gentle Sulaimani & Kozhikode Halwa rain overlay (triggered silently by 7 taps on the Home logo).
struct SulaimaniHalwaOverlay: View {
    let onDismiss: () -> Void
    @State private var fall = false
    private let items = ["☕", "🍬", "☕", "🍬", "☕", "🍬", "☕", "🍬"]

    var body: some View {
        ZStack {
            Color(argb: 0x6620025A).ignoresSafeArea().onTapGesture(perform: onDismiss)
            GeometryReader { g in
                ForEach(0..<items.count, id: \.self) { i in
                    let x = g.size.width * (0.12 + Double(i % 4) * 0.24 + (i >= 4 ? 0.06 : 0))
                    Text(items[i]).font(.system(size: 26))
                        .position(x: x, y: fall ? g.size.height + 30 : -40 - CGFloat(i * 28))
                        .animation(.linear(duration: 2.5).delay(Double(i) * 0.08), value: fall)
                }
            }.allowsHitTesting(false)
            NtCard {
                VStack(spacing: 6) {
                    Text("☕  🍬").font(.system(size: 24))
                    Text("Kozhikode to UAE — Nammale Thekkepuram!")
                        .font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
                        .multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity)
            }.padding(.horizontal, 24)
        }
        .onAppear {
            fall = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { onDismiss() }
        }
    }
}

/// Tiny plane flying DXB -> CCJ banner (triggered silently by long-pressing the AED -> INR rate chip).
struct DxbToCcjPlaneBanner: View {
    let onDismiss: () -> Void
    @State private var flown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("DXB").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                GeometryReader { g in
                    Text("✈️").font(.system(size: 15))
                        .offset(x: flown ? max(0, g.size.width - 24) : 0)
                        .animation(.linear(duration: 2.1), value: flown)
                }.frame(height: 18)
                Text("CCJ · 2,670 km").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            }
            Text("Next trip home soon, InshaAllah.").font(.system(size: 12)).foregroundColor(.white.opacity(0.92))
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(LinearGradient(colors: [.indigo, .violet], startPoint: .leading, endPoint: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal, 12)
        .onTapGesture(perform: onDismiss)
        .onAppear {
            flown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { onDismiss() }
        }
    }
}

/// Malabar dinner wheel modal (triggered silently by shaking the phone on Home).
struct MalabarDinnerSheet: View {
    let onDismiss: () -> Void
    @State private var idx: Int = Int.random(in: 0..<SurprisesLogic290.malabarDishes.count)

    var body: some View {
        let dish = SurprisesLogic290.malabarDishes[idx]
        VStack(spacing: 14) {
            Text("What to eat tonight?").font(.system(size: 19, weight: .bold)).foregroundColor(.indigo)
            VStack(spacing: 6) {
                Text(dish.emoji).font(.system(size: 38))
                Text(dish.name).font(.system(size: 17, weight: .bold)).foregroundColor(.indigo).multilineTextAlignment(.center)
                Text(dish.note).font(.system(size: 12)).foregroundColor(.muted).multilineTextAlignment(.center)
            }
            .padding(16).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color(argb: 0xFFF5F1FC)))
            HStack(spacing: 10) {
                Pill(text: "Spin again", filled: true, expand: true) {
                    var next = Int.random(in: 0..<SurprisesLogic290.malabarDishes.count)
                    if next == idx { next = (idx + 1) % SurprisesLogic290.malabarDishes.count }
                    idx = next
                }
                Pill(text: "Close", filled: false, expand: true, onClick: onDismiss)
            }
        }
        .padding(20)
        .presentationDetents([.height(290)])
    }
}

/// Subtle Kozhikode / Kuttichira heritage memory card (shown when searching "Thekkepuram" or "Kuttichira").
struct HeritageMemoryCard: View {
    let query: String
    @State private var seed = Int(Date().timeIntervalSince1970)
    var body: some View {
        NtCard {
            HStack(spacing: 6) {
                TagChip("Heritage", bg: Color(argb: 0xFFFDD95E).opacity(0.45))
                Text("Old Kuttichira & Thekkepuram").font(.system(size: 14, weight: .bold)).foregroundColor(.indigo)
            }
            Text(SurprisesLogic290.heritageFact(for: query, seed: seed))
                .font(.system(size: 13)).foregroundColor(.ink)
        }
    }
}

/// Gentle plain-language adaptive tip card (no toggles, no technical wording).
struct AdaptiveTipCard: View {
    let tip: AdaptiveTip290
    var body: some View {
        NtCard {
            TagChip(tip.tag, bg: .lavenderChip)
            Text(tip.title).font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
            Text(tip.body).font(.system(size: 13)).foregroundColor(.ink)
        }
    }
}

// MARK: - Device Shake Notification Helper (Home only)
extension UIDevice {
    static let deviceDidShakeNotification = Notification.Name("nammaleDeviceDidShake290")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: UIDevice.deviceDidShakeNotification, object: nil)
        }
    }
}

struct DeviceShakeModifier: ViewModifier {
    let action: () -> Void
    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: UIDevice.deviceDidShakeNotification)) { _ in action() }
    }
}

extension View {
    func onDeviceShake(perform action: @escaping () -> Void) -> some View {
        self.modifier(DeviceShakeModifier(action: action))
    }
}
