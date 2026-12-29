import SwiftUI
import PhotosUI
import UIKit

// =====================================================================================
// 3.0.0 event cards: designed in the app (6 styles, colours, logo, photo) or the organiser's own picture, always shown whole
// =====================================================================================
struct CardData: Equatable {
    var title: String, date: String, venue: String, org: String
    var spec: EventCardSpec
    var needReg = true   // 3.0.4
}

enum EventCardPainter {
    static let W: CGFloat = 1080
    static let postH: CGFloat = 1350
    static let statusH: CGFloat = 1920

    static func niceDate(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.isLenient = false
        guard t.count >= 10, let d = f.date(from: String(t.prefix(10))) else { return t }
        f.dateFormat = "EEE d MMM yyyy"
        return f.string(from: d) + String(t.dropFirst(10))
    }

    static func data(title: String, x: [String: String]) -> CardData {
        CardData(title: title.ifBlank("Event name"), date: niceDate(x["eventDate"] ?? ""), venue: (x["venue"] ?? "").trimmed, org: (x["cardOrg"] ?? "").trimmed, spec: EventCardSpec.decode(x["cardDesign"] ?? ""), needReg: x["needReg"] != "no")
    }
    static func data(_ p: Post) -> CardData {
        data(title: p.title, x: ["eventDate": p.xs("eventDate"), "venue": p.xs("venue"), "cardOrg": p.xs("cardOrg"), "cardDesign": p.xs("cardDesign"), "needReg": p.needsReg304 ? "yes" : "no"])
    }

    private static func ui(_ argb: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((argb >> 16) & 0xFF) / 255, green: CGFloat((argb >> 8) & 0xFF) / 255, blue: CGFloat(argb & 0xFF) / 255, alpha: alpha)
    }
    private static func face(_ name: String, _ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? .boldSystemFont(ofSize: size) }
    private static let bold = "Montserrat-Bold", body = "DMSans-SemiBold"

    /// A text that fits its room. `width` is the widest line.
    private struct Block { let text: NSAttributedString; let height: CGFloat; let width: CGFloat; let box: CGFloat }

    /// Text block of `width`; the size steps down from `max` to `min` until it fits `height`.
    private static func block(_ s: String, _ width: CGFloat, _ height: CGFloat, _ big: CGFloat, _ small: CGFloat, _ color: UInt32, _ font: String, _ centre: Bool, _ lines: Int) -> Block {
        let words = s.components(separatedBy: .whitespacesAndNewlines)
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
        var size = big
        while true {
            let f = face(font, size)
            let para = NSMutableParagraphStyle()
            para.alignment = centre ? .center : .natural
            para.lineBreakMode = .byWordWrapping
            para.lineSpacing = size * 0.05
            let a = NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: ui(color), .paragraphStyle: para])
            let r = a.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: options, context: nil)
            let h = ceil(r.height)
            let lineH = f.lineHeight + para.lineSpacing
            let widest = words.map { NSAttributedString(string: $0, attributes: [.font: f]).size().width }.max() ?? 0
            let fits = h <= height && h <= lineH * (CGFloat(lines) + 0.6) && widest <= width
            if fits || size <= small { return Block(text: a, height: min(h, height), width: ceil(r.width), box: width) }
            size -= 4
        }
    }
    private static func put(_ b: Block, _ x: CGFloat, _ y: CGFloat) {
        b.text.draw(with: CGRect(x: x, y: y, width: b.box, height: b.height + 2), options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], context: nil)
    }
    private static func cover(_ img: UIImage, _ r: CGRect, _ c: CGContext) {
        guard img.size.width > 0, img.size.height > 0 else { return }
        let s = max(r.width / img.size.width, r.height / img.size.height)
        let w = img.size.width * s, h = img.size.height * s
        c.saveGState(); c.clip(to: r)
        img.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
        c.restoreGState()
    }
    private static func icon(_ id: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat) {
        UIImage(named: "ntw_" + id)?.draw(in: CGRect(x: x, y: y, width: size, height: size))
    }
    private static func fill(_ c: CGContext, _ r: CGRect, _ radius: CGFloat, _ color: UIColor) {
        color.setFill()
        UIBezierPath(roundedRect: r, cornerRadius: radius).fill()
    }

    /// Same picture every time.
    private struct Dice { var s: UInt64 = 7; mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10_000) / 10_000 } }

    private static func decor(_ c: CGContext, _ style: String, _ h: CGFloat, _ accent: UInt32) {
        let w = W
        switch style {
        case "Ring":
            c.setStrokeColor(ui(accent, 0.92).cgColor); c.setLineWidth(74)
            c.strokeEllipse(in: CGRect(x: w * 0.93 - 300, y: h * 0.16 - 300, width: 600, height: 600))
            c.setFillColor(ui(accent, 0.43).cgColor)
            c.fillEllipse(in: CGRect(x: w * 0.93 - 120, y: h * 0.16 - 120, width: 240, height: 240))
        case "Confetti":
            var r = Dice()
            let cols: [UInt32] = [0xFFFAB8DC, 0xFF7FDCFD, 0xFFFDD95E, 0xFFCDB9F7]
            for i in 0..<46 {
                let x = r.next() * w, y = r.next() * h * 0.40, s = 14 + r.next() * 22
                c.saveGState(); c.translateBy(x: x, y: y); c.rotate(by: r.next() * 2 * .pi)
                let q = i % 3 == 0 ? CGRect(x: -s * 0.6, y: -s * 0.6, width: s * 1.2, height: s * 1.2) : CGRect(x: -s, y: -s * 0.35, width: 2 * s, height: s * 0.7)
                fill(c, q, i % 3 == 0 ? s * 0.6 : 6, ui(cols[i % 4], 0.9))
                c.restoreGState()
            }
        case "Pattern":   // eight-point stars
            c.setStrokeColor(ui(accent, 0.59).cgColor); c.setLineWidth(5)
            let s: CGFloat = 74, step: CGFloat = 216
            var y: CGFloat = 60, row = 0
            while y < h * 0.42 {
                var x: CGFloat = row % 2 == 0 ? 40 : 40 + step / 2
                while x < w + s {
                    c.saveGState(); c.translateBy(x: x, y: y)
                    c.stroke(CGRect(x: -s, y: -s, width: 2 * s, height: 2 * s))
                    c.rotate(by: .pi / 4)
                    c.stroke(CGRect(x: -s, y: -s, width: 2 * s, height: 2 * s))
                    c.restoreGState()
                    x += step
                }
                y += step / 2 + 20; row += 1
            }
        case "Stripes":
            for i in 0..<5 {
                let a = w * 0.52 + CGFloat(i) * 128, slant = h * 0.30, d = h * 0.36
                c.setFillColor(ui(accent, 0.88 - CGFloat(i) * 0.10).cgColor)
                c.beginPath(); c.move(to: CGPoint(x: a, y: 0)); c.addLine(to: CGPoint(x: a + 62, y: 0)); c.addLine(to: CGPoint(x: a + 62 - slant, y: d)); c.addLine(to: CGPoint(x: a - slant, y: d)); c.closePath(); c.fillPath()
            }
        default: break
        }
    }

    private static func render(_ height: CGFloat, _ paint: (CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: height), format: f).image { paint($0.cgContext) }
    }

    /// Draws the card. The title takes whatever room is left between the organiser line on top and the date and venue below, so nothing overlaps.
    static func draw(_ d: CardData, logo: UIImage?, photo: UIImage?, height: CGFloat = postH) -> UIImage {
        render(height) { c in paint(c, d, logo, photo, height) }
    }

    private static func paint(_ c: CGContext, _ d: CardData, _ logo: UIImage?, _ photo: UIImage?, _ h: CGFloat) {
        let sp = d.spec
        let w = W, m: CGFloat = 84, wide = W - 2 * 84
        let bg = sp.background, ink = EventCardSpec.ink(sp.background), accent = sp.accent
        ui(bg).setFill(); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let split = sp.style == "Split", full = sp.style == "Photo"
        let panel: CGFloat = split ? h * 0.46 : 0
        if split || full {
            let r = CGRect(x: 0, y: 0, width: w, height: split ? panel : h)
            if let p = photo { cover(p, r, c) } else {
                ui(accent).setFill(); c.fill(r)
                icon(sp.icon, w / 2 - 190, r.height * (split ? 0.5 : 0.30) - 190, 380)
            }
            if full, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [ui(bg, 0).cgColor, ui(bg, 0.96).cgColor] as CFArray, locations: [0, 1]) {
                c.drawLinearGradient(g, start: CGPoint(x: 0, y: h * 0.24), end: CGPoint(x: 0, y: h * 0.66), options: [.drawsAfterEndLocation])
            }
        } else { decor(c, sp.style, h, accent) }

        // top: logo and organiser
        var top = m
        if let l = logo, l.size.width > 0, l.size.height > 0 {
            let k = min(330 / l.size.width, 150 / l.size.height)
            let lw = l.size.width * k, lh = l.size.height * k
            let pad: CGFloat = sp.plate ? 24 : 0
            let x: CGFloat = sp.centre ? (w - lw) / 2 : m + pad
            if sp.plate { fill(c, CGRect(x: x - pad, y: top, width: lw + 2 * pad, height: lh + 2 * pad), 28, .white) }
            l.draw(in: CGRect(x: x, y: top + pad, width: lw, height: lh))
            top += lh + 2 * pad + 26
        }
        if split { top = max(top, panel + 54) }
        let overPhoto = full && photo != nil
        // bottom: how to join, then venue and date above it
        let foot = block(d.needReg ? "Register in the Nammale Thekkepuram app" : "Everyone is welcome. Nammale Thekkepuram app", wide, 60, 30, 22, ink, body, sp.centre, 1)
        var y = h - m + 18 - foot.height
        put(foot, m, y)
        y -= 26
        ui(accent).setFill(); c.fill(CGRect(x: m, y: y, width: wide, height: 3))
        y -= 26
        if !d.venue.isEmpty { let l = block(d.venue, wide, 110, 42, 28, ink, body, sp.centre, 2); y -= l.height; put(l, m, y); y -= 14 }
        if !d.date.isEmpty {
            let l = block(d.date, wide - 56, 70, 46, 30, EventCardSpec.ink(accent), bold, false, 1)
            let bh = l.height + 34
            y -= bh
            let x: CGFloat = sp.centre ? (w - l.width - 56) / 2 : m
            fill(c, CGRect(x: x, y: y, width: l.width + 56, height: bh), bh / 2, ui(accent))
            put(l, x + 28, y + 17)
            y -= 34
        }
        // organiser: with the title on photo cards (readable on the dark part), on top elsewhere
        let org: Block? = d.org.isEmpty ? nil : block(d.org, wide, 90, 36, 26, ink, body, sp.centre, 2)
        if let o = org, !overPhoto { put(o, m, top); top += o.height + 20 }
        let taken: CGFloat = overPhoto ? (org.map { $0.height + 20 } ?? 0) : 0
        let room = max(120, y - top - taken)
        let title = block(d.title, wide, overPhoto ? min(room, h * 0.34) : room, h > postH ? 118 : 104, 40, ink, bold, sp.centre, 6)
        y -= title.height
        put(title, m, y)
        if overPhoto, let o = org { y -= o.height + 20; put(o, m, y) }
        // the event icon only when there is clear room for it
        if !split && !full && y - top > 250 {
            let s = min(210, y - top - 60)
            let ix: CGFloat = sp.centre ? (w - s) / 2 : m
            fill(c, CGRect(x: ix, y: y - s - 34, width: s, height: s), s * 0.3, ui(accent))
            icon(sp.icon, ix + s * 0.18, y - s - 34 + s * 0.18, s * 0.64)
        }
    }

    /// The organiser's own picture, whole, on a coloured page of the asked height.
    static func frame(_ card: UIImage, height: CGFloat) -> UIImage {
        render(height) { c in
            ui(0xFF20025A).setFill(); c.fill(CGRect(x: 0, y: 0, width: W, height: height))
            let foot = block("Register in the Nammale Thekkepuram app", W - 160, 60, 32, 22, 0xFFFFFFFF, body, true, 1)
            let room = height - 190
            let k = min((W - 80) / max(card.size.width, 1), room / max(card.size.height, 1))
            let w = card.size.width * k, h = card.size.height * k
            card.draw(in: CGRect(x: (W - w) / 2, y: 40 + (room - h) / 2, width: w, height: h))
            put(foot, 80, height - 100)
        }
    }

    static func jpeg(_ img: UIImage, max limit: Int = MAX_PHOTO_BYTES) -> Data? {
        var q: CGFloat = 0.9
        var out = img.jpegData(compressionQuality: q)
        while let o = out, o.count > limit, q > 0.34 { q -= 0.08; out = img.jpegData(compressionQuality: q) }
        return out
    }

    /// Logo kept as PNG so a clear background stays clear; at most 500 px.
    static func logoBytes(_ data: Data) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1; f.opaque = false
        var side: CGFloat = 500
        while true {
            let s = min(1, side / max(img.size.width, img.size.height, 1))
            let size = CGSize(width: max(1, (img.size.width * s).rounded()), height: max(1, (img.size.height * s).rounded()))
            let out = UIGraphicsImageRenderer(size: size, format: f).pngData { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
            if out.count <= MAX_PHOTO_BYTES || side < 160 { return out }
            side *= 0.75
        }
    }
}

// =====================================================================================
// The card part of the event form
// =====================================================================================
struct EventCardMaker300: View {
    @ObservedObject var vm: CreatePostModel
    @State private var upload: PhotosPickerItem? = nil
    @State private var logoItem: PhotosPickerItem? = nil
    @State private var backItem: PhotosPickerItem? = nil
    @State private var shown: UIImage? = nil
    @State private var zoom = false
    @State private var hue = 0.55
    @State private var light = 0.35

    private var spec: EventCardSpec { EventCardSpec.decode(vm.f("cardDesign")) }
    private func adjust(_ change: (inout EventCardSpec) -> Void) { var s = spec; change(&s); vm.setX("cardDesign", s.encode()) }
    private var data: CardData { EventCardPainter.data(title: vm.title, x: vm.x) }
    /// changes when the picture must be drawn again
    private var stamp: String { [data.title, data.date, data.venue, data.org, vm.f("cardDesign"), "\(data.needReg)", "\(vm.logo?.count ?? 0)", "\(vm.cardPhoto?.count ?? 0)"].joined(separator: "~") }

    var body: some View {
        let kind = vm.cardKind300
        NtCard {
            Heading("Event poster")
            ChipRow(options: ["Upload my poster", "Design here"], selected: kind == "design" ? "Design here" : "Upload my poster") { v in vm.setX("cardKind", v.hasPrefix("Design") ? "design" : "upload") }
            if kind == "design" { design } else { own }
        }
        .onAppear { if vm.f("cardKind") != kind { vm.setX("cardKind", kind) } }
        .onChange(of: upload) { i in read(i) { vm.setPhoto($0) } }
        .onChange(of: logoItem) { i in read(i) { d in if let b = d.flatMap({ EventCardPainter.logoBytes($0) }) { vm.logo = b } else { Toast.show("That picture could not be read.") } } }
        .onChange(of: backItem) { i in read(i) { d in if let b = d.flatMap({ Images.compress($0) }) { vm.cardPhoto = b } else { Toast.show("That picture could not be read.") } } }
    }

    private func read(_ item: PhotosPickerItem?, _ done: @escaping (Data?) -> Void) {
        guard let i = item else { return }
        launch { done(try? await i.loadTransferable(type: Data.self)) }
    }

    private func picker(_ title: String, _ item: Binding<PhotosPickerItem?>, filled: Bool = false) -> some View {
        PhotosPicker(selection: item, matching: .images) {
            Text(title).font(.nt(size: 14, weight: .semibold)).foregroundColor(filled ? .white : .brandText)
                .frame(maxWidth: .infinity, minHeight: 44).background(Capsule().fill(filled ? Color.indigo : Color.lavenderChip))
        }
    }

    // ---------------------------------------------------------------- the organiser's own picture
    private var saved: Bool { vm.existing.map { ($0.inlinePhoto || !$0.photoUrl.isBlank) && !vm.removePhoto } ?? false }

    @ViewBuilder private var own: some View {
        if let b = vm.photo, let i = UIImage(data: b) {
            Image(uiImage: i).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 14))
                .onTapGesture { zoom = true }
                .accessibilityLabel("Your event poster, tap to see it full screen")
                .fullScreenCover(isPresented: $zoom) { PhotoViewer(img: i) { zoom = false } }
        } else if saved, let e = vm.existing { PostPhoto(p: e) }
        else { Note("Your poster is shown whole, never cut. Members can tap it to see it full screen.") }
        let has = vm.photo != nil || saved
        HStack(spacing: 10) {
            picker(has ? "Change poster" : "Choose picture", $upload, filled: !has)
            if has { Pill(text: "Remove", filled: false, expand: true) { vm.photo = nil; vm.removePhoto = vm.existing != nil } }
        }
    }

    // ---------------------------------------------------------------- designed in the app
    private func label(_ s: String) -> some View { Text(s).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink) }

    @ViewBuilder private var design: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color.lavenderChip).aspectRatio(0.8, contentMode: .fit)
            if let i = shown { Image(uiImage: i).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityLabel("Event card preview") }
            else { ProgressView().tint(.accentText) }
        }
        .task(id: stamp) { await draw() }
        styles
        colours
        logo
        words
        Note("The card shows the title, date and venue you typed above. It updates as you type.")
    }

    private func draw() async {
        try? await Task.sleep(nanoseconds: 150_000_000)
        if Task.isCancelled { return }
        let d = data, l = vm.logo, p = vm.cardPhoto
        let img = await Task.detached(priority: .userInitiated) { EventCardPainter.draw(d, logo: l.flatMap { UIImage(data: $0) }, photo: p.flatMap { UIImage(data: $0) }) }.value
        if !Task.isCancelled { shown = img }
    }

    @ViewBuilder private var styles: some View {
        label("Style")
        ChipRow(options: EventCardSpec.styles, selected: spec.style) { v in adjust { $0.style = v } }
        if spec.style == "Photo" || spec.style == "Split" {
            HStack(spacing: 10) {
                picker(vm.cardPhoto == nil ? "Add a photo" : "Change photo", $backItem)
                if vm.cardPhoto != nil { Pill(text: "Remove", filled: false, expand: true) { vm.cardPhoto = nil } }
            }
        }
    }

    @ViewBuilder private var colours: some View {
        label("Colour")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) { ForEach(EventCardSpec.colors.indices, id: \.self) { i in swatch(i) } }
        }
        Text("Your own colour").font(.nt(size: 13)).foregroundColor(.muted)
        Slider(value: Binding(get: { hue }, set: { hue = $0; ownColour() }), in: 0...1).tint(.accentText).accessibilityLabel("Colour")
        Slider(value: Binding(get: { light }, set: { light = $0; ownColour() }), in: 0...1).tint(.accentText).accessibilityLabel("Brightness")
    }

    private func swatch(_ i: Int) -> some View {
        let c = EventCardSpec.colors[i]
        let on = spec.own.isEmpty && spec.color == i
        return Button { adjust { $0.color = i; $0.own = "" } } label: {
            Circle().fill(Color(argb: c.back)).frame(width: 38, height: 38)
                .overlay(Circle().stroke(on ? Color(argb: V3.pink) : Color.line, lineWidth: on ? 4 : 1))
                .frame(width: 48, height: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(c.name)
    }

    private func ownColour() {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(hue: CGFloat(hue), saturation: 0.72, brightness: 0.15 + CGFloat(light) * 0.85, alpha: 1).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        let hex = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
        adjust { $0.own = hex }
    }

    @ViewBuilder private var logo: some View {
        label("Your logo")
        HStack(spacing: 10) {
            picker(vm.logo == nil ? "Add logo" : "Change logo", $logoItem)
            if vm.logo != nil { Pill(text: "Remove", filled: false, expand: true) { vm.logo = nil } }
        }
        if vm.logo != nil { SwitchRow(label: "White box behind the logo", checked: spec.plate) { v in adjust { $0.plate = v } } }
        Field("Organiser name (optional)", vm.bindX("cardOrg", 60))
    }

    @ViewBuilder private var words: some View {
        label("Text position")
        ChipRow(options: ["Left", "Centre"], selected: spec.centre ? "Centre" : "Left") { v in adjust { $0.centre = v == "Centre" } }
        label("Icon")
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(EventCardSpec.icons.indices, id: \.self) { n in
                    let i = EventCardSpec.icons[n]
                    Button { adjust { $0.icon = i.id } } label: {
                        VStack(spacing: 4) { NtIcon(i.id, 32); Text(i.name).font(.nt(size: 12)).foregroundColor(.brandText) }
                            .padding(8).background(RoundedRectangle(cornerRadius: 14).fill(spec.icon == i.id ? Color.lavenderChip : Color.cardBg))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

/// Event page: the invite picture for WhatsApp, and editing the card for the organiser.
struct EventCardTools300: View {
    let p: Post
    let canEdit: Bool
    @EnvironmentObject var nav: Nav
    var body: some View {
        HStack(spacing: 10) {
            Pill(text: "Invite picture", filled: false, expand: true) { nav.go(.eventCard(p.id)) }
            // 3.0.0 (build 46): "Edit event card" now lives in the bottom Admin / Your post section of the post page
        }
    }
}

struct EventCardScreen: View {
    let id: String
    @EnvironmentObject var nav: Nav
    @StateObject private var live: LiveDoc<Post>
    @State private var tall = false
    @State private var img: UIImage? = nil

    init(id: String) {
        self.id = id
        _live = StateObject(wrappedValue: LiveDoc(Graph.posts.doc(id)) { Post.from(id: $0.documentID, data: $0.data()) })
    }

    private func make() async {
        guard let p = live.value else { return }
        img = nil
        let h = tall ? EventCardPainter.statusH : EventCardPainter.postH
        if p.xs("cardKind") != "design", let own = await PhotoStore.load(p) { img = EventCardPainter.frame(own, height: h); return }
        let logo = await Graph.posts.photoBytes(p.id + "_logo"), back = await Graph.posts.photoBytes(p.id + "_bg")
        if Task.isCancelled { return }
        img = EventCardPainter.draw(EventCardPainter.data(p), logo: logo.flatMap { UIImage(data: $0) }, photo: back.flatMap { UIImage(data: $0) }, height: h)
    }

    private func share(_ p: Post) {
        guard let i = img, let j = EventCardPainter.jpeg(i, max: 3_000_000) else { return }
        let name = "Invite " + Rx(#"[^\p{L}\p{M}\p{N} _-]"#).drop(p.title).trimmed.take(50) + ".jpg"
        let lines = [p.title, EventCardPainter.niceDate(p.xs("eventDate")), p.xs("venue").ifBlank(emirateName(p.emirate)), Links.host]
        ShareFile300.share(name: name, bytes: j, text: lines.filter { !$0.isBlank }.joined(separator: "\n"))
    }

    var body: some View {
        Screen("Invite picture", onBack: { nav.back() }, subtitle: live.value?.title) {
            if let p = live.value {
                ChipRow(options: ["Post", "WhatsApp status"], selected: tall ? "WhatsApp status" : "Post") { v in tall = v != "Post" }
                if let i = img { Image(uiImage: i).resizable().scaledToFit().frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: Corner.card)).accessibilityLabel("Invite picture") }
                else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).frame(height: 320) }
                PrimaryButton("Share on WhatsApp or other apps", enabled: img != nil) { share(p) }
                Note("To keep it in Photos, choose Save Image in the share list.")
                if p.posterUid == Graph.uid || Graph.isAdmin { SecondaryButton("Edit event card") { nav.go(.create(cat: nil, share: false, edit: p.id)) } }
            } else if live.loaded { Empty("This event is not available.") }
            else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(24) }
        }
        .fab(Route?.none)
        .task(id: "\(live.value?.id ?? "")_\(live.value?.editedAt ?? 0)_\(tall)") { await make() }
    }
}

// =====================================================================================
// 3.0.0 Emergency: ask for blood
// =====================================================================================
struct BloodHelp300: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @ObservedObject private var feed = Feed300.shared
    private var open: [Post] {
        let l = feed.posts.filter { $0.cat == .blood && $0.status == "approved" && !$0.closed && !$0.resolved && !Moderation.hidden($0) }
        return Array(l.prefix(3))
    }
    private var donorLine: String {
        guard let me = session.state.user, !me.bloodGroup.isBlank else { return "Add your blood group in your profile" }
        return "Your group: " + me.bloodGroup + ". Donor alert is " + (me.donor ? "on" : "off")
    }

    var body: some View {
        let list = open
        SectionHead("Blood requirement", action: list.isEmpty ? nil : "See all") { nav.go(.cat("blood")) }
        NtCard(bg: Color(argb: 0xFFFFE6E6)) {
            HStack(spacing: 12) {
                NtIcon("blood", 46)
                VStack(alignment: .leading, spacing: 2) {
                    Heading("Need blood urgently?")
                    Text("We alert members whose blood group matches.").font(.nt(size: 14)).foregroundColor(.ink)
                }
            }
            PrimaryButton("Request blood") { nav.go(.create(cat: Cat.blood.rawValue, share: false, edit: nil)) }
        }
        ForEach(list) { p in card(p) }
        RowList { ListRow("blood", "I am willing to donate", donorLine, last: true) { nav.go(.profile) } }
    }

    private func card(_ p: Post) -> some View {
        NtCard(onClick: { nav.go(.post(p.id)) }) {
            HStack(spacing: 12) {
                Text(p.xs("bloodGroup").ifBlank("?")).font(.head(16)).foregroundColor(.urgentRed).frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 16).fill(Color(argb: 0xFFFFE6E6)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.title).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                    Text([p.xs("hospital"), p.xs("neededBy")].filter { !$0.isBlank }.joined(separator: " · ")).font(.nt(size: 13)).foregroundColor(.muted)
                }
            }
            CallWhatsAppRow(onCall: { Outbound.call(Outbound.contactFor(p)) }, onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) }, waLabel: "I can donate")
        }
    }
}
