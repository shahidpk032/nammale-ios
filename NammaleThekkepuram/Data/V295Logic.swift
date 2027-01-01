import Foundation

// =====================================================================================
// 2.9.5 Pure Logic: My Relatives, Zakat Calculator, Friday Sunnah Card
// Exact parity with Android V295Logic.kt
// =====================================================================================

enum RelativesLogic295 {
    struct RelativeCandidate: Hashable {
        let uid: String
        let fullName: String
        var emirate: String = ""
        var area: String = ""
        var phone: String = ""
        var houseName: String = ""
        var fatherHouseName: String = ""
        var motherHouseName: String = ""
        var hideFamilyRoots: Bool = false
    }

    struct MatchedRelative: Identifiable, Hashable {
        var id: String { uid + "|" + matchNote }
        let uid: String
        let fullName: String
        let emirate: String
        let area: String
        let phone: String
        let matchNote: String
    }

    struct RelativesResult: Hashable {
        let fatherSide: [MatchedRelative]
        let motherSide: [MatchedRelative]
    }

    /// Case-insensitive, trimmed, collapsed internal whitespace.
    static func normalizeHouse(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    private static func matchAgainst(_ c: RelativeCandidate, targetNorm: String) -> String? {
        if targetNorm.isEmpty { return nil }
        let h = c.houseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fh = c.fatherHouseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let mh = c.motherHouseName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !h.isEmpty && normalizeHouse(h) == targetNorm { return "House: \(h)" }
        if !fh.isEmpty && normalizeHouse(fh) == targetNorm { return "Father's house: \(fh)" }
        if !mh.isEmpty && normalizeHouse(mh) == targetNorm { return "Mother's house: \(mh)" }
        return nil
    }

    static func matchRelatives(
        selfUid: String,
        myFatherHouse: String,
        myMotherHouse: String,
        candidates: [RelativeCandidate]
    ) -> RelativesResult {
        let fhNorm = normalizeHouse(myFatherHouse)
        let mhNorm = normalizeHouse(myMotherHouse)
        if fhNorm.isEmpty && mhNorm.isEmpty { return RelativesResult(fatherSide: [], motherSide: []) }

        var father: [MatchedRelative] = []
        var mother: [MatchedRelative] = []
        for c in candidates {
            if c.uid == selfUid || c.hideFamilyRoots { continue }
            if !fhNorm.isEmpty, let note = matchAgainst(c, targetNorm: fhNorm) {
                father.append(MatchedRelative(
                    uid: c.uid,
                    fullName: c.fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                    emirate: c.emirate,
                    area: c.area.trimmingCharacters(in: .whitespacesAndNewlines),
                    phone: c.phone.trimmingCharacters(in: .whitespacesAndNewlines),
                    matchNote: note
                ))
            }
            if !mhNorm.isEmpty, let note = matchAgainst(c, targetNorm: mhNorm) {
                mother.append(MatchedRelative(
                    uid: c.uid,
                    fullName: c.fullName.trimmingCharacters(in: .whitespacesAndNewlines),
                    emirate: c.emirate,
                    area: c.area.trimmingCharacters(in: .whitespacesAndNewlines),
                    phone: c.phone.trimmingCharacters(in: .whitespacesAndNewlines),
                    matchNote: note
                ))
            }
        }
        return RelativesResult(
            fatherSide: father.sorted { $0.fullName.lowercased() < $1.fullName.lowercased() },
            motherSide: mother.sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
        )
    }

    static func hasFamilyRootsChanged(
        old: UserProfile?,
        fatherName: String,
        fatherHouseName: String,
        motherName: String,
        motherHouseName: String,
        hideFamilyRoots: Bool
    ) -> Bool {
        guard let old = old else { return true }
        return old.fatherName.trimmed != fatherName.trimmed ||
            old.fatherHouseName.trimmed != fatherHouseName.trimmed ||
            old.motherName.trimmed != motherName.trimmed ||
            old.motherHouseName.trimmed != motherHouseName.trimmed ||
            old.hideFamilyRoots != hideFamilyRoots
    }
}

enum ZakatLogic295 {
    static let nisabGoldGrams: Double = 85.0
    static let zakatRate: Double = 0.025

    static func karatPurity(_ karat: Int) -> Double {
        switch karat {
        case 24: return 1.0
        case 22: return 22.0 / 24.0
        case 21: return 21.0 / 24.0
        case 18: return 18.0 / 24.0
        default: return 1.0
        }
    }

    struct GoldZakatResult {
        let pure24kGrams: Double
        let totalAed: Double
        let totalInr: Double
        let nisabAed: Double
        let isEligible: Bool
        let zakatAed: Double
        let zakatInr: Double
    }

    static func calculateGoldZakat(
        grams: Double,
        karat: Int,
        rate24kAedPerGram: Double,
        aedToInr: Double
    ) -> GoldZakatResult {
        let g = max(0.0, grams)
        let r24 = max(0.0, rate24kAedPerGram)
        let fx = max(0.0, aedToInr)
        let pure = g * karatPurity(karat)
        let totalAed = pure * r24
        let totalInr = totalAed * fx
        let nisabAed = nisabGoldGrams * r24
        let eligible = pure >= nisabGoldGrams && r24 > 0.0
        let zakatAed = eligible ? totalAed * zakatRate : 0.0
        let zakatInr = zakatAed * fx
        return GoldZakatResult(
            pure24kGrams: pure, totalAed: totalAed, totalInr: totalInr,
            nisabAed: nisabAed, isEligible: eligible, zakatAed: zakatAed, zakatInr: zakatInr
        )
    }

    struct SalaryZakatResult {
        let monthlySurplusAed: Double
        let yearlyNetAed: Double
        let nisabAed: Double
        let isEligible: Bool
        let zakatAed: Double
        let zakatInr: Double
    }

    static func calculateSalaryZakat(
        monthlySalaryAed: Double,
        monthlyExpensesAed: Double,
        existingSavingsAed: Double,
        debtsDueAed: Double,
        rate24kAedPerGram: Double,
        aedToInr: Double
    ) -> SalaryZakatResult {
        let sal = max(0.0, monthlySalaryAed)
        let exp = max(0.0, monthlyExpensesAed)
        let sav = max(0.0, existingSavingsAed)
        let debt = max(0.0, debtsDueAed)
        let r24 = max(0.0, rate24kAedPerGram)
        let fx = max(0.0, aedToInr)
        let monthlySurplus = max(0.0, sal - exp)
        let yearlyNet = max(0.0, (monthlySurplus * 12.0) + sav - debt)
        let nisabAed = nisabGoldGrams * r24
        let eligible = r24 > 0.0 && yearlyNet >= nisabAed
        let zakatAed = eligible ? yearlyNet * zakatRate : 0.0
        let zakatInr = zakatAed * fx
        return SalaryZakatResult(
            monthlySurplusAed: monthlySurplus, yearlyNetAed: yearlyNet,
            nisabAed: nisabAed, isEligible: eligible, zakatAed: zakatAed, zakatInr: zakatInr
        )
    }
}

enum FridaySunnahLogic295 {
    struct Item: Identifiable {
        let id: String
        let label: String
    }

    static let items: [Item] = [
        Item(id: "ghusl", label: "Ghusl & clean clothes"),
        Item(id: "kahf", label: "Read Surah Al-Kahf"),
        Item(id: "salawat", label: "Send abundant Salawat"),
        Item(id: "jumuah", label: "Go early for Jumu'ah"),
        Item(id: "dua", label: "Make Dua in the last hour before Maghrib"),
    ]

    static func isFriday(_ date: Date = Date(), calendar: Calendar = Calendar.current) -> Bool {
        calendar.component(.weekday, from: date) == 6
    }

    static func dateKey(_ date: Date = Date(), timeZone: TimeZone = TimeZone.current) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = timeZone
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: date)
    }
}
