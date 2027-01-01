import Foundation

// 2.8.5 Knowledge (renamed Innovation): Quran (api.quran.com), Hadith (fawazahmed0/hadith-api on jsDelivr), Tips (member posts),
// Did you know (one checked, sourced fact a day). Quran and hadith text is only ever fetched from the source, never generated.
// Port of Android data/Knowledge285.kt. Foundation only (CI: ci/Knowledge285Tests.swift); network + UI in UI/Knowledge285.swift.

struct DykFact: Equatable {
    let id: String
    let topic: String
    let text: String
    let source: String
    let url: String
    /// Quran facts: the ayah shown under the fact is fetched from Quran.com by this key (e.g. "108:1"), never typed here
    var verseKey: String = ""
}

enum KnowledgeLogic {
    static let QURAN_API = "https://api.quran.com/api/v4"
    static let HADITH_CDN = "https://cdn.jsdelivr.net/gh/fawazahmed0/hadith-api@1/editions"
    /// Saheeh International (English) and Muhammad Karakunnu & Vanidas Elayavoor (Malayalam), both on Quran.com
    static let TR_EN = 20
    static let TR_ML = 80

    struct Book: Equatable { let key: String; let name: String; let sahihCollection: Bool }
    static let BOOKS: [Book] = [
        Book(key: "bukhari", name: "Sahih al-Bukhari", sahihCollection: true), Book(key: "muslim", name: "Sahih Muslim", sahihCollection: true),
        Book(key: "abudawud", name: "Sunan Abu Dawud", sahihCollection: false), Book(key: "tirmidhi", name: "Jami at-Tirmidhi", sahihCollection: false),
        Book(key: "nasai", name: "Sunan an-Nasa'i", sahihCollection: false), Book(key: "ibnmajah", name: "Sunan Ibn Majah", sahihCollection: false),
    ]
    static func book(_ key: String) -> Book { BOOKS.first { $0.key == key } ?? BOOKS[0] }

    enum Grade: Equatable { case sahih, hasan, daif, unknown }

    /// One grader's verdict. "Hasan Sahih" counts as Sahih; any weak / fabricated wording counts as Da'if.
    static func gradeOf(_ text: String) -> Grade {
        let t = text.lowercased().replacingOccurrences(of: "\u{2018}", with: "'").replacingOccurrences(of: "\u{2019}", with: "'")
        if ["da'if", "daif", "dhaif", "da'eef", "daeef", "weak", "munkar", "maudu", "mawdu", "fabricated", "shadh", "batil"].contains(where: { t.contains($0) }) { return .daif }
        if t.contains("sahih") || t.contains("saheeh") { return .sahih }
        if t.contains("hasan") { return .hasan }
        return .unknown
    }

    /// Overall grade for the card colour: all Sahih = Sahih, all Da'if = Da'if, a mix = in between (Hasan).
    static func overall(_ bookKey: String, _ grades: [(String, String)]) -> Grade {
        let gs = grades.map { gradeOf($0.1) }.filter { $0 != .unknown }
        if gs.isEmpty { return book(bookKey).sahihCollection ? .sahih : .unknown }
        if gs.allSatisfy({ $0 == .sahih }) { return .sahih }
        if gs.allSatisfy({ $0 == .daif }) { return .daif }
        return .hasan
    }

    static func gradeLabel(_ g: Grade) -> String {
        switch g { case .sahih: return "Sahih"; case .hasan: return "Hasan"; case .daif: return "Da'if"; case .unknown: return "Grade not given" }
    }

    /// Who graded it: the collection itself for Bukhari / Muslim, else the graders exactly as given by the source.
    static func gradedBy(_ bookKey: String, _ grades: [(String, String)]) -> String {
        if grades.isEmpty { return book(bookKey).sahihCollection ? book(bookKey).name + " (the whole collection is Sahih)" : "" }
        return grades.map { "\($0.0): \($0.1)" }.joined(separator: " · ")
    }

    /// "Narrated Abu Huraira:" at the start of the English text = the narrator; shown as-is from the source.
    static func narrator(_ english: String) -> String {
        let t = english.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.lowercased().hasPrefix("narrated"), let colon = t.firstIndex(of: ":") else { return "" }
        let i = t.distance(from: t.startIndex, to: colon)
        guard i >= 9 && i <= 90 else { return "" }
        return String(t[t.index(t.startIndex, offsetBy: 9)..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func re(_ p: String, _ s: String, _ with: String, _ opts: NSRegularExpression.Options = []) -> String {
        guard let r = try? NSRegularExpression(pattern: p, options: opts) else { return s }
        return r.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: with)
    }

    /// remove Quran.com footnote / highlight markup (the words stay exactly as fetched)
    static func stripTags(_ s: String) -> String {
        var t = re("<sup[^>]*>.*?</sup>", s, "")
        t = re("<[^>]+>", t, "")
        return t.replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "2:255" or "2 255" -> (surah, ayah) when valid
    static func parseVerseKey(_ q: String, _ counts: [Int]) -> (Int, Int)? {
        guard let r = try? NSRegularExpression(pattern: "^\\s*(\\d{1,3})\\s*[:.\\s]\\s*(\\d{1,3})\\s*$"),
              let m = r.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)),
              let r1 = Range(m.range(at: 1), in: q), let r2 = Range(m.range(at: 2), in: q),
              let s = Int(q[r1]), let a = Int(q[r2]) else { return nil }
        if s < 1 || s > 114 { return nil }
        if counts.count == 114 && (a < 1 || a > counts[s - 1]) { return nil }
        return (s, a)
    }

    private static func floorMod(_ a: Int64, _ b: Int64) -> Int64 { let r = a % b; return r < 0 ? r + b : r }

    /// Ayah of the day: walks the whole Quran (6236 ayahs, Hafs count as on Quran.com), a different ayah each day.
    static func ayahOfDay(_ dayIndex: Int64, _ counts: [Int]) -> (Int, Int) {
        if counts.count != 114 { return (1, 1) }
        var n = Int(floorMod(dayIndex * 37, Int64(counts.reduce(0, +))))   // a step of 37 spreads days across surahs
        for (i, c) in counts.enumerated() { if n < c { return (i + 1, n + 1) }; n -= c }
        return (1, 1)
    }

    /// Hadith search inside one book: every keyword must appear (case-insensitive); a number matches the hadith number.
    static func matches(_ text: String, _ number: String, _ keywords: [String]) -> Bool {
        !keywords.isEmpty && keywords.allSatisfy { k in k.allSatisfy({ $0.isNumber }) ? number == k : text.range(of: k, options: .caseInsensitive) != nil }
    }

    static func keywords(_ q: String) -> [String] {
        guard let r = try? NSRegularExpression(pattern: "[^\\p{L}\\p{N}']+") else { return [] }
        let low = q.lowercased()
        let parts = r.stringByReplacingMatches(in: low, range: NSRange(low.startIndex..., in: low), withTemplate: " ").split(separator: " ").map(String.init)
        var out: [String] = []
        for w in parts where !w.isEmpty && (w.count >= 3 || w.allSatisfy({ $0.isNumber })) && !STOP.contains(w) && !out.contains(w) { out.append(w) }
        return Array(out.prefix(6))
    }
    private static let STOP: Set<String> = ["the", "and", "for", "about", "hadith", "hadeeth", "what", "does", "say", "says", "said", "prophet",
                                            "with", "that", "this", "from", "who", "how", "when", "which", "are", "was", "is"]

    /// Did you know: one fact a day (local date), in order, so nothing repeats until the whole list has been shown.
    static func dykIndex(_ dayIndex: Int64, _ size: Int) -> Int { size <= 0 ? 0 : Int(floorMod(dayIndex, Int64(size))) }

    /// Today's fact first, then the earlier days' facts (newest first), skipping removed ones.
    static func dykFeed(_ dayIndex: Int64, _ facts: [DykFact], _ removed: Set<String>, count: Int = 14) -> [(Int64, DykFact)] {
        let live = facts.filter { !removed.contains($0.id) }
        if live.isEmpty { return [] }
        return (0..<min(count, live.count)).map { back in (dayIndex - Int64(back), live[dykIndex(dayIndex - Int64(back), live.count)]) }
    }

    /// local day number (days since 1970 in the phone's time zone)
    static func localDayIndex(_ now: Date = Date(), tz: TimeZone = .current) -> Int64 {
        let ms = Int64(now.timeIntervalSince1970 * 1000) + Int64(tz.secondsFromGMT(for: now)) * 1000
        return ms >= 0 ? ms / 86_400_000 : (ms - 86_399_999) / 86_400_000
    }

    /// Checked, sourced facts (science, general knowledge, Quran), checked against the named source on 17 Dec 2026 (same list as Android).
    /// Quran facts carry a verse key; the ayah itself is fetched from Quran.com when shown.
    /// Admins can add facts in config/dyk.extra (same fields) and remove any from the card's menu (config/dyk.removed).
    static let FACTS: [DykFact] = [
        DykFact(id: "venus-day", topic: "Science", text: "A day on Venus is longer than its year: one spin takes 243 Earth days, but one trip around the Sun takes only 225 Earth days.", source: "NASA Science, Venus facts", url: "https://science.nasa.gov/venus/venus-facts/"),
        DykFact(id: "q-kawthar", topic: "Quran", text: "Al-Kawthar (Surah 108) is the shortest surah in the Quran. It has 3 ayahs, like Al-Asr (103) and An-Nasr (110), but the fewest words.", source: "Quran.com", url: "https://quran.com/108", verseKey: "108:1"),
        DykFact(id: "saturn-float", topic: "Science", text: "Saturn is the only planet in our solar system with an average density less than water. It could float in a bathtub, if one were big enough.", source: "NASA Science, Saturn facts", url: "https://science.nasa.gov/saturn/facts/"),
        DykFact(id: "khwarizmi", topic: "General knowledge", text: "The word \"algorithm\" comes from the name of the 9th-century Baghdad scholar Muhammad ibn Musa al-Khwarizmi, and \"algebra\" comes from al-jabr in the title of his book.", source: "Encyclopaedia Britannica, al-Khwarizmi", url: "https://www.britannica.com/biography/al-Khwarizmi"),
        DykFact(id: "lightning", topic: "Science", text: "Lightning can heat the air it passes through to about 50,000 °F, around five times hotter than the surface of the Sun.", source: "US National Weather Service", url: "https://www.weather.gov/safety/lightning-temperature"),
        DykFact(id: "q-longest-ayah", topic: "Quran", text: "The longest ayah in the Quran is Al-Baqarah 2:282, about writing down debts and having witnesses.", source: "Quran.com", url: "https://quran.com/2/282", verseKey: "2:282"),
        DykFact(id: "chimborazo", topic: "Science", text: "Measured from the centre of the Earth, the top of Mount Chimborazo in Ecuador is farther out than Mount Everest, because the Earth bulges at the equator.", source: "NOAA Ocean Service", url: "https://oceanservice.noaa.gov/facts/highestpoint.html"),
        DykFact(id: "calicut-1498", topic: "History", text: "Vasco da Gama's first voyage from Europe to India landed near Calicut (Kozhikode) in May 1498.", source: "Encyclopaedia Britannica, Vasco da Gama", url: "https://www.britannica.com/biography/Vasco-da-Gama"),
        DykFact(id: "mars-red", topic: "Science", text: "Mars looks red because iron minerals in its dust and rocks oxidise, or rust.", source: "NASA Science, Mars facts", url: "https://science.nasa.gov/mars/facts/"),
        DykFact(id: "q-tawbah", topic: "Quran", text: "At-Tawbah (Surah 9) is the only surah that does not begin with Bismillah, while An-Naml (Surah 27) has it twice: at the start and inside ayah 27:30.", source: "Quran.com", url: "https://quran.com/27/30", verseKey: "27:30"),
        DykFact(id: "seahorse", topic: "Science", text: "In seahorses and their relatives the sea dragons, it is the male that gets pregnant and gives birth.", source: "NOAA Ocean Service", url: "https://oceanservice.noaa.gov/facts/seahorse.html"),
        DykFact(id: "ibn-haytham", topic: "General knowledge", text: "In his Book of Optics (about 1011 to 1021), Ibn al-Haytham explained that we see because light enters the eye, not because the eye sends out rays.", source: "Encyclopaedia Britannica, Ibn al-Haytham", url: "https://www.britannica.com/biography/Ibn-al-Haytham"),
        DykFact(id: "olympus", topic: "Science", text: "The largest volcano in the solar system is Olympus Mons on Mars.", source: "NASA Science, Mars facts", url: "https://science.nasa.gov/mars/facts/"),
        DykFact(id: "q-maryam", topic: "Quran", text: "Maryam is the only woman mentioned by name in the Quran, and Surah 19 is named after her.", source: "Quran.com", url: "https://quran.com/19/16", verseKey: "19:16"),
        DykFact(id: "ocean-water", topic: "Science", text: "About 97 percent of all the water on Earth is in the ocean, and the ocean covers more than 70 percent of the planet's surface.", source: "NOAA Ocean Service", url: "https://oceanservice.noaa.gov/facts/oceanwater.html"),
        DykFact(id: "numerals", topic: "General knowledge", text: "The digits 0 to 9 we use every day began in India and reached Europe through Arab and Persian scholars, which is why they are called Hindu-Arabic numerals.", source: "Encyclopaedia Britannica, Hindu-Arabic numerals", url: "https://www.britannica.com/topic/Hindu-Arabic-numerals"),
        DykFact(id: "great-red-spot", topic: "Science", text: "Jupiter's Great Red Spot is a storm bigger than the whole Earth, and it has been raging for hundreds of years.", source: "NASA Science, Jupiter facts", url: "https://science.nasa.gov/jupiter/facts/"),
        DykFact(id: "q-first", topic: "Quran", text: "The first words revealed of the Quran were \"Read\" (Iqra), at the start of Surah Al-Alaq (96).", source: "Quran.com", url: "https://quran.com/96", verseKey: "96:1"),
        DykFact(id: "starfish", topic: "Science", text: "Starfish are not fish. There are about 2,000 species of sea star, and all of them live in the sea.", source: "NOAA Ocean Service", url: "https://oceanservice.noaa.gov/facts/starfish.html"),
        DykFact(id: "burj", topic: "General knowledge", text: "The Burj Khalifa in Dubai is 828 metres tall, the tallest building in the world since it opened in 2010.", source: "Council on Tall Buildings and Urban Habitat", url: "https://www.skyscrapercenter.com/building/burj-khalifa/3"),
        DykFact(id: "uranus", topic: "Science", text: "Uranus spins on its side, so it seems to roll around the Sun like a ball.", source: "NASA Science, Uranus facts", url: "https://science.nasa.gov/uranus/facts/"),
        DykFact(id: "q-hadid", topic: "Quran", text: "Surah 57 is called Al-Hadid, which means \"The Iron\", and iron is mentioned in its ayah 57:25.", source: "Quran.com", url: "https://quran.com/57/25", verseKey: "57:25"),
        DykFact(id: "octopus", topic: "Science", text: "An octopus has three hearts and blue blood.", source: "NOAA Ocean Service", url: "https://oceanservice.noaa.gov/facts/octopus.html"),
        DykFact(id: "ibn-sina", topic: "General knowledge", text: "Ibn Sina's Canon of Medicine, written in the early 11th century, was used as a medical textbook in Europe for centuries.", source: "Encyclopaedia Britannica, The Canon of Medicine", url: "https://www.britannica.com/topic/The-Canon-of-Medicine"),
        DykFact(id: "neptune", topic: "Science", text: "Neptune takes about 165 years to go once around the Sun. It finished its first full orbit since its discovery (1846) only in 2011.", source: "NASA Science, Neptune facts", url: "https://science.nasa.gov/neptune/facts/"),
        DykFact(id: "q-yusuf", topic: "Quran", text: "Surah Yusuf (12) tells one story from beginning to end, and in ayah 12:3 the Quran calls it the best of stories.", source: "Quran.com", url: "https://quran.com/12/3", verseKey: "12:3"),
        DykFact(id: "bees", topic: "Science", text: "Honeybees tell each other where food is with a \"waggle dance\". Karl von Frisch shared the 1973 Nobel Prize in Physiology or Medicine for discoveries about animal behaviour, including this.", source: "NobelPrize.org", url: "https://www.nobelprize.org/prizes/medicine/1973/frisch/facts/"),
        DykFact(id: "camel", topic: "General knowledge", text: "A camel's hump stores fat, not water.", source: "Encyclopaedia Britannica, camel", url: "https://www.britannica.com/animal/camel"),
        DykFact(id: "q-count", topic: "Quran", text: "The Quran has 114 surahs and 6,236 ayahs in the Hafs reading used on Quran.com, and Al-Baqarah (Surah 2) is the longest surah, with 286 ayahs.", source: "Quran.com", url: "https://quran.com/2/286", verseKey: "2:286"),
        DykFact(id: "light-sun", topic: "Science", text: "Sunlight takes about 8 minutes and 20 seconds to reach the Earth.", source: "NASA Science, Earth facts", url: "https://science.nasa.gov/earth/facts/"),
        DykFact(id: "q-ikhlas", topic: "Quran", text: "The Prophet ﷺ said that Surah Al-Ikhlas (112) is equal to a third of the Quran (Sahih al-Bukhari 5013).", source: "Quran.com and Sahih al-Bukhari 5013", url: "https://quran.com/112", verseKey: "112:1"),
        DykFact(id: "q-kursi", topic: "Quran", text: "Ayat al-Kursi (2:255) is the greatest ayah in the Quran, as the Prophet ﷺ told Ubayy ibn Ka'b (Sahih Muslim 810, sunnah.com numbering).", source: "Quran.com and Sahih Muslim 810", url: "https://quran.com/2/255", verseKey: "2:255"),
    ]
}
