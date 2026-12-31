import Foundation
import SwiftUI
import UserNotifications
import FirebaseFirestore

/// 3.0.2 Event Safeguards (Asia/Dubai UTC+4):
/// - Events never expire until after their eventDate has fully finished (23:59:59.999 GST).
/// - Registrations lock starting 7 days before eventDate (no cancel/delete/edit).
/// - Food coupon scratching stays locked until event day after event start time.
enum EventSafeguards302 {
    private static let gst = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!
    private static let dayMs: Int64 = 86_400_000

    private static func parseYmd(_ raw: String) -> (Int, Int, Int)? {
        let s = raw.trimmed
        let parts = s.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let mo = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(mo), (1...31).contains(d) else { return nil }
        return (y, mo, d)
    }

    static func eventDateStartOfDayGstMs(_ eventDate: String) -> Int64? {
        guard let (y, mo, d) = parseYmd(eventDate) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = gst
        var comps = DateComponents()
        comps.year = y; comps.month = mo; comps.day = d
        comps.hour = 0; comps.minute = 0; comps.second = 0
        guard let dt = cal.date(from: comps) else { return nil }
        return Int64(dt.timeIntervalSince1970 * 1000)
    }

    static func eventDateEndOfDayGstMs(_ eventDate: String) -> Int64? {
        guard let (y, mo, d) = parseYmd(eventDate) else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = gst
        var comps = DateComponents()
        comps.year = y; comps.month = mo; comps.day = d
        comps.hour = 23; comps.minute = 59; comps.second = 59
        guard let dt = cal.date(from: comps) else { return nil }
        return Int64(dt.timeIntervalSince1970 * 1000) + 999
    }

    /// True ONLY when an event post's eventDate has fully finished in Asia/Dubai time (or non-event normal expiry).
    static func isPostExpired(_ p: Post, now: Int64 = nowMs()) -> Bool {
        if p.cat == .events {
            if let endMs = eventDateEndOfDayGstMs(p.xs("eventDate")) {
                return now > endMs
            }
        }
        return p.status == "expired" || (p.expiresAt >= 1 && p.expiresAt < now)
    }

    /// 3.0.2 Registration close date: registrationLastDate when entered and valid (YYYY-MM-DD),
    /// otherwise the event day (eventDate). Blank when neither is a valid date.
    static func registrationCloseDate(_ p: Post) -> String {
        let reg = p.xs("registrationLastDate").trimmingCharacters(in: .whitespacesAndNewlines)
        if parseYmd(reg) != nil { return reg }
        let ev = p.xs("eventDate").trimmingCharacters(in: .whitespacesAndNewlines)
        return parseYmd(ev) != nil ? ev : ""
    }

    /// New registrations close after the end (23:59:59.999 GST) of the effective registration close date, Asia/Dubai.
    static func isRegistrationClosed(_ p: Post, now: Int64 = nowMs()) -> Bool {
        guard p.cat == .events else { return false }
        let close = registrationCloseDate(p)
        guard !close.isEmpty, let endMs = eventDateEndOfDayGstMs(close) else { return false }
        return now > endMs
    }

    static func isRegistrationLocked(_ p: Post, now: Int64 = nowMs()) -> Bool {
        guard p.cat == .events, let startMs = eventDateStartOfDayGstMs(p.xs("eventDate")) else { return false }
        return now >= (startMs - 7 * dayMs)
    }

    static func couponUnlockMs(_ p: Post) -> Int64? {
        guard let (y, mo, d) = parseYmd(p.xs("eventDate")) else { return nil }
        // 3.0.2: the poster's / admin's optional Food coupon unlock time wins; otherwise the event start time
        let custom = p.xs("couponUnlockTime").trimmed
        let rawTime = !custom.isEmpty ? custom : ([p.xs("eventTime"), p.xs("startTime"), p.xs("time")]
            .first(where: { !$0.trimmed.isEmpty })?.trimmed ?? "")
        var hour = 0
        var minute = 0
        if let ampm = try? NSRegularExpression(pattern: #"(\d{1,2})(?::(\d{2}))?\s*([aApP][mM])"#),
           let m = ampm.firstMatch(in: rawTime, range: NSRange(rawTime.startIndex..., in: rawTime)),
           let r1 = Range(m.range(at: 1), in: rawTime),
           let r3 = Range(m.range(at: 3), in: rawTime) {
            var h = Int(rawTime[r1]) ?? 0
            let minVal = Range(m.range(at: 2), in: rawTime).flatMap { Int(rawTime[$0]) } ?? 0
            let isPm = rawTime[r3].lowercased() == "pm"
            if h == 12 { h = isPm ? 12 : 0 } else if isPm { h += 12 }
            hour = min(max(h, 0), 23)
            minute = min(max(minVal, 0), 59)
        } else if let h24 = try? NSRegularExpression(pattern: #"\b(\d{1,2}):(\d{2})\b"#),
                  let m = h24.firstMatch(in: rawTime, range: NSRange(rawTime.startIndex..., in: rawTime)),
                  let r1 = Range(m.range(at: 1), in: rawTime),
                  let r2 = Range(m.range(at: 2), in: rawTime) {
            hour = min(max(Int(rawTime[r1]) ?? 0, 0), 23)
            minute = min(max(Int(rawTime[r2]) ?? 0, 0), 59)
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = gst
        var comps = DateComponents()
        comps.year = y; comps.month = mo; comps.day = d
        comps.hour = hour; comps.minute = minute; comps.second = 0
        guard let dt = cal.date(from: comps) else { return nil }
        return Int64(dt.timeIntervalSince1970 * 1000)
    }

    static func isCouponLocked(_ p: Post, now: Int64 = nowMs()) -> Bool {
        guard let unlock = couponUnlockMs(p) else { return false }
        return now < unlock
    }

    static func couponUnlockLabel(_ p: Post) -> String {
        guard let ms = couponUnlockMs(p) else { return p.xs("eventDate") }
        let fmt = DateFormatter()
        fmt.timeZone = gst
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "d MMM yyyy 'at' h:mm a"
        return fmt.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0))
    }
}

/// 3.0.2 Local Dark Mode preference (Light mode preserves exact original glossy purple colours).
@MainActor
final class ThemePref302: ObservableObject {
    static let shared = ThemePref302()
    private let key = "nt_v302_dark_mode"
    @Published var dark: Bool {
        didSet { UserDefaults.standard.set(dark, forKey: key) }
    }
    private init() {
        self.dark = UserDefaults.standard.bool(forKey: key)
    }
}

/// 3.0.2 Local Quran preferences: bookmarks, meaning/translation toggle, and 30-Juz Ramadan Khatam progress.
@MainActor
final class QuranPref302: ObservableObject {
    static let shared = QuranPref302()
    private let kMeaning = "nt_v302_quran_meaning"
    private let kBookmarks = "nt_v302_quran_bookmarks"
    private let kKhatam = "nt_v302_quran_khatam"

    @Published var showMeaning: Bool {
        didSet { UserDefaults.standard.set(showMeaning, forKey: kMeaning) }
    }
    @Published var bookmarks: [String] {
        didSet { UserDefaults.standard.set(bookmarks, forKey: kBookmarks) }
    }
    @Published var khatamJuz: Set<Int> {
        didSet { UserDefaults.standard.set(Array(khatamJuz).sorted(), forKey: kKhatam) }
    }

    private init() {
        let ud = UserDefaults.standard
        self.showMeaning = ud.object(forKey: kMeaning) == nil ? true : ud.bool(forKey: kMeaning)
        self.bookmarks = ud.stringArray(forKey: kBookmarks) ?? []
        self.khatamJuz = Set((ud.array(forKey: kKhatam) as? [Int]) ?? [])
    }

    func isBookmarked(surah: Int, ayah: Int) -> Bool {
        let k = "\(surah):\(ayah)"
        return bookmarks.contains { $0.hasPrefix(k + "|") || $0 == k }
    }

    func toggleBookmark(surah: Int, ayah: Int, surahName: String) {
        let k = "\(surah):\(ayah)"
        let entry = "\(k)|\(surahName)"
        if bookmarks.contains(where: { $0.hasPrefix(k + "|") || $0 == k }) {
            bookmarks.removeAll { $0.hasPrefix(k + "|") || $0 == k }
        } else {
            bookmarks = Array(([entry] + bookmarks).prefix(60))
        }
    }

    func toggleJuz(_ juz: Int) {
        guard (1...30).contains(juz) else { return }
        if khatamJuz.contains(juz) { khatamJuz.remove(juz) } else { khatamJuz.insert(juz) }
    }
}

/// 3.0.2 Strictly verified Sahih Hadith (Sahih al-Bukhari & Sahih Muslim only) for Categorized Hadith Study.
struct SahihHadithEntry302: Identifiable {
    let id = UUID()
    let category: String
    let arabic: String
    let english: String
    let malayalam: String
    let reference: String
    let lifeTip: String
}

enum SahihHadithCatalog302 {
    static let categories = [
        "Character & Manners",
        "Family & Parents",
        "Patience & Gratitude",
        "Charity & Helping Others",
        "Prayer & Dhikr",
        "Business & Honesty",
        "Seeking Knowledge",
        "Community & Brotherhood",
    ]

    static let entries: [SahihHadithEntry302] = [
        SahihHadithEntry302(
            category: "Character & Manners",
            arabic: "إِنَّ خِيَارَكُمْ أَحَاسِنُكُمْ أَخْلَاقًا",
            english: "Indeed, the best among you are those who have the best character and manners.",
            malayalam: "നിങ്ങളിൽ ഏറ്റവും ഉത്തമർ ഏറ്റവും നല്ല സ്വഭാവമുള്ളവരാണ്.",
            reference: "Sahih al-Bukhari 3559",
            lifeTip: "Start today by speaking gently to the first person who tests your patience."
        ),
        SahihHadithEntry302(
            category: "Character & Manners",
            arabic: "لَيْسَ الشَّدِيدُ بِالصُّرَعَةِ، إِنَّمَا الشَّدِيدُ الَّذِي يَمْلِكُ نَفْسَهُ عِنْدَ الْغَضَبِ",
            english: "The strong person is not the one who overcomes others in wrestling, but the one who controls himself while in anger.",
            malayalam: "ഗുസ്തിയിൽ ജയിക്കുന്നവനല്ല ശക്തൻ; കോപം വരുമ്പോൾ സ്വയം നിയന്ത്രിക്കുന്നവനാണ് യഥാർത്ഥ ശക്തൻ.",
            reference: "Sahih al-Bukhari 6114 · Sahih Muslim 2609",
            lifeTip: "When irritation rises, pause for ten seconds and seek refuge with Allah before replying."
        ),
        SahihHadithEntry302(
            category: "Family & Parents",
            arabic: "خَيْرُكُمْ خَيْرُكُمْ لِأَهْلِهِ",
            english: "The best of you are those who are best to their families.",
            malayalam: "നിങ്ങളിൽ ഏറ്റവും ഉത്തമൻ തന്റെ കുടുംബത്തോട് ഏറ്റവും നന്നായി പെരുമാറുന്നവനാണ്.",
            reference: "Sahih al-Bukhari (Kitab al-Adab) · Sahih Muslim 2328",
            lifeTip: "Call your parents or check in on a close relative today with warmth and gratitude."
        ),
        SahihHadithEntry302(
            category: "Family & Parents",
            arabic: "مَنْ أَحَبَّ أَنْ يُبْسَطَ لَهُ فِي رِزْقِهِ، وَيُنْسَأَ لَهُ فِي أَثَرِهِ، فَلْيَصِلْ رَحِمَهُ",
            english: "Whoever would like his provision expanded and his lifespan blessed, let him uphold the ties of kinship.",
            malayalam: "ഉപജീവനത്തിൽ വിശാലതയും ആയുസ്സിൽ ബറക്കത്തും ആഗ്രഹിക്കുന്നവൻ കുടുംബബന്ധം ചേർക്കട്ടെ.",
            reference: "Sahih al-Bukhari 5986 · Sahih Muslim 2557",
            lifeTip: "Send a kind message to a relative you have not spoken with in weeks."
        ),
        SahihHadithEntry302(
            category: "Patience & Gratitude",
            arabic: "عَجَبًا لِأَمْرِ الْمُؤْمِنِ، إِنَّ أَمْرَهُ كُلَّهُ خَيْرٌ",
            english: "Wondrous is the affair of the believer, for all of his affairs are good: if ease comes, he is grateful; if hardship comes, he is patient.",
            malayalam: "വിശ്വാസിയുടെ കാര്യം അത്ഭുതകരമാണ്; അവന്റെ എല്ലാ കാര്യങ്ങളും നന്മയാണ്. സന്തോഷത്തിൽ നന്ദിയും പ്രയാസത്തിൽ ക്ഷമയും അവൻ കാണിക്കുന്നു.",
            reference: "Sahih Muslim 2999",
            lifeTip: "Name three quiet blessings in your life before sleeping tonight."
        ),
        SahihHadithEntry302(
            category: "Patience & Gratitude",
            arabic: "انْظُرُوا إِلَى مَنْ أَسْفَلَ مِنْكُمْ، وَلَا تَنْظُرُوا إِلَى مَنْ هُوَ فَوْقَكُمْ",
            english: "Look at those who have less than you in worldly matters, and do not look at those above you, so you do not belittle Allah's blessings upon you.",
            malayalam: "ഭൗതിക കാര്യങ്ങളിൽ നിങ്ങളെക്കാൾ താഴെയുള്ളവരെ നോക്കുക; അല്ലാഹുവിന്റെ അനുഗ്രഹങ്ങളെ നിസ്സാരമായി കാണാതിരിക്കാൻ അത് സഹായിക്കും.",
            reference: "Sahih Muslim 2963",
            lifeTip: "Replace one comparison today with a sincere 'Alhamdulillah' for what you already hold."
        ),
        SahihHadithEntry302(
            category: "Charity & Helping Others",
            arabic: "وَاللَّهُ فِي عَوْنِ الْعَبْدِ مَا كَانَ الْعَبْدُ فِي عَوْنِ أَخِيهِ",
            english: "Allah remains in the aid of the servant as long as the servant remains in the aid of his brother.",
            malayalam: "ഒരു അടിമ തന്റെ സഹോദരനെ സഹായിക്കുന്നിടത്തോളം അല്ലാഹു അവന്റെ സഹായത്തിനുണ്ടായിരിക്കും.",
            reference: "Sahih Muslim 2699",
            lifeTip: "Look for one small way to lighten someone's burden today, even with a helpful introduction or kind word."
        ),
        SahihHadithEntry302(
            category: "Charity & Helping Others",
            arabic: "مَا نَقَصَتْ صَدَقَةٌ مِنْ مَالٍ",
            english: "Charity never decreases wealth.",
            malayalam: "ദാനധർമ്മം ഒരിക്കലും സമ്പത്ത് കുറയ്ക്കുകയില്ല.",
            reference: "Sahih Muslim 2588",
            lifeTip: "Give even a modest amount quietly today—sincere charity brings unseen barakah."
        ),
        SahihHadithEntry302(
            category: "Prayer & Dhikr",
            arabic: "كَلِمَتَانِ خَفِيفَتَانِ عَلَى اللِّسَانِ، ثَقِيلَتَانِ فِي الْمِيزَانِ: سُبْحَانَ اللَّهِ وَبِحَمْدِهِ، سُبْحَانَ اللَّهِ الْعَظِيمِ",
            english: "Two phrases are light on the tongue, heavy on the scale, and beloved to the Most Merciful: SubhanAllahi wa bihamdihi, SubhanAllahil-Azim.",
            malayalam: "നാവിന് ലളിതവും തുലാസിൽ ഭാരമുള്ളതും പരമകാരുണികന് പ്രിയപ്പെട്ടതുമായ രണ്ട് വാക്കുകൾ: സുബ്ഹാനല്ലാഹി വബിഹംദിഹി, സുബ്ഹാനല്ലാഹിൽ അളീം.",
            reference: "Sahih al-Bukhari 6406 · Sahih Muslim 2694",
            lifeTip: "Repeat these two phrases during your commute or between tasks today."
        ),
        SahihHadithEntry302(
            category: "Prayer & Dhikr",
            arabic: "أَحَبُّ الأَعْمَالِ إِلَى اللَّهِ أَدْوَمُهَا وَإِنْ قَلَّ",
            english: "The most beloved deeds to Allah are those that are most consistent, even if they are small.",
            malayalam: "അല്ലാഹുവിന് ഏറ്റവും പ്രിയപ്പെട്ട കർമ്മം ചെറുതാണെങ്കിലും നിരന്തരമായി ചെയ്യുന്നതാണ്.",
            reference: "Sahih al-Bukhari 6464 · Sahih Muslim 783",
            lifeTip: "Commit to one small daily habit—even 5 minutes of Quran or two rak'ahs of Duha—and protect it daily."
        ),
        SahihHadithEntry302(
            category: "Business & Honesty",
            arabic: "الْبَيِّعَانِ بِالْخِيَارِ... فَإِنْ صَدَقَا وَبَيَّنَا بُورِكَ لَهُمَا فِي بَيْعِهِمَا",
            english: "If the buyer and seller are truthful and clear about any faults, their transaction will be blessed.",
            malayalam: "കച്ചവടക്കാരനും വാങ്ങുന്നവനും സത്യം പറയുകയും കാര്യങ്ങൾ വ്യക്തമാക്കുകയും ചെയ്താൽ അവരുടെ ഇടപാടിൽ ബറക്കത്ത് ലഭിക്കും.",
            reference: "Sahih al-Bukhari 2079 · Sahih Muslim 1532",
            lifeTip: "Be completely transparent in your work promises and dealings today—honesty invites lasting barakah."
        ),
        SahihHadithEntry302(
            category: "Business & Honesty",
            arabic: "مَا أَكَلَ أَحَدٌ طَعَامًا قَطُّ خَيْرًا مِنْ أَنْ يَأْكُلَ مِنْ عَمَلِ يَدِهِ",
            english: "Nobody has ever eaten a better meal than that which one has earned by working with one's own hands.",
            malayalam: "സ്വന്തം കൈകൊണ്ട് അധ്വാനിച്ച് നേടിയതിനേക്കാൾ ഉത്തമമായ ഭക്ഷണം ആരും കഴിച്ചിട്ടില്ല.",
            reference: "Sahih al-Bukhari 2072",
            lifeTip: "Take pride in honest work today and renew your intention to provide for your family with halal earnings."
        ),
        SahihHadithEntry302(
            category: "Seeking Knowledge",
            arabic: "مَنْ سَلَكَ طَرِيقًا يَلْتَمِسُ فِيهِ عِلْمًا، سَهَّلَ اللَّهُ لَهُ بِهِ طَرِيقًا إِلَى الْجَنَّةِ",
            english: "Whoever treads a path seeking knowledge, Allah will make easy for him a path to Paradise.",
            malayalam: "വിജ്ഞാനം തേടി ഒരു വഴിയിൽ പ്രവേശിച്ചവന് അല്ലാഹു സ്വർഗ്ഗത്തിലേക്കുള്ള വഴി എളുപ്പമാക്കിക്കൊടുക്കും.",
            reference: "Sahih Muslim 2699",
            lifeTip: "Learn one new beneficial ayah, ruling, or practical skill today and share it with someone."
        ),
        SahihHadithEntry302(
            category: "Seeking Knowledge",
            arabic: "خَيْرُكُمْ مَنْ تَعَلَّمَ الْقُرْآنَ وَعَلَّمَهُ",
            english: "The best among you are those who learn the Quran and teach it.",
            malayalam: "നിങ്ങളിൽ ഏറ്റവും ഉത്തമൻ ഖുർആൻ പഠിക്കുകയും പഠിപ്പിക്കുകയും ചെയ്യുന്നവനാണ്.",
            reference: "Sahih al-Bukhari 5027",
            lifeTip: "Read even half a page of the Quran today with reflection on its meaning."
        ),
        SahihHadithEntry302(
            category: "Community & Brotherhood",
            arabic: "لَا يُؤْمِنُ أَحَدُكُمْ حَتَّى يُحِبَّ لِأَخِيهِ مَا يُحِبُّ لِنَفْسِهِ",
            english: "None of you truly believes until he loves for his brother what he loves for himself.",
            malayalam: "തനിക്കായി ഇഷ്ടപ്പെടുന്നത് തന്റെ സഹോദരനും ഇഷ്ടപ്പെടുന്നതുവരെ നിങ്ങളിലാരും പൂർണ്ണ വിശ്വാസിയാവുകയില്ല.",
            reference: "Sahih al-Bukhari 13 · Sahih Muslim 45",
            lifeTip: "Celebrate another community member's success today and make a quiet dua for them."
        ),
        SahihHadithEntry302(
            category: "Community & Brotherhood",
            arabic: "تَبَسُّمُكَ فِي وَجْهِ أَخِيكَ لَكَ صَدَقَةٌ",
            english: "Do not belittle any good deed, even meeting your brother with a cheerful face.",
            malayalam: "സഹോദരനെ പുഞ്ചിരിയോടെ സ്വീകരിക്കുന്നത് ഉൾപ്പെടെ ഒരു നന്മയെയും നിസ്സാരമായി കാണരുത്.",
            reference: "Sahih Muslim 2626",
            lifeTip: "Greet people you meet today with Salam and a genuine smile."
        ),
    ]

    static func byCategory(_ cat: String) -> [SahihHadithEntry302] {
        entries.filter { $0.category == cat }
    }
}

/// 3.0.2 Behaviour-based Daily Life-Improvement Tips (Quran verse + Sahih Hadith, zero Firestore writes).
struct DailyReflection302 {
    let topic: String
    let title: String
    let surah: Int
    let ayah: Int
    let quranRef: String
    let quranText: String
    let hadithRef: String
    let hadithText: String
    let tip: String
    var quranRoute: String { "knowledge/surah/\(surah)?a=\(ayah)" }
}

@MainActor
final class DailyTips302: ObservableObject {
    static let shared = DailyTips302()
    private let kEnabled = "nt_v302_daily_tips_enabled"
    private let notifId = "nt_v302_daily_reflection"

    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: kEnabled)
            if enabled { scheduleDaily() } else { cancelDaily() }
        }
    }

    private init() {
        let ud = UserDefaults.standard
        self.enabled = ud.object(forKey: kEnabled) == nil ? true : ud.bool(forKey: kEnabled)
    }

    nonisolated static func recordInterest(_ topic: String) {
        let ud = UserDefaults.standard
        let k = "nt_v302_cnt_\(topic.lowercased())"
        ud.set(ud.integer(forKey: k) + 1, forKey: k)
    }

    nonisolated static func topTopic() -> String {
        let ud = UserDefaults.standard
        let topics = ["jobs", "help", "prayer", "quran", "business", "events"]
        let best = topics.max { ud.integer(forKey: "nt_v302_cnt_\($0)") < ud.integer(forKey: "nt_v302_cnt_\($1)") }
        if let b = best, ud.integer(forKey: "nt_v302_cnt_\(b)") > 0 { return b }
        return "general"
    }

    // Next update: 36 unique Quran verses (with Sahih Bukhari / Muslim hadiths and a daily tip), rotated by Dubai calendar day.
    private static let reflections: [DailyReflection302] = [
        DailyReflection302(
            topic: "jobs", title: "Hope, Rizq & Steady Effort",
            surah: 65, ayah: 2,
            quranRef: "Surah At-Talaq 65:2-3",
            quranText: "Whoever fears Allah, He will make for him a way out and provide for him from where he does not expect.",
            hadithRef: "Sahih al-Bukhari 2072",
            hadithText: "Nobody has ever eaten a better meal than that which one has earned by working with one's own hands.",
            tip: "Apply with tawakkul today: polish one detail of your CV, make sincere dua, and take the next steady step."
        ),
        DailyReflection302(
            topic: "help", title: "Compassion & Helping Others",
            surah: 5, ayah: 2,
            quranRef: "Surah Al-Ma'idah 5:2",
            quranText: "Cooperate in righteousness and piety, and do not cooperate in sin and aggression.",
            hadithRef: "Sahih Muslim 2699",
            hadithText: "Allah is helping the servant as long as the servant is helping his brother.",
            tip: "Reach out to someone who may need a small hand today. Allah opens doors for those who open doors for others."
        ),
        DailyReflection302(
            topic: "prayer", title: "Serenity in Prayer & Dhikr",
            surah: 13, ayah: 28,
            quranRef: "Surah Ar-Ra'd 13:28",
            quranText: "Unquestionably, by the remembrance of Allah do hearts find rest.",
            hadithRef: "Sahih al-Bukhari 6407",
            hadithText: "Two words are beloved to the Most Merciful, light on the tongue and heavy on the Scale: SubhanAllahi wa bihamdihi, SubhanAllahil-Azim.",
            tip: "Arrive two minutes early for one prayer today and sit quietly in dhikr after salam."
        ),
        DailyReflection302(
            topic: "quran", title: "Daily Consistency with the Quran",
            surah: 17, ayah: 9,
            quranRef: "Surah Al-Isra 17:9",
            quranText: "Indeed, this Quran guides to that which is most upright.",
            hadithRef: "Sahih al-Bukhari 5027",
            hadithText: "The best among you are those who learn the Quran and teach it.",
            tip: "Read even one page of the Quran today at a calm pace and carry one verse into your actions."
        ),
        DailyReflection302(
            topic: "business", title: "Honesty & Barakah in Work",
            surah: 4, ayah: 29,
            quranRef: "Surah An-Nisa 4:29",
            quranText: "Do not consume one another's wealth unjustly, but only in lawful trade by mutual consent.",
            hadithRef: "Sahih al-Bukhari 2079",
            hadithText: "If both parties speak the truth and make things clear, their sale will be blessed.",
            tip: "Keep one promise cleanly and transparently today. Barakah grows where trust lives."
        ),
        DailyReflection302(
            topic: "events", title: "Brotherhood & Community Ties",
            surah: 49, ayah: 10,
            quranRef: "Surah Al-Hujurat 49:10",
            quranText: "The believers are but brothers, so make settlement between your brothers and fear Allah.",
            hadithRef: "Sahih al-Bukhari 13",
            hadithText: "None of you truly believes until he loves for his brother what he loves for himself.",
            tip: "Greet a neighbour or community member warmly today and check on their wellbeing."
        ),
        DailyReflection302(
            topic: "general", title: "Gratitude & Good Character",
            surah: 14, ayah: 7,
            quranRef: "Surah Ibrahim 14:7",
            quranText: "If you are grateful, I will surely increase you in favour.",
            hadithRef: "Sahih al-Bukhari 3559",
            hadithText: "The best among you are those who have the best manners and character.",
            tip: "Begin your morning with Alhamdulillah and choose kindness in every conversation today."
        ),
        DailyReflection302(
            topic: "prayer", title: "Patience & Prayer",
            surah: 2, ayah: 153,
            quranRef: "Surah Al-Baqarah 2:153",
            quranText: "O you who believe, seek help through patience and prayer. Indeed, Allah is with the patient.",
            hadithRef: "Sahih al-Bukhari 5641",
            hadithText: "No fatigue, illness, worry, grief, harm or sadness afflicts a Muslim, even a thorn that pricks him, but Allah expiates some of his sins because of it.",
            tip: "When something feels heavy today, pause, make wudu, and pray two rak'ahs before deciding anything."
        ),
        DailyReflection302(
            topic: "general", title: "Ease After Hardship",
            surah: 94, ayah: 5,
            quranRef: "Surah Ash-Sharh 94:5-6",
            quranText: "For indeed, with hardship comes ease. Indeed, with hardship comes ease.",
            hadithRef: "Sahih al-Bukhari 6463",
            hadithText: "Whoever is patient, Allah will give him patience, and no one is given a gift better and more abundant than patience.",
            tip: "Write down one difficulty you came through before, and remind yourself that ease followed it."
        ),
        DailyReflection302(
            topic: "general", title: "Allah Never Burdens Beyond Capacity",
            surah: 2, ayah: 286,
            quranRef: "Surah Al-Baqarah 2:286",
            quranText: "Allah does not burden a soul beyond that it can bear.",
            hadithRef: "Sahih Muslim 2999",
            hadithText: "How wonderful is the affair of the believer, for all his affairs are good: if something good happens he is grateful, and if something harmful happens he is patient.",
            tip: "Pick the one task that worries you most and take just its first small step today."
        ),
        DailyReflection302(
            topic: "general", title: "Reliance on Allah",
            surah: 3, ayah: 159,
            quranRef: "Surah Aal-Imran 3:159",
            quranText: "When you have decided, then rely upon Allah. Indeed, Allah loves those who rely upon Him.",
            hadithRef: "Sahih al-Bukhari 660",
            hadithText: "Seven people will be shaded by Allah on the Day when there is no shade but His, among them a young person who grew up worshipping Allah.",
            tip: "Plan carefully, ask good people for advice, then leave the result to Allah without anxiety."
        ),
        DailyReflection302(
            topic: "general", title: "A Good Life Through Good Deeds",
            surah: 16, ayah: 97,
            quranRef: "Surah An-Nahl 16:97",
            quranText: "Whoever does righteousness, whether male or female, while a believer, We will surely give them a good life.",
            hadithRef: "Sahih Muslim 2564",
            hadithText: "Do not envy one another, do not hate one another, and be, O servants of Allah, brothers.",
            tip: "Do one quiet good deed today that nobody needs to know about."
        ),
        DailyReflection302(
            topic: "general", title: "Striving Brings Guidance",
            surah: 29, ayah: 69,
            quranRef: "Surah Al-Ankabut 29:69",
            quranText: "Those who strive for Us, We will surely guide them to Our ways. And indeed, Allah is with the doers of good.",
            hadithRef: "Sahih al-Bukhari 6502",
            hadithText: "Allah says: whoever draws near to Me by a hand's span, I draw near to him by an arm's length.",
            tip: "Add one small act of worship you can keep every day, even if it takes only two minutes."
        ),
        DailyReflection302(
            topic: "general", title: "Never Despair of Allah's Mercy",
            surah: 39, ayah: 53,
            quranRef: "Surah Az-Zumar 39:53",
            quranText: "Do not despair of the mercy of Allah. Indeed, Allah forgives all sins.",
            hadithRef: "Sahih Muslim 2759",
            hadithText: "Allah stretches out His hand at night to accept the repentance of the one who sinned by day, and by day to accept the repentance of the one who sinned by night.",
            tip: "Make sincere istighfar today and turn a fresh page with Allah."
        ),
        DailyReflection302(
            topic: "prayer", title: "Remember Allah",
            surah: 2, ayah: 152,
            quranRef: "Surah Al-Baqarah 2:152",
            quranText: "So remember Me; I will remember you. And be grateful to Me and do not deny Me.",
            hadithRef: "Sahih al-Bukhari 6407",
            hadithText: "Two words are beloved to the Most Merciful, light on the tongue and heavy on the Scale: SubhanAllahi wa bihamdihi, SubhanAllahil-Azim.",
            tip: "Use waiting time today, in traffic or a queue, for a few quiet words of dhikr."
        ),
        DailyReflection302(
            topic: "help", title: "Goodness Returns as Goodness",
            surah: 55, ayah: 60,
            quranRef: "Surah Ar-Rahman 55:60",
            quranText: "Is the reward for good anything but good?",
            hadithRef: "Sahih Muslim 2586",
            hadithText: "Do not belittle any good deed, even meeting your brother with a cheerful face.",
            tip: "Smile at the people you meet today; it costs nothing and is counted as charity."
        ),
        DailyReflection302(
            topic: "events", title: "Getting to Know One Another",
            surah: 49, ayah: 13,
            quranRef: "Surah Al-Hujurat 49:13",
            quranText: "We made you peoples and tribes that you may know one another. Indeed, the most noble of you in the sight of Allah is the most righteous.",
            hadithRef: "Sahih al-Bukhari 6011",
            hadithText: "Whoever believes in Allah and the Last Day should speak good or remain silent.",
            tip: "Learn the name of one person you often see but have never greeted properly."
        ),
        DailyReflection302(
            topic: "general", title: "Kindness to Parents",
            surah: 31, ayah: 14,
            quranRef: "Surah Luqman 31:14",
            quranText: "We have enjoined upon man care for his parents. His mother carried him, weakness upon weakness.",
            hadithRef: "Sahih al-Bukhari 5971",
            hadithText: "A man asked: who is most deserving of my good company? The Prophet said: your mother, then your mother, then your mother, then your father.",
            tip: "Call or visit your parents today, or make dua for them if they have passed away."
        ),
        DailyReflection302(
            topic: "general", title: "Gentle Words to Parents",
            surah: 17, ayah: 23,
            quranRef: "Surah Al-Isra 17:23",
            quranText: "Do not say to them uff, and do not repel them, but speak to them a noble word.",
            hadithRef: "Sahih al-Bukhari 527",
            hadithText: "The deed most loved by Allah is prayer at its proper time, then kindness to parents, then striving in the way of Allah.",
            tip: "Answer your parents, or elders in your family, with patience and a gentle tone today."
        ),
        DailyReflection302(
            topic: "general", title: "Time, Faith & Patience",
            surah: 103, ayah: 3,
            quranRef: "Surah Al-Asr 103:1-3",
            quranText: "By time, indeed mankind is in loss, except those who believe, do righteous deeds, and advise one another to truth and patience.",
            hadithRef: "Sahih al-Bukhari 6412",
            hadithText: "Two blessings which many people lose are health and free time.",
            tip: "Protect thirty minutes today from the phone and spend them on something that benefits your akhirah."
        ),
        DailyReflection302(
            topic: "help", title: "True Righteousness",
            surah: 2, ayah: 177,
            quranRef: "Surah Al-Baqarah 2:177",
            quranText: "Righteousness is to believe in Allah and the Last Day, and to give wealth, in spite of love for it, to relatives, orphans, the needy and the traveller.",
            hadithRef: "Sahih al-Bukhari 6021",
            hadithText: "Every good deed is charity.",
            tip: "Give a small sadaqah today, even if it is only a little."
        ),
        DailyReflection302(
            topic: "help", title: "Goodness to Neighbours",
            surah: 4, ayah: 36,
            quranRef: "Surah An-Nisa 4:36",
            quranText: "Be good to parents, relatives, orphans, the needy, the near neighbour, the distant neighbour and the companion at your side.",
            hadithRef: "Sahih al-Bukhari 6014",
            hadithText: "Jibril kept advising me about the neighbour until I thought he would make him an heir.",
            tip: "Check whether a neighbour needs anything, or simply greet them kindly."
        ),
        DailyReflection302(
            topic: "general", title: "Justice & Good Conduct",
            surah: 16, ayah: 90,
            quranRef: "Surah An-Nahl 16:90",
            quranText: "Indeed, Allah commands justice, good conduct and giving to relatives, and forbids immorality, wrongdoing and oppression.",
            hadithRef: "Sahih Muslim 2577",
            hadithText: "Allah says: O My servants, I have forbidden oppression for Myself and made it forbidden among you, so do not oppress one another.",
            tip: "Be fair in one dealing today, even when nobody is watching."
        ),
        DailyReflection302(
            topic: "general", title: "Walking Humbly",
            surah: 25, ayah: 63,
            quranRef: "Surah Al-Furqan 25:63",
            quranText: "The servants of the Most Merciful are those who walk upon the earth humbly, and when the ignorant address them, they say words of peace.",
            hadithRef: "Sahih Muslim 91",
            hadithText: "He will not enter Paradise who has even a mustard seed's weight of pride in his heart.",
            tip: "Let someone else have the last word today, and answer harshness with calm."
        ),
        DailyReflection302(
            topic: "general", title: "Repel Evil with Good",
            surah: 41, ayah: 34,
            quranRef: "Surah Fussilat 41:34",
            quranText: "Repel evil with that which is better, and the one between whom and you was enmity will become like a devoted friend.",
            hadithRef: "Sahih al-Bukhari 6116",
            hadithText: "The strong person is not the one who wrestles others down; the strong person is the one who controls himself when angry.",
            tip: "If someone upsets you today, reply with a better word than the one you received."
        ),
        DailyReflection302(
            topic: "general", title: "Restraining Anger & Pardoning",
            surah: 3, ayah: 134,
            quranRef: "Surah Aal-Imran 3:134",
            quranText: "Those who spend in ease and hardship, who restrain anger and pardon people; and Allah loves the doers of good.",
            hadithRef: "Sahih Muslim 2588",
            hadithText: "The believers in their mutual kindness, compassion and sympathy are like one body: when one part suffers, the whole body responds with sleeplessness and fever.",
            tip: "Forgive one person in your heart today, for your own peace."
        ),
        DailyReflection302(
            topic: "general", title: "Doing the Best You Can",
            surah: 64, ayah: 16,
            quranRef: "Surah At-Taghabun 64:16",
            quranText: "So fear Allah as much as you are able, and listen and obey and spend; it is better for yourselves.",
            hadithRef: "Sahih al-Bukhari 6464",
            hadithText: "The most beloved deeds to Allah are those done regularly, even if they are small.",
            tip: "Choose one good habit and keep it small enough that you can repeat it every day."
        ),
        DailyReflection302(
            topic: "events", title: "Unity Without Dispute",
            surah: 8, ayah: 46,
            quranRef: "Surah Al-Anfal 8:46",
            quranText: "Do not dispute, lest you lose courage and your strength departs; and be patient. Indeed, Allah is with the patient.",
            hadithRef: "Sahih al-Bukhari 2442",
            hadithText: "Help your brother, whether he is an oppressor or oppressed. When asked how to help an oppressor, he said: by stopping him from oppressing.",
            tip: "If a disagreement starts today, look for the point you both agree on first."
        ),
        DailyReflection302(
            topic: "general", title: "Truthful Speech",
            surah: 33, ayah: 70,
            quranRef: "Surah Al-Ahzab 33:70-71",
            quranText: "O you who believe, fear Allah and speak words of uprightness. He will amend your deeds for you and forgive your sins.",
            hadithRef: "Sahih al-Bukhari 6094",
            hadithText: "Whoever guarantees me what is between his jaws and what is between his legs, I guarantee him Paradise.",
            tip: "Before sharing any news today, make sure it is true and helpful."
        ),
        DailyReflection302(
            topic: "events", title: "Respect for One Another",
            surah: 49, ayah: 11,
            quranRef: "Surah Al-Hujurat 49:11",
            quranText: "Let not a people ridicule another people; perhaps they may be better than them.",
            hadithRef: "Sahih Muslim 2564",
            hadithText: "Do not envy one another, do not hate one another, and be, O servants of Allah, brothers.",
            tip: "Avoid jokes that embarrass someone today, and speak well of others in their absence."
        ),
        DailyReflection302(
            topic: "general", title: "Pardon & Overlook",
            surah: 24, ayah: 22,
            quranRef: "Surah An-Nur 24:22",
            quranText: "Let them pardon and overlook. Would you not like that Allah should forgive you?",
            hadithRef: "Sahih Muslim 2588",
            hadithText: "The believers in their mutual kindness, compassion and sympathy are like one body.",
            tip: "Let go of one small hurt today instead of holding on to it."
        ),
        DailyReflection302(
            topic: "general", title: "Speak of Allah's Blessings",
            surah: 93, ayah: 11,
            quranRef: "Surah Ad-Duha 93:11",
            quranText: "And as for the favour of your Lord, proclaim it.",
            hadithRef: "Sahih al-Bukhari 6416",
            hadithText: "Look at those below you and do not look at those above you, so that you do not belittle the favours Allah has given you.",
            tip: "Name three blessings you have today and thank Allah for each one."
        ),
        DailyReflection302(
            topic: "help", title: "Do Good",
            surah: 2, ayah: 195,
            quranRef: "Surah Al-Baqarah 2:195",
            quranText: "And do good; indeed, Allah loves the doers of good.",
            hadithRef: "Sahih al-Bukhari 6011",
            hadithText: "Whoever believes in Allah and the Last Day should speak good or remain silent.",
            tip: "Offer help before being asked, at home, at work or in the community."
        ),
        DailyReflection302(
            topic: "general", title: "Your Share of This World",
            surah: 28, ayah: 77,
            quranRef: "Surah Al-Qasas 28:77",
            quranText: "Seek, through what Allah has given you, the home of the Hereafter, and do not forget your share of the world. And do good as Allah has done good to you.",
            hadithRef: "Sahih al-Bukhari 1",
            hadithText: "Actions are judged by intentions, and every person will have only what he intended.",
            tip: "Set your intention this morning: work honestly for your family and for Allah's pleasure."
        ),
        DailyReflection302(
            topic: "general", title: "Sincerity",
            surah: 98, ayah: 5,
            quranRef: "Surah Al-Bayyinah 98:5",
            quranText: "They were not commanded except to worship Allah, being sincere to Him in religion.",
            hadithRef: "Sahih Muslim 2564",
            hadithText: "Allah does not look at your bodies or your forms, but He looks at your hearts and your deeds.",
            tip: "Renew your intention before one act today so it is done for Allah alone."
        ),
        DailyReflection302(
            topic: "general", title: "Allah Is With Us",
            surah: 9, ayah: 40,
            quranRef: "Surah At-Tawbah 9:40",
            quranText: "Do not grieve; indeed Allah is with us.",
            hadithRef: "Sahih al-Bukhari 7405",
            hadithText: "Allah says: I am as My servant thinks of Me, and I am with him when he remembers Me.",
            tip: "When you feel alone in a problem today, say: Allah is with me."
        ),
    ]

    /// Dubai calendar day number (days since 1970-01-01 in Asia/Dubai), so the verse changes at Dubai midnight.
    nonisolated static func dubaiDay(_ date: Date = Date()) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
        let start = cal.startOfDay(for: date)
        let epoch = cal.startOfDay(for: Date(timeIntervalSince1970: 0))
        return cal.dateComponents([.day], from: epoch, to: start).day ?? 0
    }

    nonisolated static func reflection(forDay day: Int) -> DailyReflection302 {
        let all = DailyVerses306.all
        let n = all.count
        let e = all[((day % n) + n) % n]
        return DailyReflection302(
            topic: "quran",
            title: e.title,
            surah: e.surah,
            ayah: e.ayah,
            quranRef: "Surah \(e.surahName) \(e.surah):\(e.ayah)",
            quranText: e.text,
            hadithRef: "",
            hadithText: "",
            tip: e.tip
        )
    }

    /// Next update: rotates across the FULL pool by calendar day (no longer filtered to a 1-item topic bucket).
    nonisolated static func todaysReflection() -> DailyReflection302 {
        reflection(forDay: dubaiDay())
    }

    nonisolated static let scheduleDays = 14
    nonisolated static let datedPrefix = "daily_reflection_"

    /// Next update: pre-schedules 14 distinct dated notifications, each at 8:00 AM Dubai with that date's own verse,
    /// hadith and Quran route, instead of one repeating notification frozen on a single verse.
    func scheduleDaily() {
        guard enabled else { return }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            // clear the old repeating request and any earlier dated ones
            let stale = pending.map(\.identifier).filter { $0 == self.notifId || $0.hasPrefix(Self.datedPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: stale)
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
            let now = Date()
            var day = cal.startOfDay(for: now)
            let eight = cal.date(bySettingHour: 8, minute: 0, second: 0, of: day) ?? day
            if eight <= now { day = cal.date(byAdding: .day, value: 1, to: day) ?? day }
            for i in 0..<Self.scheduleDays {
                guard let d = cal.date(byAdding: .day, value: i, to: day) else { continue }
                let r = Self.reflection(forDay: Self.dubaiDay(d))
                let content = UNMutableNotificationContent()
                content.title = "Daily reflection · \(r.title)"
                content.body = r.hadithRef.isEmpty ? "\(r.quranRef): \(r.quranText) — \(r.tip)" : "\(r.quranRef): \(r.quranText) | \(r.hadithRef): \(r.hadithText) — \(r.tip)"
                content.userInfo = ["route": r.quranRoute, "surah": r.surah, "ayah": r.ayah]
                content.sound = .default
                var comps = cal.dateComponents([.year, .month, .day], from: d)
                comps.hour = 8
                comps.minute = 0
                comps.timeZone = cal.timeZone
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal.timeZone; f.dateFormat = "yyyyMMdd"
                let req = UNNotificationRequest(identifier: Self.datedPrefix + f.string(from: d), content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
                center.add(req)
            }
        }
    }

    func cancelDaily() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ids = pending.map(\.identifier).filter { $0 == self.notifId || $0.hasPrefix(Self.datedPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }
}

/// 3.0.2 Name & Tharavadu change request workflow (locked after registration; Admin approves/rejects).
struct ProfileChangeRequest302: Identifiable {
    let id: String
    let uid: String
    let currentName: String
    let currentTharavad: String
    let requestedName: String
    let requestedTharavad: String
    let reason: String
    let status: String
}

enum ProfileChangeRepo302 {
    private static var db: Firestore { Graph.db }
    private static var col: CollectionReference { db.collection("profileChangeRequests") }

    static func submit(currentName: String, currentTharavad: String, requestedName: String, requestedTharavad: String, reason: String) async throws {
        guard let uid = Graph.uid, !uid.isBlank else { throw NSError(domain: "Auth", code: 1) }
        _ = try await col.addDocument(data: [
            "uid": uid,
            "currentName": String(currentName.trimmed.prefix(60)),
            "currentTharavad": String(currentTharavad.trimmed.prefix(60)),
            "requestedName": String(requestedName.trimmed.prefix(60)),
            "requestedTharavad": String(requestedTharavad.trimmed.prefix(60)),
            "reason": String(reason.trimmed.prefix(240)),
            "status": "pending",
            "createdAt": FieldValue.serverTimestamp(),
        ])
    }

    static func pending() async -> [ProfileChangeRequest302] {
        guard let snap = try? await col.whereField("status", isEqualTo: "pending")
            .order(by: "createdAt", descending: true).limit(to: 50).getDocuments() else { return [] }
        return snap.documents.map { d in
            let m = d.data()
            return ProfileChangeRequest302(
                id: d.documentID,
                uid: (m["uid"] as? String) ?? "",
                currentName: (m["currentName"] as? String) ?? "",
                currentTharavad: (m["currentTharavad"] as? String) ?? "",
                requestedName: (m["requestedName"] as? String) ?? "",
                requestedTharavad: (m["requestedTharavad"] as? String) ?? "",
                reason: (m["reason"] as? String) ?? "",
                status: (m["status"] as? String) ?? "pending"
            )
        }
    }

    static func approve(_ req: ProfileChangeRequest302) async throws {
        let b = db.batch()
        var updates: [String: Any] = ["updatedAt": FieldValue.serverTimestamp()]
        if !req.requestedName.isBlank { updates["fullName"] = req.requestedName }
        if !req.requestedTharavad.isBlank {
            updates["houseName"] = req.requestedTharavad
            let hk = req.requestedTharavad.trimmed.lowercased().replacingOccurrences(of: "[^a-z0-9]+", with: "", options: .regularExpression)
            updates["houseKey"] = hk
        }
        b.updateData(updates, forDocument: db.collection("users").document(req.uid))
        b.updateData([
            "status": "approved",
            "reviewedBy": Graph.uid ?? "",
            "reviewedAt": FieldValue.serverTimestamp(),
        ], forDocument: col.document(req.id))
        try await b.commit()
    }

    static func reject(_ req: ProfileChangeRequest302) async throws {
        try await col.document(req.id).updateData([
            "status": "rejected",
            "reviewedBy": Graph.uid ?? "",
            "reviewedAt": FieldValue.serverTimestamp(),
        ])
    }
}
