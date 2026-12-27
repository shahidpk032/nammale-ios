import UIKit

/// 3.2.0: one layout for every iPhone (same idea as Android core/Fit320.kt).
/// Pages are drawn for an iPhone 375 pt wide. fit() makes text, icons, gaps and cards larger or smaller by the same factor.
/// .nt(size:), .head() and NtIcon already include it, so do not wrap their numbers again.
enum Fit320 {
    /// Golden ratio: shape of photos and cards, and the split between a large and a small part.
    static let phi: CGFloat = 1.618
    /// The smaller part of a golden split.
    static let minor: CGFloat = 0.382
    static let designWidth: CGFloat = 375

    static var k: CGFloat = 1
    /// Width and height the pages are laid out for (points of the 375 pt design).
    static var width: CGFloat = 375
    static var height: CGFloat = 812

    static func scale(_ narrow: CGFloat) -> CGFloat { narrow <= 0 ? 1 : min(max(narrow / designWidth, 0.88), 1.15) }

    /// Called once, before the first page is drawn.
    @MainActor static func start() {
        let b = UIScreen.main.bounds
        let w = min(b.width, b.height), h = max(b.width, b.height)
        k = scale(w); width = w / k; height = h / k
    }
}

/// A size of the 375 pt design on this iPhone.
func fit(_ v: CGFloat) -> CGFloat { v * Fit320.k }
