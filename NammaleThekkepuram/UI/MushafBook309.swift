import SwiftUI
import UIKit

// =====================================================================================
// 3.0.9: the Quran as a printed book, same as Android ui/MushafBook309.kt. A page has an illuminated border in blue, green, rust and
// gold, the surah and the juz in the frame, and text sized so that the whole page is seen at once. A page turns like paper: it folds
// under the finger, its patterned gold back shows, and it throws a shadow. Used inside the Quran page and in full screen.
// The Arabic letters are Amiri Quran (SIL Open Font License, Resources/Fonts/AmiriQuran-OFL.txt).
// =====================================================================================

enum QuranFont309 {
    static let name = "AmiriQuran-Regular"
    static func ui(_ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size) }
    static func font(_ size: CGFloat) -> Font { Font.custom(name, fixedSize: size) }
}

/// Colours of the printed border for each of the three papers.
struct BookInk309 {
    let paper: Color, panel: Color, text: Color, band: Color, blue: Color, rust: Color, leaf: Color, gold: Color, card: Color, cardInk: Color, back: Color, backInk: Color

    private static func of(_ c: [UInt32]) -> BookInk309 {
        func k(_ i: Int) -> Color { Color(red: Double((c[i] >> 16) & 255) / 255, green: Double((c[i] >> 8) & 255) / 255, blue: Double(c[i] & 255) / 255) }
        return BookInk309(paper: k(0), panel: k(1), text: k(2), band: k(3), blue: k(4), rust: k(5), leaf: k(6), gold: k(7), card: k(8), cardInk: k(9), back: k(10), backInk: k(11))
    }
    static let paperInk = of([0xF8EBCB, 0xFFFDF6, 0x17120C, 0xD9DDB4, 0x2F4C9E, 0xB4532F, 0x5E8A5A, 0xB98E37, 0xFFFDF6, 0x1F2F66, 0xCDA65A, 0x8A6726])
    static let sepiaInk = of([0xEBD9B4, 0xF6EAD0, 0x2B2118, 0xCDBE8C, 0x3F5686, 0x9E4A2C, 0x64804F, 0x9C7228, 0xF6EAD0, 0x2B3A66, 0xBE9650, 0x7C5B22])
    static let darkInk = of([0x100D18, 0x17131F, 0xF5EFE6, 0x232A38, 0x5E7FD6, 0xC46A45, 0x6E9C74, 0xC9A24C, 0x221C30, 0xF0D690, 0x4A3A1C, 0x8C6E2E])
}

extension MushafTheme308 {
    var ink: BookInk309 {
        switch self {
        case .paper: return BookInk309.paperInk
        case .sepia: return BookInk309.sepiaInk
        case .dark: return BookInk309.darkInk
        }
    }
}

// ---------------------------------------------------------------------------- the border
private let bandW: CGFloat = 18
private let marginW: CGFloat = 8

/// Pointed oval around a middle point.
private func lobe(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    var p = Path()
    p.move(to: CGPoint(x: cx - rx, y: cy))
    p.addCurve(to: CGPoint(x: cx + rx, y: cy), control1: CGPoint(x: cx - rx * 0.45, y: cy - ry), control2: CGPoint(x: cx + rx * 0.45, y: cy - ry))
    p.addCurve(to: CGPoint(x: cx - rx, y: cy), control1: CGPoint(x: cx + rx * 0.45, y: cy + ry), control2: CGPoint(x: cx - rx * 0.45, y: cy + ry))
    p.closeSubpath()
    return p
}

private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

/// One piece of the border, `len` long and `h` high, around the zero point: blue lozenge with a flower, leaves, half a rust flower at each end.
private func motif(_ g: GraphicsContext, _ k: BookInk309, _ len: CGFloat, _ h: CGFloat, lozenge: Color? = nil) {
    let a = lobe(0, 0, len * 0.36, h * 0.44)
    g.fill(a, with: .color(lozenge ?? k.blue))
    g.stroke(a, with: .color(k.gold), lineWidth: h * 0.045)
    for s in [CGFloat(-1), CGFloat(1)] {
        for v in [CGFloat(-1), CGFloat(1)] {
            var leaf = Path()
            leaf.move(to: CGPoint(x: s * len * 0.47, y: 0))
            leaf.addCurve(to: CGPoint(x: s * len * 0.20, y: v * h * 0.40), control1: CGPoint(x: s * len * 0.42, y: v * h * 0.42), control2: CGPoint(x: s * len * 0.30, y: v * h * 0.46))
            leaf.addCurve(to: CGPoint(x: s * len * 0.47, y: 0), control1: CGPoint(x: s * len * 0.30, y: v * h * 0.34), control2: CGPoint(x: s * len * 0.38, y: v * h * 0.26))
            leaf.closeSubpath()
            g.fill(leaf, with: .color(k.leaf))
        }
        let x: CGFloat = s * len * 0.5
        var r = Path()
        r.move(to: CGPoint(x: x, y: -h * 0.26))
        r.addLine(to: CGPoint(x: x - s * h * 0.20, y: 0))
        r.addLine(to: CGPoint(x: x, y: h * 0.26))
        r.closeSubpath()
        g.fill(r, with: .color(k.rust))
    }
    for i in 0..<6 {
        let t = CGFloat(i) * CGFloat.pi / 3
        g.fill(dot(cos(t) * h * 0.15, sin(t) * h * 0.15, h * 0.085), with: .color(k.card))
    }
    g.fill(dot(0, 0, h * 0.085), with: .color(k.gold))
}

private func corner(_ g: GraphicsContext, _ k: BookInk309, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat) {
    g.fill(Path(CGRect(x: x - h / 2, y: y - h / 2, width: h, height: h)), with: .color(k.blue))
    for i in 0..<8 {
        let t = CGFloat(i) * CGFloat.pi / 4
        g.fill(dot(x + cos(t) * h * 0.27, y + sin(t) * h * 0.27, h * 0.12), with: .color(i % 2 == 0 ? k.card : k.rust))
    }
    g.fill(dot(x, y, h * 0.15), with: .color(k.gold))
    g.fill(dot(x, y, h * 0.06), with: .color(k.card))
}

private func side(_ g: GraphicsContext, _ k: BookInk309, x: CGFloat, y: CGFloat, angle: Double, len: CGFloat, h: CGFloat) {
    guard len > h else { return }
    let n = max(1, Int((len / (h * 2.1)).rounded()))
    let l = len / CGFloat(n)
    var s = g
    s.translateBy(x: x, y: y)
    s.rotate(by: .degrees(angle))
    for i in 0..<n {
        var one = s
        one.translateBy(x: l * (CGFloat(i) + 0.5), y: 0)
        motif(one, k, l, h)
    }
}

/// Cream paper, fine rays, the coloured band and the white panel for the text.
private func bookFrame(_ g: GraphicsContext, _ size: CGSize, _ k: BookInk309) {
    let w = size.width, ht = size.height, m = marginW, h = bandW
    g.fill(Path(CGRect(origin: .zero, size: size)), with: .color(k.paper))
    guard w > 4 * (m + h), ht > 4 * (m + h) else { return }
    // rays around the band, every second one longer with a small drop at its end
    var lines = Path(), drops = Path()
    func rays(_ len: CGFloat, _ at: (CGFloat, CGFloat) -> CGPoint) {
        let n = Int(len / 4)
        for i in 0...n {
            let long = i % 2 == 0
            let t = len * CGFloat(i) / CGFloat(n), e = long ? m * 0.62 : m * 0.34
            lines.move(to: at(t, 0)); lines.addLine(to: at(t, e))
            if long { let q = at(t, e); drops.addPath(dot(q.x, q.y, 0.75)) }
        }
    }
    rays(w - 2 * m) { t, e in CGPoint(x: m + t, y: m - e) }
    rays(w - 2 * m) { t, e in CGPoint(x: m + t, y: ht - m + e) }
    rays(ht - 2 * m) { t, e in CGPoint(x: m - e, y: m + t) }
    rays(ht - 2 * m) { t, e in CGPoint(x: w - m + e, y: m + t) }
    g.stroke(lines, with: .color(k.blue.opacity(0.55)), lineWidth: 0.6)
    g.fill(drops, with: .color(k.rust.opacity(0.7)))
    let outer = Path(CGRect(x: m, y: m, width: w - 2 * m, height: ht - 2 * m))
    g.fill(outer, with: .color(k.band))
    let lw = w - 2 * m - 2 * h, lh = ht - 2 * m - 2 * h
    side(g, k, x: m + h, y: m + h / 2, angle: 0, len: lw, h: h)
    side(g, k, x: m + h, y: ht - m - h / 2, angle: 0, len: lw, h: h)
    side(g, k, x: m + h / 2, y: m + h, angle: 90, len: lh, h: h)
    side(g, k, x: w - m - h / 2, y: m + h, angle: 90, len: lh, h: h)
    for x in [m + h / 2, w - m - h / 2] { for y in [m + h / 2, ht - m - h / 2] { corner(g, k, x, y, h) } }
    g.stroke(outer, with: .color(k.gold), lineWidth: 1.5)
    let i = m + h
    let panel = CGRect(x: i, y: i, width: w - 2 * i, height: ht - 2 * i)
    g.fill(Path(panel), with: .color(k.panel))
    g.stroke(Path(panel), with: .color(k.gold), lineWidth: 2)
    g.stroke(Path(panel.insetBy(dx: 3, dy: 3)), with: .color(k.blue), lineWidth: 0.8)
}

/// White cartouche with lobed ends; a word of the frame is written in it.
private struct CartoucheShape309: Shape {
    func path(in b: CGRect) -> Path {
        let w = b.width, h = b.height, r = b.height / 2
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: w - r, y: 0))
        p.addCurve(to: CGPoint(x: w, y: r), control1: CGPoint(x: w - r * 0.55, y: 0), control2: CGPoint(x: w - r * 0.5, y: h * 0.28))
        p.addCurve(to: CGPoint(x: w - r, y: h), control1: CGPoint(x: w - r * 0.5, y: h * 0.72), control2: CGPoint(x: w - r * 0.55, y: h))
        p.addLine(to: CGPoint(x: r, y: h))
        p.addCurve(to: CGPoint(x: 0, y: r), control1: CGPoint(x: r * 0.55, y: h), control2: CGPoint(x: r * 0.5, y: h * 0.72))
        p.addCurve(to: CGPoint(x: r, y: 0), control1: CGPoint(x: r * 0.5, y: h * 0.28), control2: CGPoint(x: r * 0.55, y: 0))
        p.closeSubpath()
        return p
    }
}

private struct Cartouche309: View {
    let k: BookInk309
    let text: String
    var body: some View {
        Text(text)
            .font(QuranFont309.font(12))
            .foregroundColor(k.cardInk)
            .lineLimit(1)
            .fixedSize()
            .frame(height: 24)
            .padding(.horizontal, 16)
            .background(CartoucheShape309().fill(k.card))
            .overlay(CartoucheShape309().stroke(k.gold, lineWidth: 1.5))
    }
}

// ---------------------------------------------------------------------------- one page
private struct BookBlock309: Identifiable {
    let id: Int
    let banner: MushafAyah308?
    let ayahs: [MushafAyah308]

    static func of(_ d: MushafPageData308) -> [BookBlock309] {
        var out: [BookBlock309] = [], cur: [MushafAyah308] = [], banner: MushafAyah308? = nil
        for a in d.ayahs {
            if a.numberInSurah == 1 {
                if let f = cur.first { out.append(BookBlock309(id: f.number, banner: banner, ayahs: cur)) }
                cur = []; banner = a
            }
            cur.append(a)
        }
        if let f = cur.first { out.append(BookBlock309(id: f.number, banner: banner, ayahs: cur)) }
        return out
    }
}

private let bookLine: CGFloat = 1.95
private let bannerH: CGFloat = 32
private let bismillah309 = "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"

private enum BookText309 {
    static let ayahKey = NSAttributedString.Key("ntAyah")

    static func attributes(_ size: CGFloat, _ color: UIColor, centered: Bool = false) -> [NSAttributedString.Key: Any] {
        let font = QuranFont309.ui(size), line = (size * bookLine).rounded()
        let p = NSMutableParagraphStyle()
        p.alignment = centered ? .center : .justified
        p.baseWritingDirection = .rightToLeft
        p.minimumLineHeight = line
        p.maximumLineHeight = line
        return [.font: font, .foregroundColor: color, .paragraphStyle: p, .baselineOffset: (line - (font.ascender - font.descender)) / 2]
    }

    static func flow(_ ayahs: [MushafAyah308], _ size: CGFloat, _ k: BookInk309, selected: Int?) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let ink = attributes(size, UIColor(k.text)), gold = attributes(size, UIColor(k.gold))
        for a in ayahs {
            let start = out.length
            out.append(NSAttributedString(string: a.arabic + "\u{00A0}", attributes: ink))
            out.append(NSAttributedString(string: "\u{06DD}" + MadaniIndex308.arabicDigits(a.numberInSurah), attributes: gold))
            let r = NSRange(location: start, length: out.length - start)
            out.addAttribute(ayahKey, value: a.number, range: r)
            if a.number == selected { out.addAttribute(.backgroundColor, value: UIColor(k.gold).withAlphaComponent(0.28), range: r) }
            out.append(NSAttributedString(string: " ", attributes: ink))
        }
        return out
    }

    private static func height(_ b: BookBlock309, _ size: CGFloat, _ k: BookInk309, _ w: CGFloat) -> CGFloat {
        let box = flow(b.ayahs, size, k, selected: nil).boundingRect(with: CGSize(width: w, height: 100_000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        return ceil(box.height)
    }

    /// Sizes already worked out, by page and by the room on the screen.
    private static var known: [String: CGFloat] = [:]

    /// The largest text size at which the whole page fits into the room.
    static func fitSize(_ page: Int, _ blocks: [BookBlock309], _ k: BookInk309, _ room: CGSize) -> CGFloat {
        let key = "\(page)-\(Int(room.width))-\(Int(room.height))-\(blocks.count)"
        if let s = known[key] { return s }
        func high(_ s: CGFloat) -> CGFloat {
            var y: CGFloat = 0
            for b in blocks {
                if let a = b.banner {
                    y += bannerH + 4
                    if a.surahNumber != 1 && a.surahNumber != 9 { y += (s * bookLine).rounded() }
                }
                y += height(b, s, k, room.width)
            }
            return y
        }
        var lo = 18, hi = 60          // half points: 9 to 30
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if high(CGFloat(mid) / 2) <= room.height { lo = mid } else { hi = mid - 1 }
        }
        let s = CGFloat(lo) / 2
        known[key] = s
        return s
    }
}

/// Text of one block. Taps are passed on by the hand that lies over the book, see BookHand309.
final class AyahTextView309: UITextView {
    var onAyah: ((Int) -> Void)?

    func tapped(at p: CGPoint) {
        guard textStorage.length > 0 else { return }
        let q = CGPoint(x: p.x - textContainerInset.left, y: p.y - textContainerInset.top)
        let i = layoutManager.characterIndex(for: q, in: textContainer, fractionOfDistanceBetweenInsertionPoints: nil)
        guard i < textStorage.length, let n = textStorage.attribute(BookText309.ayahKey, at: i, effectiveRange: nil) as? Int else { return }
        onAyah?(n)
    }
}

private struct AyahText309: UIViewRepresentable {
    let text: NSAttributedString
    let onAyah: (Int) -> Void

    func makeUIView(context: Context) -> AyahTextView309 {
        let store = NSTextStorage(), layout = NSLayoutManager(), box = NSTextContainer(size: CGSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        box.widthTracksTextView = true
        box.lineFragmentPadding = 0
        layout.addTextContainer(box)
        store.addLayoutManager(layout)
        let v = AyahTextView309(frame: .zero, textContainer: box)
        v.isEditable = false
        v.isSelectable = false
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.clipsToBounds = false
        v.textContainerInset = .zero
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return v
    }

    func updateUIView(_ v: AyahTextView309, context: Context) {
        v.onAyah = onAyah
        if !v.attributedText.isEqual(to: text) { v.attributedText = text }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AyahTextView309, context: Context) -> CGSize? {
        guard let w = proposal.width, w > 0, w < 10_000 else { return nil }
        return CGSize(width: w, height: ceil(uiView.sizeThatFits(CGSize(width: w, height: CGFloat.greatestFiniteMagnitude)).height))
    }
}

/// Heading of a surah: blue band with gold edges and its name in a white cartouche.
private struct SurahBand309: View {
    let k: BookInk309
    let ayah: MushafAyah308
    var body: some View {
        Canvas { g, size in
            let all = CGRect(origin: .zero, size: size)
            g.fill(Path(all), with: .color(k.blue))
            g.stroke(Path(all.insetBy(dx: 1, dy: 1)), with: .color(k.gold), lineWidth: 2)
            g.stroke(Path(all.insetBy(dx: 3, dy: 3)), with: .color(k.gold), lineWidth: 0.7)
            for x in [CGFloat(0.14), CGFloat(0.86)] {
                var one = g
                one.translateBy(x: size.width * x, y: size.height / 2)
                motif(one, k, size.width * 0.2, size.height * 0.72, lozenge: k.rust)
            }
        }
        .frame(height: bannerH)
        .overlay(Cartouche309(k: k, text: ayah.surahArabic.isBlank ? ayah.surahName : ayah.surahArabic))
        .padding(.bottom, 4)
    }
}

private struct BookPage309: View, Equatable {
    let page: Int
    let theme: MushafTheme308
    let selected: Int?
    let retry: Int
    let onAyah: (MushafAyah308) -> Void
    @State private var data: MushafPageData308? = nil
    @State private var failed = false

    static func == (a: BookPage309, b: BookPage309) -> Bool {
        a.page == b.page && a.theme == b.theme && a.selected == b.selected && a.retry == b.retry
    }

    var body: some View {
        let k = theme.ink
        ZStack {
            Canvas { g, size in bookFrame(g, size, k) }
            if let d = data, let first = d.ayahs.first {
                GeometryReader { geo in
                    let blocks = BookBlock309.of(d)
                    let size = BookText309.fitSize(page, blocks, k, geo.size)
                    VStack(spacing: 0) {
                        ForEach(blocks) { b in
                            if let a = b.banner {
                                SurahBand309(k: k, ayah: a)
                                if a.surahNumber != 1 && a.surahNumber != 9 {
                                    AyahText309(text: NSAttributedString(string: bismillah309, attributes: BookText309.attributes(size, UIColor(k.text), centered: true))) { _ in }
                                }
                            }
                            AyahText309(text: BookText309.flow(b.ayahs, size, k, selected: selected)) { n in
                                if let a = b.ayahs.first(where: { $0.number == n }) { onAyah(a) }
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
                }
                .padding(.horizontal, marginW + bandW + 8)
                .padding(.vertical, marginW + bandW + 12)
                // the frame: surah on the right, juz on the left, page number below
                VStack {
                    HStack {
                        Cartouche309(k: k, text: "الجزء " + MadaniIndex308.arabicDigits(first.juz))
                        Spacer(minLength: 0)
                        Cartouche309(k: k, text: first.surahArabic.isBlank ? first.surahName : first.surahArabic)
                    }
                    .padding(.horizontal, 36)
                    Spacer(minLength: 0)
                    Cartouche309(k: k, text: MadaniIndex308.arabicDigits(page))
                }
                .padding(.vertical, 5)
            } else if failed {
                Text("Could not load page \(page). Check the internet, then tap here to try again.")
                    .font(.nt(size: 14)).foregroundColor(k.text).multilineTextAlignment(.center).padding(.horizontal, 48)
            } else {
                ProgressView().tint(k.gold)
            }
            // the spine side is a little darker, as where a page goes into the binding
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                LinearGradient(colors: [Color.black.opacity(0), Color.black.opacity(0.16)], startPoint: .leading, endPoint: .trailing).frame(width: 16)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .task(id: retry) {
            guard data == nil else { return }
            failed = false
            if let d = await MushafPageRepo308.shared.page(page) { data = d } else if !Task.isCancelled { failed = true }
        }
    }
}

// ---------------------------------------------------------------------------- the book
/// Which page is open and how far the page in the hand is turned.
@MainActor
final class MushafBookState309: ObservableObject {
    @Published private(set) var page: Int
    /// 1 = the next page is being opened, -1 = the page before, 0 = the book lies still
    @Published private(set) var dir = 0
    @Published private(set) var turned: CGFloat = 0
    @Published private(set) var lean: CGFloat = 0.14
    @Published private(set) var retry = 0
    private var held = false

    init(_ start: Int) { page = max(1, min(604, start)) }

    private func still(_ change: () -> Void) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { change() }
    }

    func open(_ p: Int) { if dir == 0 { still { page = max(1, min(604, p)) } } }
    func again() { retry += 1 }

    /// Turns one page by itself (buttons, and a tap on the edge of the page).
    func turn(_ by: Int) {
        guard dir == 0, (1...604).contains(page + by) else { return }
        still { lean = 0.14; turned = 0; dir = by }
        Task { @MainActor in
            finish(go: true, seconds: UIAccessibility.isReduceMotionEnabled ? 0.01 : 0.9)
        }
    }

    fileprivate func drag(_ dx: CGFloat, top: CGFloat, width: CGFloat) {
        if dir == 0 && !held && abs(dx) > 2 {
            let d = dx > 0 ? 1 : -1       // the free edge is on the left, so a finger to the right opens the next page
            guard (1...604).contains(page + d) else { return }
            held = true
            still { lean = (top - 0.5) * 0.34; turned = 0; dir = d }
        }
        if held { still { turned = max(0, min(0.98, dx * CGFloat(dir) / max(1, width * 0.95))) } }
    }

    fileprivate func letGo(_ cancelled: Bool) {
        guard held else { return }
        held = false
        let go = !cancelled && turned > 0.28
        finish(go: go, seconds: go ? max(0.22, 0.7 * Double(1 - turned)) : 0.3)
    }

    private func finish(go: Bool, seconds: Double) {
        withAnimation(.timingCurve(0.35, 0, 0.25, 1, duration: seconds)) { turned = go ? 1 : 0 }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64((seconds + 0.02) * 1_000_000_000))
            still {
                if go { page = max(1, min(604, page + dir)) }
                dir = 0
                turned = 0
            }
        }
    }
}

/// Everything on one side of the fold. `sign` -1 = left of it, 1 = right of it.
private struct HalfPage309: Shape {
    var fold: CGFloat
    var angle: CGFloat
    let sign: CGFloat
    func path(in b: CGRect) -> Path {
        let n = CGVector(dx: cos(angle), dy: sin(angle)), far = b.width + b.height
        let p = CGPoint(x: fold, y: b.height / 2)
        let a = CGPoint(x: p.x - n.dy * far, y: p.y + n.dx * far), c = CGPoint(x: p.x + n.dy * far, y: p.y - n.dx * far)
        let ox = n.dx * far * sign, oy = n.dy * far * sign
        var s = Path()
        s.move(to: a); s.addLine(to: c)
        s.addLine(to: CGPoint(x: c.x + ox, y: c.y + oy)); s.addLine(to: CGPoint(x: a.x + ox, y: a.y + oy))
        s.closeSubpath()
        return s
    }
}

/// The patterned gold back of a page, as a small tile.
private enum BackTile309 {
    private static var made: [MushafTheme308: UIImage] = [:]
    static func image(_ t: MushafTheme308) -> UIImage {
        if let i = made[t] { return i }
        let s: CGFloat = 10, k = t.ink
        let i = UIGraphicsImageRenderer(size: CGSize(width: s, height: s)).image { c in
            UIColor(k.back).setFill()
            c.fill(CGRect(x: 0, y: 0, width: s, height: s))
            UIColor(k.backInk).withAlphaComponent(0.34).setFill()
            let big: [(CGFloat, CGFloat)] = [(0, 0), (s, 0), (0, s), (s, s), (s / 2, s / 2)]
            for (x, y) in big { UIBezierPath(cgPath: lobe(x, y, s * 0.20, s * 0.34).cgPath).fill() }
            UIColor(k.backInk).withAlphaComponent(0.42).setFill()
            let small: [(CGFloat, CGFloat)] = [(s / 2, 0), (s / 2, s), (0, s / 2), (s, s / 2)]
            for (x, y) in small { UIBezierPath(cgPath: dot(x, y, s * 0.06).cgPath).fill() }
        }
        made[t] = i
        return i
    }
}

private func shade(_ stops: [(Color, CGFloat)], _ from: CGPoint, _ to: CGPoint) -> GraphicsContext.Shading {
    let all: [Gradient.Stop] = stops.map { Gradient.Stop(color: $0.0, location: $0.1) }
    return .linearGradient(Gradient(stops: all), startPoint: from, endPoint: to)
}

/// The open page, its two neighbours and the page being turned. SwiftUI runs `turned` through this view, so every frame is drawn from it.
private struct BookSheet309: View, Animatable {
    let page: Int
    let dir: Int
    var turned: CGFloat
    let lean: CGFloat
    let theme: MushafTheme308
    let selected: Int?
    let retry: Int
    let onAyah: (MushafAyah308) -> Void

    var animatableData: CGFloat {
        get { turned }
        set { turned = newValue }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let fold = dir < 0 ? w * (1 - turned) : w * turned
            let a = lean * sin(CGFloat.pi * max(0, min(1, fold / max(1, w))))
            let top = dir < 0 ? page - 1 : page, under = dir < 0 ? page : page + 1
            ZStack(alignment: .topLeading) {
                ForEach([page - 1, page, page + 1].filter { (1...604).contains($0) }, id: \.self) { n in
                    BookPage309(page: n, theme: theme, selected: n == page ? selected : nil, retry: retry, onAyah: onAyah)
                        .equatable()
                        .frame(width: w, height: h)
                        .mask(HalfPage309(fold: n == top || dir != 0 ? fold : 0, angle: a, sign: n == top ? 1 : -1))
                        .opacity(n == top || (dir != 0 && n == under) ? 1 : 0)
                        .zIndex(n == top ? 1 : 0)
                        .accessibilityHidden(n != page)
                }
                if dir != 0 { folded(w, h, fold, a).zIndex(2) }
            }
            .frame(width: w, height: h, alignment: .topLeading)
            .clipped()
            .transaction { $0.animation = nil }        // the parts follow `turned`, they have no movement of their own
        }
    }

    @ViewBuilder private func folded(_ w: CGFloat, _ h: CGFloat, _ fold: CGFloat, _ a: CGFloat) -> some View {
        let nx = cos(a), ny = sin(a), px = fold, py = h / 2
        let wide = max(1, fold * nx)                       // width of the part that is folded over
        let c = 2 * (px * nx + py * ny)
        let p = CGPoint(x: px, y: py)
        let edge = CGPoint(x: px + nx * wide, y: py + ny * wide)
        let black = Color.black
        // shadows: on the page below, left of the fold, and on the page the folded part lies on
        Canvas { g, size in
            let all = CGRect(origin: .zero, size: size)
            let s = min(34, wide)
            var l = g
            l.clip(to: HalfPage309(fold: fold, angle: a, sign: -1).path(in: all))
            l.fill(Path(all), with: shade([(black.opacity(0.34), 0), (black.opacity(0.13), 0.35), (black.opacity(0), 1)], p, CGPoint(x: px - nx * s, y: py - ny * s)))
            var r = g
            r.clip(to: HalfPage309(fold: fold, angle: a, sign: 1).path(in: all))
            r.fill(Path(all), with: shade([(black.opacity(0), 0), (black.opacity(0.30), 0.02), (black.opacity(0), 1)], CGPoint(x: edge.x - nx, y: edge.y - ny), CGPoint(x: edge.x + nx * 26, y: edge.y + ny * 26)))
        }
        .frame(width: w, height: h)
        .allowsHitTesting(false)
        // the folded part: the left piece of the page, back up, mirrored over the fold
        Image(uiImage: BackTile309.image(theme))
            .resizable(resizingMode: .tile)
            .frame(width: w, height: h)
            .overlay(
                Canvas { g, size in
                    // round at the fold: dark edge, bright crest, then flat paper with a little shade at the free edge
                    let light: [(Color, CGFloat)] = [
                        (black.opacity(0.42), 0), (black.opacity(0.10), 0.07), (Color.white.opacity(0.38), 0.16),
                        (Color.white.opacity(0.06), 0.34), (Color.white.opacity(0), 0.75), (black.opacity(0.16), 1)
                    ]
                    g.fill(Path(CGRect(origin: .zero, size: size)), with: shade(light, p, CGPoint(x: px - nx * wide, y: py - ny * wide)))
                    g.fill(Path(CGRect(x: 0, y: 0, width: 1, height: size.height)), with: .color(theme.ink.paper))
                }
            )
            .mask(HalfPage309(fold: fold, angle: a, sign: -1))
            .transformEffect(CGAffineTransform(a: 1 - 2 * nx * nx, b: -2 * nx * ny, c: -2 * nx * ny, d: 1 - 2 * ny * ny, tx: c * nx, ty: c * ny))
            .allowsHitTesting(false)
    }
}

/// The hand over the book: sideways drags turn the page, taps on an edge turn it too, other taps go to the ayah below.
/// Up and down movements are left to the page that scrolls.
private struct BookHand309: UIViewRepresentable {
    let book: MushafBookState309

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Hand.pan(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Hand.tap(_:))))
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.book = book }
    func makeCoordinator() -> Hand { Hand(book) }

    @MainActor
    final class Hand: NSObject, UIGestureRecognizerDelegate {
        var book: MushafBookState309
        private var top: CGFloat = 0.5
        init(_ b: MushafBookState309) { book = b }

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view)
            return abs(v.x) > abs(v.y)
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            guard let v = g.view else { return }
            switch g.state {
            case .began: top = g.location(in: v).y / max(1, v.bounds.height)
            case .changed: book.drag(g.translation(in: v).x, top: top, width: v.bounds.width)
            case .ended: book.letGo(false)
            default: book.letGo(true)
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = g.view, let win = v.window else { return }
            let at = g.location(in: v)
            if at.x < 28 { book.turn(1); return }
            if at.x > v.bounds.width - 28 { book.turn(-1); return }
            v.isUserInteractionEnabled = false
            var hit: UIView? = win.hitTest(g.location(in: win), with: nil)
            v.isUserInteractionEnabled = true
            while let x = hit {
                if let t = x as? AyahTextView309 { t.tapped(at: g.location(in: t)); return }
                hit = x.superview
            }
            book.again()
        }
    }
}

struct MushafBook309: View {
    @ObservedObject var book: MushafBookState309
    let theme: MushafTheme308
    let selected: Int?
    let onSelect: (MushafAyah308) -> Void

    var body: some View {
        BookSheet309(page: book.page, dir: book.dir, turned: book.turned, lean: book.lean, theme: theme, selected: selected, retry: book.retry, onAyah: onSelect)
            .overlay(BookHand309(book: book).accessibilityHidden(true))
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: Text("Next page")) { book.turn(1) }
            .accessibilityAction(named: Text("Previous page")) { book.turn(-1) }
    }
}

// ---------------------------------------------------------------------------- full screen
/// The book over the whole screen, without the bars of the phone. The screen stays on while it is open.
struct MushafFullScreen309: View {
    @ObservedObject var book: MushafBookState309
    @Binding var theme: MushafTheme308
    let selected: Int?
    let onSelect: (MushafAyah308) -> Void
    let onJump: () -> Void
    let onClose: () -> Void

    var body: some View {
        let k = theme.ink
        let all = MushafTheme308.allCases
        let next = all[((all.firstIndex(of: theme) ?? 0) + 1) % all.count]
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).foregroundColor(k.text).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Close full screen")
                Text("Page \(book.page) of 604").font(.nt(size: 14, weight: .semibold)).foregroundColor(k.text).lineLimit(1)
                Spacer(minLength: 0)
                button(theme.rawValue, "Paper colour \(theme.rawValue). Tap for \(next.rawValue)") { theme = next }
                button("Jump", "Jump to a page, juz or surah", onJump)
            }
            .padding(.leading, 4).padding(.trailing, 12)
            MushafBook309(book: book, theme: theme, selected: selected, onSelect: onSelect)
        }
        .background(k.paper.ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func button(_ text: String, _ say: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.nt(size: 12, weight: .semibold)).foregroundColor(theme.ink.text).padding(.horizontal, 12).frame(height: 32)
                .background(Capsule().fill(theme.ink.gold.opacity(0.22)))
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(say)
    }
}
