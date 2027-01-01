import SwiftUI

private func arabicDigits302(_ n: Int) -> String {
    let digits = Array("٠١٢٣٤٥٦٧٨٩")
    return String(String(n).map { ch -> Character in
        if let v = ch.wholeNumberValue, (0...9).contains(v) { return digits[v] }
        return ch
    })
}

/// 3.0.2 Arabic-only Mushaf reading view with smooth 3D book page-turning animation.
struct MushafReaderView302: View {
    let surahName: String
    let surahArabic: String
    let ayahs: [Ayah]
    var initialAyah: Int = 0
    let onExitMushaf: () -> Void
    @ObservedObject private var theme = ThemePref302.shared
    @State private var pageIndex = 0
    @State private var initializedPage = false
    @State private var dragX: CGFloat = 0

    private var pages: [[Ayah]] {
        guard !ayahs.isEmpty else { return [[]] }
        var out: [[Ayah]] = []
        var i = 0
        while i < ayahs.count {
            out.append(Array(ayahs[i..<min(i + 7, ayahs.count)]))
            i += 7
        }
        return out
    }

    var body: some View {
        let pageBg = theme.dark ? Color(argb: 0xFF1E192B) : Color(argb: 0xFFFBF6E9)
        let pageInk = theme.dark ? Color(argb: 0xFFF6EFE0) : Color(argb: 0xFF23180D)
        let pageAccent = theme.dark ? Color(argb: 0xFFD8B86A) : Color(argb: 0xFF7B5B1E)
        let safeIdx = min(max(pageIndex, 0), max(pages.count - 1, 0))
        let angle = Double(max(min(dragX / 6.0, 48), -48))

        VStack(spacing: fit(10)) {
            HStack {
                Text("Page \(safeIdx + 1) of \(pages.count)").onAppear { if !initializedPage && initialAyah > 1 { initializedPage = true; pageIndex = max(0, min(pages.count - 1, (initialAyah - 1) / 7)) } }
                    .font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                Spacer()
                Pill(text: "Exit Mushaf", filled: false, onClick: onExitMushaf)
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: fit(12)) {
                    if safeIdx == 0 {
                        VStack(spacing: 2) {
                            Text(surahArabic).font(.system(size: fit(22), weight: .bold)).foregroundColor(pageAccent)
                            Text(surahName).font(.nt(size: 12)).foregroundColor(pageAccent.opacity(0.85))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, fit(8)).padding(.horizontal, fit(12))
                        .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(pageAccent.opacity(0.45), lineWidth: 1))
                    }
                    let joined = pages[safeIdx].map { a -> String in
                        let num = Int(a.key.split(separator: ":").last ?? "0") ?? 0
                        return "\(a.ar) ﴿\(arabicDigits302(num))﴾"
                    }.joined(separator: "  ")
                    Text(joined)
                        .font(.system(size: fit(24)))
                        .lineSpacing(14)
                        .foregroundColor(pageInk)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .padding(fit(18))
            }
            .frame(height: fit(480))
            .background(RoundedRectangle(cornerRadius: Corner.card).fill(pageBg))
            .overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(pageAccent.opacity(0.4), lineWidth: 1.5))
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: dragX >= 0 ? .leading : .trailing, perspective: 0.45)
            .gesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { v in dragX = v.translation.width }
                    .onEnded { v in
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                            if v.translation.width < -50 && pageIndex < pages.count - 1 {
                                pageIndex += 1
                            } else if v.translation.width > 50 && pageIndex > 0 {
                                pageIndex -= 1
                            }
                            dragX = 0
                        }
                    }
            )

            HStack {
                Pill(text: "‹ Previous", filled: false) {
                    if pageIndex > 0 { withAnimation(.easeInOut(duration: 0.3)) { pageIndex -= 1 } }
                }
                Spacer()
                Text("Swipe to turn page").font(.nt(size: 12)).foregroundColor(.muted)
                Spacer()
                Pill(text: "Next ›", filled: false) {
                    if pageIndex < pages.count - 1 { withAnimation(.easeInOut(duration: 0.3)) { pageIndex += 1 } }
                }
            }
        }
    }
}

/// 3.0.2 Compact Ramadan Full-Quran Khatam Helper card for QuranTab & RamadanScreen.
struct RamadanKhatamCard302: View {
    @ObservedObject private var pref = QuranPref302.shared
    let onOpen: () -> Void

    var body: some View {
        let done = pref.khatamJuz.count
        let pagesRead = (done * 604) / 30
        let pagesLeft = max(0, 604 - pagesRead)
        NtCard {
            Button(action: onOpen) {
                HStack(spacing: fit(10)) {
                    Image(systemName: "book.closed").font(.system(size: fit(20))).foregroundColor(.accentText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ramadan Quran Khatam Helper").font(.nt(size: 15, weight: .bold)).foregroundColor(.headingInk)
                        Text("\(done) / 30 Juz completed · \(pagesLeft) pages remaining (~20 pages/day)")
                            .font(.nt(size: 12.5)).foregroundColor(.muted)
                    }
                    Spacer()
                    Text("Open ›").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
                }
            }.buttonStyle(.plain)
            ProgressView(value: Double(done), total: 30.0)
                .tint(.accentText)
        }
    }
}

/// 3.0.2 Full 30-Juz Ramadan Full-Quran Completion Helper screen.
struct RamadanKhatamScreen302: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var pref = QuranPref302.shared

    var body: some View {
        let done = pref.khatamJuz.count
        let pagesRead = (done * 604) / 30
        let pagesLeft = max(0, 604 - pagesRead)
        let daysLeft = max(1, 30 - done)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)

        Screen("Ramadan Khatam Helper", onBack: { nav.back() }) {
            GradientCard {
                Text("Complete the Holy Quran in 30 Days").font(.head(19)).foregroundColor(.white)
                Text("\(done) of 30 Juz completed (\((done * 100) / 30)%)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.92))
                Text("~4 pages after each of the 5 daily prayers = 1 Juz (20 pages) a day.").font(.nt(size: 12.5)).foregroundColor(.white.opacity(0.85))
            }

            NtCard {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Pages read").font(.nt(size: 12)).foregroundColor(.muted)
                        Text("\(pagesRead) / 604").font(.nt(size: 16, weight: .bold)).foregroundColor(.headingInk)
                    }
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text("Remaining").font(.nt(size: 12)).foregroundColor(.muted)
                        Text("\(pagesLeft) pages · \(30 - done) Juz").font(.nt(size: 16, weight: .bold)).foregroundColor(.accentText)
                    }
                }
                ProgressView(value: Double(done), total: 30.0).tint(.accentText)
                Text("Suggested daily target: \((pagesLeft + daysLeft - 1) / daysLeft) pages/day").font(.nt(size: 12.5)).foregroundColor(.muted)
            }

            NtCard {
                Heading("30 Juz checklist")
                Text("Tap each Juz as you finish it.").font(.nt(size: 12.5)).foregroundColor(.muted)
                LazyVGrid(columns: cols, spacing: fit(8)) {
                    ForEach(1...30, id: \.self) { j in
                        let checked = pref.khatamJuz.contains(j)
                        Button { pref.toggleJuz(j) } label: {
                            VStack(spacing: 2) {
                                if checked { Image(systemName: "checkmark").font(.system(size: fit(11), weight: .bold)).foregroundColor(.white) }
                                Text("Juz \(j)").font(.nt(size: 12, weight: .semibold)).foregroundColor(checked ? .white : .headingInk)
                            }
                            .frame(maxWidth: .infinity).frame(height: fit(46))
                            .background(RoundedRectangle(cornerRadius: fit(12)).fill(checked ? Color.violet : Color.soft))
                            .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(checked ? Color.violet : Color.line, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// 3.0.2 Bookmarks list shown in QuranTab.
struct QuranBookmarksSection302: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var pref = QuranPref302.shared

    var body: some View {
        if !pref.bookmarks.isEmpty {
            NtCard {
                Heading("Your bookmarks")
                ForEach(Array(pref.bookmarks.prefix(8).enumerated()), id: \.element) { idx, raw in
                    if idx > 0 { Divider().background(Color.line) }
                    let parts = raw.split(separator: "|", maxSplits: 1).map(String.init)
                    let key = parts.first ?? "1:1"
                    let name = parts.count > 1 && !parts[1].isEmpty ? parts[1] : "Surah"
                    let s = Int(key.split(separator: ":").first ?? "1") ?? 1
                    let a = Int(key.split(separator: ":").last ?? "1") ?? 1
                    HStack {
                        Button { nav.go(.knowledgeSurah(s, a)) } label: {
                            HStack(spacing: fit(8)) {
                                Image(systemName: "bookmark").foregroundColor(.accentText)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(name) · Ayah \(a)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.headingInk)
                                    Text("Surah \(s), Ayah \(a)").font(.nt(size: 12)).foregroundColor(.muted)
                                }
                                Spacer()
                            }
                        }.buttonStyle(.plain)
                        Button("Remove") { pref.toggleBookmark(surah: s, ayah: a, surahName: name) }
                            .font(.nt(size: 12)).foregroundColor(.muted)
                    }.padding(.vertical, fit(4))
                }
            }
        }
    }
}

/// 3.0.2 Categorized Hadith Study section — strictly verified Sahih al-Bukhari & Sahih Muslim only.
struct CategorizedHadithStudySection302: View {
    @State private var selected = SahihHadithCatalog302.categories.first ?? "Character & Manners"
    @State private var sharePayload: FaithSharePayload308? = nil

    var body: some View {
        let entries = SahihHadithCatalog302.byCategory(selected)
        VStack(alignment: .leading, spacing: fit(12)) {
        NtCard {
            HStack(spacing: fit(8)) {
                Heading("Hadith Study by Category")
                TagChip("Sahih only", bg: Color(argb: 0xFFE6F4EA), fg: Color(argb: 0xFF137333))
            }
            Text("Strictly verified Sahih Hadith from Sahih al-Bukhari and Sahih Muslim with practical daily guidance.")
                .font(.nt(size: 12.5)).foregroundColor(.muted)
            ChipRow(options: SahihHadithCatalog302.categories, selected: selected) { selected = $0 }
        }
        ForEach(entries) { h in
            NtCard {
                HStack(spacing: fit(6)) {
                    TagChip(h.reference, bg: Color(argb: 0xFFE6F4EA), fg: Color(argb: 0xFF137333))
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Spacer(minLength: fit(4))
                    TagChip(h.category)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(h.arabic)
                    .font(.system(size: fit(18)))
                    .lineSpacing(7)
                    .foregroundColor(.headingInk)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Text(h.english)
                    .font(.nt(size: 14.5))
                    .foregroundColor(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(h.malayalam)
                    .font(.nt(size: 13.5))
                    .foregroundColor(.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily life tip").font(.nt(size: 12, weight: .bold)).foregroundColor(.accentText)
                    Text(h.lifeTip)
                        .font(.nt(size: 13))
                        .foregroundColor(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(fit(10))
                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
                HStack {
                    Spacer(minLength: 0)
                    Button {
                        sharePayload = FaithSharePayload308(
                            kind: .hadith,
                            arabic: h.arabic,
                            english: h.english,
                            malayalam: h.malayalam,
                            citation: h.reference
                        )
                    } label: {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: fit(12), weight: .semibold))
                            Text("Share Card").font(.nt(size: 12.5, weight: .semibold))
                        }
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                        .background(Capsule().fill(Color.lavenderChip))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, fit(2))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
        }
        .sheet(item: $sharePayload) { payload in
            ShareFaithCardSheet308(payload: payload)
        }
    }
}

/// 3.0.2 Today's behaviour-based reflection card pairing BOTH a Holy Quran verse AND a strictly Sahih Hadith.
struct DailyReflectionCard302: View {
    @EnvironmentObject var nav: Nav
    private let r = DailyTips302.todaysReflection()
    @State private var sharePayload: FaithSharePayload308? = nil
    var body: some View {
        NtCard {
            HStack {
                Text("Daily reflection · \(r.title)").font(.nt(size: 14.5, weight: .bold)).foregroundColor(.headingInk)
                Spacer()
                TagChip(r.hadithRef.isEmpty ? "Daily Verse" : "Quran + Sahih")
            }
            Button { nav.go(.knowledgeSurah(r.surah, r.ayah)) } label: {
                VStack(alignment: .leading, spacing: fit(4)) {
                    Text("\(r.quranRef): “\(r.quranText)”")
                        .font(.nt(size: 13.5))
                        .foregroundColor(.ink)
                        .multilineTextAlignment(.leading)
                    Text("Read \(r.quranRef) in Quran ›")
                        .font(.nt(size: 12.5, weight: .semibold))
                        .foregroundColor(.accentText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(fit(10))
                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
            }
            .buttonStyle(.plain)
            if !r.hadithRef.isEmpty { Text("\(r.hadithRef): “\(r.hadithText)”").font(.nt(size: 13.5)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            Text("Practice today: \(r.tip)").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
            HStack(spacing: fit(8)) {
                Button {
                    sharePayload = FaithSharePayload308(
                        kind: .quran,
                        arabic: "",
                        english: r.quranText,
                        malayalam: "",
                        citation: r.quranRef
                    )
                } label: {
                    HStack(spacing: fit(4)) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: fit(11.5), weight: .semibold))
                        Text("Share Verse Card").font(.nt(size: 12, weight: .semibold))
                    }
                    .foregroundColor(.brandText)
                    .padding(.horizontal, fit(11)).padding(.vertical, fit(6))
                    .background(Capsule().fill(Color.lavenderChip))
                }
                .buttonStyle(.plain)

                if !r.hadithRef.isEmpty {
                    Button {
                        sharePayload = FaithSharePayload308(
                            kind: .hadith,
                            arabic: "",
                            english: r.hadithText,
                            malayalam: "",
                            citation: r.hadithRef
                        )
                    } label: {
                        HStack(spacing: fit(4)) {
                            Image(systemName: "sparkles").font(.system(size: fit(11.5), weight: .semibold))
                            Text("Share Hadith Card").font(.nt(size: 12, weight: .semibold))
                        }
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(11)).padding(.vertical, fit(6))
                        .background(Capsule().fill(Color.lavenderChip))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
            .padding(.top, fit(2))
        }
        .sheet(item: $sharePayload) { payload in
            ShareFaithCardSheet308(payload: payload)
        }
    }
}
