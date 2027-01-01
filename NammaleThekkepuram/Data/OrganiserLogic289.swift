import Foundation

// =====================================================================================
// 2.8.9: Pure organiser logic for Sports, Events & Volunteer (unit-tested in CI)
// =====================================================================================

struct JoinedMember: Identifiable, Equatable {
    var uid: String
    var name: String
    var phone: String = ""
    var tharavad: String = ""
    var attending: Bool = true
    var people: Int = 1
    var adults: Int = 0
    var kids: Int = 0
    var food: String = "none"
    var foodNotes: String = ""
    var familyComing: Bool = false
    var coupleKey: String = ""
    var updatedAt: Int64 = 0
    var email: String = ""   // 3.0.4: email given for this event (admins only)
    var id: String { uid }
}

enum OrganiserLogic {
    static let maxPushLen = 240

    static func canManage(ownerUid: String, myUid: String, isAdmin: Bool) -> Bool {
        if isAdmin { return true }
        let o = ownerUid.trimmingCharacters(in: .whitespacesAndNewlines)
        let m = myUid.trimmingCharacters(in: .whitespacesAndNewlines)
        return !o.isEmpty && !m.isEmpty && o == m
    }

    static func canRemove(targetUid: String, ownerUid: String, myUid: String, isAdmin: Bool) -> Bool {
        !targetUid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && canManage(ownerUid: ownerUid, myUid: myUid, isAdmin: isAdmin)
    }

    static func filterJoined(_ list: [JoinedMember], query: String) -> [JoinedMember] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return list }
        let digits = q.filter { $0.isNumber }
        return list.filter { m in
            if m.name.lowercased().contains(q) { return true }
            if m.tharavad.lowercased().contains(q) { return true }
            if m.phone.lowercased().contains(q) { return true }
            if digits.count >= 3 && m.phone.filter({ $0.isNumber }).contains(digits) { return true }
            return false
        }
    }

    static func validatePushMessage(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return String(trimmed.prefix(maxPushLen))
    }

    /// Direct 1-to-1 WhatsApp greeting — strictly no app promo text and no app links.
    static func whatsAppGreeting(kind: String, memberName: String, title: String) -> String {
        let first = memberName.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ").first.map(String.init) ?? "there"
        let cleanTitle = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
        switch kind {
        case "sports":
            return "Assalamu Alaikum \(first), regarding \(cleanTitle)."
        case "event":
            return "Assalamu Alaikum \(first), regarding the event \"\(cleanTitle)\"."
        case "volunteer":
            return "Assalamu Alaikum \(first), thank you for volunteering for \"\(cleanTitle)\"."
        default:
            return "Assalamu Alaikum \(first)."
        }
    }
}
