import SwiftUI
import UIKit

// =====================================================================================
// 2.8.5 iPhone port of ui/Snap.kt (Android 2.0.5 "Thanos snap"):
// the card is captured once, broken into small squares, and each square drifts up and to the
// right while fading, sweeping from left to right, like dust in the wind. Then the space closes.
// Shown only the first time a member sees a post after it expired (Local205 "shown" record), then never again.
// Reduce Motion: a simple fade instead of the particles.
// =====================================================================================

struct SnapParticle {
    let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
    let delay: Double, vx: CGFloat, vy: CGFloat
}

/// Small deterministic generator (same idea as Kotlin Random(seed): the pattern is stable across redraws).
private struct SnapRandom {
    private var s: UInt64
    init(seed: UInt64) { s = seed &* 6364136223846793005 &+ 1442695040888963407 }
    mutating func next() -> Double {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return Double((s >> 33) & 0x7FFF_FFFF) / Double(0x8000_0000)
    }
}

func snapParticles(width: CGFloat, height: CGFloat, cell: CGFloat, seed: UInt64 = 7) -> [SnapParticle] {
    var r = SnapRandom(seed: seed)
    var out: [SnapParticle] = []
    guard width > 0, height > 0, cell > 0 else { return out }
    var y: CGFloat = 0
    while y < height {
        var x: CGFloat = 0
        let h = min(cell, height - y)
        while x < width {
            let w = min(cell, width - x)
            let sweep = Double(x / max(1, width))
            let delay = min(0.8, max(0, sweep * 0.6 + r.next() * 0.25))
            let vx = CGFloat(40 + r.next() * 160)
            let vy = -CGFloat(30 + r.next() * 140)
            out.append(SnapParticle(x: x, y: y, w: w, h: h, delay: delay, vx: vx, vy: vy))
            x += cell
        }
        y += cell
    }
    return out
}

struct SnapDissolve<Content: View>: View {
    var play: Bool = true
    let onDone: () -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @EnvironmentObject private var nav: Nav   // PostCard's manage menu reads it; passed on to the off-screen render
    @State private var image: UIImage? = nil
    @State private var size: CGSize = .zero
    @State private var start: Date? = nil
    @State private var fade: Double = 1
    @State private var fading = false
    @State private var collapse: CGFloat = 1
    @State private var started = false
    @State private var finished = false

    private let holdMs = 350.0        // let the member see the card first
    private let snapMs = 1500.0
    private let fadeMs = 600.0        // Reduce Motion
    private let collapseMs = 250.0

    var body: some View {
        Group {
            if fading {
                content()
                    .opacity(fade)
                    .frame(height: size.height * collapse, alignment: .top)
                    .clipped()
            } else if let img = image {
                TimelineView(.animation) { tl in
                    let t = progress(at: tl.date)
                    Canvas { ctx, _ in draw(img, t: t, in: &ctx) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: size.height * collapse, alignment: .top)
                .clipped()
            } else {
                content()
                    .background(GeometryReader { g in
                        Color.clear
                            .onAppear { size = g.size }
                            .onChange(of: g.size) { size = $0 }
                    })
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: play && size.width > 0) { await run() }
    }

    private func progress(at date: Date) -> Double {
        guard let s = start else { return 0 }
        return min(1, max(0, date.timeIntervalSince(s) * 1000 / snapMs))
    }

    private func draw(_ img: UIImage, t: Double, in ctx: inout GraphicsContext) {
        let cell: CGFloat = 5
        let resolved = ctx.resolve(Image(uiImage: img))
        for p in snapParticles(width: size.width, height: size.height, cell: cell) {
            // each square starts once the sweep reaches it
            let local = min(1, max(0, (t - p.delay) / max(1 - p.delay, 0.2)))
            let alpha = 1 - local
            if alpha <= 0 { continue }
            let e = CGFloat(local * local)
            let dx = p.vx * e
            let dy = p.vy * e
            let dst = CGRect(x: p.x + dx, y: p.y + dy, width: p.w, height: p.h)
            var c = ctx
            c.opacity = alpha
            c.clip(to: Path(dst))
            // draw the whole snapshot shifted so this square lands on dst
            c.draw(resolved, in: CGRect(x: dx, y: dy, width: size.width, height: size.height))
        }
    }

    @MainActor private func run() async {
        guard play, size.width > 0, size.height > 0, !started else { return }
        started = true
        try? await Task.sleep(nanoseconds: UInt64(holdMs * 1_000_000))
        if reduceMotion {
            fading = true
            withAnimation(.linear(duration: fadeMs / 1000)) { fade = 0 }
            try? await Task.sleep(nanoseconds: UInt64(fadeMs * 1_000_000))
        } else {
            let renderer = ImageRenderer(content: content().frame(width: size.width)
                .environment(\.colorScheme, .light).environmentObject(nav))
            renderer.scale = displayScale
            guard let img = renderer.uiImage else { done(); return }
            image = img
            start = Date()
            try? await Task.sleep(nanoseconds: UInt64(snapMs * 1_000_000))
        }
        withAnimation(.linear(duration: collapseMs / 1000)) { collapse = 0 }
        try? await Task.sleep(nanoseconds: UInt64(collapseMs * 1_000_000))
        done()
    }

    private func done() {
        guard !finished else { return }
        finished = true
        onDone()
    }
}

// =====================================================================================
// Where the snaps play: category lists as on Android, plus the iPhone Home feed (owner 17 Dec: vanishing animation on the homepage also)
// =====================================================================================

/// 2.8.5: Carry for me posts stay inside their tile, so they never show (or vanish) on the Home feed.
enum SnapHome {
    static func allowed(_ p: Post) -> Bool { p.category != Cat.carry.rawValue && p.category != Cat.gems.rawValue }   // 2.8.7 Hidden Gems never on Home
}

@MainActor
final class SnapTracker: ObservableObject {
    @Published private(set) var snaps: [Post] = []

    /// Port of rememberSnaps: forget posts that are live again (extended), find expired posts this member saw,
    /// then remember what is on screen now.
    func update(_ posts: [Post]?, cats: Set<String>?) {
        guard let list = posts else { return }
        let l5 = Graph.local205
        let live = Set(list.map { $0.id })
        l5.forgetShown(Array(live))
        let due = l5.dueToSnap(cats).filter { !live.contains($0.id) }
        l5.rememberShown(list)
        if !due.isEmpty {
            var seen = Set(snaps.map { $0.id })
            for p in due where !seen.contains(p.id) { snaps.append(p); seen.insert(p.id) }
        }
    }

    func remove(_ id: String) { snaps.removeAll { $0.id == id } }
}

/// One expired post drawn once more as it crumbles (Android SnapItem uses the full PostCard).
struct SnapItem: View {
    let p: Post
    var compact = false
    let onGone: () -> Void
    @State private var gone = false
    var body: some View {
        if !gone {
            SnapDissolve(play: true, onDone: {
                Graph.local205.snapped(p.id)
                gone = true
                onGone()
            }) {
                if compact {
                    HomeFeedCard(r: HomeFeedLogic.post(p), onOpen: {})
                } else {
                    PostCard(p: p, onOpen: {}, onCall: {}, onWhatsApp: {})
                }
            }
        }
    }
}
