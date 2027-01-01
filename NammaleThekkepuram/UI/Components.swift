import SwiftUI
import UIKit

// Port of ui/Common.kt. Locked UI: same palette, shapes, sizes and wording as Android 2.0.3.

// ---------- palette ----------
extension Color {
    init(argb: UInt32) {
        self.init(.sRGB, red: Double((argb >> 16) & 0xFF) / 255, green: Double((argb >> 8) & 0xFF) / 255,
                  blue: Double(argb & 0xFF) / 255, opacity: Double((argb >> 24) & 0xFF) / 255)
    }
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { tc in
            let v = tc.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((v >> 16) & 0xFF) / 255.0,
                green: CGFloat((v >> 8) & 0xFF) / 255.0,
                blue: CGFloat(v & 0xFF) / 255.0,
                alpha: CGFloat((v >> 24) & 0xFF) / 255.0
            )
        })
    }
    static let indigo = Color(argb: 0xFF20025A)
    static let violet = Color(argb: 0xFF50139E)
    static let pageBg = dyn(0xFFF5F1FC, 0xFF0F0A1F)
    static let cardBg = dyn(0xFFFFFFFF, 0xFF1C1535)
    /// 3.0.2 Dark mode: top bar, bottom tab bar and sheets (#16102B); white in Light mode
    static let barBg = dyn(0xFFFFFFFF, 0xFF16102B)
    /// 3.0.2 Dark mode: subtle card border (#2F2552)
    static let cardBorder = dyn(0xFFE6DFF3, 0xFF2F2552)
    /// 3.0.2 Dark mode: hairline above/below the bars (#2A204A)
    static let barLine = dyn(0xFFE6DFF3, 0xFF2A204A)
    /// 3.0.2 brand text/icons: original indigo in Light mode, bright soft lavender in Dark mode
    static let brandText = dyn(0xFF20025A, 0xFFCBB8FF)
    /// 3.0.2 accent text/links: original violet in Light mode, soft lavender in Dark mode
    static let accentText = dyn(0xFF50139E, 0xFFCBB8FF)
    /// 3.0.2 primary filled buttons: original indigo in Light mode, bright purple in Dark mode
    static let primaryFill = dyn(0xFF20025A, 0xFF7C4DFF)
    /// 3.0.2 body copy that was a fixed dark slate (#3A3350)
    static let bodyInk = dyn(0xFF3A3350, 0xFFE2DCF2)
    /// 3.0.2 inactive bottom-tab icons/labels
    static let tabInactive = dyn(0xFF625B78, 0xFF8F84B3)
    /// 3.0.2 Emergency tab: original red in Light mode, softer red in Dark mode
    static let emergencyTint = dyn(0xFFC62828, 0xFFFF6B6B)
    /// 3.0.2 Home header gradient stops (Dark mode: deep glossy purple; Light mode: original indigo)
    static let heroTop = dyn(0xFF20025A, 0xFF2D0E6E)
    static let heroBottom = dyn(0xFF50139E, 0xFF1B0747)
    static let headingInk = dyn(0xFF20025A, 0xFFCBB8FF)
    static let lavender = dyn(0xFFF5F1FC, 0xFF271E47)   // 3.0.2: exact original light colour, adapts cleanly in dark mode
    static let lavenderChip = dyn(0xFFEDE6FA, 0xFF2A1F4D)
    static let line = dyn(0xFFE6DFF3, 0xFF2F2552)
    static let muted = dyn(0xFF625B78, 0xFFB8AED6)
    static let urgentRed = Color(argb: 0xFFC62828)
    static let ink = dyn(0xFF1C1530, 0xFFF7F4FF)
}

extension Tint { var color: Color { Color(argb: rawValue) } }

enum S {
    static let appName = "NAMMALE THEKKEPURAM"
    static let initiatedBy = "initiated by FCB Dubai"
    static let managedBy = "Managed by FCB Dubai"
    static let waitingTitle = "Waiting for FCB Dubai approval"
    static let waitingBody = "Your details have been sent to the FCB Dubai admins. You can use the app as soon as they approve your request."
    static let aiFreeTierNote = ""
    static let feedbackNote = "Only FCB Dubai can read feedback. An official feedback email will be added later."
    static let rideSafetyNote = "Coordination is between parents; verify before sharing transport."
    static let googleUnavailable = "Google sign-in isn't available right now, please use email"
}

// ---------- toast (Android Toast) ----------
@MainActor
final class Toast: ObservableObject {
    static let shared = Toast()
    @Published var message: String? = nil
    private var work: DispatchWorkItem?
    static func show(_ m: String) {
        shared.message = m
        shared.work?.cancel()
        let w = DispatchWorkItem { shared.message = nil }
        shared.work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w)
    }
}

struct ToastOverlay: View {
    @ObservedObject var t = Toast.shared
    var body: some View {
        VStack {
            Spacer()
            if let m = t.message {
                Text(m).font(.nt(size: 14)).foregroundColor(.white)
                    .padding(.horizontal, fit(16)).padding(.vertical, fit(10))
                    .background(Capsule().fill(Color(white: 0.2).opacity(0.92)))
                    .padding(.bottom, fit(120)).padding(.horizontal, fit(24))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: t.message)
        .allowsHitTesting(false)
    }
}

// ---------- brand header: the logo is always the image, never retyped ----------
struct LogoHeader: View {
    var onBell: (() -> Void)? = nil
    /// 2.0.5: "N members | ● N online" pill, left of the bell (Home only)
    var showMembers: Bool = false
    /// 2.1.1: profile completion ring, left of the bell (Home only)
    var profilePercent: Int? = nil
    var onRing: (() -> Void)? = nil
    /// #91 Home logo 1-tap zoom-in (with Event Day fireworks when today has an event)
    var easterEgg: Bool = false
    var eventDay: Bool = false
    @ObservedObject private var egg = LogoEgg.shared
    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Image("LogoFull").resizable().scaledToFit().frame(height: fit(44))
                    .clipShape(RoundedRectangle(cornerRadius: fit(10))).accessibilityLabel(S.appName)
                    .opacity(easterEgg && egg.active ? 0 : 1)
                    .background(
                        GeometryReader { g in
                            Color.clear
                                .onAppear { if easterEgg { egg.origin = g.frame(in: .global) } }
                                .onChange(of: g.frame(in: .global)) { f in if easterEgg { egg.origin = f } }
                        }
                    )
                    .onTapGesture {
                        guard easterEgg else { return }
                        egg.open(fireworks: eventDay)
                    }
                Text(S.initiatedBy).font(.nt(size: 11)).foregroundColor(.muted)
            }
            Spacer()
            if showMembers { MembersPill(); Spacer().frame(width: fit(8)) }
            if let pct = profilePercent { ProfileRing(pct: pct) { onRing?() }; Spacer().frame(width: fit(8)) }
            if let onBell = onBell {
                Button(action: onBell) {
                    Image(systemName: "bell").font(.system(size: fit(18))).foregroundColor(.brandText)
                        .frame(width: fit(42), height: fit(42)).background(Circle().fill(Color.cardBg))
                }.accessibilityLabel("Notification settings")
            }
        }
        .padding(.horizontal, fit(16)).padding(.vertical, fit(8))
    }
}


/// Standard inner screen. A page of the catalogue (Core/V300Catalog.swift) gets its coloured header, which folds while scrolling,
/// and the strip of its neighbour pages. Everything else (forms, posts, settings) gets the plain white bar.
struct Screen<Content: View, Actions: View>: View {
    let title: String
    var onBack: (() -> Void)?
    var scroll: Bool = true
    var subtitle: String? = nil
    /// Build 78: false when the page puts its own search lens in `actions`, so the header never shows two search icons.
    var showGlobalSearch: Bool = true
    @ViewBuilder var actions: () -> Actions
    @ViewBuilder var content: () -> Content
    @Environment(\.screenRoute) private var route

    init(_ title: String, onBack: (() -> Void)?, scroll: Bool = true, subtitle: String? = nil, showGlobalSearch: Bool = true,
         @ViewBuilder actions: @escaping () -> Actions, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.onBack = onBack; self.scroll = scroll; self.subtitle = subtitle; self.showGlobalSearch = showGlobalSearch; self.actions = actions; self.content = content
    }

    var body: some View {
        if let page = V3.byRoute(route.text300) {
            HeroPage300(page: page, title: title, sub: (subtitle ?? "").ifBlank(page.sub), onBack: onBack, scroll: scroll, showGlobalSearch: showGlobalSearch, actions: actions, content: content)
        } else {
            VStack(spacing: 0) {
                PlainBar(title: title, sub: subtitle, onBack: onBack, actions: actions)
                if scroll {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: Compact.gap) {
                            content()
                            PageEnd309()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Compact.side).padding(.top, fit(8))
                    }
                    .scrollIndicators(.hidden)
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    VStack(alignment: .leading, spacing: Compact.gap) { content() }.padding(.horizontal, Compact.side).padding(.top, fit(8)).frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .pageLight()
            .ignoresSafeArea(edges: .bottom)
        }
    }
}

extension Screen where Actions == EmptyView {
    init(_ title: String, onBack: (() -> Void)?, scroll: Bool = true, subtitle: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, onBack: onBack, scroll: scroll, subtitle: subtitle, actions: { EmptyView() }, content: content)
    }
}

private struct PagedEntry<Item, ID: Hashable>: Identifiable {
    let id: ID
    let index: Int
    let item: Item
}

/// Lazy, incrementally paged list so long menus open and scroll smoothly without building every card up front.
struct PagedList<Item, ID: Hashable, Row: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    var pageSize: Int = V301.pageSize
    var spacing: CGFloat = 8
    var resetKey: String = ""
    @ViewBuilder let row: (Int, Item) -> Row
    @State private var visibleCount: Int

    init(_ items: [Item], id: KeyPath<Item, ID>, pageSize: Int = V301.pageSize, spacing: CGFloat = 8, resetKey: String = "",
         @ViewBuilder row: @escaping (Int, Item) -> Row) {
        self.items = items; self.id = id; self.pageSize = pageSize; self.spacing = spacing; self.resetKey = resetKey; self.row = row
        _visibleCount = State(initialValue: pageSize)
    }

    var body: some View {
        let shownCount = min(visibleCount, items.count)
        let entries = (0..<shownCount).map { i in PagedEntry(id: items[i][keyPath: id], index: i, item: items[i]) }
        LazyVStack(alignment: .leading, spacing: spacing) {
            ForEach(entries) { entry in
                row(entry.index, entry.item)
                    .onAppear {
                        if entry.index >= shownCount - 2 && visibleCount < items.count {
                            visibleCount = min(visibleCount + pageSize, items.count)
                        }
                    }
            }
            if visibleCount < items.count {
                Button("Load more") {
                    visibleCount = min(visibleCount + pageSize, items.count)
                }
                .font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                .frame(maxWidth: .infinity).padding(.vertical, fit(8))
            }
        }
        .onChange(of: resetKey) { _ in visibleCount = pageSize }
    }
}

extension PagedList where Item: Identifiable, ID == Item.ID {
    init(_ items: [Item], pageSize: Int = V301.pageSize, spacing: CGFloat = 8, resetKey: String = "",
         @ViewBuilder row: @escaping (Item) -> Row) {
        self.init(items, id: \.id, pageSize: pageSize, spacing: spacing, resetKey: resetKey, row: { _, item in row(item) })
    }
    init(indexed items: [Item], pageSize: Int = V301.pageSize, spacing: CGFloat = 8, resetKey: String = "",
         @ViewBuilder row: @escaping (Int, Item) -> Row) {
        self.init(items, id: \.id, pageSize: pageSize, spacing: spacing, resetKey: resetKey, row: row)
    }
}

struct NtCard<Content: View>: View {
    var onClick: (() -> Void)? = nil
    var bg: Color = .cardBg   // 2.3.3: card background (member-posted News uses a soft tint)
    @ViewBuilder var content: () -> Content
    init(onClick: (() -> Void)? = nil, bg: Color = .cardBg, @ViewBuilder content: @escaping () -> Content) { self.onClick = onClick; self.bg = bg; self.content = content }
    var body: some View {
        let inner = VStack(alignment: .leading, spacing: fit(8)) { content() }
            .padding(Compact.card).frame(maxWidth: .infinity, alignment: .leading)
            .glass(cornerRadius: Corner.card, level: .base, tint: bg == .cardBg ? nil : bg)
            .contentShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        if let onClick = onClick { Button(action: onClick) { inner }.buttonStyle(.plain) } else { inner }
    }
}

struct GradientCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(.horizontal, fit(16)).padding(.vertical, fit(12)).frame(maxWidth: .infinity, alignment: .leading)
            .background(BrandGloss())
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
    }
}

struct Pill: View {
    let text: String
    var icon: String? = nil
    var filled: Bool
    var enabled: Bool = true
    var expand: Bool = false
    var compact: Bool = false
    let onClick: () -> Void
    var body: some View {
        let fg: Color = filled ? .white : .brandText
        Button(action: onClick) {
            HStack(spacing: compact ? 4 : 6) {
                if let i = icon { Image(systemName: i).font(.system(size: compact ? 13 : 15)).foregroundColor(fg) }
                Text(text).font(.nt(size: compact ? 13 : 14, weight: .semibold)).foregroundColor(fg).lineLimit(1).minimumScaleFactor(0.72)
            }
            .padding(.horizontal, fit(compact ? 8 : 12)).padding(.vertical, fit(4)).frame(minHeight: Compact.pill)
            .frame(maxWidth: expand ? .infinity : nil)
            .background(Capsule().fill(enabled ? (filled ? Color.indigo : Color.lavenderChip) : Color.line))
        }.buttonStyle(PressStyle320()).disabled(!enabled)
    }
}

/// The only two actions a post ever has: Call (lavender) and WhatsApp (indigo, filled). There is no Share.
struct CallWhatsAppRow: View {
    let onCall: () -> Void
    let onWhatsApp: () -> Void
    /// 2.0.4: "Condolence" on Demise News
    var waLabel: String? = nil
    /// 2.9.4: Equal-width Share pill on News & Job posts
    var onShare: (() -> Void)? = nil
    /// Demise News without a relative's number: hide Call and Condolence (Share stays)
    var showContact: Bool = true
    var body: some View {
        if let onShare = onShare {
            HStack(spacing: Compact.gap) {
                if showContact {
                    Pill(text: "Call", icon: "phone", filled: false, expand: true, compact: true, onClick: onCall)
                    Pill(text: waLabel ?? "WhatsApp", icon: "paperplane", filled: true, expand: true, compact: true, onClick: onWhatsApp)
                }
                Pill(text: "Share", icon: "square.and.arrow.up", filled: false, expand: true, compact: true, onClick: onShare)
            }
        } else if !showContact {
            EmptyView()
        } else {
            HStack(spacing: Compact.gap) {
                Pill(text: "Call", icon: "phone", filled: false, expand: true, onClick: onCall)
                Pill(text: waLabel ?? "WhatsApp", icon: "paperplane", filled: true, expand: true, onClick: onWhatsApp)
            }
        }
    }
}

struct TagChip: View {
    let text: String
    var bg: Color = .lavenderChip
    var fg: Color = .brandText
    init(_ text: String, bg: Color = .lavenderChip, fg: Color = .brandText) { self.text = text; self.bg = bg; self.fg = fg }
    var body: some View {
        Text(text).font(.nt(size: 12, weight: .semibold)).foregroundColor(fg)
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)   // 3.0.3: badge never wraps mid-word
            .padding(.horizontal, fit(8)).padding(.vertical, fit(3)).background(Capsule().fill(bg))
    }
}

/// 2.3.2: Demise News shows "IMPORTANT" instead of "URGENT" (same badge style); real urgent alerts keep "URGENT"
struct UrgentBadge: View {
    var p: Post? = nil
    var body: some View { TagChip(p?.cat == .demise ? "IMPORTANT" : "URGENT", bg: .urgentRed, fg: .white) }
}

func statusLabel(_ p: Post) -> String? {
    if p.status == "pending" { return "Waiting for approval" }
    if p.status == "flagged" { return "Hidden for review" }
    if p.status == "rejected" && p.removedAt > 0 { return "Removed" }
    if p.status == "rejected" { return "Not approved" }
    if p.closed { return "Closed" }
    if EventSafeguards302.isPostExpired(p) { return "Expired" }
    return nil
}

/// One-line facts under the title, by category.
func postFacts(_ p: Post) -> String {
    func opt(_ s: String, _ f: (String) -> String) -> String { s.isBlank ? "" : f(s) }
    let parts: [String]
    switch p.cat {
    case .blood: parts = [p.xs("bloodGroup"), p.xs("hospital"), opt(p.xs("unitsNeeded")) { "\($0) units" }, p.xs("neededBy")]
    case .classifieds: parts = CarLogic.isCar(p) ? [CarLogic.facts(p)] : []   // 3.0.0
    case .rooms: parts = [p.xs("roomType"), opt(p.xs("rent")) { "AED \($0)" }]
    case .jobs: parts = p.isSeeker ? [p.xs("role"), p.xs("experience")] : [p.xs("role"), p.xs("company")]   // 2.8.4 Job Seekers
    case .events: parts = [DateWords.short(p.xs("eventDate")), opt(p.xs("registrationLastDate")) { "Register by \(DateWords.short($0))" }, p.xs("venue")]
    case .demise: parts = [p.xs("masjid"), p.xs("prayerTime")]
    case .ladiesDiscount: parts = [p.xs("shop"), p.xs("offer"), opt(p.xs("validity")) { "valid till \(DateWords.short($0))" }]
    case .schoolBook: parts = [p.xs("school"), opt(p.xs("grade")) { "Grade \($0)" }, p.xs("subject"), p.xs("condition"), p.xs("mode")]
    case .schoolUniform: parts = [p.xs("school"), opt(p.xs("size")) { "Size \($0)" }, p.xs("condition"), p.xs("mode")]
    case .hajj: parts = [p.xs("tripType"), opt(p.xs("travelDate")) { "Travel \(DateWords.short($0))" }, p.xs("groupName")]   // 2.8.5
    case .gems: parts = [opt(p.xs("price")) { "Entry: \($0)" }, p.xs("mapsUrl")]   // 2.8.7
    case .seniorTravel: parts = [p.xs("direction").ifBlank(p.xs("travelRoute")), p.xs("flightNumber"), p.xs("airports"), DateWords.short(p.xs("travelDate"))]   // 2.9.4
    case .memberPicks: parts = [p.xs("pickCategory")]   // 2.9.4
    case .carry: parts = [p.xs("direction"), opt(p.xs("travelDate")) { "Travel \(DateWords.short($0))" }, p.xs("airports"), p.xs("canCarry")]
    case .schoolTuition, .schoolMadrasa: parts = [p.xs("subject"), p.xs("madrasaName"), p.xs("grade"), p.xs("ages"), p.xs("timings")]   // 2.8.0
    case .carpoolOffer, .carpoolRequest:
        let carpoolFor: String = p.xs("carpoolFor") == "work" ? "Work" : p.xs("carpoolFor") == "school" ? "School" : ""
        parts = [[p.xs("carpoolFrom"), p.xs("carpoolTo")].filter { !$0.isBlank }.joined(separator: " → "),
                 DateWords.time(p.xs("carpoolTime")), p.xs("carpoolDays"),
                 p.cat == .carpoolOffer ? opt(p.xs("seatsFree")) { "\($0) seats free" } : opt(p.xs("seatsNeeded")) { "\($0) seats needed" },
                 carpoolFor]
    default: parts = []
    }
    return parts.filter { !$0.isBlank }.joined(separator: " · ")
}

/// Name on the small chip of a post.
func tagLabel300(_ p: Post) -> String { CarLogic.isCar(p) ? "Cars" : p.cat == .committee ? "UAE Govt" : p.jobsLabel }

struct PostCard: View {
    let p: Post
    let onOpen: () -> Void
    let onCall: () -> Void
    let onWhatsApp: () -> Void
    var showStatus = false
    /// 2.3.3: News posted by a member (not auto news from news sites) gets a soft lavender card background
    private var memberNews: Bool { p.cat == .news && !p.isAuto && !p.posterUid.isBlank }
    var body: some View {
        // 2.5.1 #97: dimmed once opened, small unread dot on the left while unread (still tappable)
        ReadStateCard(postId: p.id) { card }
    }
    private var card: some View {
        // 3.0.9 compact card: what and when / title, facts and details beside a small photo / reactions and Save / Call, WhatsApp, Share
        NtCard(onClick: onOpen, bg: memberNews ? .lavenderChip : .cardBg) {
            HStack(spacing: fit(4)) {
                TagChip(tagLabel300(p), bg: pageOf(p.cat).color.opacity(0.45))
                if p.isSeeker { TagChip("Looking for work") }   // 2.8.4: existing TagChip, lavender
                if p.isUrgent { UrgentBadge(p: p) }
                PostTopChips(p: p)
                Spacer(minLength: 0)
                ReadStatusLabel308(postId: p.id)
                Text("· " + timeAgo(p.approvedAt > 0 ? p.approvedAt : p.createdAt) + (p.editedAt > 0 ? " · Edited" : "")).font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1)
                PostManageMenu(p: p)   // 2.2.2: edit / delete for the poster or any admin
            }
            HStack(alignment: .top, spacing: fit(12)) {
                VStack(alignment: .leading, spacing: Compact.line) {
                    Text(p.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink).lineLimit(3).multilineTextAlignment(.leading)
                    let facts = p.cat == .demise ? "" : postFacts(p)   // the Janazah box below has the masjid and the time
                    if !facts.isBlank { Text(facts).font(.nt(size: 14, weight: .medium)).foregroundColor(.accentText).multilineTextAlignment(.leading) }
                    if showStatus, let s = statusLabel(p) { TagChip(s, bg: Color(argb: 0xFFFDD95E).opacity(0.5)) }
                    PostMeta309(p: p)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PostThumb309(p: p)   // 2.2.0: the uploaded photo shows right inside the feed card; a tap opens it full screen
            }
            if p.cat == .demise { JanazahDetailsBlock(p: p, canEdit: p.posterUid == Graph.uid || Graph.isAdmin) }
            if p.status == "approved" {
                // 2.0.5: reactions, Ameen (Demise), seen by, save
                if p.cat == .memberPicks {
                    MemberPickRecommendRow(p: p)
                    PostFooterLine(p: p, compact: true)
                } else if p.cat == .demise {
                    // Build 78: no React on Demise posts; Seen by, Ameen and Save stay on one clean line
                    HStack(spacing: fit(8)) {
                        Spacer(minLength: 0)
                        PostFooterLine(p: p, compact: true).fixedSize(horizontal: true, vertical: false)
                    }
                } else {
                    HStack(alignment: .center, spacing: fit(8)) {
                        ReactionBar(p: p)
                        PostFooterLine(p: p, compact: true).fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
            let showShare = p.cat != .ladies && p.cat != .ladiesDiscount
            // 2.9.4: News & Job posts always show 3 equal pills (Call, WhatsApp, Share), including automated posts
            if !p.isAuto || showShare {
                CallWhatsAppRow(
                    onCall: onCall,
                    onWhatsApp: onWhatsApp,
                    waLabel: p.cat == .demise ? "Condolence" : nil,
                    onShare: showShare ? { Outbound.shareToWhatsApp(p) } : nil,
                    showContact: Outbound.showsDirectContact(p)
                )
            }
        }
    }
}

/// Place, who posted it and days left, in small text that wraps. A member's name shows only on their own posts.
struct PostMeta309: View {
    let p: Post
    var body: some View {
        let place = dedupPlace(p.area, p.emirate)
        FlowLayout(spacing: 8, lineSpacing: 2) {
            if !place.isBlank {
                HStack(spacing: 2) {
                    Image(systemName: "mappin.and.ellipse").font(.system(size: fit(11)))
                    Text(place).font(.nt(size: 12)).lineLimit(1)
                }.foregroundColor(.muted)
            }
            if !p.posterName.isBlank && !p.isAuto { NameWithBadge(prefix: "By ", name: p.posterName, uid: p.posterUid) }
            if p.status == "approved", let d = daysLeftText(p) { Text(d).font(.nt(size: 12)).foregroundColor(.muted) }
        }
    }
}

/// The photo of a post as a small square beside its text. A tap shows it full screen.
struct PostThumb309: View {
    let p: Post
    var width: CGFloat = 88
    @State private var img: UIImage? = nil
    @State private var failed = false
    @State private var zoom = false
    var body: some View {
        if (!p.photoUrl.isBlank || p.inlinePhoto) && !failed {
            let event = p.cat == .events
            ZStack(alignment: .bottomTrailing) {
                Color.lavenderChip
                if let i = img {
                    Image(uiImage: i).resizable().aspectRatio(contentMode: event ? .fit : .fill).frame(width: fit(width), height: fit(event ? width * 1.25 : width)).clipped()
                } else { ProgressView().tint(.accentText).frame(maxWidth: .infinity, maxHeight: .infinity) }
                PhotoCountChip310(n: ClassifiedPhotos.countOf(p), small: true)
            }
            .frame(width: fit(width), height: fit(event ? width * 1.25 : width))
            .clipShape(RoundedRectangle(cornerRadius: Corner.item, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Corner.item, style: .continuous))
            .onTapGesture { if img != nil { zoom = true } }
            .accessibilityLabel("Post photo, tap to see it full screen").accessibilityAddTraits(.isButton)
            .task(id: PhotoStore.key(p)) { if let i = await PhotoStore.load(p) { img = i } else { failed = true } }
            .fullScreenCover(isPresented: $zoom) { if let i = img { PhotoViewer(img: i) { zoom = false } } }
        }
    }
}

/// 3.0.8: Small round magnifying-glass lens button in the top header bar for category screens.
struct HeaderSearchLensButton308: View {
    @Binding var isOpen: Bool
    @Binding var query: String
    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                if isOpen {
                    query = ""
                    isOpen = false
                } else {
                    isOpen = true
                }
            }
        } label: {
            Image(systemName: isOpen ? "xmark" : "magnifyingglass")
                .font(.system(size: fit(14), weight: .semibold))
                .foregroundColor(isOpen ? .white : .brandText)
                .frame(width: fit(34), height: fit(34))
                .background(Circle().fill(isOpen ? Color.indigo : Color.cardBg.opacity(0.92)))
                .overlay(Circle().stroke(Color.line.opacity(0.75), lineWidth: 1))
        }
        .buttonStyle(PressStyle320())
        .accessibilityLabel(isOpen ? "Close search" : "Search")
    }
}

/// 3.0.8: Expandable inline search field revealed only when the header lens button is tapped.
struct ExpandableSearchBar308: View {
    let placeholder: String
    @Binding var text: String
    @Binding var isOpen: Bool
    @FocusState private var focused: Bool
    var body: some View {
        if isOpen || !text.isEmpty {
            HStack(spacing: fit(8)) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: fit(14), weight: .semibold))
                    .foregroundColor(.muted)
                TextField(placeholder, text: $text)
                    .font(.nt(size: 14))
                    .foregroundColor(.ink)
                    .submitLabel(.search)
                    .focused($focused)
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        text = ""
                        focused = false
                        isOpen = false
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: fit(16)))
                        .foregroundColor(.muted)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, fit(14))
            .frame(height: fit(42))
            .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.cardBg))
            .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color.line, lineWidth: 1))
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { focused = true } }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

/// 3.0.8: Right-side rounded event poster thumbnail used on both Featured Hero and Event Row cards.
struct EventPosterThumb308: View {
    let p: Post
    var width: CGFloat = 86
    var height: CGFloat = 104
    @State private var img: UIImage? = nil
    var body: some View {
        ZStack {
            if let img = img {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: fit(width), height: fit(height))
                    .clipped()
            } else {
                LinearGradient(
                    colors: [Color.indigo.opacity(0.88), Color.violet.opacity(0.85)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(width: fit(width), height: fit(height))
                .overlay(
                    VStack(spacing: fit(4)) {
                        Image("LogoWhite")
                            .resizable()
                            .scaledToFit()
                            .frame(width: fit(width * 0.62))
                        Text(p.isEidEvent ? "EID 2027" : "EVENT")
                            .font(.nt(size: 9.5, weight: .bold))
                            .foregroundColor(Color(argb: 0xFFF5D76E))
                    }
                    .padding(fit(6))
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: fit(14), style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: fit(14), style: .continuous)
                .stroke(Color.white.opacity(0.28), lineWidth: 1)
        )
        .task(id: PhotoStore.key(p)) {
            guard !p.photoUrl.isBlank || p.inlinePhoto else { return }
            if let loaded = await PhotoStore.load(p) { img = loaded }
        }
    }
}

/// 3.0.8: Featured top hero Event card with uniform 16pt padding, Eid Day rule, and right-side event poster thumbnail.
struct EventHeroCard308: View {
    let p: Post
    let onOpen: () -> Void
    var body: some View {
        let dateText = p.eventDisplayDate(DateWords.short(p.xs("eventDate")))
        let venue = p.xs("venue").ifBlank(dedupPlace(p.area, p.emirate))
        Button(action: onOpen) {
            HStack(alignment: .top, spacing: fit(14)) {
                VStack(alignment: .leading, spacing: fit(7)) {
                    Text("FEATURED EVENT")
                        .font(.nt(size: 10.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFFF5D76E))
                        .padding(.horizontal, fit(9)).padding(.vertical, fit(3))
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                    Text(p.title)
                        .font(.head(17))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !dateText.isBlank {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "calendar").font(.system(size: fit(11.5), weight: .semibold))
                            Text(dateText).font(.nt(size: 13, weight: .bold))
                        }
                        .foregroundColor(.white.opacity(0.95))
                    }
                    if p.isEidEvent {
                        Text("Date may change with moon sighting")
                            .font(.nt(size: 11))
                            .foregroundColor(.white.opacity(0.78))
                    }
                    if !venue.isBlank {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "mappin.and.ellipse").font(.system(size: fit(11.5)))
                            Text(venue).font(.nt(size: 12.5)).lineLimit(1)
                        }
                        .foregroundColor(.white.opacity(0.86))
                    }
                    HStack(spacing: fit(8)) {
                        Text(p.needsReg304 ? "Register" : "View Event")
                            .font(.nt(size: 13, weight: .bold))
                            .foregroundColor(.indigo)
                            .padding(.horizontal, fit(16)).padding(.vertical, fit(8))
                            .background(Capsule().fill(Color.white))
                    }
                    .padding(.top, fit(4))
                }
                Spacer(minLength: 0)
                EventPosterThumb308(p: p, width: 92, height: 116)
            }
            .padding(fit(16))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BrandGloss())
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        }
        .buttonStyle(PressStyle320())
    }
}

/// 3.0.8: Event row card with uniform 16pt padding, right-side poster thumbnail, Eid Day support, Register button, and bottom-left Read/Unread.
struct EventRowCard308: View {
    let p: Post
    let onOpen: () -> Void
    var body: some View {
        let dateText = p.eventDisplayDate(DateWords.short(p.xs("eventDate")))
        let venue = p.xs("venue").ifBlank(dedupPlace(p.area, p.emirate))
        ReadStateCard(postId: p.id) {
            NtCard(onClick: onOpen) {
                HStack(alignment: .top, spacing: fit(14)) {
                    VStack(alignment: .leading, spacing: fit(6)) {
                        HStack(spacing: fit(6)) {
                            TagChip("Event", bg: pageOf(.events).color.opacity(0.45))
                            if !dateText.isBlank {
                                Text(dateText)
                                    .font(.nt(size: 12, weight: .bold))
                                    .foregroundColor(.accentText)
                            }
                        }
                        Text(p.title)
                            .font(.nt(size: 16, weight: .bold))
                            .foregroundColor(.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if p.isEidEvent {
                            Text("Date may change with moon sighting")
                                .font(.nt(size: 11))
                                .foregroundColor(.muted)
                        }
                        if !venue.isBlank {
                            HStack(spacing: fit(4)) {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: fit(11.5))).foregroundColor(.muted)
                                Text(venue).font(.nt(size: 12.5)).foregroundColor(.muted).lineLimit(1)
                            }
                        }
                        HStack(spacing: fit(10)) {
                            Text(p.needsReg304 ? "Register" : "View details")
                                .font(.nt(size: 12.5, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, fit(14)).padding(.vertical, fit(7))
                                .background(Capsule().fill(Color.indigo))
                            Spacer(minLength: 0)
                        }
                        .padding(.top, fit(2))
                    }
                    Spacer(minLength: 0)
                    EventPosterThumb308(p: p, width: 82, height: 100)
                }
                HStack {
                    ReadStatusLabel308(postId: p.id)
                    Spacer(minLength: 0)
                }
                .padding(.top, fit(2))
            }
        }
    }
}

struct Field: View {
    let label: String
    @Binding var value: String
    var error: String? = nil
    var singleLine = true
    var minLines = 1
    var enabled = true
    var keyboard: UIKeyboardType = .default
    var placeholder: String? = nil
    var secure = false

    init(_ label: String, _ value: Binding<String>, error: String? = nil, singleLine: Bool = true, minLines: Int = 1,
         enabled: Bool = true, keyboard: UIKeyboardType = .default, placeholder: String? = nil, secure: Bool = false) {
        self.label = label; self._value = value; self.error = error; self.singleLine = singleLine; self.minLines = minLines
        self.enabled = enabled; self.keyboard = keyboard; self.placeholder = placeholder; self.secure = secure
    }

    var body: some View {
        let words = LabelWords.split(label)          // 3.2.0: the example moves from the label to the hint
        let hint = placeholder ?? words.example ?? ""
        VStack(alignment: .leading, spacing: fit(4)) {
            Text(words.name).font(.nt(size: 12)).foregroundColor(error != nil ? .urgentRed : .muted).lineLimit(1).minimumScaleFactor(0.8)
            Group {
                if secure {
                    SecureField(hint, text: $value)
                } else if singleLine {
                    TextField(hint, text: $value)
                } else {
                    MultilineField(text: $value, placeholder: hint, minLines: minLines)
                }
            }
            .keyboardType(keyboard)
            .textInputAutocapitalization(keyboard == .emailAddress || secure ? .never : .sentences)
            .autocorrectionDisabled(keyboard == .emailAddress || keyboard == .phonePad)
            .font(.nt(size: 16)).foregroundColor(.ink)
            .padding(.horizontal, fit(12)).padding(.vertical, fit(12))
            .background(RoundedRectangle(cornerRadius: Corner.item).fill(enabled ? Color.cardBg : Color.lavenderChip))
            .overlay(RoundedRectangle(cornerRadius: Corner.item).stroke(error != nil ? Color.urgentRed : Color.line, lineWidth: 1))
            .disabled(!enabled)
            if let e = error { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
        }
    }
}

/// iOS 16 multi-line text field with a minimum height.
struct MultilineField: View {
    @Binding var text: String
    let placeholder: String
    let minLines: Int
    var body: some View {
        if #available(iOS 16.0, *) {
            TextField(placeholder, text: $text, axis: .vertical).lineLimit(minLines...max(minLines, 12))
        } else {
            TextEditor(text: $text).frame(minHeight: CGFloat(minLines) * 22)
        }
    }
}

/// Simple dropdown, like Android's read-only OutlinedTextField + DropdownMenu.
struct Dropdown: View {
    let label: String
    let value: String
    let options: [String]
    var error: String? = nil
    let onPick: (String) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: fit(4)) {
            Text(label).font(.nt(size: 12)).foregroundColor(error != nil ? .urgentRed : .muted)
            Menu {
                ForEach(options, id: \.self) { o in Button(o) { onPick(o) } }
            } label: {
                HStack {
                    Text(value.isEmpty ? " " : value).font(.nt(size: 16)).foregroundColor(.ink)
                    Spacer()
                    Image(systemName: "chevron.down").foregroundColor(.muted)
                }
                .padding(.horizontal, fit(12)).padding(.vertical, fit(12))
                .background(RoundedRectangle(cornerRadius: Corner.item).fill(Color.cardBg))
                .overlay(RoundedRectangle(cornerRadius: Corner.item).stroke(error != nil ? Color.urgentRed : Color.line, lineWidth: 1))
            }
            if let e = error { Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed) }
        }
    }
}

/// Wrapping row layout (Compose FlowRow).
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW { y += rowH + lineSpacing; x = 0; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { y += rowH + lineSpacing; x = bounds.minX; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

struct ChoiceChip: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text).font(.nt(size: 13, weight: .semibold)).foregroundColor(on ? .white : .brandText)
                .lineLimit(1).minimumScaleFactor(0.8)   // 3.0.3: chip label stays on one line
                .padding(.horizontal, fit(12)).frame(minHeight: Compact.chip)
                .background(Capsule().fill(on ? Color.indigo : Color.lavenderChip))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ChipRow: View {
    let options: [String]
    let selected: String?
    let onPick: (String) -> Void
    var body: some View {
        FlowLayout { ForEach(options, id: \.self) { o in ChoiceChip(text: o, on: o == selected) { onPick(o) } } }
    }
}

struct MultiChipRow: View {
    let options: [String]
    let selected: [String]
    let onToggle: (String) -> Void
    var body: some View {
        FlowLayout { ForEach(options, id: \.self) { o in ChoiceChip(text: o, on: selected.contains(o)) { onToggle(o) } } }
    }
}

/// 3.0.0: Compact rectangular small option card (replaces oval pills in registration & event forms).
struct RectOptionCard: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.nt(size: 13, weight: .semibold))
                .foregroundColor(on ? .white : .brandText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.84)
                .frame(maxWidth: .infinity, minHeight: fit(38), alignment: .center)
                .padding(.horizontal, fit(8)).padding(.vertical, fit(6))
                .background(RoundedRectangle(cornerRadius: fit(10)).fill(on ? Color.indigo : Color.lavenderChip.opacity(0.65)))
                .overlay(RoundedRectangle(cornerRadius: fit(10)).stroke(on ? Color.indigo : Color.line, lineWidth: 1))
        }
        .buttonStyle(PressStyle320())
    }
}

/// 3.0.0: Single-select grid of compact rectangular cards.
struct RectOptionGrid: View {
    let options: [String]
    let selected: String?
    var columns: Int = 2
    let onPick: (String) -> Void
    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: max(columns, 1))
        LazyVGrid(columns: cols, spacing: fit(8)) {
            ForEach(options, id: \.self) { o in
                RectOptionCard(text: o, on: o == selected) { onPick(o) }
            }
        }
    }
}

/// 3.0.0: Multi-select grid of compact rectangular cards.
struct MultiRectOptionGrid: View {
    let options: [String]
    let selected: [String]
    var columns: Int = 2
    let onToggle: (String) -> Void
    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: max(columns, 1))
        LazyVGrid(columns: cols, spacing: fit(8)) {
            ForEach(options, id: \.self) { o in
                RectOptionCard(text: o, on: selected.contains(o)) { onToggle(o) }
            }
        }
    }
}

struct PrimaryButton: View {
    let text: String
    var enabled = true
    var busy = false
    let onClick: () -> Void
    init(_ text: String, enabled: Bool = true, busy: Bool = false, onClick: @escaping () -> Void) {
        self.text = text; self.enabled = enabled; self.busy = busy; self.onClick = onClick
    }
    var body: some View {
        Button(action: onClick) {
            ZStack {
                if busy { ProgressView().tint(.white) } else { Text(text).font(.nt(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75) }
            }
            .foregroundColor(.white).frame(maxWidth: .infinity, minHeight: Compact.button)
            .background(Capsule().fill(enabled && !busy ? Color.primaryFill : Color.primaryFill.opacity(0.4)))
        }.buttonStyle(PressStyle320()).disabled(!enabled || busy)
    }
}

struct SecondaryButton: View {
    let text: String
    var enabled = true
    var compact = false
    let onClick: () -> Void
    init(_ text: String, enabled: Bool = true, onClick: @escaping () -> Void) { self.text = text; self.enabled = enabled; self.onClick = onClick }
    var body: some View {
        Button(action: onClick) {
            Text(text).font(.nt(size: 15, weight: .semibold)).foregroundColor(enabled ? .brandText : .muted)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, minHeight: Compact.button).background(Capsule().fill(Color.lavenderChip))
        }.buttonStyle(PressStyle320()).disabled(!enabled)
    }
}

struct Empty: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { NtCard { Text(text).font(.nt(size: 14)).foregroundColor(.muted).frame(maxWidth: .infinity, alignment: .leading) } }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.nt(size: 12)).foregroundColor(.muted).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
}

struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.head(17)).foregroundColor(.brandText) }
}

struct KeyValue: View {
    let k: String
    let v: String
    var onTap: (() -> Void)? = nil   // 2.3.2 #78: optional tap (Venue / Masjid open the maps chooser); no visual change
    init(_ k: String, _ v: String, onTap: (() -> Void)? = nil) { self.k = k; self.v = v; self.onTap = onTap }
    var body: some View {
        if !v.isBlank {
            HStack(alignment: .top, spacing: 0) {
                Text(k).font(.nt(size: 13)).foregroundColor(.muted).frame(width: fit(112), alignment: .leading)
                Text(v).font(.nt(size: 14)).foregroundColor(.ink).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }
            .allowsHitTesting(onTap != nil)
        }
    }
}

struct SwitchRow: View {
    let label: String
    let checked: Bool
    var enabled = true
    var sub: String? = nil
    let onChange: (Bool) -> Void
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.nt(size: 14, weight: .medium)).foregroundColor(.ink)
                if let s = sub { Text(s).font(.nt(size: 12)).foregroundColor(.muted) }
            }
            Spacer()
            Toggle("", isOn: Binding(get: { checked }, set: onChange)).labelsHidden().tint(.brandText).disabled(!enabled)
        }
    }
}

/// Confirm dialog (title, text, red confirm button, Cancel).
struct ConfirmSpec: Identifiable {
    let id = UUID()
    let title: String
    let text: String
    let confirm: String
    let action: () -> Void
}

extension View {
    func confirm(_ spec: Binding<ConfirmSpec?>) -> some View {
        alert(item: spec) { s in
            Alert(title: Text(s.title), message: Text(s.text),
                  primaryButton: .destructive(Text(s.confirm), action: s.action), secondaryButton: .cancel(Text("Cancel")))
        }
    }

    /// Android FLAG_SECURE equivalent for the admin screens: iOS cannot block screenshots, so the content is
    /// hidden while the screen is being recorded or mirrored.
    func secureScreen() -> some View { modifier(SecureScreen()) }
}

struct SecureScreen: ViewModifier {
    @State private var captured = UIScreen.main.isCaptured
    func body(content: Content) -> some View {
        ZStack {
            content.opacity(captured ? 0 : 1)
            if captured { Text("Hidden while the screen is being recorded").foregroundColor(.muted) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            captured = UIScreen.main.isCaptured
        }
    }
}

/// Small helper so async button actions read like Android's scope.launch { }.
func launch(_ f: @escaping @MainActor () async -> Void) { Task { @MainActor in await f() } }


// ---------------------------------------------------------------------------------------------
// #91 Logo easter egg (Home only). Tap the header logo: it lifts to the centre of the screen
// (scale-up with a gentle bounce, about 600 ms) over a dimmed backdrop, then "An initiative by FCB"
// fades in below it. A tap anywhere, or about 3 s, animates it back to the header. No ad on the overlay.
// ---------------------------------------------------------------------------------------------
@MainActor
final class LogoEgg: ObservableObject {
    static let shared = LogoEgg()
    @Published var active = false      // overlay is on screen (the header logo is hidden meanwhile)
    @Published var shown = false       // logo is at the centre
    @Published var textShown = false
    @Published var fireworks = false   // 2.9.6: true on Event Day
    var openedAt: Date = Date()
    var origin: CGRect = .zero         // header logo frame in global coordinates
    private var run = 0

    func open(fireworks: Bool = false) {
        guard !active else { return }
        run += 1
        let id = run
        self.fireworks = fireworks
        self.openedAt = Date()
        active = true
        withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { shown = true }
        Task {
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard id == run, active else { return }
            withAnimation(.easeIn(duration: 0.35)) { textShown = true }
            try? await Task.sleep(nanoseconds: 3_350_000_000)
            guard id == run, active else { return }
            close()
        }
    }

    func close() {
        guard active, shown else { return }
        run += 1
        let id = run
        withAnimation(.easeOut(duration: 0.15)) { textShown = false }
        withAnimation(.easeInOut(duration: 0.45)) { shown = false }
        Task {
            try? await Task.sleep(nanoseconds: 470_000_000)
            guard id == run else { return }
            active = false
        }
    }
}

struct LogoEasterEggOverlay: View {
    @ObservedObject private var egg = LogoEgg.shared
    var body: some View {
        GeometryReader { g in
            if egg.active {
                let full = g.frame(in: .global)
                let o = egg.origin
                let w0 = o.width > 0 ? o.width : 120
                let h0 = o.height > 0 ? o.height : 44
                let target = min(3.5, max(1, full.width * 0.65 / w0))   // centred logo about 65% of the screen width
                let startC = o.width > 0 ? CGPoint(x: o.midX - full.minX, y: o.midY - full.minY)
                                        : CGPoint(x: g.size.width / 2, y: g.size.height / 2)
                let endC = CGPoint(x: g.size.width / 2, y: g.size.height / 2 - 20)
                let shown = egg.shown
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(shown ? 0.6 : 0)
                    if egg.fireworks {
                        EventDayFireworksCanvasIOS(startDate: egg.openedAt)
                            .frame(width: g.size.width, height: g.size.height)
                            .allowsHitTesting(false)
                    }
                    Image("LogoFull").resizable().scaledToFit()
                        .frame(width: w0, height: h0)
                        .clipShape(RoundedRectangle(cornerRadius: fit(10)))
                        .scaleEffect(shown ? target : 1)
                        .position(shown ? endC : startC)
                        .accessibilityLabel(S.appName)
                    Text("An initiative by FCB")
                        .font(.nt(size: 18, weight: .semibold)).foregroundColor(.white)
                        .frame(width: g.size.width)
                        .position(x: g.size.width / 2, y: endC.y + h0 * target / 2 + 18 + 11)
                        .opacity(egg.textShown ? 1 : 0)
                }
                .frame(width: g.size.width, height: g.size.height)
                .contentShape(Rectangle())
                .onTapGesture { egg.close() }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(egg.active)
    }
}


/// 2.9.6: Festive Event Day fireworks burst animation behind the zoomed-in Home logo (parity with Android).
private struct EventDayFireworksCanvasIOS: View {
    let startDate: Date
    private let bursts: [(CGFloat, CGFloat, Double)] = [
        (0.22, 0.28, 0.00),
        (0.78, 0.25, 0.12),
        (0.50, 0.20, 0.24),
        (0.20, 0.66, 0.36),
        (0.80, 0.64, 0.48),
        (0.52, 0.74, 0.60),
    ]
    private let palette: [Color] = [
        Color(argb: 0xFFFDD95E), // gold
        Color(argb: 0xFF7FDCFD), // sky
        Color(argb: 0xFFFAB8DC), // pink
        Color(argb: 0xFFEDE6FA), // lavender
        Color(argb: 0xFFFF7A59), // coral
        Color(argb: 0xFF5CE1A8), // emerald
    ]

    var body: some View {
        TimelineView(.animation) { tl in
            let t = min(1.0, max(0.0, tl.date.timeIntervalSince(startDate) / 3.6))
            Canvas { ctx, size in
                let maxR = min(size.width, size.height) * 0.22
                for (bi, b) in bursts.enumerated() {
                    let local = min(1.0, max(0.0, (t - b.2) / 0.45))
                    if local <= 0 || local >= 1 { continue }
                    let cx = size.width * b.0
                    let cy = size.height * b.1
                    let fade = max(0.0, 1.0 - local)
                    let ease = 1.0 - (1.0 - local) * (1.0 - local)
                    let sparks = 18
                    for s in 0..<sparks {
                        let angle = (Double(s) / Double(sparks)) * Double.pi * 2.0 + Double(bi) * 0.35
                        let speed = 0.65 + Double(s % 3) * 0.2
                        let dist = maxR * CGFloat(ease * speed)
                        let gravity = CGFloat(46.0 * local * local)
                        let px = cx + CGFloat(cos(angle)) * dist
                        let py = cy + CGFloat(sin(angle)) * dist + gravity
                        let trailDist = dist * 0.72
                        let tx = cx + CGFloat(cos(angle)) * trailDist
                        let ty = cy + CGFloat(sin(angle)) * trailDist + gravity * 0.6
                        let col = palette[(bi + s) % palette.count]
                        var line = Path()
                        line.move(to: CGPoint(x: tx, y: ty))
                        line.addLine(to: CGPoint(x: px, y: py))
                        ctx.stroke(line, with: .color(col.opacity(fade * 0.55)), lineWidth: 2.5)
                        let r = max(1.5, CGFloat(5.5 * fade))
                        ctx.fill(Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)), with: .color(col.opacity(fade)))
                    }
                    if local < 0.25 {
                        let flash = (1.0 - local / 0.25) * 0.5
                        let fr = maxR * 0.16 * CGFloat(local)
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - fr, y: cy - fr, width: fr * 2, height: fr * 2)), with: .color(Color.white.opacity(flash)))
                    }
                }
            }
        }
    }
}
