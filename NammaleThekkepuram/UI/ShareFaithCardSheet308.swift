import SwiftUI
import UIKit
import Photos

// =====================================================================================
// 3.0.8: Hadith & Quran WhatsApp Share Card Studio
// Supports English / മലയാളം / Both, WhatsApp Status (9:16, 1080x1920) & Square (1:1, 1080x1080),
// 4 auto-generated styles with NAMMALE THEKKEPURAM logo + "An initiative by FCB Dubai".
// =====================================================================================

struct FaithSharePayload308: Identifiable, Equatable {
    enum Kind: String {
        case quran = "HOLY QURAN"
        case hadith = "SAHIH HADITH"
    }
    let id = UUID().uuidString
    let kind: Kind
    let arabic: String
    let english: String
    let malayalam: String
    let citation: String
    var subtitle: String = ""
}

enum FaithShareLang308: String, CaseIterable, Identifiable {
    case english = "English"
    case malayalam = "മലയാളം"
    case both = "Both"
    var id: String { rawValue }
}

enum FaithShareFormat308: String, CaseIterable, Identifiable {
    case status = "WhatsApp Status (9:16)"
    case square = "Square (1:1)"
    var id: String { rawValue }
    var shortLabel: String { self == .status ? "Status 9:16" : "Square 1:1" }
    /// Logical canvas size rendered at scale = 3.0 -> 1080x1920 or 1080x1080 px
    var canvasSize: CGSize { self == .status ? CGSize(width: 360, height: 640) : CGSize(width: 360, height: 360) }
}

enum FaithShareStyle308: Int, CaseIterable, Identifiable {
    case royalPurple = 0
    case emeraldNight = 1
    case ivoryParchment = 2
    case sunsetMosque = 3

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .royalPurple: return "Royal Purple & Gold"
        case .emeraldNight: return "Emerald Night"
        case .ivoryParchment: return "Warm Ivory"
        case .sunsetMosque: return "Sunset Gold"
        }
    }

    var swatchColors: [Color] {
        switch self {
        case .royalPurple: return [Color(argb: 0xFF20025A), Color(argb: 0xFF50139E)]
        case .emeraldNight: return [Color(argb: 0xFF063B2C), Color(argb: 0xFF0F6B4E)]
        case .ivoryParchment: return [Color(argb: 0xFFFFFBF0), Color(argb: 0xFFF2E5C6)]
        case .sunsetMosque: return [Color(argb: 0xFF431C08), Color(argb: 0xFFC7731D)]
        }
    }

    var isLight: Bool { self == .ivoryParchment }

    var accentColor: Color {
        switch self {
        case .royalPurple: return Color(argb: 0xFFF2CF66)
        case .emeraldNight: return Color(argb: 0xFFEDD07A)
        case .ivoryParchment: return Color(argb: 0xFFB8862B)
        case .sunsetMosque: return Color(argb: 0xFFFFE08A)
        }
    }

    var primaryInk: Color {
        isLight ? Color(argb: 0xFF20025A) : .white
    }

    var secondaryInk: Color {
        isLight ? Color(argb: 0xFF3E3060) : Color.white.opacity(0.90)
    }

    var mutedInk: Color {
        isLight ? Color(argb: 0xFF6B5D8C) : Color.white.opacity(0.72)
    }
}

/// Subtle mosque dome & minaret silhouette for Sunset Mosque Gold style.
private struct MosqueSkyline308: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: h * 0.72))
        // Left minaret
        p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.72))
        p.addLine(to: CGPoint(x: w * 0.12, y: h * 0.25))
        p.addLine(to: CGPoint(x: w * 0.145, y: h * 0.10))
        p.addLine(to: CGPoint(x: w * 0.17, y: h * 0.25))
        p.addLine(to: CGPoint(x: w * 0.17, y: h * 0.72))
        // Small left dome
        p.addLine(to: CGPoint(x: w * 0.25, y: h * 0.72))
        p.addQuadCurve(to: CGPoint(x: w * 0.37, y: h * 0.72), control: CGPoint(x: w * 0.31, y: h * 0.42))
        // Center grand dome
        p.addQuadCurve(to: CGPoint(x: w * 0.63, y: h * 0.72), control: CGPoint(x: w * 0.50, y: h * 0.08))
        // Small right dome
        p.addQuadCurve(to: CGPoint(x: w * 0.75, y: h * 0.72), control: CGPoint(x: w * 0.69, y: h * 0.42))
        // Right minaret
        p.addLine(to: CGPoint(x: w * 0.83, y: h * 0.72))
        p.addLine(to: CGPoint(x: w * 0.83, y: h * 0.25))
        p.addLine(to: CGPoint(x: w * 0.855, y: h * 0.10))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.25))
        p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.72))
        p.addLine(to: CGPoint(x: w, y: h * 0.72))
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

/// Decorative pointed arch border for Royal Purple & Gold style.
private struct ArchBorder308: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        let archDrop: CGFloat = min(56, h * 0.12)
        p.move(to: CGPoint(x: 0, y: archDrop))
        p.addQuadCurve(to: CGPoint(x: w * 0.5, y: 0), control: CGPoint(x: w * 0.18, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: archDrop), control: CGPoint(x: w * 0.82, y: 0))
        p.addLine(to: CGPoint(x: w, y: h - 18))
        p.addQuadCurve(to: CGPoint(x: w - 18, y: h), control: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: 18, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - 18), control: CGPoint(x: 0, y: h))
        p.closeSubpath()
        return p
    }
}

/// High-resolution SwiftUI canvas rendered both for live preview and ImageRenderer export.
struct FaithShareCardCanvas308: View {
    let payload: FaithSharePayload308
    let lang: FaithShareLang308
    let format: FaithShareFormat308
    let style: FaithShareStyle308

    private var isStatus: Bool { format == .status }
    private var showEn: Bool {
        let hasEn = !payload.english.isBlank
        if lang == .english { return hasEn }
        if lang == .both { return hasEn }
        return payload.malayalam.isBlank && hasEn
    }
    private var showMl: Bool {
        let hasMl = !payload.malayalam.isBlank
        return (lang == .malayalam || lang == .both) && hasMl
    }

    var body: some View {
        let sz = format.canvasSize
        ZStack {
            backgroundLayer
            decorativeOverlay
            VStack(spacing: isStatus ? 14 : 8) {
                // Top ornamental badge
                HStack(spacing: 6) {
                    Image(systemName: payload.kind == .quran ? "book.closed.fill" : "sparkles")
                        .font(.system(size: isStatus ? 11 : 10, weight: .bold))
                    Text(payload.kind.rawValue)
                        .font(.system(size: isStatus ? 11 : 10, weight: .bold, design: .rounded))
                        .tracking(1.4)
                }
                .foregroundColor(style.accentColor)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(style.isLight ? Color(argb: 0xFF20025A).opacity(0.08) : Color.white.opacity(0.12))
                )
                .overlay(Capsule().stroke(style.accentColor.opacity(0.45), lineWidth: 0.8))

                Spacer(minLength: isStatus ? 10 : 2)

                // Arabic verse / hadith
                if !payload.arabic.isBlank {
                    Text(payload.arabic)
                        .font(.system(size: arabicSize, weight: .medium))
                        .lineSpacing(isStatus ? 8 : 5)
                        .foregroundColor(style.primaryInk)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.62)
                        .lineLimit(isStatus ? 7 : 4)
                        .environment(\.layoutDirection, .rightToLeft)
                }

                // Ornamental gold divider
                HStack(spacing: 8) {
                    Rectangle().fill(style.accentColor.opacity(0.55)).frame(width: 34, height: 1)
                    Image(systemName: "diamond.fill").font(.system(size: 6)).foregroundColor(style.accentColor)
                    Rectangle().fill(style.accentColor.opacity(0.55)).frame(width: 34, height: 1)
                }
                .padding(.vertical, isStatus ? 4 : 1)

                // Meaning text
                VStack(spacing: isStatus ? 10 : 6) {
                    if showEn {
                        Text("“\(payload.english.trimmed)”")
                            .font(.system(size: meaningSize, weight: .medium, design: .serif))
                            .lineSpacing(isStatus ? 4 : 2.5)
                            .foregroundColor(style.secondaryInk)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.62)
                            .lineLimit(isStatus ? (showMl ? 6 : 10) : (showMl ? 3 : 6))
                    }
                    if showMl {
                        Text(payload.malayalam.trimmed)
                            .font(.system(size: meaningSize - 0.5, weight: .regular))
                            .lineSpacing(isStatus ? 4 : 2.5)
                            .foregroundColor(style.secondaryInk.opacity(0.95))
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.60)
                            .lineLimit(isStatus ? (showEn ? 5 : 9) : (showEn ? 3 : 5))
                    }
                }

                // Citation pill
                if !payload.citation.isBlank {
                    Text("— \(payload.citation)")
                        .font(.system(size: isStatus ? 12 : 11, weight: .bold))
                        .foregroundColor(style.accentColor)
                        .multilineTextAlignment(.center)
                        .padding(.top, isStatus ? 4 : 1)
                }

                Spacer(minLength: isStatus ? 12 : 2)

                // Bottom brand bar with authentic NAMMALE THEKKEPURAM logo
                VStack(spacing: 4) {
                    Rectangle().fill(style.accentColor.opacity(0.28)).frame(height: 0.8)
                        .padding(.horizontal, 18)
                    HStack(spacing: 8) {
                        Image(style.isLight ? "LogoFull" : "LogoWhite")
                            .resizable()
                            .scaledToFit()
                            .frame(height: isStatus ? 26 : 22)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("NAMMALE THEKKEPURAM")
                                .font(.system(size: isStatus ? 10 : 9, weight: .bold, design: .rounded))
                                .tracking(0.6)
                                .foregroundColor(style.primaryInk)
                            Text("An initiative by FCB Dubai")
                                .font(.system(size: isStatus ? 9 : 8, weight: .medium))
                                .foregroundColor(style.mutedInk)
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, isStatus ? 28 : 22)
            .padding(.vertical, isStatus ? 34 : 20)
        }
        .frame(width: sz.width, height: sz.height)
        .clipped()
    }

    private var arabicSize: CGFloat {
        let len = payload.arabic.count
        if isStatus {
            return len > 180 ? 17 : (len > 100 ? 20 : 23)
        } else {
            return len > 150 ? 14 : (len > 80 ? 16 : 18)
        }
    }

    private var meaningSize: CGFloat {
        let total = (showEn ? payload.english.count : 0) + (showMl ? payload.malayalam.count : 0)
        if isStatus {
            return total > 260 ? 12.5 : (total > 150 ? 13.5 : 15)
        } else {
            return total > 220 ? 11 : (total > 120 ? 12 : 13)
        }
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        switch style {
        case .royalPurple:
            LinearGradient(
                colors: [Color(argb: 0xFF1A024A), Color(argb: 0xFF3E0F82), Color(argb: 0xFF20025A)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        case .emeraldNight:
            LinearGradient(
                colors: [Color(argb: 0xFF042A1F), Color(argb: 0xFF0C543E), Color(argb: 0xFF063326)],
                startPoint: .top, endPoint: .bottom
            )
        case .ivoryParchment:
            LinearGradient(
                colors: [Color(argb: 0xFFFFFDF6), Color(argb: 0xFFFBF3E0), Color(argb: 0xFFF3E6C8)],
                startPoint: .top, endPoint: .bottom
            )
        case .sunsetMosque:
            LinearGradient(
                colors: [Color(argb: 0xFF2E1206), Color(argb: 0xFF7D3C12), Color(argb: 0xFFC7731D)],
                startPoint: .top, endPoint: .bottom
            )
        }
    }

    @ViewBuilder
    private var decorativeOverlay: some View {
        switch style {
        case .royalPurple:
            ArchBorder308()
                .stroke(style.accentColor.opacity(0.45), lineWidth: 1.4)
                .padding(14)
            ArchBorder308()
                .stroke(style.accentColor.opacity(0.20), lineWidth: 0.8)
                .padding(20)
        case .emeraldNight:
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(style.accentColor.opacity(0.38), lineWidth: 1.2)
                    .padding(14)
                VStack {
                    HStack {
                        Image(systemName: "moon.stars.fill")
                            .font(.system(size: 18))
                            .foregroundColor(style.accentColor.opacity(0.28))
                        Spacer()
                        Image(systemName: "sparkles")
                            .font(.system(size: 15))
                            .foregroundColor(style.accentColor.opacity(0.24))
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 24)
                    Spacer()
                }
            }
        case .ivoryParchment:
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(style.accentColor.opacity(0.55), lineWidth: 1.5)
                    .padding(12)
                RoundedRectangle(cornerRadius: 12)
                    .stroke(style.accentColor.opacity(0.28), lineWidth: 0.8)
                    .padding(17)
            }
        case .sunsetMosque:
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(style.accentColor.opacity(0.35), lineWidth: 1.2)
                    .padding(14)
                VStack {
                    Spacer()
                    MosqueSkyline308()
                        .fill(Color.black.opacity(0.22))
                        .frame(height: isStatus ? 110 : 72)
                }
            }
        }
    }
}

/// Photo-save completion bridge for UIImageWriteToSavedPhotosAlbum.
private final class PhotoSaveDelegate308: NSObject {
    static var active: PhotoSaveDelegate308?
    let onDone: (Error?) -> Void
    init(onDone: @escaping (Error?) -> Void) { self.onDone = onDone }
    @objc func didSave(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        DispatchQueue.main.async {
            self.onDone(error)
            PhotoSaveDelegate308.active = nil
        }
    }
}

/// Interactive Share Card Studio sheet for Quran verses and Sahih Hadith.
struct ShareFaithCardSheet308: View {
    let payload: FaithSharePayload308
    @Environment(\.dismiss) private var dismiss
    @State private var lang: FaithShareLang308
    @State private var format: FaithShareFormat308 = .status
    @State private var style: FaithShareStyle308 = .royalPurple
    @State private var busy = false
    @State private var statusMsg: String? = nil

    init(payload: FaithSharePayload308) {
        self.payload = payload
        let defaultLang: FaithShareLang308 = payload.malayalam.isBlank ? .english : .both
        _lang = State(initialValue: defaultLang)
    }

    @MainActor
    private func renderImage() -> UIImage? {
        let canvas = FaithShareCardCanvas308(payload: payload, lang: lang, format: format, style: style)
        let renderer = ImageRenderer(content: canvas)
        renderer.scale = 3.0
        renderer.proposedSize = ProposedViewSize(format.canvasSize)
        return renderer.uiImage
    }

    @MainActor
    private func shareCard() {
        busy = true
        guard let img = renderImage() else {
            busy = false
            Toast.show("Could not prepare card image.")
            return
        }
        busy = false
        let vc = UIActivityViewController(activityItems: [img], applicationActivities: nil)
        if let top = Self.topViewController() {
            if let pop = vc.popoverPresentationController {
                pop.sourceView = top.view
                pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
            }
            top.present(vc, animated: true)
        }
    }

    @MainActor
    private func saveCard() {
        busy = true
        guard let img = renderImage() else {
            busy = false
            Toast.show("Could not prepare card image.")
            return
        }
        let delegate = PhotoSaveDelegate308 { err in
            busy = false
            if let err = err {
                statusMsg = "Could not save: \(err.localizedDescription)"
                Toast.show("Allow Photos access in Settings to save.")
            } else {
                statusMsg = "Saved to Photos!"
                Toast.show("Card saved to Photos")
            }
        }
        PhotoSaveDelegate308.active = delegate
        UIImageWriteToSavedPhotosAlbum(img, delegate, #selector(PhotoSaveDelegate308.didSave(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    @MainActor
    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let root = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })?.rootViewController
        var cur = root
        while let next = cur?.presentedViewController { cur = next }
        return cur
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: fit(16)) {
                    // Live scaled card preview
                    let previewScale: CGFloat = format == .status ? 0.62 : 0.78
                    let sz = format.canvasSize
                    FaithShareCardCanvas308(payload: payload, lang: lang, format: format, style: style)
                        .scaleEffect(previewScale)
                        .frame(width: sz.width * previewScale, height: sz.height * previewScale)
                        .clipShape(RoundedRectangle(cornerRadius: fit(18), style: .continuous))
                        .shadow(color: Color.black.opacity(0.18), radius: 14, y: 6)
                        .frame(maxWidth: .infinity)
                        .padding(.top, fit(4))

                    // Meaning language segmented control
                    NtCard {
                        Text("Meaning Language")
                            .font(.nt(size: 13, weight: .bold))
                            .foregroundColor(.headingInk)
                        Picker("Meaning Language", selection: $lang) {
                            ForEach(FaithShareLang308.allCases) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .pickerStyle(.segmented)

                        // Format toggle
                        Text("Card Format")
                            .font(.nt(size: 13, weight: .bold))
                            .foregroundColor(.headingInk)
                            .padding(.top, fit(4))
                        HStack(spacing: fit(8)) {
                            ForEach(FaithShareFormat308.allCases) { f in
                                let on = f == format
                                Button { withAnimation(.easeInOut(duration: 0.18)) { format = f } } label: {
                                    HStack(spacing: fit(6)) {
                                        Image(systemName: f == .status ? "rectangle.portrait" : "square")
                                            .font(.system(size: fit(13), weight: .semibold))
                                        Text(f.shortLabel)
                                            .font(.nt(size: 13, weight: .semibold))
                                    }
                                    .foregroundColor(on ? .white : .brandText)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, fit(10))
                                    .background(Capsule().fill(on ? Color.indigo : Color.lavenderChip))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // 4 Styles + Shuffle
                        HStack {
                            Text("Card Style · \(style.name)")
                                .font(.nt(size: 13, weight: .bold))
                                .foregroundColor(.headingInk)
                            Spacer()
                            Button {
                                let all = FaithShareStyle308.allCases
                                let next = all.filter { $0 != style }.randomElement() ?? .royalPurple
                                withAnimation(.easeInOut(duration: 0.2)) { style = next }
                            } label: {
                                HStack(spacing: fit(4)) {
                                    Image(systemName: "shuffle").font(.system(size: fit(11.5), weight: .bold))
                                    Text("Shuffle").font(.nt(size: 12, weight: .semibold))
                                }
                                .foregroundColor(.brandText)
                                .padding(.horizontal, fit(10)).padding(.vertical, fit(5))
                                .background(Capsule().fill(Color.lavenderChip))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, fit(4))

                        HStack(spacing: fit(10)) {
                            ForEach(FaithShareStyle308.allCases) { s in
                                let on = s == style
                                Button { withAnimation(.easeInOut(duration: 0.18)) { style = s } } label: {
                                    VStack(spacing: fit(4)) {
                                        RoundedRectangle(cornerRadius: fit(12))
                                            .fill(LinearGradient(colors: s.swatchColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(height: fit(44))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: fit(12))
                                                    .stroke(on ? Color.indigo : Color.line, lineWidth: on ? 2.5 : 1)
                                            )
                                            .overlay(
                                                on ? Image(systemName: "checkmark.circle.fill")
                                                    .foregroundColor(s.isLight ? .indigo : .white)
                                                    .font(.system(size: fit(16))) : nil
                                            )
                                        Text(s.name.split(separator: " ").first.map(String.init) ?? s.name)
                                            .font(.nt(size: 11, weight: on ? .bold : .medium))
                                            .foregroundColor(on ? .headingInk : .muted)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Action buttons
                    HStack(spacing: fit(10)) {
                        Pill(text: "Save Image", icon: "square.and.arrow.down", filled: false, enabled: !busy, expand: true) {
                            saveCard()
                        }
                        Pill(text: "Share to WhatsApp", icon: "paperplane.fill", filled: true, enabled: !busy, expand: true) {
                            shareCard()
                        }
                    }

                    if let msg = statusMsg {
                        Text(msg)
                            .font(.nt(size: 12.5, weight: .semibold))
                            .foregroundColor(.accentText)
                    }
                }
                .padding(.horizontal, fit(16))
                .padding(.bottom, fit(32))
            }
            .background(Color.pageBg.ignoresSafeArea())
            .navigationTitle("Share Card Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.nt(size: 15, weight: .semibold))
                }
            }
        }
    }
}
