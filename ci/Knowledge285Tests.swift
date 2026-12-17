import Foundation

// 2.8.5: unit tests for Knowledge, Hajj & Umrah / Carry for me, Reject request and the CV maker
// (swiftc Data/Knowledge285.swift Data/Travel285.swift Data/Cv285.swift main.swift). Mirrors the Android unit tests.
var failures = 0
var count = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}

// ---- Knowledge: hadith grades
expect(KnowledgeLogic.gradeOf("Sahih (Darussalam)"), .sahih, "sahih")
expect(KnowledgeLogic.gradeOf("Hasan Sahih"), .sahih, "hasan sahih counts as sahih")
expect(KnowledgeLogic.gradeOf("Hasan"), .hasan, "hasan")
expect(KnowledgeLogic.gradeOf("Da\u{2019}if (Al-Albani)"), .daif, "daif curly quote")
expect(KnowledgeLogic.gradeOf("Maudu"), .daif, "fabricated is daif")
expect(KnowledgeLogic.gradeOf(""), .unknown, "empty grade")
expect(KnowledgeLogic.overall("bukhari", []), .sahih, "bukhari without grades is sahih")
expect(KnowledgeLogic.overall("abudawud", []), .unknown, "abu dawud without grades")
expect(KnowledgeLogic.overall("abudawud", [("Al-Albani", "Sahih"), ("Zubair Ali Zai", "Hasan")]), .hasan, "mixed = hasan")
expect(KnowledgeLogic.overall("tirmidhi", [("Al-Albani", "Da'if")]), .daif, "all daif")
expect(KnowledgeLogic.gradedBy("muslim", []), "Sahih Muslim (the whole collection is Sahih)", "graded by collection")
expect(KnowledgeLogic.gradedBy("nasai", [("Al-Albani", "Sahih")]), "Al-Albani: Sahih", "graded by source")
expect(KnowledgeLogic.narrator("Narrated Abu Huraira: The Prophet said ..."), "Abu Huraira", "narrator")
expect(KnowledgeLogic.narrator("The Prophet said: ..."), "", "no narrator")
expect(KnowledgeLogic.book("unknown").key, "bukhari", "unknown book falls back")
// ---- Quran helpers
expect(KnowledgeLogic.stripTags("Praise<sup foot_note=1>1</sup> be to <i>Allah</i> &amp; &quot;Lord&quot;"), "Praise be to Allah & \"Lord\"", "strip tags")
var counts = [Int](repeating: 10, count: 114); counts[1] = 286
expect(KnowledgeLogic.parseVerseKey("2:255", counts).map { "\($0.0):\($0.1)" }, "2:255" as String?, "verse key")
expect(KnowledgeLogic.parseVerseKey(" 2 255 ", counts).map { "\($0.0):\($0.1)" }, "2:255" as String?, "verse key with space")
expect(KnowledgeLogic.parseVerseKey("2:300", counts).map { "\($0.0)" }, nil as String?, "ayah out of range")
expect(KnowledgeLogic.parseVerseKey("115:1", counts).map { "\($0.0)" }, nil as String?, "surah out of range")
expect(KnowledgeLogic.parseVerseKey("mercy", counts).map { "\($0.0)" }, nil as String?, "a word is not a key")
let real = [7,286,200,176,120,165,206,75,129,109,123,111,43,52,99,128,111,110,98,135,112,78,118,64,77,227,93,88,69,60,34,30,73,54,45,83,182,88,75,85,54,53,89,59,37,35,38,29,18,45,60,49,62,55,78,96,29,22,24,13,14,11,11,18,12,12,30,52,52,44,28,28,20,56,40,31,50,40,46,42,29,19,36,25,22,17,19,26,30,20,15,21,11,8,8,19,5,8,8,11,11,8,3,9,5,4,7,3,6,3,5,4,5,6]
expect(real.reduce(0, +), 6236, "6236 ayahs")
let a0 = KnowledgeLogic.ayahOfDay(0, real)
expect("\(a0.0):\(a0.1)", "1:1", "ayah of day 0")
var days = Set<String>()
for d in Int64(20000)..<Int64(20030) { let a = KnowledgeLogic.ayahOfDay(d, real); days.insert("\(a.0):\(a.1)"); if a.1 < 1 || a.1 > real[a.0 - 1] { failures += 1; print("FAIL ayah in range") } }
expect(days.count, 30, "a different ayah each day")
// ---- hadith search
expect(KnowledgeLogic.keywords("What does the hadith say about the neighbour?"), ["neighbour"], "keywords drop stop words")
expect(KnowledgeLogic.keywords("guest honour 6018"), ["guest", "honour", "6018"], "keywords keep numbers")
expect(KnowledgeLogic.matches("Whoever believes in Allah should honour his guest", "6018", ["honour", "guest"]), true, "all words match")
expect(KnowledgeLogic.matches("Whoever believes in Allah should honour his guest", "6018", ["honour", "neighbour"]), false, "every word needed")
expect(KnowledgeLogic.matches("x", "6018", ["6018"]), true, "number matches")
expect(KnowledgeLogic.matches("x", "6018", []), false, "no keywords")
// ---- Did you know
expect(KnowledgeLogic.FACTS.count, 32, "32 facts (same list as Android)")
expect(Set(KnowledgeLogic.FACTS.map { $0.id }).count, KnowledgeLogic.FACTS.count, "fact ids unique")
expect(KnowledgeLogic.FACTS.allSatisfy { $0.url.hasPrefix("https://") && !$0.source.isEmpty }, true, "every fact has a source link")
expect(KnowledgeLogic.FACTS.filter { $0.topic == "Quran" }.allSatisfy { !$0.verseKey.isEmpty }, true, "Quran facts carry a verse key")
let feed = KnowledgeLogic.dykFeed(100, KnowledgeLogic.FACTS, [])
expect(feed.count, 14, "14 days in the feed")
expect(feed[0].1.id, KnowledgeLogic.FACTS[KnowledgeLogic.dykIndex(100, 32)].id, "today first")
expect(Set(feed.map { $0.1.id }).count, 14, "no repeats in the feed")
expect(KnowledgeLogic.dykFeed(100, KnowledgeLogic.FACTS, Set(KnowledgeLogic.FACTS.map { $0.id })).count, 0, "all removed")
expect(KnowledgeLogic.dykIndex(-1, 32), 31, "negative day wraps")
expect(KnowledgeLogic.localDayIndex(Date(timeIntervalSince1970: 86_400 * 3 + 3600), tz: TimeZone(secondsFromGMT: 0)!), 3, "local day index")
expect(KnowledgeLogic.localDayIndex(Date(timeIntervalSince1970: 86_400 * 3 - 3600), tz: TimeZone(secondsFromGMT: 4 * 3600)!), 3, "local day index Dubai")

// ---- Hajj & Umrah / Carry for me
let day = TravelLogic.DAY
let today: Int64 = 1_800_000_000_000 - (1_800_000_000_000 % day)
let now = today + 10 * 3_600_000
expect(TravelLogic.expiry(today + 5 * day, now: now), today + 5 * day, "gone at the start of the travel day")
expect(TravelLogic.expiry(today, now: now), today + day, "a trip today stays until tonight")
expect(TravelLogic.error(nil, todayStart: today), "Enter your travel date as YYYY-MM-DD (required)" as String?, "date required")
expect(TravelLogic.error(today - day, todayStart: today), "The travel date has already passed" as String?, "past date")
expect(TravelLogic.error(today + 401 * day, todayStart: today), "Enter a travel date within the next 12 months" as String?, "too far")
expect(TravelLogic.error(today, todayStart: today), nil as String?, "today is fine")
expect(TravelLogic.error(today + 400 * day, todayStart: today), nil as String?, "400 days is fine")

// ---- Reject request
expect(RejectLogic.left(0), 3, "3 chances")
expect(RejectLogic.left(5), 0, "never below 0")
expect(RejectLogic.confirmText(0), "This declines the join request without blocking. It will be rejection 1 of 3. They will have 2 chances left to request again.", "first reject")
expect(RejectLogic.confirmText(1).hasSuffix("They will have 1 chance left to request again."), true, "second reject")
expect(RejectLogic.confirmText(2).hasSuffix("After this they cannot send a request again (no chances left)."), true, "last reject")
expect(RejectLogic.memberLine(1), "You have 2 chances left to send your request again.", "member line 2 left")
expect(RejectLogic.memberLine(2), "You have 1 chance left to send your request again.", "member line 1 left")
expect(RejectLogic.memberLine(3).hasPrefix("You have used all 3 chances."), true, "member line none left")

// ---- CV maker
expect(CvLogic.clean("Volunteer at Nammale Thekkepuram app, Dubai."), "Volunteer at app, Dubai.", "app and community names removed")
expect(CvLogic.clean("THEKKEPURAM-born accountant"), "-born accountant", "case-insensitive")
expect(CvLogic.fileName(" Mohamed Shahid P.K "), "Mohamed_Shahid_P_K_CV.pdf", "file name")
expect(CvLogic.fileName("  "), "My_CV.pdf", "empty file name")
expect(CvLogic.splitList("Excel, Tally ; VAT\n- Excel, • SAP"), ["Excel", "Tally", "VAT", "SAP"], "split list")
var cvd = CvData(name: "A", role: "Accountant", phone: "+971500000000", email: "a@b.com", location: "Dubai")
expect(CvLogic.contactLine(cvd), "+971500000000  |  a@b.com  |  Dubai", "contact line")
expect(CvLogic.error(cvd), "Add a few lines about your experience" as String?, "needs experience")
cvd.experience = "- Accountant, ABC LLC, 2019 to 2024\nPrepared VAT returns at Thekkepuram association"
expect(CvLogic.error(cvd), nil as String?, "valid CV")
let secs = CvLogic.sections(cvd)
expect(secs.map { $0.0 }, ["Experience"], "only filled sections")
expect(secs[0].1, ["Accountant, ABC LLC, 2019 to 2024", "Prepared VAT returns at association"], "experience lines cleaned")
cvd.summary = "Accountant"; cvd.skills = ["Excel", "Tally"]; cvd.bullets = ["Did X"]; cvd.languages = "English"
expect(CvLogic.sections(cvd).map { $0.0 }, ["Profile", "Experience", "Skills", "Languages"], "section order")
expect(CvLogic.sections(cvd)[1].1, ["Did X"], "AI bullets replace the notes")
expect(CvLogic.sections(cvd)[2].1, ["Excel  •  Tally"], "skills line")
expect(CvLogic.error(CvData(role: "x", phone: "1", experience: "y")), "Add your name" as String?, "needs name")

print("\(count - failures)/\(count) passed")
if failures > 0 { exit(1) }
