import SwiftUI

// =====================================================================================
// 3.1.0 design system (port of Android ui/Design310.kt).
//  Grid   every padding, gap, size and corner is a multiple of 8 pt; 4 pt is the only half step.
//  Type   12 caption, 14 body, 16 card title, 20 section title, 24 page title, 32 display.
//  Light  ambient light from the logo colours (pink, sky, yellow) on brand indigo & violet.
//  Glass  BASE = cards on the page, RAISED = lead cards, FLOAT = floating bars & panels. Every card has the same 16 pt corner.
//         Purple cards (Member Card, lead cards) use BrandGloss.
// =====================================================================================

enum Ts {
    static let caption: CGFloat = 12
    static let body: CGFloat = 14
    static let card: CGFloat = 16
    static let section: CGFloat = 20
    static let page: CGFloat = 24
    static let display: CGFloat = 32
}

enum Grid {
    static var half: CGFloat { fit(4) }
    static var x1: CGFloat { fit(8) }
    static var x2: CGFloat { fit(16) }
    static var x3: CGFloat { fit(24) }
    static var x4: CGFloat { fit(32) }
    static var x5: CGFloat { fit(40) }
    static var x6: CGFloat { fit(48) }
    static var x7: CGFloat { fit(56) }
    static var x8: CGFloat { fit(64) }
}

enum Corner {
    static var small: CGFloat { fit(8) }
    static var item: CGFloat { fit(16) }
    static var card: CGFloat { fit(16) }   // 3.2.0: cards, tiles and dialogs share one corner
    static var hero: CGFloat { fit(32) }
}

/// 3.0.9 compact layout: one set of sizes for every page, same numbers as Android ui/Design310.kt.
enum Compact {
    /// edge of the page
    static var side: CGFloat { fit(12) }
    /// inside a card
    static var card: CGFloat { fit(12) }
    /// between two cards, and between two buttons
    static var gap: CGFloat { fit(8) }
    /// between two lines of a card
    static var line: CGFloat { fit(4) }
    /// page bar: back, title, search
    static var bar: CGFloat { fit(52) }
    /// round button in the page bar
    static var round: CGFloat { fit(40) }
    /// main button across the page
    static var button: CGFloat { fit(46) }
    /// button inside a card
    static var pill: CGFloat { fit(38) }
    /// choice chip
    static var chip: CGFloat { fit(34) }
    /// row of a list
    static var row: CGFloat { fit(54) }
    /// text field
    static var field: CGFloat { fit(48) }
}

private struct AdSpaceKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    /// Height of the advert below the pill, 0 when there is none.
    var adSpace309: CGFloat {
        get { self[AdSpaceKey.self] }
        set { self[AdSpaceKey.self] = newValue }
    }
}

/// Room at the end of a page: the pill, a loaded advert, and the Post button only on pages that have one.
struct PageEnd309: View {
    @Environment(\.adSpace309) private var ad
    @Environment(\.screenRoute) private var route
    @EnvironmentObject private var nav: Nav
    var body: some View { Color.clear.frame(height: NavConst310.pill + ad + (nav.fabs[route] != nil ? fit(60) : fit(8))).accessibilityHidden(true) }
}

enum Glass { case base, raised, float }

struct GlowSpec {
    let color: Color
    let x: CGFloat
    let y: CGFloat
    let reach: CGFloat
}

struct AmbientBackground: View {
    let base: LinearGradient
    let glows: [GlowSpec]
    var ring: Color? = nil

    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            let h = max(geo.size.height, 1)
            ZStack {
                base
                if let ring {
                    Circle()
                        .stroke(
                            LinearGradient(colors: [ring, ring.opacity(0.2)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 56
                        )
                        .frame(width: fit(416), height: fit(416))
                        .position(x: w + 24, y: 184)
                }
                ForEach(Array(glows.enumerated()), id: \.offset) { _, g in
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: g.color, location: 0),
                            .init(color: g.color.opacity(0.42), location: 0.45),
                            .init(color: g.color.opacity(0), location: 1),
                        ]),
                        center: UnitPoint(x: g.x, y: g.y),
                        startRadius: 0,
                        endRadius: max(w * g.reach, 1)
                    )
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .allowsHitTesting(false)
    }
}

struct PageLightModifier: ViewModifier {
    var tint: Color? = nil
    @ObservedObject private var theme = ThemePref302.shared

    func body(content: Content) -> some View {
        let night = theme.dark
        let lead = tint ?? Color(argb: V3.lilac)
        let glows: [GlowSpec] = night ? [
            GlowSpec(color: Color.violet.opacity(0.55), x: 0.95, y: 0.05, reach: 1.0),
            GlowSpec(color: lead.opacity(0.10), x: 0.0, y: 0.30, reach: 0.9),
            GlowSpec(color: Color(argb: V3.sky).opacity(0.06), x: 1.0, y: 0.85, reach: 0.9),
        ] : [
            GlowSpec(color: lead.opacity(0.42), x: 1.0, y: 0.10, reach: 1.0),
            GlowSpec(color: Color(argb: V3.sky).opacity(0.20), x: 0.0, y: 0.45, reach: 0.9),
            GlowSpec(color: Color(argb: V3.pink).opacity(0.22), x: 1.0, y: 0.85, reach: 1.0),
        ]
        content.background(
            AmbientBackground(
                base: LinearGradient(colors: [Color.pageBg, Color.pageBg], startPoint: .top, endPoint: .bottom),
                glows: glows
            )
            .ignoresSafeArea()
        )
    }
}

struct HeroLightBackground: View {
    let nextPrayer: String

    var body: some View {
        let pink = Color(argb: V3.pink)
        let sky = Color(argb: V3.sky)
        let warm = Color(argb: 0xFFFFB08A)
        let pair: (Color, Color) = {
            switch nextPrayer {
            case "Fajr": return (sky.opacity(0.22), Color.violet.opacity(0.70))
            case "Dhuhr": return (sky.opacity(0.34), warm.opacity(0.20))
            case "Asr": return (warm.opacity(0.40), Color.violet.opacity(0.70))
            case "Maghrib": return (pink.opacity(0.42), warm.opacity(0.26))
            default: return (pink.opacity(0.24), Color.violet.opacity(0.80))
            }
        }()
        AmbientBackground(
            base: LinearGradient(colors: [Color.heroTop, Color.heroBottom], startPoint: .top, endPoint: .bottom),
            glows: [
                GlowSpec(color: pair.0, x: 0.98, y: 0.10, reach: 0.85),
                GlowSpec(color: pair.1, x: 0.0, y: 0.95, reach: 0.95),
            ],
            ring: Color(argb: 0xFF6A22C4).opacity(0.62)
        )
    }
}

struct HeaderLightBackground: View {
    let color: Color

    var body: some View {
        AmbientBackground(
            base: LinearGradient(colors: [color, color], startPoint: .top, endPoint: .bottom),
            glows: [
                GlowSpec(color: Color.white.opacity(0.62), x: 0.05, y: 0.0, reach: 0.75),
                GlowSpec(color: Color.violet.opacity(0.16), x: 1.0, y: 1.0, reach: 0.60),
            ]
        )
    }
}

/// The colour of the day on Home (the countdown): it follows the next prayer.
func prayerTint(_ nextPrayer: String) -> Color {
    switch nextPrayer {
    case "Fajr": return Color(argb: 0xFF9DB8FF)
    case "Dhuhr": return Color(argb: V3.sky)
    case "Asr": return Color(argb: V3.yellow)
    case "Maghrib": return Color(argb: V3.pink)
    default: return Color(argb: V3.lilac)
    }
}

/// The glossy brand purple of the Member Card and every lead card: indigo to violet, two soft lights and a bright upper edge.
struct BrandGloss: View {
    var radius: CGFloat = Corner.card
    var light: Color = Color(argb: V3.pink)
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        AmbientBackground(
            base: LinearGradient(colors: [.indigo, .violet], startPoint: .topLeading, endPoint: .bottomTrailing),
            glows: [
                GlowSpec(color: light.opacity(0.28), x: 1.0, y: 0.0, reach: 0.60),
                GlowSpec(color: Color(argb: V3.sky).opacity(0.16), x: 0.0, y: 1.0, reach: 0.60),
            ]
        )
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

struct GlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let level: Glass
    var tint: Color? = nil
    @ObservedObject private var theme = ThemePref302.shared

    func body(content: Content) -> some View {
        let night = theme.dark
        let fillAlpha: Double = {
            if level == .float { return 1.0 }
            if night && tint != nil { return 0.96 }
            if level == .raised { return 0.86 }
            return 0.72
        }()
        let bottomAlpha = level == .float ? 0.98 : max(fillAlpha - 0.10, 0.50)
        let bodyColor = tint ?? (night ? Color(argb: 0xFF2A2050) : Color.white)
        let fill = LinearGradient(
            colors: [bodyColor.opacity(fillAlpha), bodyColor.opacity(bottomAlpha)],
            startPoint: .top, endPoint: .bottom
        )
        let rim = night
            ? LinearGradient(colors: [Color.white.opacity(0.20), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color.white, Color(argb: 0xFFDCD0F2)], startPoint: .top, endPoint: .bottom)
        let shade = night ? Color.black : Color.violet
        let shadowSpec: (Double, CGFloat, CGFloat)? = {
            switch level {
            case .base: return nil   // 3.0.3: zero offscreen shadow pass on scrolling cards
            case .raised: return (night ? 0.22 : 0.10, 8, 4)
            case .float: return (night ? 0.30 : 0.16, 10, 4)
            }
        }()
        content
            .background {
                if let sh = shadowSpec {
                    shape.fill(fill).shadow(color: shade.opacity(sh.0), radius: sh.1, y: sh.2)
                } else {
                    shape.fill(fill)
                }
            }
            .overlay(shape.strokeBorder(rim, lineWidth: 1))
            .clipShape(shape)
    }
}

struct HeroGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let level: Glass

    func body(content: Content) -> some View {
        let top: Double = {
            switch level {
            case .base: return 0.16
            case .raised: return 0.20
            case .float: return 0.22
            }
        }()
        content
            .background(
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(top), Color.white.opacity(top * 0.45)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.42), Color.white.opacity(0.08)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 1
                )
            )
            .clipShape(shape)
    }
}

extension View {
    func pageLight(tint: Color? = nil) -> some View {
        modifier(PageLightModifier(tint: tint))
    }

    func glass(cornerRadius: CGFloat = Corner.card, level: Glass = .base, tint: Color? = nil) -> some View {
        modifier(GlassModifier(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), level: level, tint: tint))
    }

    func glassCapsule(level: Glass = .float, tint: Color? = nil) -> some View {
        modifier(GlassModifier(shape: Capsule(), level: level, tint: tint))
    }

    func glassCircle(level: Glass = .float, tint: Color? = nil) -> some View {
        modifier(GlassModifier(shape: Circle(), level: level, tint: tint))
    }

    func heroGlass(cornerRadius: CGFloat = Corner.card, level: Glass = .base) -> some View {
        modifier(HeroGlassModifier(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous), level: level))
    }

    func heroGlassCapsule(level: Glass = .base) -> some View {
        modifier(HeroGlassModifier(shape: Capsule(), level: level))
    }

    func heroGlassCircle(level: Glass = .base) -> some View {
        modifier(HeroGlassModifier(shape: Circle(), level: level))
    }

    func heroInlay(cornerRadius: CGFloat = Corner.item) -> some View {
        background(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color(argb: 0xFF14003F).opacity(0.42)))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
