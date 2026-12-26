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
            hadithText: "Allah remains in the aid of the servant as long as the servant remains in the aid of his brother.",
            tip: "Reach out to someone who may need a small hand today—Allah opens doors for those who open doors for others."
        ),
        DailyReflection302(
            topic: "prayer", title: "Serenity in Prayer & Dhikr",
            surah: 13, ayah: 28,
            quranRef: "Surah Ar-Ra'd 13:28",
            quranText: "Unquestionably, by the remembrance of Allah do hearts find rest.",
            hadithRef: "Sahih al-Bukhari 6406",
            hadithText: "Two phrases are light on the tongue and heavy on the scale: SubhanAllahi wa bihamdihi, SubhanAllahil-Azim.",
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
            hadithText: "If both parties are truthful and clear, their transaction will be blessed.",
            tip: "Keep one promise cleanly and transparently today—barakah grows where trust lives."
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
            hadithText: "Indeed, the best among you are those who have the best character and manners.",
            tip: "Begin your morning with Alhamdulillah and choose kindness in every conversation today."
        ),
    ]

    nonisolated static func todaysReflection() -> DailyReflection302 {
        let t = topTopic()
        let pool = reflections.filter { $0.topic == t }
        let use = pool.isEmpty ? reflections : pool
        let day = Int(Date().timeIntervalSince1970 / 86400.0)
        return use[abs(day) % use.count]
    }

    func scheduleDaily() {
        guard enabled else { return }
        let r = Self.todaysReflection()
        let content = UNMutableNotificationContent()
        content.title = "Daily reflection · \(r.title)"
        content.body = "\(r.quranRef): \(r.quranText) | \(r.hadithRef): \(r.hadithText) — \(r.tip)"
        content.userInfo = ["route": r.quranRoute]
        content.sound = .default
        var comps = DateComponents()
        comps.hour = 8
        comps.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let req = UNNotificationRequest(identifier: notifId, content: content, trigger: trigger)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notifId])
        center.add(req)
    }

    func cancelDaily() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notifId])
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
