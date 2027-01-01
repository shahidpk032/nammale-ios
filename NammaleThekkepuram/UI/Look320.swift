import SwiftUI

// 3.2.0 look, same pieces as Android ui/Look320.kt and util/DateWords.kt.
// Saved values do not change: dates stay yyyy-MM-dd and times stay HH:mm.

/// A button gives way a little under the finger.
struct PressStyle320: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Dates and times in words. Anything else a member typed is shown as it is.
enum DateWords {
    private static func words(_ ms: Int64, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
    }
    /// "Today", "Tomorrow", "Yesterday", "Sun, 17 Jan" this year, "Sun, 17 Jan 2027" in another year.
    static func short(_ raw: String, now: Date = Date()) -> String {
        guard let ms = parseDate(raw) else { return raw.trimmed }
        let day = Date(timeIntervalSince1970: Double(ms) / 1000)
        let cal = Calendar(identifier: .gregorian)
        let gap = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: day)).day ?? 99
        switch gap {
        case 0: return "Today"
        case 1: return "Tomorrow"
        case -1: return "Yesterday"
        default: return cal.component(.year, from: day) == cal.component(.year, from: now) ? words(ms, "EEE, d MMM") : full(raw)
        }
    }
    /// "Sun, 17 Jan 2027"
    static func full(_ raw: String) -> String {
        guard let ms = parseDate(raw) else { return raw.trimmed }
        return words(ms, "EEE, d MMM yyyy")
    }
    static func hourMinute(_ raw: String) -> (Int, Int)? {
        let p = raw.trimmed.split(separator: ":")
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]), (0...23).contains(h), (0...59).contains(m) else { return nil }
        return (h, m)
    }
    /// "7:15 AM" from "07:15"
    static func time(_ raw: String) -> String {
        guard let t = hourMinute(raw) else { return raw.trimmed }
        return String(format: "%d:%02d %@", t.0 % 12 == 0 ? 12 : t.0 % 12, t.1, t.0 < 12 ? "AM" : "PM")
    }
    static func ymd(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }
}

/// "Offer headline (e.g. 15% off for members)" = label "Offer headline" and hint "e.g. 15% off for members".
enum LabelWords {
    static func split(_ label: String) -> (name: String, example: String?) {
        guard label.hasSuffix(")"), let open = label.range(of: " ("), let eg = label.range(of: "e.g. "), eg.lowerBound >= open.upperBound else { return (label, nil) }
        let name = String(label[..<open.lowerBound])
        let example = String(label[eg.lowerBound...].dropLast())
        let before = String(label[open.upperBound..<eg.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        if before.isEmpty { return (name, example) }
        return before.lowercased() == "optional" ? (name + " (optional)", example) : (name, before + ", " + example)
    }
}

private struct PickFrame320<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: fit(4)) {
            Text(label).font(.nt(size: 12)).foregroundColor(.muted)
            HStack(spacing: fit(8)) { content() }
                .padding(.horizontal, Compact.card).frame(maxWidth: .infinity, minHeight: fit(50), alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Corner.item).fill(Color.cardBg))
                .overlay(RoundedRectangle(cornerRadius: Corner.item).stroke(Color.line, lineWidth: 1))
        }
    }
}

/// Date from the calendar.
struct DateField: View {
    let label: String
    @Binding var value: String
    var optional = false
    var body: some View {
        PickFrame320(label: label) {
            if let ms = parseDate(value) {
                DatePicker("", selection: Binding(get: { Date(timeIntervalSince1970: Double(ms) / 1000) }, set: { value = DateWords.ymd($0) }), displayedComponents: .date)
                    .labelsHidden().accessibilityLabel(label)
                Spacer(minLength: 0)
                if optional { Button("Clear") { value = "" }.font(.nt(size: 14, weight: .semibold)).foregroundColor(.accentText) }
            } else {
                Button { value = DateWords.ymd(Date()) } label: {
                    HStack {
                        Text(value.isBlank ? "Choose a date" : value).font(.nt(size: 16)).foregroundColor(.muted)
                        Spacer(minLength: 0)
                        Image(systemName: "calendar").foregroundColor(.accentText)
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle320())
            }
        }
    }
}

/// Time from the clock.
struct TimeField: View {
    let label: String
    @Binding var value: String
    var body: some View {
        PickFrame320(label: label) {
            if let t = DateWords.hourMinute(value) {
                DatePicker("", selection: Binding(
                    get: { Calendar.current.date(bySettingHour: t.0, minute: t.1, second: 0, of: Date()) ?? Date() },
                    set: { d in
                        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                        value = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
                    }), displayedComponents: .hourAndMinute)
                    .labelsHidden().accessibilityLabel(label)
                Spacer(minLength: 0)
            } else {
                Button { value = "08:00" } label: {
                    HStack {
                        Text(value.isBlank ? "Choose a time" : value).font(.nt(size: 16)).foregroundColor(.muted)
                        Spacer(minLength: 0)
                        Image(systemName: "clock").foregroundColor(.accentText)
                    }.contentShape(Rectangle())
                }.buttonStyle(PressStyle320())
            }
        }
    }
}
