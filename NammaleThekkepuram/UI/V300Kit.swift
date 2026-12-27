import SwiftUI
import UIKit

// =====================================================================================
// 3.0.0 look (port of Android ui/V300Kit.kt): white page, one coloured header per page with its own icon, and a strip of neighbour pages.
// Letters the two fonts do not have (Malayalam, Arabic, emoji) use the phone's own fonts automatically.
// =====================================================================================
extension Font {
    /// DM Sans, the text font of the app (same fixed sizes as before)
    static func nt(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black: name = "DMSans-Bold"
        case .semibold: name = "DMSans-SemiBold"
        case .medium: name = "DMSans-Medium"
        default: name = "DMSans-Regular"
        }
        return .custom(name, fixedSize: size)
    }
    /// Montserrat, for titles and big numbers
    static func head(_ size: CGFloat) -> Font { .custom("Montserrat-Bold", fixedSize: size) }
}

extension Color {
    static let soft = Color.lavender
    static let onDark = Color(argb: 0xFFE5DBFA)
}

extension V3.Page { var color: Color { Color(argb: argb) } }

/// Two-colour icon of the 3.0.0 set. `white` = white accent for use on a coloured background.
struct NtIcon: View {
    let id: String
    var size: CGFloat = 28
    var white = false
    init(_ id: String, _ size: CGFloat = 28, white: Bool = false) { self.id = id; self.size = size; self.white = white }
    @ObservedObject private var theme302 = ThemePref302.shared   // 3.0.2: dark-mode icon set (light lavender strokes)
    var body: some View {
        Image((white ? "ntw_" : (theme302.dark ? "ntdk_" : "nt_")) + id).resizable().scaledToFit().frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Rounded square with an icon, used by lists.
struct IconBox: View {
    let id: String
    var size: CGFloat = 44
    var bg: Color = .soft
    var body: some View {
        NtIcon(id, size * 0.58).frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.32).fill(bg))
    }
}

// ------------------------------------------------------------------ route text (the same words as Android, see Route.parse)
extension Route {
    var text300: String {
        switch self {
        case .home: return "home"
        case .categories: return "categories"
        case .categoriesEdit: return "categories/edit"
        case .prayer: return "prayer"
        case .emergency: return "emergency"
        case .more: return "more"
        case .find: return "find"
        case .cat(let id): return "cat/" + id
        case .catFocus(let id, let f): return "cat/" + id + "?focus=" + f
        case .catSearch(let id, _): return "cat/" + id
        case .post(let id): return "post/" + id
        case .create(let cat, _, _, _, _): return cat.map { "create?cat=" + $0 } ?? "create"
        case .myposts: return "myposts"
        case .rate(let t): return "rate/" + t
        case .school: return "school"
        case .ladies: return "ladies"
        case .biz: return "biz"
        case .bizMap: return "biz?map=1"
        case .support: return "support"
        case .invite: return "invite"
        case .feedback: return "feedback"
        case .askai, .askaiQ: return "askai"
        case .settings: return "settings"
        case .notifications: return "notifications"
        case .profile: return "profile"
        case .flights: return "flights"
        case .carpool: return "carpool"
        case .eventAttendees(let id): return "event/" + id + "/attendees"
        case .eventCard(let id): return "event/" + id + "/card"
        case .cars: return "cars"
        case .carSell: return "cars/sell"
        case .paste: return "paste"
        case .committee: return "committee"
        case .volunteer: return "volunteer"
        case .govt: return "govt"
        case .walkers: return "walkers"
        case .saved: return "saved"
        case .rules: return "rules"
        case .blocked: return "blocked"
        case .weather: return "weather"
        case .history: return "history"
        case .diaries: return "diaries"
        case .match: return "match"
        case .relatives: return "relatives"
        case .zakat: return "zakat"
        case .memberCard: return "card"
        case .tools: return "tools"
        case .tool(let id): return "tools/" + id
        case .dua: return "dua"
        case .podcast: return "podcast"
        case .podcastEp(let id): return "podcast/" + id
        case .podcastUpload: return "create/podcast"
        case .ramadan: return "ramadan"
        case .supermarket: return "supermarket"
        case .supermarketItem(let k): return "supermarket/item/" + k
        case .supermarketPost: return "supermarket/post"
        case .group(let k): return "group/" + k
        case .sports: return "sports"
        case .sportsPost: return "sports/new"
        case .flyer: return "flyer"
        case .funtime: return "funtime"
        case .funQuiz: return "fun/quiz"
        case .funWq(let t): return "fun/wq/" + t
        case .funBoards: return "fun/boards"
        case .knowledgeSurah: return "knowledge/surah"
        case .knowledgeHadith: return "knowledge/hadith"
        case .cvMaker: return "jobs/cv"
        case .uaeGuide: return "uaeguide"
        case .where2Live: return "where2live"
        default: return "admin"
        }
    }
}

// ------------------------------------------------------------------ what is new (filled by Home, no extra reads)
/// Posts Home already has in memory. The tab strip and the category pages read them from here, so they cost no Firebase reads.
@MainActor
final class Feed300: ObservableObject {
    static let shared = Feed300()
    @Published private(set) var posts: [Post] = []
    /// unread items per tab key (Core/Tabs.swift)
    @Published private(set) var unread: [String: Int] = [:]
    private var volunteer: [Int64] = [], govt: [Int64] = [], podcast: [Int64] = [], fun = 0

    func set(posts: [Post], volunteer: [Int64], govt: [Int64], podcast: [Int64], fun: Int) {
        self.posts = posts; self.volunteer = volunteer; self.govt = govt; self.podcast = podcast; self.fun = fun
        recount()
    }

    /// Call after a tab or a post was opened.
    func recount() {
        let l5 = Graph.local205
        var m: [String: Int] = [:]
        for p in posts {
            let at = p.approvedAt > 0 ? p.approvedAt : p.createdAt
            var key = Tabs.forCat(p.cat).key
            // 3.0.0: rule changes come as committee posts with a link; they are shown and counted in UAE Govt
            if p.cat == .committee { if Committee300.isRuleAlert(p) { key = "govt" } else { continue } }
            if at > l5.lastOpened(key) && !l5.viewed(p.id) && (Feed300.automated(p) || p.posterUid != Graph.uid) { m[key, default: 0] += 1 }
        }
        m["volunteer"] = volunteer.filter { $0 > l5.lastOpened("volunteer") }.count
        m["govt", default: 0] += govt.filter { $0 > l5.lastOpened("govt") }.count
        m["podcast"] = podcast.filter { $0 > l5.lastOpened("podcast") }.count
        m["funtime"] = fun
        if m != unread { unread = m }
    }

    private static func automated(_ p: Post) -> Bool {
        func on(_ k: String) -> Bool { (p.x[k] as? Bool) == true }
        return p.isAuto || on("adminAdded") || on("jobPortal") || on("externalJob") || on("localNews") || (p.x["source"] as? String) == "job_portal"
    }

    /// Count of a page; a category adds up its pages (each unread tab counted once).
    func count(_ key: String) -> Int {
        var tabs = Set<String>()
        for p in [V3.page(key)] + V3.children(key) { if let t = p.tab { tabs.insert(t) } }
        return tabs.reduce(0) { $0 + (unread[$1] ?? 0) }
    }
}

// ------------------------------------------------------------------ headers
struct RoundButton<Icon: View>: View {
    let label: String
    var bg: Color = .white
    let onClick: () -> Void
    @ViewBuilder var icon: () -> Icon
    var body: some View {
        Button(action: onClick) {
            icon()
                .frame(width: 48, height: 48)
                .background(Circle().fill(bg.opacity(0.76)))
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.9), Color.white.opacity(0.2)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}

/// Coloured header of a page: back, title, one line about the page and its icon. It folds to one row while the page is scrolled.
/// `fold` 0 = open, 1 = folded.
struct HeroHeader<Actions: View>: View {
    let page: V3.Page
    let title: String
    let sub: String
    let onBack: (() -> Void)?
    let fold: CGFloat
    let height: CGFloat
    @ViewBuilder var actions: () -> Actions
    @EnvironmentObject var nav: Nav

    var body: some View {
        ZStack(alignment: .topLeading) {
            NtIcon(page.icon, 124, white: true)
                .opacity(Double(max(0, 1 - fold * 1.4)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .offset(x: 14, y: 22)
            VStack(alignment: .leading, spacing: 0) {
                row
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.head(24)).foregroundColor(.indigo).lineLimit(1).minimumScaleFactor(0.66).accessibilityAddTraits(.isHeader)
                    Text(sub).font(.nt(size: 14)).foregroundColor(Color(argb: 0xFF2D1260)).lineLimit(2)
                }
                .padding(.leading, 4).padding(.trailing, 104)
                .opacity(Double(max(0, 1 - fold * 1.6)))
            }
            .padding(.horizontal, 12)
        }
        .frame(height: height, alignment: .top)
        .frame(maxWidth: .infinity)
        .clipped()
        .background(HeaderLightBackground(color: page.color).ignoresSafeArea(edges: .top))
    }

    private var row: some View {
        HStack(spacing: 8) {
            if let back = onBack {
                RoundButton(label: "Back", onClick: back) { Image(systemName: "arrow.left").font(.system(size: 18, weight: .semibold)).foregroundColor(.indigo) }
            }
            Text(title).font(.head(18)).foregroundColor(.indigo).lineLimit(1)
                .opacity(Double(min(1, max(0, (fold - 0.5) * 2)))).accessibilityHidden(true)
            Spacer(minLength: 0)
            actions()
            RoundButton(label: "Search the app", onClick: { nav.go(.find) }) { Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .semibold)).foregroundColor(.indigo) }
        }
        .frame(height: 60)
    }
}

/// White bar for forms, posts, settings and the bottom tabs.
struct PlainBar<Actions: View>: View {
    let title: String
    let sub: String?
    let onBack: (() -> Void)?
    @ViewBuilder var actions: () -> Actions
    @Environment(\.openDrawer310) private var openDrawer
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if let back = onBack {
                    RoundButton(label: "Back", bg: .lavenderChip, onClick: back) { Image(systemName: "arrow.left").font(.system(size: 18, weight: .semibold)).foregroundColor(.brandText) }
                } else {
                    RoundButton(label: "Open the menu", bg: .lavenderChip, onClick: openDrawer) { Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .semibold)).foregroundColor(.brandText) }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.head(onBack == nil ? Ts.page : Ts.section)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    if let s = sub, !s.isBlank { Text(s).font(.nt(size: Ts.body)).foregroundColor(.muted).lineLimit(2) }
                }
                Spacer(minLength: 0)
                actions()
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 64)
            Rectangle().fill(Color.line.opacity(0.6)).frame(height: 1)
        }
    }
}

/// The other pages of the same category. A red dot marks pages with something new.
struct TabStrip300: View {
    let page: V3.Page
    @EnvironmentObject var nav: Nav
    @ObservedObject private var feed = Feed300.shared

    static let height: CGFloat = 59
    static func pages(_ page: V3.Page) -> [V3.Page] {
        guard let parent = V3.parentOf(page.key) else { return [] }
        return (parent.hasPrefix("g_") ? [] : [V3.page(parent)]) + V3.children(parent)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TabStrip300.pages(page)) { p in chip(p).id(p.key) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                }
                .onAppear { proxy.scrollTo(page.key, anchor: .center) }
            }
            .frame(height: TabStrip300.height - 1)
            Rectangle().fill(Color.line).frame(height: 1)
        }
        .background(Color.barBg)
    }

    private func chip(_ p: V3.Page) -> some View {
        let on = p.key == page.key
        let new = !on && p.tab != nil && (feed.unread[p.tab ?? ""] ?? 0) > 0
        return Button { if !on { opened300(p); nav.swap(p.route) } } label: {
            HStack(spacing: 6) {
                if !on { NtIcon(p.icon, 22) }
                Text(p.label).font(.nt(size: 14, weight: .semibold)).foregroundColor(on ? .white : .brandText).lineLimit(1).fixedSize()
                if new { Circle().fill(Color.urgentRed).frame(width: 8, height: 8) }
            }
            .padding(.leading, on ? 14 : 10).padding(.trailing, 14).frame(height: 42)
            .background(Capsule().fill(on ? Color.indigo : Color.soft))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(p.label + (on ? ", open" : new ? ", new" : ""))
    }
}

struct ScrollY300: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// Page of the catalogue: the coloured header folds while the content scrolls below it; the neighbour strip stays.
struct HeroPage300<Actions: View, Content: View>: View {
    let page: V3.Page
    let title: String
    let sub: String
    let onBack: (() -> Void)?
    let scroll: Bool
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var content: () -> Content
    /// 0 at rest, negative while scrolled up (down to -(open - folded)), positive while pulled down
    @State private var y: CGFloat = 0

    private var open: CGFloat { 146 }
    private var folded: CGFloat { 60 }

    var body: some View {
        let strip: CGFloat = TabStrip300.pages(page).count > 1 ? TabStrip300.height : 0
        let h: CGFloat = max(folded, open + y)
        let fold: CGFloat = min(1, max(0, (open - h) / (open - folded)))
        ZStack(alignment: .top) {
            if scroll {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: open + strip)
                            .background(GeometryReader { g in Color.clear.preference(key: ScrollY300.self, value: g.frame(in: .named("scr300")).minY) })
                        VStack(alignment: .leading, spacing: 12) {
                            content()
                            Spacer().frame(height: 72 + NavConst310.navClear)    // room so the last item clears the floating pill and Post button
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.top, 14)
                    }
                }
                .coordinateSpace(name: "scr300")
                .onPreferenceChange(ScrollY300.self) { v in
                    let c = max(v, folded - open)
                    if c != y { y = c }
                }
            } else {
                VStack(alignment: .leading, spacing: 12) { content() }
                    .padding(.horizontal, 16).padding(.top, open + strip + 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            VStack(spacing: 0) {
                HeroHeader(page: page, title: title, sub: sub, onBack: onBack, fold: fold, height: h, actions: actions)
                if strip > 0 { TabStrip300(page: page) }
            }
        }
        .pageLight(tint: page.color)
    }
}

// ------------------------------------------------------------------ building blocks
/// A page tile: icon in a soft rounded square, its count or a lock, and its name.
struct Tile300: View {
    let page: V3.Page
    var count = 0
    var locked = false
    /// Edit Home: true = on Home, false = not on Home, nil = normal tile
    var pin: Bool? = nil
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 5) {
                NtIcon(page.icon, 30).frame(width: 56, height: 56)
                    .background(RoundedRectangle(cornerRadius: 19).fill(Color.soft))
                    .overlay(alignment: .topTrailing) { badge.offset(x: 6, y: -5) }
                Text(page.label).font(.nt(size: 12.5, weight: .medium)).foregroundColor(.ink)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4).padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private var badge: some View {
        if let on = pin {
            Image(systemName: on ? "checkmark" : "plus").font(.system(size: 11, weight: .bold)).foregroundColor(on ? .brandText : .white)
                .frame(width: 24, height: 24).background(Circle().fill(on ? Color(argb: V3.yellow) : .brandText))
        } else if locked {
            Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.white)
                .frame(width: 22, height: 22).background(Circle().fill(Color.indigo))
        } else {
            UnreadBadge(n: count)
        }
    }

    private var spoken: String {
        var s = page.label
        if count > 0 { s += ", \(count) new" }
        if locked { s += ", women members only" }
        if let on = pin { s += on ? ", on Home" : ", not on Home" }
        return s
    }
}

/// Tiles in rows of `per`.
struct TileGrid300<Cell: View>: View {
    let pages: [V3.Page]
    let per: Int
    @ViewBuilder var cell: (V3.Page) -> Cell
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: per), spacing: 8) {
            ForEach(pages) { p in cell(p) }
        }
    }
}

/// Section title with an optional action on the right.
struct SectionHead: View {
    let title: String
    var action: String? = nil
    var onAction: () -> Void = {}
    init(_ title: String, action: String? = nil, onAction: @escaping () -> Void = {}) { self.title = title; self.action = action; self.onAction = onAction }
    var body: some View {
        HStack {
            Text(title).font(.head(17)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.85).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let a = action {
                Button(action: onAction) {
                    Text(a).font(.nt(size: 13.5, weight: .semibold)).foregroundColor(.accentText).lineLimit(1).fixedSize(horizontal: true, vertical: false).padding(.horizontal, 6).frame(minHeight: 34).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(.top, 6)
    }
}

/// One white rounded card holding list rows.
struct RowList<Content: View>: View {
    @ViewBuilder var content: () -> Content
    init(@ViewBuilder content: @escaping () -> Content) { self.content = content }
    var body: some View {
        VStack(spacing: 0) { content() }
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.cardBg))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.cardBorder, lineWidth: 1))
    }
}

struct ListRow: View {
    let icon: String
    let label: String
    var sub: String? = nil
    var tag: String? = nil
    var last = false
    let onClick: () -> Void
    init(_ icon: String, _ label: String, _ sub: String? = nil, tag: String? = nil, last: Bool = false, onClick: @escaping () -> Void) {
        self.icon = icon; self.label = label; self.sub = sub; self.tag = tag; self.last = last; self.onClick = onClick
    }
    var body: some View {
        VStack(spacing: 0) {
            Button(action: onClick) {
                HStack(spacing: 12) {
                    IconBox(id: icon)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(label).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
                        if let s = sub, !s.isBlank { Text(s).font(.nt(size: 13)).foregroundColor(.muted) }
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let t = tag { TagChip(t, bg: Color(argb: 0xFFFFF0B8)) }
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(.muted)
                }
                .padding(.horizontal, 12).padding(.vertical, 9).frame(minHeight: 60).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !last { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, 68) }
        }
    }
}

/// Taps are counted on this phone only, for "You use most".
enum Use300 {
    private static let name = "v300_use"
    private static var all: [String: Int] { (UserDefaults.standard.dictionary(forKey: name) as? [String: Int]) ?? [:] }
    static func tap(_ key: String) { var m = all; m[key, default: 0] += 1; UserDefaults.standard.set(m, forKey: name) }
    static func most(_ n: Int) -> [V3.Page] {
        let m = all
        let used = V3.pages.filter { !V3.home.contains($0.key) && (m[$0.key] ?? 0) > 0 }
        return Array(used.sorted { (m[$0.key] ?? 0) > (m[$1.key] ?? 0) }.prefix(n))
    }
}

/// The 9 Home slots, saved on this phone.
enum Home300 {
    private static let name = "v300_home"
    static func load() -> [String] { HomeTiles300.resolve(UserDefaults.standard.stringArray(forKey: name)) }
    static func save(_ keys: [String]) { UserDefaults.standard.set(keys, forKey: name) }
    static func reset() { UserDefaults.standard.removeObject(forKey: name) }
}

/// Opening a page counts the tap and clears its own badge only.
@MainActor
func opened300(_ p: V3.Page) {
    Use300.tap(p.key)
    if ["rides", "school", "ladies", "podcast"].contains(p.key), let t = p.tab { Graph.local205.markOpened(t) }   // 3.0.0 (build 46): + podcast
    Feed300.shared.recount()
}

/// Page of a post category, for the icon and colour of its cards.
func pageOf(_ c: Cat) -> V3.Page {
    switch c {
    case .ourBusinesses: return V3.page("biz")
    case .committee: return V3.page("govt")
    case .support: return V3.page("support")
    default:
        let t = Tabs.forCat(c).key
        return V3.pages.first { $0.tab == t } ?? V3.page("news")
    }
}

/// Sharing a file made on the phone (guest list, invite picture).
enum ShareFile300 {
    /// Puts the file in a private folder and opens the phone's share sheet (WhatsApp, Mail, Files "Save to Files" ...).
    @MainActor
    static func share(name: String, bytes: Data, text: String = "") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("share", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let clean = Rx(#"[\\/:*?"<>|]"#).with(name, " ").trimmed
        let url = dir.appendingPathComponent(clean.isEmpty ? "file" : clean)
        do { try bytes.write(to: url) } catch { Toast.show("Could not make the file"); return }
        var items: [Any] = [url]
        if !text.isBlank { items.append(text) }
        present(items)
    }

    @MainActor
    static func present(_ items: [Any]) {
        let sc = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard var top = sc?.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let p = top.presentedViewController { top = p }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1)
        top.present(vc, animated: true)
    }
}

// ------------------------------------------------------------------ cars: helpers that read a post (rules in Data/V300Logic.swift)
extension CarLogic {
    static func isCar(_ p: Post) -> Bool { p.category == Cat.classifieds.rawValue && p.xs("itemType") == type }
    static func price(_ p: Post) -> Int64 { digits(anyText(p.x["price"])) }
    static func km(_ p: Post) -> String { let n = digits(anyText(p.x["carKm"])); return n > 0 ? group(n) + " km" : "" }
    static func photoCount(_ p: Post) -> Int? { (p.x["photoCount"] as? NSNumber)?.intValue }
    /// one line under the title of a car
    static func facts(_ p: Post) -> String {
        let n = price(p)
        return [n > 0 ? "AED " + group(n) : "", km(p), p.xs("carGear")].filter { !$0.isBlank }.joined(separator: " · ")
    }
    static func matches(_ p: Post, _ q: String, _ range: (label: String, from: Int64, to: Int64)) -> Bool {
        if !isCar(p) { return false }
        let n = price(p)
        if range.to != Int64.max || range.from > 0 { if n < range.from || n > range.to { return false } }
        let hay = [p.title, p.xs("carMake"), p.xs("carModel"), p.xs("carYear"), p.xs("carFuel"), p.xs("carGear"), p.area, p.description].joined(separator: " ").lowercased()
        return q.lowercased().split(whereSeparator: { $0.isWhitespace }).allSatisfy { hay.contains($0) }
    }
}
