import SwiftUI

/// Formats "yyyy-MM-dd" (e.g. "2027-03-09") into "9 Mar 2027"; falls back to raw or "Community".
func formatEventDate296(_ raw: String, fallback: String = "Community") -> String {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return fallback }
    let parts = s.split(separator: "-")
    if parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), m >= 1, m <= 12 {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(d) \(months[m - 1]) \(y)"
    }
    return s
}
