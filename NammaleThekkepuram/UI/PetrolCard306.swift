import SwiftUI
import UIKit

// 3.0.6: Redesigned shareable UAE Petrol Prices card (Super 98, Special 95, E-Plus 91, Diesel,
// month-over-month change, effective month, FCB Dubai footer, Share on WhatsApp & Save as Image).

private func petrolMonthLabel306(_ ms: Int64) -> String {
    let df = DateFormatter()
    df.dateFormat = "MMMM yyyy"
    df.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
    return df.string(from: ms > 0 ? Date(timeIntervalSince1970: Double(ms) / 1000.0) : Date())
}

struct PetrolShareCardView306: View {
    let rate: Rate?

    private var s98: Double { rate?.values["super98"] ?? 0 }
    private var s95: Double { rate?.values["special95"] ?? rate?.value ?? 0 }
    private var e91: Double { rate?.values["eplus91"] ?? 0 }
    private var diesel: Double { rate?.values["diesel"] ?? 0 }
    private var change: Double { rate?.change ?? 0 }
    private var monthText: String { petrolMonthLabel306(rate?.updatedAt ?? 0) }

    var body: some View {
        VStack(spacing: 0) {
            // Deep purple glossy header
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("UAE PETROL PRICES")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(Color(argb: 0xFFFDD95E))
                    Spacer()
                    Text(monthText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                }
                Text("Fuel Rates (AED / Litre)")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
                HStack(spacing: 6) {
                    let badgeBg: Color = change > 0 ? Color(argb: 0xFFFFE4E6) : change < 0 ? Color(argb: 0xFFDCFCE7) : Color.white.opacity(0.18)
                    let badgeFg: Color = change > 0 ? Color(argb: 0xFF9F1239) : change < 0 ? Color(argb: 0xFF166534) : .white
                    let badgeText: String = change > 0 ? "▲ +\(fmt2(abs(change))) AED vs last month"
                        : change < 0 ? "▼ -\(fmt2(abs(change))) AED vs last month"
                        : "— Unchanged vs last month"
                    Text(badgeText)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(badgeFg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(badgeBg))
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                LinearGradient(
                    colors: [Color(argb: 0xFF3E187C), Color(argb: 0xFF6B32C3)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 2x2 Fuel grid
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    fuelCell("Super 98", value: s98, accent: Color(argb: 0xFF6B32C3))
                    fuelCell("Special 95", value: s95, accent: Color(argb: 0xFF0E7490))
                }
                HStack(spacing: 10) {
                    fuelCell("E-Plus 91", value: e91, accent: Color(argb: 0xFF15803D))
                    fuelCell("Diesel", value: diesel, accent: Color(argb: 0xFFB45309))
                }
            }
            .padding(16)
            .background(Color.white)

            // Branded footer
            HStack {
                Text("NAMMALE THEKKEPURAM")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color(argb: 0xFF3E187C))
                Text("·")
                    .foregroundColor(.gray)
                Text("An initiative by FCB Dubai")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(argb: 0xFF5A5270))
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(argb: 0xFFF5F1FC))
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(argb: 0xFFE2D8F5), lineWidth: 1))
    }

    private func fuelCell(_ label: String, value: Double, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 8, height: 8)
                Text(label)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Color(argb: 0xFF4B435E))
            }
            Text(value > 0 ? "AED \(fmt2(value))" : "—")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color(argb: 0xFF1B1430))
                .monospacedDigit()
            Text("per litre")
                .font(.system(size: 10.5))
                .foregroundColor(Color(argb: 0xFF7B7390))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(argb: 0xFFFAF8FF)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(argb: 0xFFECE6F8), lineWidth: 1))
    }
}

struct PetrolCardSection306: View {
    let rate: Rate?

    private func shareCaption() -> String {
        let m = petrolMonthLabel306(rate?.updatedAt ?? 0)
        let s98 = rate?.values["super98"] ?? 0
        let s95 = rate?.values["special95"] ?? rate?.value ?? 0
        let e91 = rate?.values["eplus91"] ?? 0
        let diesel = rate?.values["diesel"] ?? 0
        var lines = ["⛽ UAE Petrol Prices — \(m)"]
        if s98 > 0 { lines.append("• Super 98: AED \(fmt2(s98))/L") }
        if s95 > 0 { lines.append("• Special 95: AED \(fmt2(s95))/L") }
        if e91 > 0 { lines.append("• E-Plus 91: AED \(fmt2(e91))/L") }
        if diesel > 0 { lines.append("• Diesel: AED \(fmt2(diesel))/L") }
        lines.append("")
        lines.append("NAMMALE THEKKEPURAM · An initiative by FCB Dubai")
        return lines.joined(separator: "\n")
    }

    @MainActor
    private func renderImage() -> UIImage? {
        if #available(iOS 16.0, *) {
            let renderer = ImageRenderer(content: PetrolShareCardView306(rate: rate).frame(width: 360).padding(12).background(Color.white))
            renderer.scale = 3.0
            return renderer.uiImage
        }
        return nil
    }

    @MainActor
    private func shareOnWhatsApp() {
        let caption = shareCaption()
        if let img = renderImage(),
           let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
            var top = root
            while let p = top.presentedViewController { top = p }
            let vc = UIActivityViewController(activityItems: [img, caption], applicationActivities: nil)
            if let pop = vc.popoverPresentationController {
                pop.sourceView = top.view
                pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            }
            top.present(vc, animated: true)
            return
        }
        Outbound.whatsApp("", caption)
    }

    @MainActor
    private func saveAsImage() {
        guard let img = renderImage() else {
            Toast.show("Could not render image")
            return
        }
        UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
        Toast.show("Saved to Photos")
    }

    var body: some View {
        VStack(spacing: Compact.gap) {
            PetrolShareCardView306(rate: rate)
            HStack(spacing: Compact.gap) {
                PrimaryButton("Share on WhatsApp") { shareOnWhatsApp() }
                SecondaryButton("Save as Image") { saveAsImage() }
            }
        }
    }
}
