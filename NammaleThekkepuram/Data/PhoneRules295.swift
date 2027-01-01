import Foundation

// 2.9.5: members use a UAE mobile for their own number and for post contact numbers.
// An Indian / other alternative contact number is allowed only on Demise News and Job posts.
enum PhoneRules295 {
    static let uaeOnlyMessage =
        "Please enter a valid UAE phone number. Indian numbers can only be added as an alternative contact on Demise News or Job posts."

    /// True only for a UAE mobile (+971 5x xxx xxxx, 00971..., or 05x xxx xxxx).
    static func isUaeMobile(_ raw: String, code: String = "+971") -> Bool {
        if raw.trimmingCharacters(in: .whitespaces).isEmpty { return false }
        return Uae.normalize(Phone.normalise(raw, defaultCode: code)) != nil
    }

    static func allowsAlternative(_ categoryId: String) -> Bool { categoryId == "demise" || categoryId == "jobs" }

    /// Blank is fine. Demise News / Jobs accept any valid number (incl. +91); other categories need a UAE mobile.
    static func alternativeOk(_ categoryId: String, _ raw: String) -> Bool {
        if raw.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        if allowsAlternative(categoryId) { return Phone.isValid(Phone.normalise(raw)) }
        return isUaeMobile(raw)
    }
}
