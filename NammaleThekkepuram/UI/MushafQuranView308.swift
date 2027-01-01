import SwiftUI
import UIKit
import AVFoundation

// =====================================================================================
// 3.0.8: Proper 604-Page Madani Mushaf Quran Reader
// - RTL horizontal page-by-page swipe across pages 1..604 (remembers last read page)
// - Fetches & caches pages locally from AlQuran.cloud (quran-uthmani + en.asad + ml.abdulhameed)
// - ZERO Firebase reads!
// - Paper / Sepia / Dark themes, Jump to Juz / Page / Surah
// - Tap any Ayah -> highlight + sheet with English & Malayalam meaning, Listen, Bookmark, Copy, Share Card
// =====================================================================================

struct MushafAyah308: Codable, Identifiable, Equatable {
    let number: Int           // global ayah number 1..6236 (used for audio CDN)
    let numberInSurah: Int
    let surahNumber: Int
    let surahName: String
    let surahArabic: String
    let juz: Int
    let arabic: String
    let english: String
    let malayalam: String
    var id: Int { number }
    var verseKey: String { "\(surahNumber):\(numberInSurah)" }
    var citation: String { "Surah \(surahName) (\(surahNumber):\(numberInSurah))" }
}

struct MushafPageData308: Codable, Equatable {
    let page: Int
    let ayahs: [MushafAyah308]
}

enum MushafTheme308: String, CaseIterable, Identifiable {
    case paper = "Paper"
    case sepia = "Sepia"
    case dark = "Dark"
    var id: String { rawValue }

    var pageBg: Color {
        switch self {
        case .paper: return Color(argb: 0xFFFFFBF0)
        case .sepia: return Color(argb: 0xFFF4E8D1)
        case .dark: return Color(argb: 0xFF141026)
        }
    }

    var textInk: Color {
        switch self {
        case .paper: return Color(argb: 0xFF1C1330)
        case .sepia: return Color(argb: 0xFF2B1E12)
        case .dark: return Color(argb: 0xFFF6F1E3)
        }
    }

    var borderGold: Color {
        switch self {
        case .paper: return Color(argb: 0xFFC59B38)
        case .sepia: return Color(argb: 0xFFAD8230)
        case .dark: return Color(argb: 0xFFD9B252)
        }
    }

    var mutedInk: Color {
        switch self {
        case .paper: return Color(argb: 0xFF6B5D86)
        case .sepia: return Color(argb: 0xFF735A3E)
        case .dark: return Color(argb: 0xFFB8AED6)
        }
    }
}

/// Standard 604-page Madani Mushaf start pages for all 30 Juz and 114 Surahs.
enum MadaniIndex308 {
    static let juzStartPages: [Int] = [
        1, 22, 42, 62, 82, 102, 121, 142, 162, 182,
        201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
        402, 422, 442, 462, 482, 502, 522, 542, 562, 582
    ]

    static let juzNames: [String] = [
        "Alif Lam Meem", "Sayaqool", "Tilkal Rusul", "Lan Tana Loo", "Wal Mohsanat",
        "La Yuhibbullah", "Wa Iza Samiu", "Wa Lau Annana", "Qalal Malao", "Wa A'lamu",
        "Yatazeroon", "Wa Mamin Da'abat", "Wa Ma Ubrioo", "Rubama", "Subhanallazi",
        "Qal Alam", "Aqtarabo", "Qadd Aflaha", "Wa Qalallazina", "A'man Khalaq",
        "Utlu Ma Oohi", "Wa Manyaqnut", "Wa Mali", "Faman Azlam", "Elahe Yuruddo",
        "Ha'a Meem", "Qala Fama Khatbukum", "Qadd Sami Allah", "Tabarakallazi", "Amma Yatasa'aloon"
    ]

    static let surahStartPages: [Int] = [
        1, 2, 50, 77, 106, 128, 151, 177, 187, 208,
        221, 235, 249, 255, 262, 267, 282, 293, 305, 312,
        322, 332, 342, 350, 359, 367, 377, 385, 396, 404,
        411, 415, 418, 428, 434, 440, 446, 453, 458, 467,
        477, 483, 489, 496, 499, 502, 507, 511, 515, 518,
        520, 523, 526, 528, 531, 534, 537, 542, 545, 549,
        551, 553, 554, 556, 558, 560, 562, 564, 566, 568,
        570, 572, 574, 575, 577, 578, 580, 582, 583, 585,
        586, 587, 587, 589, 590, 591, 591, 592, 593, 594,
        595, 595, 596, 596, 597, 597, 598, 598, 599, 599,
        600, 600, 601, 601, 601, 602, 602, 602, 603, 603,
        603, 604, 604, 604
    ]

    static func pageForJuz(_ juz: Int) -> Int {
        let idx = max(1, min(30, juz)) - 1
        return juzStartPages[idx]
    }

    static func pageForSurah(_ surah: Int) -> Int {
        let idx = max(1, min(114, surah)) - 1
        return surahStartPages[idx]
    }

    static func arabicDigits(_ n: Int) -> String {
        let map: [Character: Character] = [
            "0": "٠", "1": "١", "2": "٢", "3": "٣", "4": "٤",
            "5": "٥", "6": "٦", "7": "٧", "8": "٨", "9": "٩"
        ]
        return String(String(n).map { map[$0] ?? $0 })
    }
}

/// Disk + memory cached fetcher for AlQuran.cloud Mushaf pages (zero Firebase reads).
actor MushafPageRepo308 {
    static let shared = MushafPageRepo308()
    private var mem: [Int: MushafPageData308] = [:]

    private struct ApiResp: Decodable {
        let data: ApiPage?
    }
    private struct ApiPage: Decodable {
        let number: Int
        let ayahs: [ApiAyah]
    }
    private struct ApiAyah: Decodable {
        let number: Int
        let text: String
        let numberInSurah: Int
        let juz: Int
        let surah: ApiSurah
    }
    private struct ApiSurah: Decodable {
        let number: Int
        let name: String
        let englishName: String
    }

    private func cacheURL(for page: Int) -> URL? {
        guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let folder = dir.appendingPathComponent("mushaf308", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("page_\(page).json")
    }

    func page(_ n: Int) async -> MushafPageData308? {
        let p = max(1, min(604, n))
        if let cached = mem[p] { return cached }
        if let url = cacheURL(for: p),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(MushafPageData308.self, from: data),
           !decoded.ayahs.isEmpty {
            mem[p] = decoded
            return decoded
        }

        async let arTask = fetchEdition(page: p, edition: "quran-uthmani")
        async let enTask = fetchEdition(page: p, edition: "en.asad")
        async let mlTask = fetchEdition(page: p, edition: "ml.abdulhameed")

        guard let ar = await arTask, !ar.ayahs.isEmpty else { return nil }
        let enMap = Dictionary(uniqueKeysWithValues: (await enTask)?.ayahs.map { ($0.number, $0.text) } ?? [])
        let mlMap = Dictionary(uniqueKeysWithValues: (await mlTask)?.ayahs.map { ($0.number, $0.text) } ?? [])

        let items: [MushafAyah308] = ar.ayahs.map { a in
            MushafAyah308(
                number: a.number,
                numberInSurah: a.numberInSurah,
                surahNumber: a.surah.number,
                surahName: a.surah.englishName,
                surahArabic: a.surah.name,
                juz: a.juz,
                arabic: Self.cleanArabic(a.text, surah: a.surah.number, ayahInSurah: a.numberInSurah),
                english: enMap[a.number] ?? "",
                malayalam: mlMap[a.number] ?? ""
            )
        }
        let result = MushafPageData308(page: p, ayahs: items)
        mem[p] = result
        if let url = cacheURL(for: p), let encoded = try? JSONEncoder().encode(result) {
            try? encoded.write(to: url, options: .atomic)
        }
        return result
    }

    private func fetchEdition(page: Int, edition: String) async -> ApiPage? {
        guard let url = URL(string: "https://api.alquran.cloud/v1/page/\(page)/\(edition)") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 18
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(ApiResp.self, from: data).data
        } catch {
            return nil
        }
    }

    /// Strips leading Bismillah from Ayah 1 of Surahs other than Al-Fatiha (1) and At-Tawbah (9),
    /// since the Mushaf renders a dedicated centered Bismillah below the Surah header banner.
    private static func cleanArabic(_ text: String, surah: Int, ayahInSurah: Int) -> String {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ayahInSurah == 1 && surah != 1 && surah != 9 else { return t }
        let prefixes = [
            "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ ",
            "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ ",
            "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ "
        ]
        for pre in prefixes where t.hasPrefix(pre) {
            return String(t.dropFirst(pre.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }
}

/// Lightweight audio player for individual Mushaf ayah recitation (Alafasy 128kbps).
@MainActor
final class MushafAudioPlayer308: ObservableObject {
    static let shared = MushafAudioPlayer308()
    @Published var playingAyah: Int? = nil
    private var player: AVPlayer? = nil
    private var endObserver: NSObjectProtocol? = nil

    func toggle(ayahGlobalNumber: Int) {
        if playingAyah == ayahGlobalNumber {
            stop()
            return
        }
        stop()
        guard let url = URL(string: "https://cdn.islamic.network/quran/audio/128/ar.alafasy/\(ayahGlobalNumber).mp3") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        player = p
        playingAyah = ayahGlobalNumber
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.stop() }
        }
        p.play()
    }

    func stop() {
        player?.pause()
        player = nil
        if let obs = endObserver { NotificationCenter.default.removeObserver(obs); endObserver = nil }
        playingAyah = nil
    }
}

/// The 604 pages as a book inside the Quran page, with a full-screen view.
struct MushafQuranView308: View {
    let surahs: [Surah]
    @Binding var page: Int
    @StateObject private var book: MushafBookState309
    @State private var theme: MushafTheme308 = MushafTheme308(rawValue: UserDefaults.standard.string(forKey: "mushaf_theme_308") ?? "Paper") ?? .paper
    @State private var showJump = false
    @State private var full = false
    @State private var selectedAyah: MushafAyah308? = nil
    @State private var sharePayload: FaithSharePayload308? = nil

    init(surahs: [Surah], page: Binding<Int>) {
        self.surahs = surahs
        self._page = page
        self._book = StateObject(wrappedValue: MushafBookState309(page.wrappedValue))
    }

    /// The shape of a printed page, but never higher than the part of the screen between the tabs and the bottom bar.
    private var bookHeight: CGFloat {
        let s = UIScreen.main.bounds
        return min((s.width - fit(24)) * 1.56, max(460, s.height - fit(324)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            HStack(spacing: fit(4)) {
                ForEach(MushafTheme308.allCases) { t in
                    let on = t == theme
                    Button { theme = t } label: {
                        Text(t.rawValue)
                            .font(.nt(size: 12, weight: .semibold))
                            .foregroundColor(on ? .white : .brandText)
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, fit(8)).padding(.vertical, fit(8))
                            .background(Capsule().fill(on ? Color.indigo : Color.lavenderChip))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: fit(4))
                Button { showJump = true } label: {
                    HStack(spacing: fit(4)) {
                        Text("Page \(page)").font(.nt(size: 14, weight: .semibold)).lineLimit(1).fixedSize()
                        Image(systemName: "chevron.down").font(.system(size: fit(10), weight: .bold))
                    }
                    .foregroundColor(.brandText)
                    .padding(.horizontal, fit(8)).frame(height: fit(36))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle320())
                .accessibilityLabel("Page \(page) of 604. Jump to a page, juz or surah")
                Button { full = true } label: {
                    Text("Full screen").font(.nt(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1).fixedSize()
                        .padding(.horizontal, fit(12)).frame(height: fit(36))
                        .background(Capsule().fill(Color.indigo))
                }
                .buttonStyle(PressStyle320())
            }

            MushafBook309(book: book, theme: theme, selected: selectedAyah?.id) { selectedAyah = $0 }
                .frame(height: bookHeight)
                .clipShape(RoundedRectangle(cornerRadius: fit(8), style: .continuous))

            HStack(spacing: fit(8)) {
                Pill(text: "‹ Next page", filled: false, enabled: page < 604, compact: true) { book.turn(1) }
                Text("Tap an ayah for its meaning").font(.nt(size: 12)).foregroundColor(.muted)
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                Pill(text: "Prev page ›", filled: false, enabled: page > 1, compact: true) { book.turn(-1) }
            }
        }
        .onChange(of: theme) { t in UserDefaults.standard.set(t.rawValue, forKey: "mushaf_theme_308") }
        .onChange(of: book.page) { p in if page != p { page = p } }
        .onChange(of: page) { newPage in
            if book.page != newPage { book.open(newPage) }
            UserDefaults.standard.set(newPage, forKey: "mushaf_last_page_308")
            Task {
                if newPage < 604 { _ = await MushafPageRepo308.shared.page(newPage + 1) }
                if newPage > 1 { _ = await MushafPageRepo308.shared.page(newPage - 1) }
            }
        }
        .modifier(MushafSheets309(active: !full, surahs: surahs, page: $page, showJump: $showJump, selectedAyah: $selectedAyah, sharePayload: $sharePayload))
        .fullScreenCover(isPresented: $full) {
            MushafFullScreen309(book: book, theme: $theme, selected: selectedAyah?.id, onSelect: { selectedAyah = $0 }, onJump: { showJump = true }, onClose: { full = false })
                .modifier(MushafSheets309(active: full, surahs: surahs, page: $page, showJump: $showJump, selectedAyah: $selectedAyah, sharePayload: $sharePayload))
        }
    }
}

/// Jump, ayah and share sheets. They open over the page that is in front: the Quran page or the full screen.
private struct MushafSheets309: ViewModifier {
    let active: Bool
    let surahs: [Surah]
    @Binding var page: Int
    @Binding var showJump: Bool
    @Binding var selectedAyah: MushafAyah308?
    @Binding var sharePayload: FaithSharePayload308?

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { active && showJump }, set: { if active { showJump = $0 } })) {
                MushafJumpSheet308(surahs: surahs, currentPage: page) { target in
                    page = target
                    showJump = false
                }
            }
            .sheet(item: Binding(get: { active ? selectedAyah : nil }, set: { if active { selectedAyah = $0 } })) { ayah in
                MushafAyahDetailSheet308(ayah: ayah) {
                    let payload = FaithSharePayload308(
                        kind: .quran,
                        arabic: ayah.arabic,
                        english: ayah.english,
                        malayalam: ayah.malayalam,
                        citation: ayah.citation
                    )
                    selectedAyah = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        sharePayload = payload
                    }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: Binding(get: { active ? sharePayload : nil }, set: { if active { sharePayload = $0 } })) { payload in
                ShareFaithCardSheet308(payload: payload)
            }
    }
}

/// Bottom sheet shown when a member taps any Ayah on a Mushaf page.
private struct MushafAyahDetailSheet308: View {
    let ayah: MushafAyah308
    let onShareCard: () -> Void
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var qPref = QuranPref302.shared
    @ObservedObject private var audio = MushafAudioPlayer308.shared

    var body: some View {
        let isBm = qPref.isBookmarked(surah: ayah.surahNumber, ayah: ayah.numberInSurah)
        let isPlaying = audio.playingAyah == ayah.number

        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: fit(14)) {
                    HStack(spacing: fit(6)) {
                        TagChip("Surah \(ayah.surahName) \(ayah.verseKey)")
                        TagChip("Juz \(ayah.juz)")
                        Spacer()
                    }

                    Text(ayah.arabic)
                        .font(QuranFont309.font(fit(24)))
                        .lineSpacing(fit(4))
                        .foregroundColor(.brandText)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)       // leading is the right side here
                        .environment(\.layoutDirection, .rightToLeft)
                        .padding(fit(14))
                        .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.lavenderChip.opacity(0.55)))

                    if !ayah.english.isBlank {
                        VStack(alignment: .leading, spacing: fit(4)) {
                            Text("English Meaning").font(.nt(size: 11.5, weight: .bold)).foregroundColor(.accentText)
                            Text(ayah.english).font(.nt(size: 14.5)).foregroundColor(.ink).lineSpacing(4)
                        }
                    }

                    if !ayah.malayalam.isBlank {
                        VStack(alignment: .leading, spacing: fit(4)) {
                            Text("മലയാളം അർത്ഥം").font(.nt(size: 11.5, weight: .bold)).foregroundColor(.accentText)
                            Text(ayah.malayalam).font(.nt(size: 14)).foregroundColor(.muted).lineSpacing(4)
                        }
                    }

                    // Action pills: Listen, Bookmark, Copy, Share Card
                    HStack(spacing: fit(8)) {
                        Pill(text: isPlaying ? "Stop" : "Listen", icon: isPlaying ? "stop.fill" : "play.fill", filled: isPlaying, expand: true, compact: true) {
                            audio.toggle(ayahGlobalNumber: ayah.number)
                        }
                        Pill(text: isBm ? "Saved" : "Bookmark", icon: isBm ? "bookmark.fill" : "bookmark", filled: isBm, expand: true, compact: true) {
                            qPref.toggleBookmark(surah: ayah.surahNumber, ayah: ayah.numberInSurah, surahName: ayah.surahName)
                            Toast.show(isBm ? "Bookmark removed" : "Ayah bookmarked")
                        }
                        Pill(text: "Copy", icon: "doc.on.doc", filled: false, expand: true, compact: true) {
                            let text = [ayah.arabic, ayah.english, ayah.malayalam, "— \(ayah.citation)"].filter { !$0.isBlank }.joined(separator: "\n\n")
                            UIPasteboard.general.string = text
                            Toast.show("Ayah copied")
                        }
                    }

                    Pill(text: "Share as WhatsApp Status Card", icon: "sparkles.rectangle.stack.fill", filled: true, expand: true) {
                        audio.stop()
                        onShareCard()
                    }
                }
                .padding(fit(16))
            }
            .background(Color.pageBg.ignoresSafeArea())
            .navigationTitle(ayah.citation)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { audio.stop(); dismiss() }
                }
            }
            .onDisappear { audio.stop() }
        }
    }
}

/// Jump picker sheet for Page (1..604), Juz (1..30), or Surah (1..114).
private struct MushafJumpSheet308: View {
    let surahs: [Surah]
    let currentPage: Int
    let onJump: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var pageInput = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: fit(12)) {
                Picker("Jump Mode", selection: $mode) {
                    Text("Page (1–604)").tag(0)
                    Text("Juz (1–30)").tag(1)
                    Text("Surah (1–114)").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, fit(16))
                .padding(.top, fit(8))

                if mode == 0 {
                    VStack(spacing: fit(14)) {
                        NtCard {
                            Text("Enter Mushaf Page Number (1 to 604)")
                                .font(.nt(size: 14, weight: .bold))
                                .foregroundColor(.headingInk)
                            TextField("Current: \(currentPage)", text: $pageInput)
                                .keyboardType(.numberPad)
                                .font(.nt(size: 18, weight: .bold))
                                .padding(fit(12))
                                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.lavenderChip.opacity(0.6)))
                            Pill(text: "Open Page", filled: true, expand: true) {
                                let p = Int(pageInput.trimmed) ?? currentPage
                                onJump(max(1, min(604, p)))
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, fit(16))
                } else if mode == 1 {
                    List(1...30, id: \.self) { j in
                        Button {
                            onJump(MadaniIndex308.pageForJuz(j))
                        } label: {
                            HStack {
                                Text("Juz \(j)")
                                    .font(.nt(size: 15, weight: .bold))
                                    .foregroundColor(.headingInk)
                                Text("· \(MadaniIndex308.juzNames[j - 1])")
                                    .font(.nt(size: 13.5))
                                    .foregroundColor(.muted)
                                Spacer()
                                Text("Page \(MadaniIndex308.pageForJuz(j))")
                                    .font(.nt(size: 12.5, weight: .semibold))
                                    .foregroundColor(.accentText)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                } else {
                    List(surahs) { s in
                        Button {
                            onJump(MadaniIndex308.pageForSurah(s.n))
                        } label: {
                            HStack {
                                Text("\(s.n). \(s.name)")
                                    .font(.nt(size: 14.5, weight: .bold))
                                    .foregroundColor(.ink)
                                Spacer()
                                Text(s.arabic)
                                    .font(.system(size: fit(18)))
                                    .foregroundColor(.brandText)
                                Text("p.\(MadaniIndex308.pageForSurah(s.n))")
                                    .font(.nt(size: 12, weight: .semibold))
                                    .foregroundColor(.muted)
                                    .frame(width: fit(42), alignment: .trailing)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .background(Color.pageBg.ignoresSafeArea())
            .navigationTitle("Jump in Mushaf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

/// Juz (1-30) tab view inside QuranTab that opens any Juz directly in the 604-page Mushaf reader.
struct MushafJuzListView308: View {
    let onOpenPage: (Int) -> Void
    var body: some View {
        LazyVStack(spacing: fit(8)) {
            ForEach(1...30, id: \.self) { j in
                Button { onOpenPage(MadaniIndex308.pageForJuz(j)) } label: {
                    HStack(spacing: fit(12)) {
                        Text("\(j)")
                            .font(.nt(size: 13, weight: .bold))
                            .foregroundColor(.brandText)
                            .frame(width: fit(34), height: fit(34))
                            .background(Circle().fill(Color.lavenderChip))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Juz \(j) · \(MadaniIndex308.juzNames[j - 1])")
                                .font(.nt(size: 14.5, weight: .bold))
                                .foregroundColor(.ink)
                            Text("Starts on Mushaf Page \(MadaniIndex308.pageForJuz(j))")
                                .font(.nt(size: 12))
                                .foregroundColor(.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: fit(12), weight: .semibold))
                            .foregroundColor(.muted)
                    }
                    .padding(.horizontal, fit(16)).padding(.vertical, fit(12))
                    .frame(maxWidth: .infinity)
                    .glass()
                }
                .buttonStyle(PressStyle320())
            }
        }
    }
}
