import SwiftUI
import FirebaseFirestore
import UserNotifications

// =====================================================================================
// 2.8.5 Knowledge (renamed Innovation): tabs Quran, Hadith, Tips (the existing member posts), Did you know.
// Port of Android ui/Knowledge285.kt. Quran text: api.quran.com. Hadith text: fawazahmed0/hadith-api (jsDelivr).
// Never generated or retyped by AI. No ad banner on the Quran / Hadith tabs, the surah reader or hadith detail;
// Tips and Did you know keep it. Existing components only (NtCard, TagChip, ChipRow, Field, Pill, GradientCard).
// =====================================================================================

struct Surah: Identifiable { let n: Int; let name: String; let arabic: String; let meaning: String; let count: Int; let place: String; var id: Int { n } }
struct Ayah: Identifiable { let key: String; let n: Int; let ar: String; let en: String; let ml: String; var id: String { key } }
struct QHit: Identifiable { let key: String; let ar: String; let tr: String; let trName: String; var id: String { key } }
struct HadithItem: Identifiable { let book: String; let n: String; let en: String; let grades: [(String, String)]; var id: String { book + "/" + n } }
struct HadithFull { let item: HadithItem; let ar: String; let chapter: String }

private func jsonObj(_ s: String) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }
private func istr(_ o: [String: Any], _ k: String) -> String {
    if let s = o[k] as? String { return s }
    if let n = o[k] as? NSNumber { let d = n.doubleValue; return d == d.rounded() ? String(Int64(d)) : n.stringValue }
    return ""
}
private func iint(_ o: [String: Any], _ k: String) -> Int { (o[k] as? NSNumber)?.intValue ?? Int(istr(o, k)) ?? 0 }

enum KnowNet {
    private static var dir: URL {
        let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("knowledge")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    /// GET with a disk cache on the phone (offline fallback = the last copy).
    static func get(_ url: String, cache: String?, maxAge: TimeInterval) async -> String? {
        let f = cache.map { dir.appendingPathComponent($0) }
        if let f = f, let attrs = try? FileManager.default.attributesOfItem(atPath: f.path), let mod = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(mod) < maxAge, let s = try? String(contentsOf: f, encoding: .utf8) { return s }
        var fresh: String? = nil
        if let u = URL(string: url) {
            var req = URLRequest(url: u, timeoutInterval: 60)
            req.setValue("NammaleThekkepuram/2.8.5 (iOS)", forHTTPHeaderField: "User-Agent")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let (data, resp) = try? await URLSession.shared.data(for: req), let h = resp as? HTTPURLResponse, (200...299).contains(h.statusCode) {
                fresh = String(data: data, encoding: .utf8)
            }
        }
        if let s = fresh { if let f = f { try? s.write(to: f, atomically: true, encoding: .utf8) }; return s }
        if let f = f { return try? String(contentsOf: f, encoding: .utf8) }
        return nil
    }
}

@MainActor
enum KnowRepo {
    private static let DAY: TimeInterval = 86_400
    private static var chaptersCache: [Surah]? = nil
    private static var books: [String: [HadithItem]] = [:]
    private static let TR = "\(KnowledgeLogic.TR_EN),\(KnowledgeLogic.TR_ML)"

    static func chapters() async -> [Surah] {
        if let c = chaptersCache { return c }
        guard let s = await KnowNet.get(KnowledgeLogic.QURAN_API + "/chapters?language=en", cache: "chapters.json", maxAge: 30 * DAY),
              let a = jsonObj(s)?["chapters"] as? [[String: Any]] else { return [] }
        let out = a.map { o in
            Surah(n: iint(o, "id"), name: istr(o, "name_simple"), arabic: istr(o, "name_arabic"),
                  meaning: istr((o["translated_name"] as? [String: Any]) ?? [:], "name"), count: iint(o, "verses_count"),
                  place: istr(o, "revelation_place").prefix(1).uppercased() + istr(o, "revelation_place").dropFirst())
        }
        if out.count == 114 { chaptersCache = out }
        return out
    }

    private static func ayah(_ o: [String: Any]) -> Ayah {
        var en = "", ml = ""
        for t in (o["translations"] as? [[String: Any]]) ?? [] {
            let rid = iint(t, "resource_id")
            if rid == KnowledgeLogic.TR_EN { en = KnowledgeLogic.stripTags(istr(t, "text")) }
            if rid == KnowledgeLogic.TR_ML { ml = KnowledgeLogic.stripTags(istr(t, "text")) }
        }
        return Ayah(key: istr(o, "verse_key"), n: iint(o, "verse_number"), ar: istr(o, "text_uthmani").trimmed, en: en, ml: ml)
    }

    static func surah(_ n: Int) async -> [Ayah] {
        guard let s = await KnowNet.get(KnowledgeLogic.QURAN_API + "/verses/by_chapter/\(n)?translations=\(TR)&fields=text_uthmani&per_page=300",
                                        cache: "surah_\(n).json", maxAge: 60 * DAY),
              let a = jsonObj(s)?["verses"] as? [[String: Any]] else { return [] }
        return a.map(ayah)
    }

    static func verse(_ key: String) async -> Ayah? {
        guard let s = await KnowNet.get(KnowledgeLogic.QURAN_API + "/verses/by_key/\(key)?translations=\(TR)&fields=text_uthmani",
                                        cache: "v_" + key.replacingOccurrences(of: ":", with: "_") + ".json", maxAge: 60 * DAY),
              let o = jsonObj(s)?["verse"] as? [String: Any] else { return nil }
        return ayah(o)
    }

    static func search(_ q: String) async -> (Int, [QHit]) {
        let enc = q.trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let s = await KnowNet.get(KnowledgeLogic.QURAN_API + "/search?q=\(enc)&size=20&language=en", cache: nil, maxAge: 0),
              let o = jsonObj(s)?["search"] as? [String: Any] else { return (0, []) }
        let hits = ((o["results"] as? [[String: Any]]) ?? []).map { r -> QHit in
            let t = ((r["translations"] as? [[String: Any]]) ?? []).first ?? [:]
            return QHit(key: istr(r, "verse_key"), ar: istr(r, "text"), tr: KnowledgeLogic.stripTags(istr(t, "text")), trName: istr(t, "name"))
        }
        return (iint(o, "total_results"), hits)
    }

    private static func grades(_ o: [String: Any]) -> [(String, String)] {
        ((o["grades"] as? [[String: Any]]) ?? []).map { (istr($0, "name"), istr($0, "grade")) }.filter { !$0.1.isBlank }
    }

    /// a whole book (English) for in-book search; downloaded once and kept on the phone
    static func book(_ key: String) async -> [HadithItem] {
        if let b = books[key] { return b }
        guard let s = await KnowNet.get(KnowledgeLogic.HADITH_CDN + "/eng-\(key).min.json", cache: "eng-\(key).json", maxAge: 90 * DAY) else { return [] }
        let list: [HadithItem] = await Task.detached(priority: .userInitiated) {
            guard let a = jsonObj(s)?["hadiths"] as? [[String: Any]] else { return [] }
            return a.compactMap { o -> HadithItem? in
                let t = istr(o, "text").trimmingCharacters(in: .whitespacesAndNewlines)
                if t.isEmpty { return nil }
                var n = istr(o, "hadithnumber"); if n.hasSuffix(".0") { n = String(n.dropLast(2)) }
                let g = ((o["grades"] as? [[String: Any]]) ?? []).map { (istr($0, "name"), istr($0, "grade")) }.filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }
                return HadithItem(book: key, n: n, en: t, grades: g)
            }
        }.value
        if !list.isEmpty { books[key] = list }
        return list
    }

    static func hadith(_ key: String, _ n: String) async -> HadithFull? {
        guard let en = await KnowNet.get(KnowledgeLogic.HADITH_CDN + "/eng-\(key)/\(n).min.json", cache: "h_eng_\(key)_\(n).json", maxAge: 90 * DAY),
              let o = jsonObj(en), let h = (o["hadiths"] as? [[String: Any]])?.first else { return nil }
        let ar = await KnowNet.get(KnowledgeLogic.HADITH_CDN + "/ara-\(key)/\(n).min.json", cache: "h_ara_\(key)_\(n).json", maxAge: 90 * DAY)
        let sec = ((o["metadata"] as? [String: Any])?["section"] as? [String: Any]) ?? [:]
        let chapter = sec.keys.sorted().first.map { istr(sec, $0) } ?? ""
        let arText = ar.flatMap { jsonObj($0) }.flatMap { ($0["hadiths"] as? [[String: Any]])?.first }.map { istr($0, "text") } ?? ""
        return HadithFull(item: HadithItem(book: key, n: n, en: istr(h, "text").trimmed, grades: grades(h)),
                          ar: arText.replacingOccurrences(of: "\u{200F}", with: "").trimmed, chapter: chapter)
    }
}

/// local (on the phone only) saved ayahs and the Did you know notification switch
enum KnowPrefs {
    private static let ud = UserDefaults.standard
    static func saved() -> [String] { (ud.string(forKey: "k285_saved") ?? "").split(separator: "|").map(String.init).filter { !$0.isEmpty } }
    static func isSaved(_ k: String) -> Bool { saved().contains(k) }
    static func toggle(_ k: String) {
        var l = saved()
        if let i = l.firstIndex(of: k) { l.remove(at: i) } else { l.insert(k, at: 0) }
        ud.set(l.prefix(200).joined(separator: "|"), forKey: "k285_saved")
    }
    /// OFF by default (Mohamed 17 Dec)
    static var dykNotify: Bool {
        get { ud.bool(forKey: "k285_dykNotify") }
        set { ud.set(newValue, forKey: "k285_dykNotify") }
    }
}

// ---------------- hadith grade colours (approved preview 17 Dec): Sahih green to gold, Hasan in between, Da'if soft grey-beige
private func gradeColors(_ g: KnowledgeLogic.Grade) -> [Color] {
    switch g {
    case .sahih: return [Color(argb: 0xFFE3F4E6)]
    case .hasan: return [Color(argb: 0xFFFFF3C4)]
    case .daif: return [Color(argb: 0xFFEDE9E1)]
    case .unknown: return [.white]
    }
}
private func gradeBorder(_ g: KnowledgeLogic.Grade) -> Color {
    switch g { case .sahih: return Color(argb: 0xFFCFE6D2); case .hasan: return Color(argb: 0xFFE2E2CC); case .daif: return Color(argb: 0xFFDDD8CE); case .unknown: return .line }
}
private func gradeChip(_ g: KnowledgeLogic.Grade) -> Color {
    switch g { case .sahih: return Color(argb: 0xFF2E7D32); case .hasan: return Color(argb: 0xFFB89A3C); case .daif: return Color(argb: 0xFF8D857A); case .unknown: return .muted }
}

private struct GradeCard<Content: View>: View {
    let g: KnowledgeLogic.Grade
    var onClick: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content
    var body: some View {
        let inner = VStack(alignment: .leading, spacing: fit(8)) { content() }
            .padding(fit(16)).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Corner.card).fill(LinearGradient(colors: gradeColors(g), startPoint: .topLeading, endPoint: .bottomTrailing)))
            .overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(gradeBorder(g), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Corner.card))
        if let c = onClick { Button(action: c) { inner }.buttonStyle(.plain) } else { inner }
    }
}

/// the four tabs: existing pill style, slightly smaller text so "Did you know" fits on one line
struct KnowledgeTabs: View {
    let index: Int
    let onPick: (Int) -> Void
    var body: some View {
        HStack(spacing: fit(8)) {
            ForEach(Array(["Quran", "Hadith", "Tips", "Did you know"].enumerated()), id: \.offset) { i, l in
                Button { onPick(i) } label: {
                    Text(l).font(.nt(size: 12, weight: .semibold)).foregroundColor(i == index ? .white : .brandText).lineLimit(1)
                        .padding(.horizontal, fit(8)).padding(.vertical, fit(9)).frame(minHeight: fit(40)).frame(maxWidth: .infinity)
                        .background(Capsule().fill(i == index ? Color.indigo : Color.lavenderChip))
                }.buttonStyle(.plain).layoutPriority(i == 3 ? 1 : 0)
            }
        }
    }
}

struct KnowledgeBody: View {
    let tab: Int
    var body: some View {
        Group {
        switch tab {
        case 0: QuranTab()
        case 1: HadithTab()
        case 3: DykTab()
        default: EmptyView()
        }
        }.onAppear { if tab == 0 { SmartEngine290.recordVisit("quran") } else if tab == 1 { SmartEngine290.recordVisit("hadith") } }
    }
}

// ---------------------------------------------------------------- Quran
struct AyahCard: View {
    let a: Ayah
    let surahName: String
    var highlighted: Bool = false
    @ObservedObject private var qPref = QuranPref302.shared
    @State private var saved = false
    @State private var showShare = false
    var body: some View {
        NtCard {
            HStack(spacing: fit(6)) {
                TagChip(highlighted ? "Selected ayah" : "Quran", bg: highlighted ? Color.accentText.opacity(0.18) : .lavenderChip, fg: highlighted ? .accentText : .brandText)
                TagChip([surahName, a.key].filter { !$0.isBlank }.joined(separator: " "))
                Spacer(minLength: 0)
            }
            if !a.ar.isBlank { Text(a.ar).font(.nt(size: 22)).lineSpacing(10).foregroundColor(.brandText).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing) }
            if qPref.showMeaning && !a.en.isBlank { Text(a.en).font(.nt(size: 14)).foregroundColor(.ink).lineSpacing(3) }
            if qPref.showMeaning && !a.ml.isBlank { Text(a.ml).font(.nt(size: 14)).foregroundColor(.muted).lineSpacing(4) }
            HStack(spacing: fit(10)) {
                let sa = keyOf(a.key)
                let bm = qPref.isBookmarked(surah: sa.0, ayah: sa.1)
                Button { qPref.toggleBookmark(surah: sa.0, ayah: sa.1, surahName: surahName) } label: {
                    Text(bm ? "★ Bookmarked" : "☆ Bookmark")
                        .font(.nt(size: 12.5, weight: .semibold))
                        .foregroundColor(bm ? .accentText : .muted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.vertical, fit(5))
                }
                .buttonStyle(.plain)

                Button { KnowPrefs.toggle(a.key); saved.toggle() } label: {
                    Text(saved ? "Saved" : "Save")
                        .font(.nt(size: 12.5, weight: .semibold))
                        .foregroundColor(saved ? .accentText : .muted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.vertical, fit(5))
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button { showShare = true } label: {
                    HStack(spacing: fit(5)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: fit(12), weight: .semibold))
                        Text("Share Card")
                            .font(.nt(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundColor(.brandText)
                    .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                    .background(Capsule().fill(Color.lavenderChip))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, fit(4))
        }
        .onAppear { saved = KnowPrefs.isSaved(a.key) }
        .sheet(isPresented: $showShare) {
            ShareFaithCardSheet308(payload: FaithSharePayload308(
                kind: .quran,
                arabic: a.ar,
                english: a.en,
                malayalam: a.ml,
                citation: [surahName.isBlank ? "Quran" : "Surah \(surahName)", "(\(a.key))"].joined(separator: " ")
            ))
        }
    }
}

private func keyOf(_ k: String) -> (Int, Int) { let p = k.split(separator: ":"); return (Int(p.first ?? "") ?? 1, Int(p.count > 1 ? p[1] : "") ?? 1) }

private struct QuranTab: View {
    @EnvironmentObject var nav: Nav
    @State private var q = ""
    @State private var chip = "Mushaf"
    @State private var mushafPage: Int = {
        let saved = UserDefaults.standard.integer(forKey: "mushaf_last_page_308")
        return (1...604).contains(saved) ? saved : 1
    }()
    @State private var surahs: [Surah] = []
    @State private var hits: (Int, [QHit])? = nil
    @State private var busy = false
    var body: some View {
        let key = KnowledgeLogic.parseVerseKey(q, surahs.map { $0.count })
        VStack(alignment: .leading, spacing: fit(12)) {
            ChipRow(options: ["Mushaf", "Surah", "Juz", "Bookmarks"], selected: chip) { chip = $0 }
            if chip != "Mushaf" {
                Field("Search the Quran (word or surah:ayah)", Binding(get: { q }, set: { q = $0.take(80) }))
            }
            if let k = key {
                Pill(text: "Open " + (surahs.count >= k.0 ? surahs[k.0 - 1].name : "Surah") + " \(k.0):\(k.1)", filled: true, expand: true) {
                    nav.go("knowledge/surah/\(k.0)?a=\(k.1)") }
            }
            if chip != "Mushaf" && q.trimmed.count >= 3 && key == nil {
                if busy || hits == nil { ProgressView().tint(.accentText) }
                else if let h = hits {
                    Note("\(h.0) ayahs found for \"\(q.trimmed)\" · search by Quran.com")
                    if h.1.isEmpty { Empty("No ayahs found. Try another word.") }
                    ForEach(h.1) { x in
                        let sa = keyOf(x.key)
                        NtCard(onClick: { nav.go("knowledge/surah/\(sa.0)?a=\(sa.1)") }) {
                            HStack(spacing: fit(6)) { TagChip("Quran"); TagChip(((surahs.count >= sa.0 ? surahs[sa.0 - 1].name : "") + " " + x.key).trimmed) }
                            Text(x.ar).font(.nt(size: 20)).lineSpacing(8).foregroundColor(.brandText).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                            Text(x.tr).font(.nt(size: 14)).foregroundColor(.ink)
                            if !x.trName.isBlank { Note("Translation: " + x.trName + " (Quran.com search). Tap to read it with Saheeh International and Malayalam.") }
                        }
                    }
                }
            } else {
                switch chip {
                case "Mushaf":
                    MushafQuranView308(surahs: surahs, page: $mushafPage)
                case "Surah":
                    if surahs.isEmpty { ProgressView().tint(.accentText) }
                    ForEach(surahs) { s in
                        Button { nav.go("knowledge/surah/\(s.n)") } label: {
                            HStack(spacing: fit(12)) {
                                Text("\(s.n)").font(.nt(size: 13, weight: .bold)).foregroundColor(.brandText)
                                    .frame(width: fit(34), height: fit(34)).background(Circle().fill(Color.lavenderChip))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                                    Text("\(s.meaning) · \(s.count) ayahs · \(s.place)").font(.nt(size: 12)).foregroundColor(.muted)
                                }
                                Spacer()
                                Text(s.arabic).font(.nt(size: 22)).foregroundColor(.brandText)
                            }
                            .padding(.horizontal, fit(16)).padding(.vertical, fit(12)).frame(maxWidth: .infinity)
                            .glass()
                            .contentShape(RoundedRectangle(cornerRadius: Corner.card))
                        }.buttonStyle(PressStyle320())
                    }
                case "Juz":
                    MushafJuzListView308 { targetPage in
                        mushafPage = targetPage
                        chip = "Mushaf"
                    }
                default:
                    DailyReflectionCard302()
                    RamadanKhatamCard302 { nav.go(.khatam) }
                    QuranBookmarksSection302()
                    AyahOfDay(surahs: surahs)
                    SavedAyahs(surahs: surahs)
                }
                Note("Quran text in Uthmani script with English & മലയാളം meanings.")
            }
        }
        .task { DailyTips302.recordInterest("quran"); surahs = await KnowRepo.chapters() }
        .task(id: q) {
            hits = nil
            let t = q.trimmed
            if t.count < 3 || KnowledgeLogic.parseVerseKey(t, surahs.map { $0.count }) != nil { return }
            try? await Task.sleep(nanoseconds: 700_000_000)
            if Task.isCancelled { return }
            busy = true; let r = await KnowRepo.search(t); if !Task.isCancelled { hits = r }; busy = false
        }
    }
}

private struct AyahOfDay: View {
    let surahs: [Surah]
    @State private var ayah: Ayah? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            if surahs.count != 114 { ProgressView().tint(.accentText) }
            else {
                let sa = KnowledgeLogic.ayahOfDay(KnowledgeLogic.localDayIndex(), surahs.map { $0.count })
                Heading("Ayah of the day")
                if let a = ayah { AyahCard(a: a, surahName: surahs[sa.0 - 1].name) } else { ProgressView().tint(.accentText) }
            }
        }
        .task(id: surahs.count) {
            guard surahs.count == 114 else { return }
            let sa = KnowledgeLogic.ayahOfDay(KnowledgeLogic.localDayIndex(), surahs.map { $0.count })
            ayah = await KnowRepo.verse("\(sa.0):\(sa.1)")
        }
    }
}

private struct SavedAyahs: View {
    let surahs: [Surah]
    @State private var keys: [String] = KnowPrefs.saved()
    @State private var loaded: [Ayah] = []
    var body: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            if keys.isEmpty { Empty("Tap Save on any ayah to keep it here (saved on this phone only).") }
            ForEach(loaded) { a in AyahCard(a: a, surahName: surahs.count >= keyOf(a.key).0 ? surahs[keyOf(a.key).0 - 1].name : "") }
        }
        .task {
            var out: [Ayah] = []
            for k in keys.prefix(30) { if let a = await KnowRepo.verse(k) { out.append(a); loaded = out } }
        }
    }
}

struct SurahScreen: View {
    let n: Int
    let focusAyah: Int
    @EnvironmentObject var nav: Nav
    @State private var surahs: [Surah] = []
    @State private var ayahs: [Ayah]? = nil
    @State private var scrolled = false
    @State private var mushafMode = false
    @ObservedObject private var qPref = QuranPref302.shared
    var body: some View {
        let s: Surah? = surahs.count >= n ? surahs[n - 1] : nil
        Screen(s != nil ? "\(s!.n). \(s!.name)" : "Surah \(n)", onBack: { nav.back() }, scroll: false) {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: fit(12)) {
                        GradientCard {
                            VStack(spacing: 2) {
                                if let s = s {
                                    Text(s.arabic).font(.nt(size: 28)).foregroundColor(.white)
                                    Text("\(s.n). \(s.name)").font(.nt(size: 17, weight: .bold)).foregroundColor(.white)
                                    Text("\(s.meaning) · \(s.count) ayahs · \(s.place)").font(.nt(size: 12)).foregroundColor(.white.opacity(0.85))
                                }
                            }.frame(maxWidth: .infinity)
                        }
                        HStack(spacing: fit(8)) {
                            Pill(text: qPref.showMeaning ? "Meaning: ON" : "Meaning: OFF", filled: qPref.showMeaning, expand: true) {
                                qPref.showMeaning.toggle()
                            }
                            Pill(text: mushafMode ? "Mushaf: ON" : "Arabic Mushaf", filled: mushafMode, expand: true) {
                                mushafMode.toggle()
                            }
                        }
                        if let list = ayahs {
                            if list.isEmpty { Empty("Could not load this surah. Check your internet connection and try again.") }
                            else if mushafMode {
                                MushafReaderView302(surahName: s?.name ?? "Surah \(n)", surahArabic: s?.arabic ?? "", ayahs: list, initialAyah: focusAyah) {
                                    mushafMode = false
                                }
                            } else {
                                ForEach(list) { a in AyahCard(a: a, surahName: s?.name ?? "", highlighted: focusAyah > 0 && a.n == focusAyah).id(a.n) }
                            }
                        } else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
                        Note("Text from Quran.com (Uthmani script, Saheeh International, Muhammad Karakunnu & Vanidas Elayavoor).")
                    }.padding(.bottom, 72 + NavConst310.navClear)
                }
                .onChange(of: ayahs?.count ?? 0) { c in
                    if c > 0 && focusAyah >= 1 && !scrolled {
                        scrolled = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(min(focusAyah, c), anchor: .top)
                            }
                        }
                    }
                }
                .onChange(of: focusAyah) { target in
                    if let c = ayahs?.count, c > 0, target >= 1 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                proxy.scrollTo(min(target, c), anchor: .top)
                            }
                        }
                    }
                }
            }
        }
        .task { surahs = await KnowRepo.chapters() }
        .task(id: n) { ayahs = await KnowRepo.surah(n) }
    }
}

// ---------------------------------------------------------------- Hadith
struct HadithCard: View {
    let h: HadithItem
    let full: Bool
    var onOpen: (() -> Void)? = nil
    @State private var showShare = false
    var body: some View {
        let g = KnowledgeLogic.overall(h.book, h.grades)
        let citation = KnowledgeLogic.book(h.book).name + " " + h.n
        GradeCard(g: g, onClick: onOpen) {
            HStack(spacing: fit(6)) {
                TagChip(citation)
                TagChip(KnowledgeLogic.gradeLabel(g), bg: gradeChip(g), fg: .white)
                Spacer(minLength: 0)
                Button { showShare = true } label: {
                    HStack(spacing: fit(4)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: fit(11.5), weight: .semibold))
                        Text("Share Card").font(.nt(size: 11.5, weight: .semibold))
                    }
                    .foregroundColor(.brandText)
                    .padding(.horizontal, fit(10)).padding(.vertical, fit(5))
                    .background(Capsule().fill(Color.lavenderChip))
                }
                .buttonStyle(.plain)
            }
            let nar = KnowledgeLogic.narrator(h.en)
            if !nar.isBlank { Text("Narrated by " + nar).font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText) }
            Text(h.en).font(.nt(size: 14)).foregroundColor(.ink).lineSpacing(3).lineLimit(full ? nil : 6).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            let by = KnowledgeLogic.gradedBy(h.book, h.grades)
            if !by.isBlank { Text("Grade: " + by).font(.nt(size: 12)).foregroundColor(.muted) }
        }
        .sheet(isPresented: $showShare) {
            ShareFaithCardSheet308(payload: FaithSharePayload308(
                kind: .hadith,
                arabic: "",
                english: h.en,
                malayalam: "",
                citation: citation
            ))
        }
    }
}

private func shortBook(_ name: String) -> String {
    var n = name
    for p in ["Sahih ", "Sunan ", "Jami "] where n.hasPrefix(p) { n = String(n.dropFirst(p.count)) }
    return n
}

private struct HadithTab: View {
    @EnvironmentObject var nav: Nav
    @State private var q = ""
    @State private var book = "bukhari"
    @State private var results: [HadithItem]? = nil
    @State private var status: String? = nil
    @State private var busy = false

    private func run() {
        let t = q.trimmed
        if t.isBlank { results = nil; return }
        if t.allSatisfy({ $0.isNumber }) { nav.go("knowledge/hadith/\(book)/\(t)"); return }
        busy = true; status = nil
        let b = book
        launch {
            var kw = KnowledgeLogic.keywords(t)
            // AI only turns a question into English search words; the hadith text always comes from the source
            if t.split(whereSeparator: { $0.isWhitespace }).count >= 4 && Graph.config.aiEnabled, let k = await AI.hadithKeywords(t), !k.isEmpty { kw = k }
            status = "Searching " + KnowledgeLogic.book(b).name + "… (the first search downloads the book once)"
            let all = await KnowRepo.book(b)
            var found = all.filter { KnowledgeLogic.matches($0.en, $0.n, kw) }
            if found.isEmpty && kw.count > 1 {
                found = all.filter { x in kw.filter { x.en.range(of: $0, options: .caseInsensitive) != nil }.count >= max(1, kw.count - 1) }
            }
            results = Array(found.prefix(40))
            status = all.isEmpty ? "Could not load the book. Check your internet connection."
                : "\(found.count) found in \(KnowledgeLogic.book(b).name) for: " + kw.joined(separator: ", ")
            busy = false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            Field("Search hadith (words, a question or a number)", Binding(get: { q }, set: { q = $0.take(160); if $0.isBlank { results = nil } }))
            ChipRow(options: KnowledgeLogic.BOOKS.map { shortBook($0.name) }, selected: shortBook(KnowledgeLogic.book(book).name)) { l in
                book = KnowledgeLogic.BOOKS.first { shortBook($0.name) == l }?.key ?? "bukhari"
                if !q.isBlank { run() }
            }
            PrimaryButton("Search", busy: busy) { run() }
            if let s = status { Note(s) }
            if let r = results {
                if r.isEmpty && !busy { Empty("No hadith found. Try other words or another book.") }
                ForEach(r) { x in HadithCard(h: x, full: false) { nav.go("knowledge/hadith/\(x.book)/\(x.n)") } }
            } else {
                CategorizedHadithStudySection302()
                HadithOfDay()
            }
            Note("Hadith text and grades from the open Hadith collection (Arabic, English and the scholars' grades). Malayalam is not available from this source. Sahih = green, Hasan = in between, Da'if = grey.")
        }
    }
}

private struct HadithOfDay: View {
    @EnvironmentObject var nav: Nav
    @State private var h: HadithFull? = nil
    // one hadith a day from Sahih al-Bukhari (a different number each day), fetched from the source
    private var n: String {
        let d = KnowledgeLogic.localDayIndex() * 53
        let m = d % 7500
        return String((m < 0 ? m + 7500 : m) + 1)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            if let x = h, !x.item.en.isBlank {
                Heading("Hadith of the day")
                HadithCard(h: x.item, full: false) { nav.go("knowledge/hadith/bukhari/\(n)") }
            }
        }
        .task { h = await KnowRepo.hadith("bukhari", n) }
    }
}

struct HadithDetailScreen: View {
    let book: String
    let n: String
    @EnvironmentObject var nav: Nav
    @State private var h: HadithFull? = nil
    @State private var tried = false
    var body: some View {
        Screen(KnowledgeLogic.book(book).name + " " + n, onBack: { nav.back() }) {
            if let x = h {
                HadithCard(h: x.item, full: true)
                if !x.ar.isBlank {
                    NtCard {
                        Text("Arabic, with the chain of narrators (sanad)").font(.nt(size: 12, weight: .semibold)).foregroundColor(.muted)
                        Text(x.ar).font(.nt(size: 20)).lineSpacing(8).foregroundColor(.brandText).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                NtCard {
                    KeyValue("Book", KnowledgeLogic.book(book).name)
                    KeyValue("Number", n)
                    KeyValue("Chapter", x.chapter)
                    KeyValue("Narrator", KnowledgeLogic.narrator(x.item.en))
                    KeyValue("Grade", KnowledgeLogic.gradeLabel(KnowledgeLogic.overall(book, x.item.grades)))
                    KeyValue("Graded by", KnowledgeLogic.gradedBy(book, x.item.grades))
                }
                Note("Source: Open Hadith collection, shown exactly as published.")
            } else if tried {
                Empty("Could not load this hadith. Check your internet connection.")
            } else { ProgressView().tint(.accentText) }
        }
        .task { h = await KnowRepo.hadith(book, n); tried = true }
    }
}

// ---------------------------------------------------------------- Did you know
private struct DykTab: View {
    @EnvironmentObject var session: Session
    @State private var on = KnowPrefs.dykNotify
    @State private var extra: [DykFact] = []
    @State private var removed: Set<String> = []
    var body: some View {
        let today = KnowledgeLogic.localDayIndex()
        let feed = KnowledgeLogic.dykFeed(today, KnowledgeLogic.FACTS + extra, removed)
        VStack(alignment: .leading, spacing: fit(12)) {
            NtCard {
                SwitchRow(label: "Notify me of the daily fact", checked: on, sub: "Off by default. One fact a day at 9:00 am.") { v in
                    on = v; KnowPrefs.dykNotify = v
                    launch { if v { _ = await Notifier.requestPermission() }; await DykAlarm.sync() }
                }
            }
            ForEach(Array(feed.enumerated()), id: \.element.1.id) { i, item in
                DykCard(first: i == 0, day: item.0, f: item.1, admin: session.state.isAdmin) { removed.insert(item.1.id) }
            }
            Note("Every fact is checked against the named source. Quran ayahs are shown from Quran.com.")
        }
        .task { if let x = await DykStore.load() { extra = x.0; removed = x.1 } }
    }
}

private struct DykCard: View {
    let first: Bool
    let day: Int64
    let f: DykFact
    let admin: Bool
    let onRemoved: () -> Void
    @State private var ayah: Ayah? = nil
    var body: some View {
        NtCard {
            HStack(spacing: fit(6)) {
                TagChip(first ? "Did you know??" : dayLabel(day))
                TagChip(f.topic)
                Spacer()
                if admin {
                    Menu {
                        Button("Remove this fact", role: .destructive) {
                            launch { if await DykStore.remove(f.id) { onRemoved() } else { Toast.show("Could not remove right now.") } }
                        }
                    } label: { Image(systemName: "ellipsis").foregroundColor(.muted).frame(width: fit(28), height: fit(24)) }
                }
            }
            Text(f.text).font(.nt(size: first ? 16 : 14, weight: first ? .semibold : .regular)).foregroundColor(.ink).lineSpacing(3)
            if let a = ayah {
                Text(a.ar).font(.nt(size: 19)).lineSpacing(8).foregroundColor(.brandText).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
                Text("\"" + a.en + "\" (" + f.verseKey + ", Saheeh International)").font(.nt(size: 13)).foregroundColor(Color.bodyInk)
            }
            Text("Source: " + f.source).font(.nt(size: 12, weight: .semibold)).foregroundColor(.accentText)
                .onTapGesture { Outbound.openUrl(f.url) }
        }
        .task(id: f.verseKey) { if !f.verseKey.isBlank { ayah = await KnowRepo.verse(f.verseKey) } }
    }
}

private func dayLabel(_ day: Int64) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "d MMM"
    return f.string(from: Date(timeIntervalSince1970: TimeInterval(day) * 86_400))
}

/// config/dyk: { extra: [ {id, topic, text, source, url, verseKey} ], removed: [ids] } (admins write; everyone reads)
@MainActor
enum DykStore {
    static func load() async -> ([DykFact], Set<String>)? {
        guard let d = try? await Graph.db.document("config/dyk").getDocument(), let m = d.data() else { return nil }
        let removed = Set(((m["removed"] as? [Any]) ?? []).map { "\($0)" })
        let extra: [DykFact] = ((m["extra"] as? [Any]) ?? []).compactMap { x in
            guard let o = x as? [String: Any] else { return nil }
            let id = (o["id"] as? String) ?? "", text = (o["text"] as? String) ?? ""
            if id.isBlank || text.isBlank { return nil }
            return DykFact(id: id, topic: (o["topic"] as? String) ?? "General knowledge", text: text,
                           source: (o["source"] as? String) ?? "", url: (o["url"] as? String) ?? "", verseKey: (o["verseKey"] as? String) ?? "")
        }
        return (extra, removed)
    }
    static func remove(_ id: String) async -> Bool {
        do {
            try await Graph.db.document("config/dyk").setData(["removed": FieldValue.arrayUnion([id]), "updatedAt": FieldValue.serverTimestamp()], merge: true)
            return true
        } catch { return false }
    }
}

/// "Notify me of the daily fact": local 9:00 am notifications for the next 14 days (each day's fact), only when the member turned it on.
enum DykAlarm {
    private static let ids = (0..<14).map { "dyk_\($0)" }
    static func sync() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard KnowPrefs.dykNotify, Graph.auth.currentUser != nil else { return }
        let cal = Calendar.current
        let now = Date()
        var start = cal.date(bySettingHour: 9, minute: 0, second: 0, of: now) ?? now
        if start <= now.addingTimeInterval(5) { start = cal.date(byAdding: .day, value: 1, to: start) ?? start }
        for i in 0..<14 {
            guard let when = cal.date(byAdding: .day, value: i, to: start) else { continue }
            let day = KnowledgeLogic.localDayIndex(when)
            guard let f = KnowledgeLogic.dykFeed(day, KnowledgeLogic.FACTS, [], count: 1).first?.1 else { continue }
            let c = UNMutableNotificationContent()
            c.title = "Did you know??"
            c.body = String(f.text.prefix(180))
            c.sound = .default
            c.threadIdentifier = "dyk"
            c.userInfo = ["route": "cat/innovation?focus=dyk"]
            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: when)
            try? await center.add(UNNotificationRequest(identifier: ids[i], content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
        }
    }
}
