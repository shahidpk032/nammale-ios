import Foundation

/// 2.0.4 Demise News: the relative's WhatsApp number = country code + local number (port of CreatePost.kt helpers).
enum Family {
    static func dial(country: String, other: String) -> String {
        !country.isEmpty ? country : other.filter { $0.isNumber }
    }

    /// E.164 for the relative's WhatsApp, e.g. +971501234567 / +919876543210 / +966512345678
    static func number(country: String, other: String, local: String) -> String {
        let d = dial(country: country, other: other)
        // 2.8.2: shared normaliser (drops the trunk 0 and a typed +971 / 00971, keeps spaces / dashes out)
        if d.isEmpty || !local.contains(where: { $0.isNumber }) { return "" }
        return Phone.normalise(local, defaultCode: "+\(d)")
    }

    /// Edit: "+971501234567" -> familyCountry=971, familyLocal=501234567 (longest matching listed code wins).
    static func split(_ e164: String, _ savedDial: String) -> [String: String] {
        if !e164.hasPrefix("+") {
            return e164.isBlank ? [:] : ["familyCountry": "971", "familyLocal": e164.filter { $0.isNumber }]
        }
        let digits = String(e164.dropFirst())
        let dial: String? = (!savedDial.isEmpty && digits.hasPrefix(savedDial)) ? savedDial
            : COUNTRIES.map { $0.dial }.filter { !$0.isEmpty && digits.hasPrefix($0) }.max { $0.count < $1.count }
        if let d = dial, COUNTRIES.contains(where: { $0.dial == d }) {
            return ["familyCountry": d, "familyLocal": String(digits.dropFirst(d.count))]
        } else if let d = dial {
            return ["familyCountry": "", "familyDialOther": d, "familyLocal": String(digits.dropFirst(d.count))]
        }
        return ["familyCountry": "", "familyLocal": digits]
    }
}
