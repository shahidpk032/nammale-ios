import SwiftUI
import Combine
import UIKit

// =====================================================================================
// 3.0.0 Home, Categories, category pages and Search (port of Android ui/V300Home.kt)
// =====================================================================================

/// Events still to come: the admins' pinned ones first, then by date.
enum Upcoming300 {
    private static let ymd = Rx(#"^\d{4}-\d{2}-\d{2}"#)
    static func day(_ p: Post) -> String { ymd.find(p.xs("eventDate").trimmed)?[0] ?? "" }

    static func pick(_ posts: [Post], now: Int64 = nowMs()) -> [Post] {
        let today = UpcomingEventsLogic296.dubaiTodayYmd(nowMs: now)
        let open = posts.filter { p in
            guard p.cat == .events, p.status == "approved", !p.closed else { return false }
            guard p.noExpiry || p.expiresAt <= 0 || p.expiresAt > now else { return false }
            let d = day(p)
            return d.isEmpty || d >= today
        }
        let sorted = open.sorted { a, b in
            if a.pinnedHomeEvent != b.pinnedHomeEvent { return a.pinnedHomeEvent }
            let x = day(a).ifBlank("9999"), y = day(b).ifBlank("9999")
            return x != y ? x < y : a.createdAt > b.createdAt
        }
        return Array(sorted.prefix(10))
    }

    /// "25 Dec" from the date, or the text the organiser typed
    static func label(_ p: Post) -> String {
        let d = day(p)
        if d.isEmpty { return p.xs("eventDate").take(18) }
        let parts = d.components(separatedBy: "-")
        let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        guard parts.count == 3, let m = Int(parts[1]), let n = Int(parts[2]), (1...12).contains(m) else { return d }
        return "\(n) \(names[m - 1])"
    }
}

/// Photo of a post at any size; its category icon while there is no photo.
struct Thumb300: View {
    let p: Post
    var whole = false
    @State private var img: UIImage? = nil
    private var has: Bool { !p.photoUrl.isBlank || p.inlinePhoto }
    private var page: V3.Page { CarLogic.isCar(p) ? V3.page("cars") : pageOf(p.cat) }
    var body: some View {
        ZStack {
            Rectangle().fill(has ? Color.soft : page.color.opacity(0.55))
            if let i = img {
                if whole { Image(uiImage: i).resizable().scaledToFit() }
                else { Color.clear.overlay(Image(uiImage: i).resizable().scaledToFill()).clipped() }
            } else {
                NtIcon(page.key == "demise" ? "demise_dua" : page.icon, 44, white: !has)
            }
            if ClassifiedPhotos.countOf(p) > 1 {
                VStack { Spacer(); HStack { Spacer(); PhotoCountChip310(n: ClassifiedPhotos.countOf(p)) } }
            }
        }
        .task(id: PhotoStore.key(p)) { if has { img = await PhotoStore.load(p) } }
    }
}

private struct RateCell300: View {
    let title: String
    let value: String
    let change: Double
    let onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 2) {
                Text(title)
                    .font(.nt(size: 11.5))
                    .foregroundColor(Color(argb: 0xFFD9CCF6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                Text(value.ifBlank("--") + (change > 0 ? " ▲" : change < 0 ? " ▼" : ""))
                    .font(.head(14))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .padding(.horizontal, fit(4))
            .frame(maxWidth: .infinity, minHeight: fit(48))
            .contentShape(Rectangle())
        }.buttonStyle(PressStyle320())
    }
}

private struct RatesBar300: View {
    let rates: [String: Rate]
    let weatherCity: String
    let weatherTemp: String
    let onOpen: (String) -> Void
    let onWeather: () -> Void
    let onPlane: () -> Void

    private func num(_ r: Rate?, _ key: String) -> String {
        guard let r = r else { return "" }
        if let v = r.values[key] { return fmt2(v) }
        return r.value > 0 ? fmt2(r.value) : ""
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1, height: fit(28))
    }

    var body: some View {
        let inr = rates["inr"]
        let rupee: String = (inr?.value ?? 0) > 0 ? "₹" + fmt2(inr?.value ?? 0) : ""
        HStack(spacing: 0) {
            RateCell300(title: "Gold 22K", value: num(rates["gold"], "k22"), change: rates["gold"]?.change ?? 0) { onOpen("gold") }
            divider
            RateCell300(title: "Petrol 95", value: num(rates["petrol"], "special95"), change: rates["petrol"]?.change ?? 0) { onOpen("petrol") }
            divider
            RateCell300(title: "1 AED", value: rupee, change: inr?.change ?? 0) { onOpen("inr") }
                .simultaneousGesture(LongPressGesture(minimumDuration: 0.5).onEnded { _ in onPlane() })
            divider
            RateCell300(title: weatherCity, value: weatherTemp, change: 0, onClick: onWeather)
        }
        .padding(.vertical, fit(3))
        .padding(.horizontal, 2)
        .background(RoundedRectangle(cornerRadius: fit(16)).fill(Color.black.opacity(0.24)))
    }
}

/// Indigo header background with the curved violet ring arc accent from the 3.0.0 design.
private struct HomeHeaderBg300: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            LinearGradient(colors: [.heroTop, .heroBottom], startPoint: .top, endPoint: .bottom)
            Circle()
                .stroke(Color.violet.opacity(0.75), lineWidth: 56)
                .frame(width: fit(420), height: fit(420))
                .offset(x: 110, y: 12)
        }
        .clipped()
    }
}

/// Translucent dark-purple members & online pill for the indigo Home header.
private struct HomeMembersPillDark: View {
    @State private var members: Int? = OnlineCache295.members
    @State private var online: Int? = OnlineCache295.online
    @State private var homeShown = true
    @Environment(\.scenePhase) private var scenePhase

    private func f(_ n: Int?) -> String {
        guard let n = n else { return "–" }
        // 3.0.3: exact full counts up to 9999
        if n < 10_000 { return "\(n)" }
        if n < 1_000_000 { return "\(n / 1_000)K" }
        let tenthsM = n / 100_000
        return tenthsM % 10 == 0 ? "\(tenthsM / 10)M" : "\(tenthsM / 10).\(tenthsM % 10)M"
    }

    @State private var showOnline = false

    var body: some View {
        Button { showOnline = true } label: {
            HStack(spacing: fit(5)) {
                Circle().fill(Color(argb: 0xFF5CE1A8)).frame(width: fit(7), height: fit(7))
                Text("\(f(members)) · \(f(online.map { max($0, 1) })) online")
                    .font(.nt(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, fit(10))
            .frame(height: fit(30))
            .background(Capsule().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(PressStyle320())
        .sheet(isPresented: $showOnline, onDismiss: { online = OnlineCache295.online }) { OnlineMembersSheet303() }
        .onReceive(NotificationCenter.default.publisher(for: OnlineCache295.sheetUpdated)) { _ in
            online = OnlineCache295.online
        }
        .onAppear { homeShown = true }
        .onDisappear { homeShown = false }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                if homeShown {
                    await Graph.community.ping()
                    if let m = await Graph.community.membersCount() { members = m; OnlineCache295.members = m }
                    let sheetRevision = OnlineCache295.sheetRevision
                    if let o = await Graph.community.onlineCount(), sheetRevision == OnlineCache295.sheetRevision { let c = max(o, 1); online = c; OnlineCache295.online = c }
                }
                try? await Task.sleep(nanoseconds: 180_000_000_000)
            }
        }
    }
}

/// Translucent dark-purple badges count pill for the indigo Home header.
private struct HomeBadgesPillDark: View {
    let uid: String
    @State private var count = 0
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: fit(4)) {
                Image(systemName: "rosette")
                    .font(.system(size: fit(12.5), weight: .semibold))
                    .foregroundColor(Color(argb: V3.yellow))
                Text("\(count)")
                    .font(.nt(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, fit(10))
            .frame(height: fit(30))
            .background(Capsule().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(PressStyle320())
        .accessibilityLabel("\(count) badges")
        .task(id: uid) {
            if !uid.isEmpty {
                count = await Graph.community.badgesOf(uid).filter { $0 != .creator }.count + (FirstMember.isFirst(uid) ? 1 : 0)
            }
        }
        .sheet(isPresented: $open) { AchievementsSheet(uid: uid, name: "My") }
    }
}

/// Dark-theme circular avatar + yellow profile progress ring for the indigo Home header.
private struct HomeAvatarRing300: View {
    let initial: String
    let pct: Int
    let onTap: () -> Void
    @State private var shown: Double = 0

    var body: some View {
        Button(action: onTap) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.22), lineWidth: 3).frame(width: fit(34), height: fit(34))
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(Color(argb: V3.yellow), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: fit(34), height: fit(34))
                Circle().fill(Color.indigo).frame(width: fit(29), height: fit(29))
                Text(initial.ifBlank("M"))
                    .font(.head(14))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .frame(width: fit(36), height: fit(36))
            .contentShape(Circle())
        }
        .buttonStyle(PressStyle320())
        .accessibilityLabel(pct >= 100 ? "Profile complete" : "Profile \(pct)% done")
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { shown = Double(min(max(pct, 0), 100)) / 100 } }
        .onChange(of: pct) { v in withAnimation(.easeOut(duration: 0.6)) { shown = Double(min(max(v, 0), 100)) / 100 } }
    }
}

/// Curved-ring indigo header: white logo + bell + avatar ring, greeting, translucent info pills, next prayer with countdown, and 4-column rates + weather bar.
private struct HomeTop300: View {
    let rates: [String: Rate]
    let welcome: String?
    let eventDay: Bool
    let onPlace: () -> Void
    let onPlane: () -> Void
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @Environment(\.openDrawer310) private var openDrawer
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var egg = LogoEgg.shared
    @State private var weather: Weather.Report? = Weather.cached()

    private var first: String { (session.state.user?.fullName ?? "").trimmed.components(separatedBy: " ").first ?? "" }
    private var initial: String { String(first.prefix(1)).uppercased() }
    private var cityLabel: String { loc.place.name.ifBlank(emirateName(session.state.user?.emirate).ifBlank("Dubai")) }
    private var weatherTemp: String { weather.map { "\(Int($0.temp.rounded()))°C" } ?? "--°C" }

    private func countdown(to hour: Double, now: Date = Date()) -> String {
        let c = Prayer.dubaiCalendar.dateComponents([.hour, .minute], from: now)
        let cur = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        var diff = Prayer.minuteOf(hour) - cur
        if diff <= 0 { diff += 1440 }
        let h = diff / 60, m = diff % 60
        if h > 0 && m > 0 { return "in \(h) h \(m) min" }
        if h > 0 { return "in \(h) h" }
        return "in \(m) min"
    }

    var body: some View {
        let next = Prayer.next(lat: loc.place.lat, lng: loc.place.lng)
        // 3.0.8 Build 77: evenly balanced Apple-style vertical rhythm inside Home purple header
        VStack(alignment: .leading, spacing: 0) {
            // Top bar: compact glass menu button + white logo + glass bell + avatar progress ring
            HStack(alignment: .center, spacing: fit(6)) {
                Button(action: openDrawer) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: fit(18), weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: fit(40), height: fit(40))
                        .heroGlassCircle(level: .base)
                        .contentShape(Circle())
                }
                .buttonStyle(PressStyle320())
                .accessibilityLabel("Open the menu")
                VStack(alignment: .leading, spacing: fit(1)) {
                    Image("LogoWhite")
                        .resizable()
                        .scaledToFit()
                        .frame(height: fit(28))
                        .accessibilityLabel(S.appName)
                        .opacity(egg.active ? 0 : 1)
                        .background(
                            GeometryReader { g in
                                Color.clear
                                    .onAppear { egg.origin = g.frame(in: .global) }
                                    .onChange(of: g.frame(in: .global)) { f in egg.origin = f }
                            }
                        )
                        .onTapGesture { egg.open(fireworks: eventDay) }
                    Text("An initiative by FCB Dubai")
                        .font(.nt(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .center, spacing: fit(6)) {
                    Button { nav.go(.find) } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: fit(17), weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: fit(36), height: fit(36))
                            .background(Circle().fill(Color.white.opacity(0.16)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle320())
                    .accessibilityLabel("Search")
                    Button { nav.go(.notifications) } label: {
                        Image(systemName: "bell")
                            .font(.system(size: fit(17), weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: fit(36), height: fit(36))
                            .background(Circle().fill(Color.white.opacity(0.16)))
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressStyle320())
                    .accessibilityLabel("Notification settings")
                    HomeAvatarRing300(initial: initial, pct: session.state.user?.profilePercent ?? 0) { nav.go(.profile) }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, fit(16))
            .padding(.bottom, fit(10))

            // Greeting
            VStack(alignment: .leading, spacing: 2) {
                Text("Assalamu Alaikum" + (first.isBlank ? "" : ", " + first))
                    .font(.head(16))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                if let w = welcome, !w.isBlank {
                    Text(w).font(.nt(size: 12)).foregroundColor(.onDark).lineLimit(1)
                }
            }
            .padding(.horizontal, fit(16))
            .padding(.bottom, fit(8))

            // Translucent purple info pills in ONE clean row
            HStack(spacing: fit(6)) {
                Button(action: onPlace) {
                    HStack(spacing: fit(4)) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: fit(12), weight: .semibold))
                            .foregroundColor(.white.opacity(0.9))
                        Text(cityLabel)
                            .font(.nt(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, fit(10))
                    .frame(height: fit(30))
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .buttonStyle(PressStyle320())
                HomeMembersPillDark()
                HomeBadgesPillDark(uid: session.state.user?.uid ?? "")
                Spacer(minLength: 0)
            }
            .padding(.horizontal, fit(16))
            .padding(.bottom, fit(10))

            // 3.1.0: One glass panel — next prayer + My Tharavadu pill on top, 4 daily figures in darker inlay below
            VStack(spacing: fit(8)) {
                // 3.0.4: the next prayer in one line instead of two
                HStack(spacing: fit(8)) {
                    Button { nav.tab(.prayer) } label: {
                        HStack(spacing: fit(8)) {
                            Image("ntd_mosque")
                                .resizable()
                                .scaledToFit()
                                .frame(width: fit(24), height: fit(24))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 0) {
                                HStack(spacing: fit(4)) {
                                    Text(next.0).font(.nt(size: 12, weight: .semibold)).foregroundColor(.white).lineLimit(1).fixedSize()
                                    Text(countdown(to: next.1)).font(.nt(size: 12)).foregroundColor(prayerTint(next.0)).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                Text(Prayer.hm(next.1)).font(.head(20)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle320())
                    HomeTharavaduPillDark { nav.go(.tharavadu) }
                }
                .frame(minHeight: fit(44))

                RatesBar300(
                    rates: rates,
                    weatherCity: cityLabel,
                    weatherTemp: weatherTemp,
                    onOpen: { nav.go(.rate($0)) },
                    onWeather: { nav.go(.weather) },
                    onPlane: onPlane
                )
                .heroInlay(cornerRadius: Corner.item)
            }
            .padding(fit(12))
            .heroGlass(cornerRadius: Corner.card, level: .float)
            .padding(.horizontal, fit(16))
        }
        .padding(.top, fit(4))
        .padding(.bottom, fit(28))
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(OpeningRise320())
        .background(HeroLightBackground(nextPrayer: next.0).ignoresSafeArea(edges: .top))
        .background(HomePopupsHost())
        .task(id: loc.place.code + String(loc.place.lat)) {
            if let c = Weather.cached() { weather = c }
            if let r = await Weather.load() { weather = r }
        }
    }
}

struct HomeScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm = FeedModel(cats: [], limit: 200, withRates: true)   // sorted by newest on the device
    @ObservedObject private var loc = Loc.shared
    @ObservedObject private var feed300 = Feed300.shared
    @ObservedObject private var announcements = AnnouncementFeed.shared
    @ObservedObject private var polls = PollFeed.shared
    @StateObject private var snaps = SnapTracker()
    @StateObject private var needs = LiveList<VolunteerNeed>(Graph.volunteer.needsQuery, map: VolunteerRepo.map)
    @StateObject private var gov = GovCacheList()
    @StateObject private var funInbox = FunInbox()
    @StateObject private var extraFeed = HomeFeedSources()
    @StateObject private var top = LiveDoc<TopPick>(Graph.db.document("weeklyTop/live")) { TopPick.from($0.data()) }
    @State private var choosePlace = false
    @State private var showPlane = false
    @State private var welcome: String? = nil
    @State private var keys: [String] = Home300.load()
    /// Home Important: re-checked every minute so a post leaves the section when its 24 hours end
    @State private var importantNow: Int64 = nowMs()
    private let importantTick = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    private var screenW: CGFloat { Fit320.width }   // width of the design; fit() turns it into this iPhone
    private var eventCardW: CGFloat { fit(min(max(screenW - 56, 286), 328)) }
    private var todayCardW: CGFloat { fit(min(max(screenW - 56, 286), 312)) }
    private var feedCardW: CGFloat { fit(min(max(screenW - 56, 276), 312)) }   // 3.0.8: clean full horizontal card width with zero clipping

    var body: some View {
        ZStack {
            VStack(spacing: 0) { Color.heroTop; Color.pageBg }.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    HomeTop300(
                        rates: vm.rates,
                        welcome: welcome,
                        eventDay: UpcomingEventsLogic296.isEventDayToday(posts: vm.posts),
                        onPlace: { choosePlace = true },
                        onPlane: { showPlane = true }
                    )
                    VStack(alignment: .leading, spacing: fit(4)) {
                        categoriesGrid.padding(.horizontal, fit(16))   // 3.0.5: top header Search button; Categories sit right at the top
                        banners.padding(.horizontal, fit(16))
                        importantSection
                        upcoming
                        latest
                        today
                        // 3.0.3: Daily 60-Second Challenge sits directly below Community today (below Latest posts when Community today is hidden)
                        DailyQuizHomeCard303 { nav.go(.dailyQuiz) }.padding(.horizontal, fit(16)).padding(.vertical, fit(4))
                    }
                    .padding(.top, fit(10))
                    .padding(.bottom, 72 + NavConst310.navClear)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onReceive(importantTick) { _ in importantNow = nowMs() }
                    .pageLight()
                    .clipShape(TopRound300(radius: Corner.hero))
                    .padding(.top, -28)
                }
            }
        }
        .refreshable {
            await extraFeed.refresh()
            let sheetRevision = OnlineCache295.sheetRevision
            if let o = await Graph.community.onlineCount(), sheetRevision == OnlineCache295.sheetRevision { OnlineCache295.online = max(o, 1) }
        }
        // 3.0.3: no .clipped() here — it clipped the hero/page backgrounds at the safe-area edges.
        // Horizontal card rows are already clipped by their own ScrollViews.
        .fab(Route.create(cat: nil, share: false, edit: nil))
        .placeChooser(isPresented: $choosePlace)
        .onAppear(perform: appeared)
        .onDisappear { extraFeed.stopPodcasts() }
        .task { await AdsConfig305.shared.refresh(); await extraFeed.refresh(); Task { await OffHomeNudge294.maybeNotify() } }
        .task(id: vm.posts != nil) { if let ps = vm.posts, welcome == nil { welcome = await WelcomeBack.line(posts: ps) } }
        .task(id: stamp) { share() }
        .onReceive(vm.$posts) { ps in snaps.update(ps, cats: nil); if let ids = ps?.prefix(30).map({ $0.id }), !ids.isEmpty { Task { await SeenBy308.shared.prefetch(ids: ids) } } }
    }

    /// Changes when any source of the unread counts changes.
    private var stamp: String {
        let newest: Int64 = (vm.posts ?? []).map { max($0.approvedAt, $0.editedAt, $0.createdAt) }.max() ?? 0
        return "\((vm.posts ?? []).count)_\(newest)_\(needs.items.count)_\(gov.items.count)_\(extraFeed.pods.count)_\(funInbox.count)"
    }

    private func share() {
        Feed300.shared.set(posts: vm.posts ?? [], volunteer: needs.items.map { $0.createdAt }, govt: gov.items.map { $0.publishedAt },
                           podcast: extraFeed.pods.map { $0.createdAt }, fun: funInbox.count)
    }

    private func appeared() {
        keys = Home300.load()
        share()
        extraFeed.startPodcasts()
        announcements.start(); polls.start()
    }

    // ---------------------------------------------------------------- search bar
    private var searchBar: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            Button { nav.go(.find) } label: {
                HStack(spacing: fit(10)) {
                    Image(systemName: "magnifyingglass").font(.system(size: fit(16), weight: .semibold)).foregroundColor(.brandText)
                    Text("Search pages, posts or ask").font(.nt(size: 14.5)).foregroundColor(.muted).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, fit(20))
                .frame(height: fit(48))
                .glassCapsule(level: .float)
                .contentShape(Capsule())
            }.buttonStyle(PressStyle320())
        }
    }

    private var banners: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            if showPlane { DxbToCcjPlaneBanner { showPlane = false } }
            RamadanHomeCard { nav.go(.ramadan) }
        }
    }

    // ---------------------------------------------------------------- categories (3.0.8: compact 6-icon 3x2 grid, all 9 via See all / Edit)
    private var categoriesGrid: some View {
        let top6 = Array(keys.prefix(6)).map { V3.page($0) }
        return VStack(alignment: .leading, spacing: fit(10)) {
            HStack(spacing: fit(10)) {
                Text("Categories").font(.head(17)).foregroundColor(.brandText).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("See all") { nav.tab(.categories) }
                    .font(.nt(size: 13.5, weight: .semibold)).foregroundColor(.accentText)
                    .buttonStyle(.plain)
                Text("·").font(.nt(size: 13)).foregroundColor(.muted)
                Button("Edit") { nav.go(.categoriesEdit) }
                    .font(.nt(size: 13.5, weight: .semibold)).foregroundColor(.accentText)
                    .buttonStyle(.plain)
            }
            .padding(.top, fit(4))
            TileGrid300(pages: top6, per: 3, gap: fit(10)) { p in
                let locked = p.key == "ladies" && !Access.canSeeLadies()
                Tile300(page: p, count: locked ? 0 : feed300.count(p.key), locked: locked, compact: true) { opened300(p); nav.go(p.route) }
            }
        }
        .padding(.bottom, fit(6))
    }

    // ---------------------------------------------------------------- Important (25 Dec 2026)
    /// Important-marked Help, Blood and Demise posts, shown above Upcoming events for 24 hours.
    private var importantPosts: [Post] {
        let list = (vm.posts ?? []).filter { !Moderation.hidden($0) && HomeAllowlist290.allowedOnHome($0) }
        return HomeImportant.activeList(list, now: importantNow)
    }

    @ViewBuilder private var importantSection: some View {
        let items = importantPosts
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: fit(8)) {
                    Circle().fill(Color(argb: 0xFFE58A86)).frame(width: fit(10), height: fit(10))
                    Text("Important").font(.head(17)).foregroundColor(.brandText).accessibilityAddTraits(.isHeader)
                }
                HStack(spacing: fit(4)) {
                    Image(systemName: "clock").font(.system(size: fit(11))).foregroundColor(.muted)
                    Text("Shown here for 24 hours only").font(.nt(size: 12)).foregroundColor(.muted)
                }.padding(.leading, fit(18))
            }
            .padding(.horizontal, fit(16))
            .padding(.top, fit(6))
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: fit(12)) {
                    ForEach(items) { p in
                        ImportantTile300(p: p, cardWidth: fit(items.count == 1 ? screenW - 32 : min(max(screenW - 64, 270), 320))) {
                            ReadPosts.shared.mark(p.id); nav.go(.post(p.id))
                        }
                    }
                }.padding(.horizontal, fit(16))
            }
        }
    }

    // ---------------------------------------------------------------- events
    @ViewBuilder private var upcoming: some View {
        let events = Upcoming300.pick((vm.posts ?? []).filter { !Moderation.hidden($0) })
        if !events.isEmpty {
            AutoHead304(title: "Upcoming events", action: "See all", canMove: events.count > 1) { nav.go(.cat("events")) }.padding(.horizontal, fit(16))
            AutoRow304(name: "a_events", ids: events.map { $0.id }, itemWidth: eventCardW, gap: fit(12)) {
                LazyHStack(spacing: fit(12)) {
                    ForEach(events) { e in EventTile300(p: e, cardWidth: eventCardW) { nav.go(.post(e.id)) } }
                }.padding(.horizontal, fit(16))
            }
            .frame(height: fit(136))   // 3.0.8: tight height around compact 130pt EventTile300 (zero blank gap)
        }
    }

    // ---------------------------------------------------------------- announcement, polls, top member
    private var topPick: TopPick? {
        guard let t = top.value, t.status == "live", Date().timeIntervalSince(t.publishedAt ?? Date()) < 2 * 86400 else { return nil }
        return t
    }

    @ViewBuilder private var today: some View {
        let t = topPick
        if t != nil || announcements.pinned != nil || !polls.pinned.isEmpty || !polls.ended.isEmpty {
            SectionHead("Community today").padding(.horizontal, fit(16))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: fit(12)) {
                    if let m = t { TopMemberCard300(t: m).frame(width: todayCardW) }
                    ForEach(polls.pinned) { pl in PollCard(p: pl, now: polls.now, pinned: true, compact: true).frame(width: todayCardW) }
                    if let a = announcements.pinned { AnnouncementCard(a: a, compact: true).frame(width: todayCardW) }
                    ForEach(polls.ended) { pl in PollCard(p: pl, now: polls.now, pinned: false, compact: true).frame(width: todayCardW) }
                }.padding(.horizontal, fit(16)).padding(.vertical, 1)
            }
        }
    }

    // ---------------------------------------------------------------- latest posts
    private var rows: [HomeFeedRow]? {
        guard let ps = vm.posts else { return nil }
        // posts active in Important are left out of Latest posts (they stay in their category listing)
        let list = HomeImportant.latest(ps.filter { !Moderation.hidden($0) && HomeAllowlist290.allowedOnHome($0) }, now: importantNow)
        let all = HomeFeedLogic.merge([list.map { HomeFeedLogic.post($0) }, HomeFeedLogic.podcasts(extraFeed.pods), HomeFeedLogic.volunteer(needs.items)])
        return Array(all.prefix(15))
    }

    @ViewBuilder private var latest: some View {
        AutoHead304(title: "Latest posts", action: "View all", canMove: !(rows ?? []).isEmpty) { nav.go(.cat("all")) }.padding(.horizontal, fit(16))
        let gone = snaps.snaps.filter { HomeAllowlist290.allowedOnHome($0) }
        if let feed = rows {
            if feed.isEmpty && gone.isEmpty {
                Empty("No posts yet. Tap Post to share something with the community.").padding(.horizontal, fit(16))
            } else {
                AutoRow304(name: "b_latest", ids: gone.map { $0.id } + feed.map { $0.id }, itemWidth: feedCardW, gap: fit(12)) {
                    LazyHStack(alignment: .top, spacing: fit(12)) {
                        ForEach(gone) { p in SnapItem(p: p, compact: true) { snaps.remove(p.id) }.frame(width: fit(min(screenW - 56, 286))) }
                        ForEach(feed) { r in FeedTile300(r: r, cardWidth: feedCardW) { ReadPosts.shared.mark(r.key); nav.go(r.route) } }
                        allTile
                    }.padding(.horizontal, fit(16))
                }
                .frame(height: fit(126))   // 3.0.8: tight height around compact 120pt FeedTile300 (zero blank gap above Knowledge Challenge)
            }
        } else {
            ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(20))
        }
    }

    private var allTile: some View {
        Button { nav.go(.cat("all")) } label: {
            VStack(spacing: fit(8)) {
                NtIcon("bulk", 38)
                Text("View all posts").font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.brandText)
            }
            .frame(width: fit(136), height: fit(120)).background(RoundedRectangle(cornerRadius: Corner.card).fill(Color.soft))
        }.buttonStyle(PressStyle320())
    }
}

/// White sheet with rounded top corners.
struct TopRound300: Shape {
    var radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: r, byRoundingCorners: [.topLeft, .topRight], cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

/// Upcoming event: its card on the left, always shown whole; date, title and place beside it.
private struct EventTile300: View {
    let p: Post
    let cardWidth: CGFloat
    let onOpen: () -> Void
    var body: some View {
        let d = p.eventDisplayDate(Upcoming300.label(p))
        let note = p.eventDateNote()
        let place = note.isEmpty ? p.xs("venue").ifBlank(emirateName(p.emirate)) : note
        let tall: CGFloat = fit(130)
        Button(action: onOpen) {
            HStack(spacing: fit(12)) {
                VStack(alignment: .leading, spacing: fit(4)) {
                    HStack(spacing: fit(6)) {
                        if !d.isBlank { TagChip(d, bg: Color(argb: V3.yellow)) }
                        if p.organizedByFcb {
                            Image("FcbDubaiLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(height: fit(18))
                        }
                    }
                    Text(p.title).font(.head(15)).foregroundColor(.ink).lineLimit(2).minimumScaleFactor(0.88)
                    if !place.isBlank { Text(place).font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1) }
                    Spacer(minLength: 0)
                    Text("Open").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText).lineLimit(1)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Thumb300(p: p, whole: true)
                    .frame(width: fit(94), height: tall - fit(24))
                    .clipShape(RoundedRectangle(cornerRadius: fit(14)))
            }
            .padding(fit(12))
            .frame(width: cardWidth, height: tall)
            .glass()
        }.buttonStyle(PressStyle320())
    }
}

/// 3.0.7: Compact horizontal Latest post card (details first on left, picture/icon on right).
private struct FeedTile300: View {
    let r: HomeFeedRow
    let cardWidth: CGFloat
    let onOpen: () -> Void
    var body: some View {
        ReadStateCard(postId: r.post?.id ?? r.key) {
            Button(action: onOpen) { card }.buttonStyle(PressStyle320())
        }
        .frame(width: cardWidth)
    }

    private var facts: String { r.post.map { postFacts($0) } ?? "" }
    private var label: String { r.post.map { CarLogic.isCar($0) } == true ? "Cars" : r.label }

    @ObservedObject private var seen308 = SeenBy308.shared

    private var card: some View {
        let tall: CGFloat = fit(120)
        let seenN = r.post.map { seen308.count(for: $0.id, baseline: $0.views) } ?? 0
        return HStack(alignment: .center, spacing: fit(10)) {
            VStack(alignment: .leading, spacing: fit(4)) {
                HStack(spacing: fit(6)) {
                    TagChip(label)
                    if let p = r.post, p.isUrgent { UrgentBadge(p: p) }
                }
                Text(r.title)
                    .font(.nt(size: 14, weight: .bold))
                    .foregroundColor(.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if !facts.isBlank {
                    Text(facts)
                        .font(.nt(size: 11.5))
                        .foregroundColor(.accentText)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: fit(8)) {
                    Text(timeAgo(r.at)).font(.nt(size: 11)).foregroundColor(.muted).lineLimit(1)
                    if seenN > 0 {
                        Text("· Seen by \(seenN)").font(.nt(size: 11)).foregroundColor(.muted).lineLimit(1)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()

            Group {
                if let p = r.post {
                    Thumb300(p: p, whole: p.cat == .events)
                } else {
                    ZStack {
                        r.tint.color.opacity(0.22)
                        NtIcon(V3.byRoute(r.route)?.icon ?? "podcast", 36, white: false)
                    }
                }
            }
            .frame(width: fit(82), height: fit(82))
            .clipShape(RoundedRectangle(cornerRadius: fit(12)))
        }
        .padding(.horizontal, fit(12))
        .padding(.vertical, fit(10))
        .frame(width: cardWidth, height: tall)
        .clipped()
        .glass()
    }
}

struct TopMemberCard300: View {
    let t: TopPick
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "trophy")
                .font(.system(size: fit(32)))
                .foregroundColor(Color.indigo.opacity(0.10))
                .padding(.top, fit(10)).padding(.trailing, fit(12))
            VStack(alignment: .leading, spacing: fit(5)) {
                HStack(spacing: fit(6)) {
                    TagChip("Top Member", bg: .cardBg, fg: .brandText)
                    Text("This week").font(.nt(size: 11.5, weight: .semibold)).foregroundColor(Color.brandText.opacity(0.75))
                    Spacer(minLength: 28)
                }
                NameWithBadge(prefix: "", name: t.name, uid: t.uid, size: 15.5)
                Text(t.reason)
                    .font(.nt(size: 12.5))
                    .foregroundColor(.ink.opacity(0.88))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, fit(13)).padding(.vertical, fit(11))
            .frame(maxWidth: .infinity, minHeight: fit(112), alignment: .topLeading)
        }
        .background(RoundedRectangle(cornerRadius: Corner.card).fill(Color(argb: V3.yellow).opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(Color.indigo.opacity(0.10), lineWidth: 1))
    }
}

// =====================================================================================
// Categories tab: the 9 categories, the pages used most, and Edit (choose the 9 on Home)
// =====================================================================================
struct CategoriesScreen300: View {
    /// true = opened from "Edit" on Home
    var editing = false
    @EnvironmentObject var nav: Nav
    @ObservedObject private var feed = Feed300.shared
    @State private var edit = false
    @State private var started = false
    @State private var q = ""
    @State private var searchOpen = false
    @State private var keys: [String] = Home300.load()

    private func open(_ p: V3.Page) { opened300(p); nav.go(p.route) }

    private func done() {
        if !edit { edit = true; return }
        guard keys.count == HomeTiles300.count else { Toast.show("Choose exactly 9 pages. You have \(keys.count)."); return }
        Home300.save(keys)
        if editing { nav.back() } else { edit = false }
    }
    private func flip(_ k: String) {
        if let i = keys.firstIndex(of: k) { keys.remove(at: i) }
        else if keys.count < HomeTiles300.count { keys.append(k) }
        else { Toast.show("Home has 9 places. Remove one first.") }
    }

    var body: some View {
        Screen(edit ? "Edit Home" : "Categories", onBack: editing ? { nav.back() } : nil,
               subtitle: edit ? "Choose 9 for Home (\(keys.count) of 9)" : "Everything in 9 categories",
               showGlobalSearch: false,
               actions: {
                   HStack(spacing: fit(8)) {
                       HeaderSearchLensButton308(isOpen: $searchOpen, query: $q)
                       Pill(text: edit ? "Done" : "Edit Home", filled: edit) { done() }
                   }
               }) {
            ExpandableSearchBar308(placeholder: "Search: ride, tailor, room…", text: $q, isOpen: $searchOpen)
            if !q.isBlank { results } else if edit { chooser } else { overview }
        }
        .fab(Route?.none)
        .onAppear { if !started { started = true; edit = editing } }
    }

    @ViewBuilder private var results: some View {
        let hits = V3.find(q, max: 12)
        if hits.isEmpty { Empty("No page matches. Try the search on Home, it also looks inside posts.") }
        else { TileGrid300(pages: hits, per: 3) { p in Tile300(page: p, count: feed.count(p.key)) { open(p) } } }
    }

    @ViewBuilder private var chooser: some View {
        SecondaryButton("Reset Home to the 9 categories") { Home300.reset(); keys = Home300.load() }
        SectionHead("Categories")
        TileGrid300(pages: V3.home.map { V3.page($0) }, per: 3) { p in Tile300(page: p, pin: keys.contains(p.key)) { flip(p.key) } }
        ForEach(V3.home.filter { !V3.children($0).isEmpty }, id: \.self) { g in
            SectionHead(V3.page(g).label)
            TileGrid300(pages: V3.children(g), per: 4) { p in Tile300(page: p, pin: keys.contains(p.key)) { flip(p.key) } }
        }
    }

    @ViewBuilder private var overview: some View {
        // 3.0.8: Symmetrical 3x3 compact pastel grid fitting all 9 categories on one screen with NOTHING below
        let all = V3.home.map { V3.page($0) }
        let cols = [
            GridItem(.flexible(), spacing: fit(9), alignment: .top),
            GridItem(.flexible(), spacing: fit(9), alignment: .top),
            GridItem(.flexible(), spacing: fit(9), alignment: .top),
        ]
        LazyVGrid(columns: cols, spacing: fit(9)) {
            ForEach(all) { p in card(p) }
        }
    }

    private func inside(_ p: V3.Page) -> String {
        switch p.key {
        case "g_news": return "News, Events, Demise & UAE Govt"
        case "g_help": return "Help, Blood, Volunteer & Picks"
        case "classifieds": return "Cars, Rooms, Rides, Hajj & Freebies"
        case "jobs": return "Openings, Seekers & CV Maker"
        case "g_uae": return "Market, Weather, Travel & Flights"
        case "g_faith": return "Quran, Hadith, Duas, Zakat & Tips"
        case "g_ourt": return "Heritage, Diaries, Podcast & Roots"
        case "g_fun": return "Games, Fitness, Sports & Tools"
        case "ladies": return "Safe space for sisters & discounts"
        default:
            let kids = V3.children(p.key)
            return kids.isEmpty ? p.sub : kids.prefix(3).map { $0.label }.joined(separator: ", ")
        }
    }

    private func card(_ p: V3.Page) -> some View {
        let locked = p.key == "ladies" && !Access.canSeeLadies()
        return Button { open(p) } label: {
            VStack(alignment: .leading, spacing: fit(5)) {
                NtIcon(p.icon, 38, white: true)
                Text(p.label)
                    .font(.head(14))
                    .foregroundColor(.brandText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.84)
                    .padding(.top, fit(4))
                Text(inside(p))
                    .font(.nt(size: 11.5))
                    .foregroundColor(Color(argb: 0xFF3A2A66))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(fit(12))
            .frame(maxWidth: .infinity, minHeight: fit(166), alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: fit(20)).fill(p.color.opacity(0.45)))
            .overlay(alignment: .topTrailing) { UnreadBadge(n: locked ? 0 : feed.count(p.key)).padding(fit(9)) }
        }.buttonStyle(PressStyle320())
    }
}

// =====================================================================================
// A category page: its pages as a list, then the latest posts from them
// =====================================================================================
/// 3.0.8: Unified compact inline search bar (reused across Categories tab and all 9 Category hubs).
struct InlineSearchBar308: View {
    let placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: fit(8)) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: fit(14), weight: .semibold))
                .foregroundColor(.muted)
            TextField(placeholder, text: $text)
                .font(.nt(size: 14))
                .foregroundColor(.ink)
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: fit(15)))
                        .foregroundColor(.muted)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, fit(14))
        .frame(height: fit(42))
        .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.cardBg))
        .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color.line, lineWidth: 1))
    }
}

/// 3.0.8: Single-row horizontally scrollable sub-category/tool icon strip (scroll-safe Button tiles).
struct HorizontalIconStrip308: View {
    let pages: [V3.Page]
    let onOpen: (V3.Page) -> Void
    @ObservedObject private var feed = Feed300.shared

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: fit(10)) {
                ForEach(pages) { p in
                    let n = feed.unread[p.tab ?? ""] ?? 0
                    Button { onOpen(p) } label: {
                        VStack(spacing: fit(5)) {
                            ZStack(alignment: .topTrailing) {
                                RoundedRectangle(cornerRadius: fit(16))
                                    .fill(p.color.opacity(0.45))
                                    .frame(width: fit(52), height: fit(52))
                                    .overlay(NtIcon(p.key == "demise" ? "demise_dua" : p.icon, 28, white: true))
                                if n > 0 { UnreadBadge(n: n).offset(x: 4, y: -4) }
                            }
                            Text(p.label)
                                .font(.nt(size: 11.5, weight: .semibold))
                                .foregroundColor(.brandText)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.82)
                                .frame(width: fit(66))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressStyle320())
                }
            }
            .padding(.vertical, fit(2))
        }
    }
}

/// 3.0.8: Unified compact Category Hub used by ALL category groups (including Faith & Knowledge):
/// Sleek colored header, single-row horizontally scrollable icon strip, inline search + filter pills, and live posts/tips directly below.
struct GroupScreen300: View {
    let routeKey: String
    @EnvironmentObject var nav: Nav
    @ObservedObject private var feed = Feed300.shared
    @State private var query = ""
    @State private var searchOpen = false
    @State private var selectedFilter = "All"

    private func defaultCreateCat(for groupKey: String) -> String? {
        switch groupKey {
        case "g_news": return Cat.news.rawValue
        case "g_help": return Cat.help.rawValue
        case "g_uae": return Cat.carry.rawValue
        case "g_faith": return Cat.innovation.rawValue
        case "g_fun": return Cat.gems.rawValue
        default: return nil
        }
    }

    var body: some View {
        let page = V3.page(V3.groupKey(routeKey))
        let pages = V3.children(page.key)
        let filterPages = pages.filter { $0.tab != nil }
        let filterOptions = ["All"] + filterPages.map { $0.label }
        let items = filteredPosts(pages: pages, filterPages: filterPages)
        let createCat = defaultCreateCat(for: page.key)

        Screen(page.label, onBack: { nav.back() }, subtitle: page.sub, showGlobalSearch: false, actions: {
            HeaderSearchLensButton308(isOpen: $searchOpen, query: $query)
        }) {
            VStack(alignment: .leading, spacing: fit(10)) {
                HorizontalIconStrip308(pages: pages) { p in opened300(p); nav.go(p.route) }
                ExpandableSearchBar308(placeholder: "Search in \(page.label)…", text: $query, isOpen: $searchOpen)
                if filterOptions.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: fit(7)) {
                            ForEach(filterOptions, id: \.self) { opt in
                                let on = opt == selectedFilter
                                Button { selectedFilter = opt } label: {
                                    Text(opt)
                                        .font(.nt(size: 12.5, weight: .semibold))
                                        .foregroundColor(on ? .white : .brandText)
                                        .padding(.horizontal, fit(12))
                                        .padding(.vertical, fit(6))
                                        .background(on ? Color.indigo : Color.lavenderChip)
                                        .clipShape(Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if page.key == "g_faith" && query.isBlank && selectedFilter == "All" {
                    DailyReflectionCard302()
                }
                if items.isEmpty {
                    Empty(query.isBlank ? "Tap any icon above or + Post to share with the community." : "No posts match your search.")
                } else {
                    ForEach(items) { p in
                        PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) }, onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) })
                    }
                }
            }
        }
        .fab(createCat.map { Route.create(cat: $0, share: false, edit: nil) })
        .task(id: items.count) {
            let ids = items.prefix(40).map { $0.id }
            if !ids.isEmpty { await SeenBy308.shared.prefetch(ids: ids) }
        }
    }

    private func filteredPosts(pages: [V3.Page], filterPages: [V3.Page]) -> [Post] {
        let tabs: Set<String>
        if selectedFilter != "All", let chosen = filterPages.first(where: { $0.label == selectedFilter }), let t = chosen.tab {
            tabs = [t]
        } else {
            var set = Set(pages.compactMap { $0.tab })
            if V3.groupKey(routeKey) == "g_faith" { set.insert(Tabs.innovation.key) }
            tabs = set
        }
        let q = query.trimmed
        let hits = feed.posts.filter { p in
            p.status == "approved" && !Moderation.hidden(p) && p.cat != .committee && tabs.contains(Tabs.forCat(p.cat).key)
            && (q.isEmpty || p.title.localizedCaseInsensitiveContains(q) || p.description.localizedCaseInsensitiveContains(q) || p.area.localizedCaseInsensitiveContains(q))
        }
        return Array(hits.prefix(30))
    }
}

struct PageRows300: View {
    let pages: [V3.Page]
    let onOpen: (V3.Page) -> Void
    @ObservedObject private var feed = Feed300.shared
    var body: some View {
        RowList {
            ForEach(pages) { p in
                let n = feed.unread[p.tab ?? ""] ?? 0
                ListRow(p.icon, p.label, p.sub, tag: n > 0 ? "\(n) new" : nil, last: p.key == pages.last?.key) { onOpen(p) }
            }
        }
    }
}

// =====================================================================================
// One search for the whole app: pages, posts, supermarket items, and Ask AI
// =====================================================================================
struct FindScreen300: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var feed = Feed300.shared
    @State private var q = ""

    var body: some View {
        let t = q.trimmed
        Screen("Search", onBack: { nav.back() }) {
            Field("Pages, posts, groceries or a question", $q)
            if t.isEmpty { quick } else { found(t) }
        }
        .fab(Route?.none)
    }

    @ViewBuilder private var quick: some View {
        let most = Use300.most(8)
        let list = most.isEmpty ? ["rooms", "jobs", "market", "events", "blood", "cars", "flights", "quran"].map { V3.page($0) } : most
        SectionHead("Quick open")
        TileGrid300(pages: list, per: 4) { p in Tile300(page: p) { opened300(p); nav.go(p.route) } }
    }

    private func posts(_ t: String) -> [Post] {
        let words = t.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let hits = feed.posts.filter { p in
            guard p.status == "approved", !Moderation.hidden(p), p.cat != .committee, !p.cat.ladiesOnly else { return false }
            let hay = [p.title, p.description, p.cleanedText, p.area, postFacts(p), emirateName(p.emirate)].joined(separator: " ").lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        return Array(hits.prefix(12))
    }

    @ViewBuilder private func found(_ t: String) -> some View {
        let pages = V3.find(t)
        let list = posts(t)
        let items = t.count < 3 ? [] : Array(GroceryFind.find(t, SmLogic.essentials).prefix(4))
        if !pages.isEmpty {
            RowList {
                ForEach(pages) { p in ListRow(p.icon, p.label, p.sub, last: p.key == pages.last?.key) { opened300(p); nav.go(p.route) } }
            }
        }
        if !items.isEmpty {
            SectionHead("Supermarket prices")
            RowList {
                ForEach(items, id: \.key) { x in ListRow("market", x.name, x.unit, last: x.key == items.last?.key) { nav.go(.supermarketItem(x.key)) } }
            }
        }
        if !list.isEmpty {
            SectionHead("Posts")
            ForEach(list) { p in CompactHomeCard(p: p) { nav.go(.post(p.id)) } }
        }
        if pages.isEmpty && items.isEmpty && list.isEmpty { Note("Nothing in the latest posts matches these words.") }
        PrimaryButton("Smart Helper: " + t.take(40)) { nav.go(.askaiQ(t)) }
    }
}

/// Tiles on top of Classifieds: cars, rooms, school, rides, businesses, map, offers, freebies.
struct ClassifiedsTiles300: View {
    @EnvironmentObject var nav: Nav
    var body: some View {
        HorizontalIconStrip308(pages: V3.children("classifieds")) { p in opened300(p); nav.go(p.route) }
    }
}

/// One Important post: compact horizontal card with a soft coral edge, category, IMPORTANT pill and title.
private struct ImportantTile300: View {
    let p: Post
    let cardWidth: CGFloat
    let onOpen: () -> Void
    private let coral = Color(argb: 0xFFE58A86)
    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 0) {
                coral.frame(width: fit(5))
                VStack(alignment: .leading, spacing: fit(4)) {
                    HStack(spacing: fit(6)) {
                        TagChip(p.cat.label)
                        TagChip("IMPORTANT", bg: coral, fg: .white)
                    }
                    Text(p.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText).lineLimit(2).multilineTextAlignment(.leading)
                    let facts = postFacts(p)
                    if !facts.isBlank { Text(facts).font(.nt(size: 12.5)).foregroundColor(.accentText).lineLimit(1) }
                    HStack {
                        Text(timeAgo(HomeImportant.since(p))).font(.nt(size: 11.5)).foregroundColor(.muted)
                        Spacer(minLength: 6)
                        Text("Tap to open ›").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.accentText)
                    }
                }
                .padding(.horizontal, fit(12)).padding(.vertical, fit(10))
            }
            .frame(width: cardWidth, alignment: .leading)
            .glass(level: .raised)
        }.buttonStyle(PressStyle320())
    }
}
