import SwiftUI

// 3.2.0 opening, same as Android ui/Opening320.kt. Plays once when the app is started from its icon:
// the three figures of the logo come together, the name slides out, waves in the logo colours sweep up and Home rises.
// It covers the loading time. A tap skips it. It does not play with Reduce Motion, nor when a notification or link opened the app.

enum OpeningMath {
    static let intro = 1.15, sweep = 1.15
    static let steps = 24
    static let bands: [UInt32] = [0xFF20025A, 0xFF50139E, 0xFF6A22C4, 0xFFB9A5F0, 0xFF7FDCFD, 0xFFFAB8DC]
    static let dots: [UInt32] = [0xFFFAB8DC, 0xFF7FDCFD, 0xFFFDD95E]
    static let markX = 0.8516, markY = 0.323, markSize = 0.1985
    static func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }
    /// Lower edge of band k at x (0...1), as a fraction of the height.
    static func edgeY(_ k: Int, _ x: Double, _ t: Double) -> Double {
        let start = 0.075 * Double(k)
        let e = smooth(ramp(t, start, start + 0.60))
        let arc = sin(Double.pi * e)
        let tilt = 0.34 * arc * (1 - e) * (x - 0.5) * 2
        let phase = 2 * Double.pi * (0.85 * x + 0.09 * Double(k)) + 2.4 * e
        return 1.02 - 1.04 * e + tilt + 0.055 * arc * sin(phase)
    }
    static func rise(_ t: Double) -> Double { smooth(ramp(t, 0.40, 1)) }
}

@MainActor
final class Opening320: ObservableObject {
    static let shared = Opening320()
    @Published var done = false
    @Published var sweepStart: Date? = nil
}

/// Home content comes up with the last wave.
struct OpeningRise320: ViewModifier {
    @ObservedObject private var o = Opening320.shared
    func body(content: Content) -> some View {
        content
            .offset(y: o.done || o.sweepStart != nil ? 0 : 72)
            .animation(.easeInOut(duration: OpeningMath.sweep * 0.6).delay(OpeningMath.sweep * 0.4), value: o.sweepStart)
    }
}

struct OpeningOverlay320: View {
    let ready: Bool
    @ObservedObject private var o = Opening320.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var began = Date()
    @State private var introDone = false

    var body: some View {
        if !o.done {
            TimelineView(.animation) { tl in
                let intro = introDone ? 1 : OpeningMath.ramp(tl.date.timeIntervalSince(began), 0, OpeningMath.intro)
                let sweep = o.sweepStart.map { OpeningMath.ramp(tl.date.timeIntervalSince($0), 0, OpeningMath.sweep) } ?? 0
                Canvas { ctx, size in
                    drawWaves(ctx, size, sweep)
                    drawLogo(ctx, size, intro, sweep)
                }
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { introDone = true; next() }
            .accessibilityLabel(S.appName)
            .onAppear {
                if reduceMotion || NavBus.shared.request != nil { o.done = true; return }
                began = Date()
                DispatchQueue.main.asyncAfter(deadline: .now() + OpeningMath.intro) { introDone = true; next() }
            }
            .onChange(of: ready) { _ in next() }
        }
    }

    /// Waves start when the logo is complete and the app is ready.
    private func next() {
        guard ready, introDone, o.sweepStart == nil, !o.done else { return }
        o.sweepStart = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + OpeningMath.sweep) { o.done = true }
    }

    private func drawWaves(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for k in stride(from: OpeningMath.bands.count - 1, through: 0, by: -1) {
            var p = Path()
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: size.width, y: 0))
            for i in stride(from: OpeningMath.steps, through: 0, by: -1) {
                let x = Double(i) / Double(OpeningMath.steps)
                p.addLine(to: CGPoint(x: CGFloat(x) * size.width, y: CGFloat(OpeningMath.edgeY(k, x, t)) * size.height))
            }
            p.closeSubpath()
            ctx.fill(p, with: .color(Color(argb: OpeningMath.bands[k])))
        }
    }

    private func drawLogo(_ base: GraphicsContext, _ size: CGSize, _ intro: Double, _ sweep: Double) {
        let fade = 1 - OpeningMath.ramp(sweep, 0.10, 0.42)
        if fade <= 0 { return }
        let nameW = min(Double(size.width) * 0.72, 304)
        let nameH = nameW * 325 / 1058
        let midX = Double(size.width) / 2, midY = Double(size.height) * Double(Fit320.minor)
        let left = midX - nameW / 2
        let top = midY - nameH / 2 - OpeningMath.ramp(sweep, 0, 0.42) * 40
        let settle = OpeningMath.smooth(OpeningMath.ramp(intro, 0.46, 0.72))
        let side = 128 + (nameW * OpeningMath.markSize - 128) * settle
        let cx = midX + (left + nameW * OpeningMath.markX - midX) * settle
        let cy = midY + (top + nameH * OpeningMath.markY - midY) * settle
        let wipe = OpeningMath.smooth(OpeningMath.ramp(intro, 0.60, 0.94))
        if wipe > 0 {
            var c = base
            c.opacity = fade
            c.clip(to: Path(CGRect(x: left, y: top, width: nameW * wipe, height: nameH)))
            c.draw(Image("OpeningName"), in: CGRect(x: left, y: top, width: nameW, height: nameH))
        }
        for i in 0..<3 {
            let from = 0.04 + 0.05 * Double(i)
            let join = OpeningMath.smooth(OpeningMath.ramp(intro, from, from + 0.32))
            let u = side / 210
            var c = base
            c.opacity = fade * join
            c.translateBy(x: CGFloat(cx), y: CGFloat(cy))
            c.rotate(by: .degrees(-120 * Double(i)))
            c.translateBy(x: 0, y: CGFloat(-(1 - join) * side * 1.1))
            var arms = Path()
            arms.move(to: CGPoint(x: -47 * u, y: -70 * u))
            arms.addLine(to: CGPoint(x: -20 * u, y: -31 * u))
            arms.addQuadCurve(to: CGPoint(x: 20 * u, y: -31 * u), control: CGPoint(x: 0, y: -4 * u))
            arms.addLine(to: CGPoint(x: 47 * u, y: -70 * u))
            c.stroke(arms, with: .color(.white), style: StrokeStyle(lineWidth: CGFloat(22 * u), lineCap: .round, lineJoin: .round))
            c.fill(Path(ellipseIn: CGRect(x: -18 * u, y: -97 * u, width: 36 * u, height: 36 * u)), with: .color(Color(argb: OpeningMath.dots[i])))
        }
    }
}
