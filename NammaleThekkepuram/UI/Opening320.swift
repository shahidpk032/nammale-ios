import Foundation

/// 3.0.3 build 62: fluid logo opening. Same numbers as Android core/OpeningMath.kt.
/// The opening always finishes by itself. It never waits for a touch, and it never waits for loading.
enum OpeningMath {
    static let total: Double = 3.60
    static let safety: Double = 4.15
    static let skip: Double = 0.22

    static let dotsEnd = 0.75
    static let logoStart = 0.55
    static let logoEnd = 1.45
    static let exitStart = 2.80
    static let exitEnd = 3.55
    /// 3.0.4: "An initiative by FCB Dubai" comes in after the logo has settled.
    static let creditStart = 1.35
    static let creditEnd = 1.85

    static let dots: [UInt32] = [0xFFFAB8DC, 0xFF7FDCFD, 0xFFFDD95E]

    static func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t - a) / (b - a))) }
    static func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    static func spring(_ t: Double) -> Double {
        let x = min(1, max(0, t)) - 1
        let c1 = 1.35
        let c3 = c1 + 1
        return 1 + c3 * x * x * x + c1 * x * x
    }

    static func dotsIn(_ sec: Double) -> Double { smooth(ramp(sec, 0, dotsEnd)) }

    static func dotsAlpha(_ sec: Double) -> Double {
        let appear = smooth(ramp(sec, 0, 0.18))
        let leave = 1 - smooth(ramp(sec, 0.85, 1.35))
        return appear * leave
    }

    static func bloom(_ sec: Double) -> Double { smooth(ramp(sec, 0, 0.80)) }

    /// Gentle breathing of the bloom after it has opened.
    static func bloomBreath(_ sec: Double) -> Double { 1 + 0.04 * sin(sec * 2.5) }

    static func logoReveal(_ sec: Double) -> Double { ramp(sec, logoStart, logoEnd) }

    static func logoAlpha(_ sec: Double) -> Double {
        smooth(logoReveal(sec)) * (1 - smooth(ramp(sec, exitStart, exitEnd)))
    }

    static func logoScale(_ sec: Double) -> Double {
        let enter = 0.86 + 0.14 * spring(logoReveal(sec))
        let exit = 1 + 0.07 * smooth(ramp(sec, exitStart, exitEnd))
        return enter * exit
    }

    static func logoLift(_ sec: Double) -> Double {
        let enter = (1 - smooth(logoReveal(sec))) * 22
        let exit = -16 * smooth(ramp(sec, exitStart, exitEnd))
        return enter + exit
    }

    static func shimmer(_ sec: Double) -> Double { ramp(sec, 0.95, 1.80) }

    static func creditAlpha(_ sec: Double) -> Double { smooth(ramp(sec, creditStart, creditEnd)) * (1 - smooth(ramp(sec, exitStart, exitEnd))) }
    static func creditLift(_ sec: Double) -> Double { (1 - smooth(ramp(sec, creditStart, creditEnd))) * 12 + min(logoLift(sec), 0) }

    static func curtain(_ sec: Double) -> Double { 1 - smooth(ramp(sec, exitStart, exitEnd)) }

    static func rise(_ sec: Double) -> Double { smooth(ramp(sec, exitStart, exitEnd)) }

    static func finished(_ elapsed: Double) -> Bool { elapsed >= total }
    static func safetyFinished(_ elapsed: Double) -> Bool { elapsed >= safety }

    static func dotOffset(_ i: Int, _ sec: Double) -> (Double, Double) {
        let p = dotsIn(sec)
        let base = -Double.pi / 2 + Double(i) * (2 * Double.pi / 3)
        let angle = base + (1 - p) * 1.35
        let radius = 1.65 - 1.15 * p
        return (cos(angle) * radius, sin(angle) * radius)
    }

    static func dotPulse(_ i: Int, _ sec: Double) -> Double {
        1 + 0.10 * sin(sec * 5.2 + Double(i) * 1.7)
    }
}

import SwiftUI

// 3.0.3 build 62: fluid logo opening, same as Android ui/Opening320.kt.
// A soft purple bloom and the three community dots glide in, the NAMMALE THEKKEPURAM logo springs in
// with one glass shimmer, then the purple curtain dissolves into Home.
// It always opens by itself after 3.6 seconds (hard stop at 4.15 seconds). A tap skips it.
// It does not play with Reduce Motion, nor when a notification or link opened the app.

@MainActor
final class Opening320: ObservableObject {
    static let shared = Opening320()
    @Published var done = false
    @Published var startedAt: Date? = nil
    @Published var skipAt: Date? = nil
    private var armed = false

    /// Starts the clock and the two finish timers once. The timers live on the shared object,
    /// so they are not lost if the overlay is redrawn, and they do not depend on a touch.
    func begin(skipImmediately: Bool) {
        guard !armed, !done else { return }
        armed = true
        if skipImmediately {
            done = true
            return
        }
        startedAt = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + OpeningMath.total) { [weak self] in
            self?.finish()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + OpeningMath.safety) { [weak self] in
            self?.finish()
        }
    }

    func skip() {
        guard !done else { return }
        if skipAt == nil { skipAt = Date() }
        DispatchQueue.main.asyncAfter(deadline: .now() + OpeningMath.skip) { [weak self] in
            self?.finish()
        }
    }

    func finish() {
        done = true
    }

    func elapsed(at date: Date) -> Double {
        guard let startedAt else { return 0 }
        return max(0, date.timeIntervalSince(startedAt))
    }

    func skipFade(at date: Date) -> Double {
        guard let skipAt else { return 1 }
        return 1 - OpeningMath.smooth(OpeningMath.ramp(date.timeIntervalSince(skipAt), 0, OpeningMath.skip))
    }
}

/// Home content rises gently as the purple curtain opens.
struct OpeningRise320: ViewModifier {
    @ObservedObject private var o = Opening320.shared
    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: o.done)) { tl in
            let sec = o.elapsed(at: tl.date)
            let lift = o.done ? 0 : (1 - OpeningMath.rise(sec)) * 28
            content.offset(y: lift)
        }
    }
}

struct OpeningOverlay320: View {
    let ready: Bool
    @ObservedObject private var o = Opening320.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !o.done {
            TimelineView(.animation) { tl in
                let sec = o.elapsed(at: tl.date)
                let fade = o.skipFade(at: tl.date)
                OpeningScene320(sec: sec)
                    .opacity(fade)
            }
            .ignoresSafeArea()
            .contentShape(Rectangle())
            .onTapGesture { o.skip() }
            .accessibilityLabel("\(S.appName). An initiative by FCB Dubai")
            .onAppear { start() }
            .task { start() }
        }
    }

    private func start() {
        o.begin(skipImmediately: reduceMotion || NavBus.shared.request != nil)
    }
}

private struct OpeningScene320: View {
    let sec: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let logoW = min(w * 0.78, 320)
            ZStack {
                RadialGradient(
                    colors: [Color(argb: 0xFF50139E), Color(argb: 0xFF2A0670), Color(argb: 0xFF20025A)],
                    center: .center,
                    startRadius: 8,
                    endRadius: max(w, h) * 0.78
                )
                bloom(width: w, height: h)
                dots(width: w, height: h, logoW: logoW)
                logo(logoW: logoW)
            }
            .frame(width: w, height: h)
            .opacity(OpeningMath.curtain(sec))
        }
    }

    private func bloom(width: CGFloat, height: CGFloat) -> some View {
        let b = OpeningMath.bloom(sec)
        return Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color(argb: 0xFFB9A5F0).opacity(0.55 * b),
                        Color(argb: 0xFF6A22C4).opacity(0.28 * b),
                        Color.clear,
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: min(width, height) * 0.55
                )
            )
            .frame(width: min(width, height) * (0.55 + 0.55 * b) * CGFloat(OpeningMath.bloomBreath(sec)), height: min(width, height) * (0.55 + 0.55 * b) * CGFloat(OpeningMath.bloomBreath(sec)))
            .blur(radius: 18)
            .opacity(b)
    }

    private func dots(width: CGFloat, height: CGFloat, logoW: CGFloat) -> some View {
        let alpha = OpeningMath.dotsAlpha(sec)
        let orbit = logoW * 0.28
        return ZStack {
            ForEach(0..<3, id: \.self) { i in
                let p = OpeningMath.dotOffset(i, sec)
                let pulse = OpeningMath.dotPulse(i, sec)
                Circle()
                    .fill(Color(argb: OpeningMath.dots[i]))
                    .frame(width: 16, height: 16)
                    .scaleEffect(pulse)
                    .shadow(color: Color(argb: OpeningMath.dots[i]).opacity(0.7), radius: 8)
                    .offset(x: CGFloat(p.0) * orbit, y: CGFloat(p.1) * orbit)
                    .opacity(alpha)
            }
        }
        .frame(width: width, height: height)
    }

    private func logo(logoW: CGFloat) -> some View {
        let shimmer = OpeningMath.shimmer(sec)
        return Image("LogoWhite")
            .resizable()
            .scaledToFit()
            .frame(width: logoW)
            .overlay {
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.0), Color.white.opacity(0.72), Color.white.opacity(0.0), .clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: logoW * 0.42)
                .offset(x: CGFloat(shimmer * 1.6 - 0.8) * logoW)
                .mask(
                    Image("LogoWhite")
                        .resizable()
                        .scaledToFit()
                        .frame(width: logoW)
                )
                .opacity(shimmer > 0 && shimmer < 1 ? 1 : 0)
                .allowsHitTesting(false)
            }
            .scaleEffect(OpeningMath.logoScale(sec))
            .offset(y: CGFloat(OpeningMath.logoLift(sec)))
            .opacity(OpeningMath.logoAlpha(sec))
            .overlay(alignment: .bottom) { credit.alignmentGuide(.bottom) { $0[.top] - 24 } }
    }

    /// 3.0.4: "An initiative by / FCB Dubai" under the logo.
    private var credit: some View {
        VStack(spacing: 0) {
            Text("An initiative by").font(.nt(size: 14, weight: .medium)).opacity(0.9)
            Text("FCB Dubai").font(.head(24))
        }
        .foregroundColor(.white)
        .fixedSize()
        .offset(y: CGFloat(OpeningMath.creditLift(sec)))
        .opacity(OpeningMath.creditAlpha(sec))
    }
}
