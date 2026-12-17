import Foundation

/// 2.8.5 Hajj & Umrah companions and Carry for me: the travel date is mandatory and the post disappears on that date.
/// Port of Android data/Travel285.kt (CI: ci/Knowledge285Tests.swift).
enum TravelLogic {
    static let MAX_DAYS: Int64 = 400
    static let DAY: Int64 = 24 * 60 * 60 * 1000

    /// dateMs = local midnight of the travel date. Gone at the start of the travel day; a trip today stays until tonight.
    static func expiry(_ dateMs: Int64, now: Int64) -> Int64 { dateMs > now ? dateMs : dateMs + DAY }

    /// nil when the date is fine; dateMs nil = not a valid YYYY-MM-DD date. todayStart = local midnight today.
    static func error(_ dateMs: Int64?, todayStart: Int64) -> String? {
        guard let d = dateMs else { return "Enter your travel date as YYYY-MM-DD (required)" }
        if d < todayStart { return "The travel date has already passed" }
        if d > todayStart + MAX_DAYS * DAY { return "Enter a travel date within the next 12 months" }
        return nil
    }

    static let HAJJ_TYPES = ["Umrah", "Hajj"]
    static let CARRY_DIRECTIONS = ["UAE → Kerala", "Kerala → UAE"]

    /// local midnight today (travel-date checks)
    static func todayStartMs(_ now: Date = Date()) -> Int64 {
        Int64(Calendar.current.startOfDay(for: now).timeIntervalSince1970 * 1000)
    }
}

/// 2.8.5 Reject request: a join request can be sent 3 times in total; Block stays the permanent ban. Port of Android data/Reject285.kt.
enum RejectLogic {
    static let CHANCES = 3

    /// chances left AFTER rejectCount rejections (never below 0)
    static func left(_ rejectCount: Int) -> Int { max(CHANCES - rejectCount, 0) }

    /// text in the admin's confirm dialog before rejecting a person already rejected rejectCount times
    static func confirmText(_ rejectCount: Int) -> String {
        let after = left(rejectCount + 1)
        let tail: String
        switch after {
        case 0: tail = "After this they cannot send a request again (no chances left)."
        case 1: tail = "They will have 1 chance left to request again."
        default: tail = "They will have \(after) chances left to request again."
        }
        return "This declines the join request without blocking. It will be rejection \(rejectCount + 1) of \(CHANCES). " + tail
    }

    /// the line on the person's own "not approved" screen
    static func memberLine(_ rejectCount: Int) -> String {
        let l = left(rejectCount)
        switch l {
        case 0: return "You have used all \(CHANCES) chances. Please contact a committee member if you think this is a mistake."
        case 1: return "You have 1 chance left to send your request again."
        default: return "You have \(l) chances left to send your request again."
        }
    }
}
