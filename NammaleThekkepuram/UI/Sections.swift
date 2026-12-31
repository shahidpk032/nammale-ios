import SwiftUI

// Port of ui/Sections.kt: rate detail + alerts, School, Ladies Only, Prayer, Emergency, Support Thekkepuram.

/// Segmented tabs made from pills.
struct PillTabs: View {
    let labels: [String]
    let index: Int
    let onPick: (Int) -> Void
    var body: some View {
        HStack(spacing: fit(8)) {
            ForEach(labels.indices, id: \.self) { i in Pill(text: labels[i], filled: i == index, expand: true) { onPick(i) } }
        }
    }
}

@MainActor private func callIfAny(_ p: Post) { Outbound.call(Outbound.contactFor(p)) }
@MainActor private func waIntro(_ p: Post) { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) }

// =====================================================================================
// Rate detail + personal price alerts
// =====================================================================================
private func rateTitle(_ t: String) -> String { t == "gold" ? "Gold" : t == "petrol" ? "Petrol" : "INR exchange rate" }
private func rateUnit(_ t: String) -> String { t == "gold" ? "AED per gram, 22K" : t == "petrol" ? "AED per litre, Special 95" : "INR for 1 AED" }
private let VALUE_LABELS = [
    "k22": "Gold 22K (AED/g)", "k24": "Gold 24K (AED/g)", "super98": "Super 98 (AED/L)",
    "special95": "Special 95 (AED/L)", "eplus91": "E-Plus 91 (AED/L)", "diesel": "Diesel (AED/L)", "INR": "1 AED in INR",
]

struct RateDetailScreen: View {
    let type: String
    @EnvironmentObject var nav: Nav
    @StateObject private var rates = LiveList<Rate>(Graph.rates.query, map: RatesRepo.mapRates)
    @StateObject private var alerts = LiveList<RateAlert>(Graph.rates.alertsCol(), map: RatesRepo.mapAlerts)
    @State private var condition = "below"
    @State private var target = ""

    var body: some View {
        let r = rates.items.first { $0.type == type }
        Screen(rateTitle(type), onBack: { nav.back() }) {
            if type == "petrol" {
                PetrolCardSection306(rate: r)
            } else {
            GradientCard {
                Text(rateUnit(type)).font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                Text(r != nil && r!.value > 0 ? fmt2(r!.value) : "Not set yet").font(.nt(size: 34, weight: .bold)).foregroundColor(.white)
                if let r = r {
                    if r.change != 0 {
                        Text((r.change > 0 ? "▲ " : "▼ ") + fmt2(abs(r.change)) + " since the last update").font(.nt(size: 13)).foregroundColor(.white)
                    }
                    Text("Last updated \(fmtDateTime(r.updatedAt))" + (r.source.isBlank ? "" : " · \(r.source)"))
                        .font(.nt(size: 12)).foregroundColor(.white.opacity(0.85))
                }
            }
            if let r = r, !r.values.isEmpty {
                let vals = r.orderedValues
                NtCard { ForEach(vals.indices, id: \.self) { i in KeyValue(VALUE_LABELS[vals[i].0] ?? vals[i].0, fmt2(vals[i].1)) } }
            }
            }
            if type != "inr" {
                Note(type == "gold" ? "Gold is updated by FCB Dubai admins, usually daily." : "UAE petrol prices change monthly and are updated by FCB Dubai admins.")
            }
            NtCard {
                let pts = r?.history ?? []
                Heading("History (last \(pts.count) updates)")
                if pts.count >= 2 {
                    RateChart(points: pts).frame(height: fit(120))
                    ForEach(Array(pts.suffix(5).reversed().enumerated()), id: \.offset) { _, p in KeyValue(fmtDateTime(p.t), fmt2(p.v)) }
                } else { Note("The chart appears after two or more updates.") }
            }
            NtCard {
                Heading("My price alerts")
                let mine = alerts.items.filter { $0.type == type }
                if mine.isEmpty { Note("No alerts yet. Example: alert me when \(rateTitle(type).lowercased()) goes below a price.") }
                ForEach(mine) { a in
                    HStack {
                        Text("When \(a.condition) \(fmt2(a.target))").foregroundColor(.ink)
                        Spacer()
                        Toggle("", isOn: Binding(get: { a.on }, set: { on in
                            var b = a; b.on = on
                            launch { try? await Graph.rates.saveAlert(b) }
                        })).labelsHidden().tint(.brandText)
                        Button("Delete") { launch { try? await Graph.rates.deleteAlert(a.id) } }.foregroundColor(.urgentRed)
                    }
                }
                Text("New alert").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
                ChipRow(options: ["below", "above"], selected: condition) { condition = $0 }
                Field("Target value (\(rateUnit(type)))", Binding(get: { target }, set: { v in
                    target = String(v.filter { $0.isNumber || $0 == "." }.prefix(10))
                }), keyboard: .decimalPad)
                PrimaryButton("Save alert", enabled: (Double(target) ?? 0) > 0) {
                    guard let t = Double(target) else { return }
                    let a = RateAlert(type: type, condition: condition, target: t, on: true)
                    launch { try? await Graph.rates.saveAlert(a); target = "" }
                }
                Note("The app checks rates every few hours and notifies you once when the rate crosses your target. Rate alerts can be switched off in Settings.")
            }
        }
    }
}

private struct RateChart: View {
    let points: [RatePoint]
    var body: some View {
        GeometryReader { g in
            let mn = points.map { $0.v }.min() ?? 0, mx = points.map { $0.v }.max() ?? 1
            let span = mx - mn > 0 ? mx - mn : 1
            let stepX = g.size.width / CGFloat(points.count - 1)
            let pos: (Int) -> CGPoint = { i in
                CGPoint(x: CGFloat(i) * stepX, y: g.size.height - CGFloat((points[i].v - mn) / span) * (g.size.height - 12) - 6)
            }
            ZStack {
                Path { p in for i in points.indices { i == 0 ? p.move(to: pos(i)) : p.addLine(to: pos(i)) } }
                    .stroke(Color.indigo, lineWidth: 2)
                ForEach(points.indices, id: \.self) { i in
                    Circle().fill(Color.violet).frame(width: fit(4), height: fit(4)).position(pos(i))
                }
            }
        }
    }
}

// =====================================================================================
// School: old book swapping, uniform swapping, pick-up & drop
// =====================================================================================
struct SchoolScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var tab: Int
    @State private var school = ""
    @State private var grade = ""
    @State private var curriculum = "Any"
    @StateObject private var books = FeedModel(cats: [Cat.schoolBook.rawValue])
    @StateObject private var uniforms = FeedModel(cats: [Cat.schoolUniform.rawValue])
    @StateObject private var rides = FeedModel(cats: [Cat.schoolRideRequest.rawValue, Cat.schoolRideOffer.rawValue])
    @StateObject private var mineList = LiveList<Post>(Graph.posts.mineQuery()) { $0.posts() }

    init(startTab: Int) { _tab = State(initialValue: min(max(startTab, 0), 4)) }

    private func request(_ p: Post, _ what: String) {
        Outbound.whatsApp(p.contactPhone,
            "Assalamu Alaikum, I'm \(Graph.me.fullName) from the Nammale Thekkepuram app. I would like to request your \(what): \(p.title)\n\(Links.post(p.id))")
    }

    var body: some View {
        Screen("School", onBack: { nav.back() }, subtitle: sectionSubtitle("school")) {
            PillTabs(labels: ["Books", "Uniforms", "Pick-up & drop"], index: tab) { tab = $0 }
            // 2.8.0: Home Tuition and Madrasa posts (same pill style)
            HStack(spacing: fit(8)) {
                Pill(text: "Home Tuition", filled: tab == 3) { tab = 3 }
                Pill(text: "Madrasa", filled: tab == 4) { tab = 4 }
                Spacer(minLength: 0)
            }
            if tab == 3 || tab == 4 { V280SchoolPosts(cat: tab == 3 ? .schoolTuition : .schoolMadrasa).id(tab) }
            else if tab == 0 || tab == 1 { swapTab } else { rideTab }
        }
        .fab(tab == 0 ? "create?cat=\(Cat.schoolBook.rawValue)" : tab == 1 ? "create?cat=\(Cat.schoolUniform.rawValue)"
             : tab == 3 ? "create?cat=\(Cat.schoolTuition.rawValue)" : tab == 4 ? "create?cat=\(Cat.schoolMadrasa.rawValue)" : nil)
    }

    @ViewBuilder private var swapTab: some View {
        let cat: Cat = tab == 0 ? .schoolBook : .schoolUniform
        let posts = tab == 0 ? books.posts : uniforms.posts
        NtCard {
            Field("Filter by school", $school)
            SchoolSuggestions(typed: school) { school = $0 }   // 2.3.0 #54
            if tab == 0 {
                HStack(alignment: .top, spacing: fit(8)) {
                    Field("Grade", $grade)
                    Dropdown(label: "Curriculum", value: curriculum, options: ["Any"] + CURRICULA) { curriculum = $0 }
                }
            }
        }
        let shown = posts?.filter { p in
            (school.isBlank || p.xs("school").localizedCaseInsensitiveContains(school.trimmed)) &&
            (tab != 0 || grade.isBlank || anyText(p.x["grade"]).caseInsensitiveCompare(grade.trimmed) == .orderedSame) &&
            (tab != 0 || curriculum == "Any" || p.xs("curriculum") == curriculum)
        }
        if let shown = shown {
            if shown.isEmpty {
                Empty(tab == 0 ? "No books listed yet. Tap + Post to list a book to swap or give away." : "No uniforms listed yet. Tap + Post to list one.")
            }
            PagedList(shown, resetKey: "\(tab)|\(school)|\(grade)|\(curriculum)") { p in
                NtCard(onClick: { nav.go(.post(p.id)) }) {
                    HStack(spacing: fit(6)) {
                        TagChip(p.xs("mode") == "giveaway" ? "Give away" : "Swap", bg: cat.tint.color.opacity(0.45))
                        Spacer()
                        Text(timeAgo(p.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    Text(p.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text(postFacts(p)).font(.nt(size: 13)).foregroundColor(.accentText)
                    if !p.posterName.isBlank { Text("Listed by \(p.posterName)").font(.nt(size: 12)).foregroundColor(.muted) }
                    HStack(spacing: fit(10)) {
                        Pill(text: "Call", icon: "phone", filled: false, expand: true) { Outbound.call(p.contactPhone) }
                        Pill(text: "Request", icon: "paperplane", filled: true, expand: true) { request(p, tab == 0 ? "book" : "uniform") }
                    }
                }
            }
        } else { ProgressView().tint(.accentText) }
    }

    @ViewBuilder private var rideTab: some View {
        let me = session.state.user
        let cfg = session.state.config
        let isAdmin = session.state.isAdmin
        let verified = me != nil && me!.isApproved && (!cfg.rideRequiresVerifiedParent || me!.verifiedParent || isAdmin)
        NtCard {
            Heading("Parent pick-up & drop")
            Note(S.rideSafetyNote)
            if verified || isAdmin {
                HStack(spacing: fit(10)) {
                    Pill(text: "I need a ride", filled: true, expand: true) { nav.go(.create(cat: Cat.schoolRideRequest.rawValue, share: false, edit: nil)) }
                    Pill(text: "I can offer seats", filled: false, expand: true) { nav.go(.create(cat: Cat.schoolRideOffer.rawValue, share: false, edit: nil)) }
                }
            } else {
                Note("Pick-up & drop is for verified members only. Ask an FCB Dubai admin to verify you as a parent.")
            }
        }
        if verified || isAdmin {
            let mine = mineList.items.filter { $0.cat.isRide && !$0.closed && $0.status != "rejected" }
            let others = (rides.posts ?? []).filter { $0.posterUid != Graph.uid }
            let matches = RideMatch.matchesFor(mine: mine, others: others)
            Heading("Matches for you")
            if mine.isEmpty { Note("Post a request or an offer to see matching parents near you.") }
            else if matches.isEmpty { Note("No match yet. You will get a notification when a matching parent posts (School alerts must be on).") }
            else {
                ForEach(matches.indices, id: \.self) { i in
                    RideCard(p: matches[i].0, tag: matches[i].1 > 0 ? String(format: "%.1f km from you", matches[i].1) : "Same area")
                }
            }
            Heading("All requests and offers")
            if others.isEmpty { Empty("No requests or offers yet.") }
            PagedList(others) { p in RideCard(p: p, tag: nil) }
            if !mine.isEmpty {
                Heading("Yours")
                PagedList(mine) { p in RideCard(p: p, tag: statusLabel(p)) }
            }
        }
    }
}

private struct RideCard: View {
    let p: Post
    let tag: String?
    @EnvironmentObject var nav: Nav
    var body: some View {
        NtCard(onClick: { nav.go(.post(p.id)) }) {
            HStack(spacing: fit(6)) {
                TagChip(p.cat == .schoolRideOffer ? "Offer" : "Request", bg: p.cat.tint.color.opacity(0.45))
                if let t = tag { TagChip(t) }
            }
            Text(p.xs("school")).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            let t = p.x.sub("timing")
            let children = anyText(p.x["children"]), seats = anyText(p.x["seatsFree"])
            Text([p.xs("homeArea").ifBlank(p.xs("routeArea")), anyText(t["kind"]), anyText(t["time"]), anyText(t["days"]),
                  children.isBlank ? "" : "\(children) children", seats.isBlank ? "" : "\(seats) seats free"]
                .filter { !$0.isBlank }.joined(separator: " · "))
                .font(.nt(size: 13)).foregroundColor(.accentText)
            if !p.posterName.isBlank { Text("Posted by \(p.posterName)").font(.nt(size: 12)).foregroundColor(.muted) }
            if p.posterUid != Graph.uid { CallWhatsAppRow(onCall: { callIfAny(p) }, onWhatsApp: { waIntro(p) }) }
        }
    }
}

// =====================================================================================
// Ladies Only: women members (and, as in 2.0.4, admins). Posts and Discounts tabs
// =====================================================================================
struct LadiesScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var tab = 0
    @StateObject private var posts = FeedModel(cats: [Cat.ladies.rawValue], ladies: true)
    @StateObject private var discounts = FeedModel(cats: [Cat.ladiesDiscount.rawValue], ladies: true)

    var body: some View {
        let allowed = Access.canSeeLadies()
        Screen("Ladies Only", onBack: { nav.back() }, subtitle: sectionSubtitle("ladies")) {
            if !allowed {
                NtCard {
                    HStack(spacing: 0) {
                        Image(systemName: "lock").foregroundColor(.brandText)
                        Text("  Women members only").font(.nt(size: 17, weight: .bold)).foregroundColor(.brandText)
                    }
                    Text("This section is open only to women members of the community and FCB Dubai admins.").foregroundColor(.muted)
                }
            } else {
                PillTabs(labels: ["Posts", "Discounts"], index: tab) { tab = $0 }
                if let list = (tab == 0 ? posts.posts : discounts.posts) {
                    if list.isEmpty { Empty(tab == 0 ? "No posts yet. Tap + Post to start." : "No discounts yet. Tap + Post to share a shop offer.") }
                    PagedList(list, resetKey: "\(tab)") { p in
                        PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { callIfAny(p) }, onWhatsApp: { waIntro(p) })
                    }
                } else { ProgressView().tint(.accentText) }
                if tab == 1 { Note("Discounts disappear after their validity date.") }
            }
        }
        .fab(!allowed ? nil : tab == 0 ? "create?cat=\(Cat.ladies.rawValue)" : "create?cat=\(Cat.ladiesDiscount.rawValue)")
    }
}

// =====================================================================================
// Prayer times
// =====================================================================================
// Umm al-Qura Hijri date (same as Android), see Prayer.hijriToday.
private func hijriToday() -> String { Prayer.hijriToday() }

struct PrayerScreen: View {
    @EnvironmentObject var nav: Nav
    // 2.0.4: current location (auto, on-device) with a manual override; see Data/Loc.swift
    @ObservedObject private var loc = Loc.shared
    @State private var alertsOn = Graph.local.prayerAlertsOn
    @State private var starrySky = false
    @State private var skyTaps = 0
    @State private var lastSkyTap = Date.distantPast
    @State private var spiritualTip: AdaptiveTip290? = nil
    @State private var perPrayer: [String: Bool] = Dictionary(uniqueKeysWithValues: PrayerAlerts.PRAYERS.map { ($0, Graph.local.prayerAlert($0)) })
    // Live clock: re-renders every 15 s ONLY while active in the foreground (zero background wakeups), and
    // immediately on foreground resume so "Next prayer" and the highlighted row advance on time.
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase

    private func reschedule() { Task { await PrayerAlerts.reschedule() } }

    var body: some View {
        let place = loc.place
        let day = Prayer.times(now, lat: place.lat, lng: place.lng)
        let next = Prayer.next(lat: place.lat, lng: place.lng, now: now)
        let df: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.timeZone = Prayer.dubai; f.dateFormat = "EEEE, d MMM yyyy"; return f }()
        Screen("Prayer Times", onBack: nil) {
            RamadanCard(fajr: day.fajr, maghrib: day.maghrib)   // 2.3.1 #74
            Dropdown(label: "Emirate", value: Loc.isAuto && Loc.autoPlace() != nil ? "📍 \(place.name) (current location)" : place.name,
                     options: [AUTO_LABEL] + PRAYER_PLACES.map { $0.name }) { n in
                if n == AUTO_LABEL { loc.useAuto() }
                else if let p = PRAYER_PLACES.first(where: { $0.name == n }) { loc.setManual(p.code); reschedule() }
            }
            Group {
                if starrySky {
                    VStack(alignment: .leading, spacing: fit(4)) {
                        HStack {
                            Text("Next prayer").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                            Spacer()
                            Text("✦  ✧  🌙  ✦").font(.nt(size: 16)).foregroundColor(Color(argb: 0xFFFFE8A3))
                        }
                        Text("\(next.0) · \(Prayer.hm(next.1))").font(.nt(size: 28, weight: .bold)).foregroundColor(.white)
                        let h = hijriToday()
                        Text(df.string(from: now) + (h.isBlank ? "" : " · \(h)")).font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                    }
                    .padding(fit(18)).frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [Color(argb: 0xFF09021F), Color(argb: 0xFF1F0C5A), Color(argb: 0xFF3B1B8C)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .clipShape(RoundedRectangle(cornerRadius: Corner.card))
                } else {
                    GradientCard {
                        Text("Next prayer").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                        Text("\(next.0) · \(Prayer.hm(next.1))").font(.nt(size: 28, weight: .bold)).foregroundColor(.white)
                        let h = hijriToday()
                        Text(df.string(from: now) + (h.isBlank ? "" : " · \(h)")).font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                    }
                }
            }
            .onTapGesture {
                let now = Date()
                skyTaps = now.timeIntervalSince(lastSkyTap) < 2.0 ? skyTaps + 1 : 1
                lastSkyTap = now
                if skyTaps >= 5 {
                    skyTaps = 0; starrySky = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { starrySky = false }
                }
            }
            .onAppear {
                SmartEngine290.recordVisit("prayer")
                spiritualTip = SmartEngine290.spiritualTip()
            }
            if let tip = spiritualTip { AdaptiveTipCard(tip: tip) }
            NtCard {
                let list = day.list()
                ForEach(list.indices, id: \.self) { i in
                    let item = list[i]
                    let now = item.0 == next.0
                    HStack {
                        Text(item.0).font(.nt(size: 16, weight: now ? .bold : .regular)).foregroundColor(now ? .brandText : .ink)
                        Spacer()
                        Text(Prayer.hm(item.1)).font(.nt(size: 16, weight: now ? .bold : .medium)).foregroundColor(now ? .brandText : .ink)
                    }.padding(.vertical, fit(4))
                }
            }
            Note("Calculated for UAE (Fajr & Isha 18.2°, Asr Shafi'i). Follow your local masjid for exact times.")
            V280NearbyMasjids()   // 3.0.0: single Nearby Masjids card directly below prayer times
            SunnahFastReminderCard301()   // 3.0.1: optional, off by default
            NtCard {
                SwitchRow(label: "Prayer alerts", checked: alertsOn, sub: "Notify me at each prayer time") { on in
                    alertsOn = on; Graph.local.prayerAlertsOn = on
                    if on { Task { _ = await Notifier.requestPermission() } }
                    reschedule()
                }
                V230SoundToggles(alertsOn: alertsOn) { reschedule() }   // 2.3.0 #44 #48
                ForEach(PrayerAlerts.PRAYERS, id: \.self) { name in
                    SwitchRow(label: name, checked: perPrayer[name] ?? true, enabled: alertsOn) { on in
                        perPrayer[name] = on; Graph.local.setPrayerAlert(name, on)
                        if on { Task { _ = await Notifier.requestPermission() } }
                        reschedule()
                    }
                }
            }
            FridaySunnahCard295()   // 2.9.5: Fridays only, private on-device checklist
            V280JumuahCard()   // 2.8.0 Friday reminder
            ZakatCalculatorCard295 { nav.go(.zakat) }   // 2.9.5: ad-free Zakat Calculator
            V280DuaCard { nav.go(.dua) }   // 2.8.0: Dua & Adhkar moved here from the Home grid
        }
        .onAppear {
            if PRAYER_PLACES.contains(where: { $0.code == place.code }) { Graph.local.prayerPlaceResolved = place.code }
            reschedule()
            if !Graph.local.prayerNotifAsked { Graph.local.prayerNotifAsked = true; Task { _ = await Notifier.requestPermission() } }
        }
        .onChange(of: loc.place) { p in
            if PRAYER_PLACES.contains(where: { $0.code == p.code }) { Graph.local.prayerPlaceResolved = p.code }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                now = Date()
                try? await Task.sleep(nanoseconds: 15_000_000_000)
            }
        }
    }
}

// =====================================================================================
// Emergency (UAE numbers, with Call buttons)
// =====================================================================================
struct EmergencyScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session

    private func call300(_ icon: String, _ label: String, _ number: String, _ color: UInt32) -> some View {
        Button { Outbound.call(number) } label: {
            VStack(spacing: fit(3)) {
                NtIcon(icon, 40, white: true)
                Text(number).font(.head(24)).foregroundColor(.brandText)
                Text(label).font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText).multilineTextAlignment(.center).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.vertical, fit(14)).padding(.horizontal, fit(6)).frame(maxWidth: .infinity, minHeight: fit(138))
            .background(RoundedRectangle(cornerRadius: Corner.card).fill(Color(argb: color)))
        }
        .buttonStyle(.plain).accessibilityLabel("Call " + label + ", " + number)
    }

    private func row(_ label: String, _ number: String, wa: String? = nil) -> some View {
        HStack(spacing: fit(8)) {
            Text(label).font(.nt(size: 14)).foregroundColor(.ink).frame(maxWidth: .infinity, alignment: .leading)
            if let w = wa { Pill(text: "WhatsApp", filled: true) { Outbound.whatsApp(w, "Assalamu Alaikum") } }
            Pill(text: number, icon: "phone", filled: false) { Outbound.call(number) }
        }
    }

    var body: some View {
        Screen("Emergency", onBack: nil, subtitle: "Tap a number to call") {
            HStack(alignment: .top, spacing: fit(10)) {
                call300("police", "Police", "999", V3.sky)
                call300("ambulance", "Ambulance", "998", V3.pink)
                call300("fire", "Fire / Civil Defence", "997", V3.yellow)
            }
            BloodHelp300()   // 3.0.0: ask for blood
            Heading("Indian Mission & Kerala help")
            NtCard {
                row("PBSK 24×7 helpline (toll-free, UAE)", "80046342", wa: "+971543090571")
                row("Consulate Dubai, death registration", "+971507347676")
                row("Embassy Abu Dhabi, emergency", "+971508995583")
                row("Embassy Abu Dhabi, death registration", "+971564038863")
                row("NORKA Roots, missed call from abroad", "+918802012345")
                row("NORKA Roots, toll-free (in India)", "18004253939")
            }
            Heading("If a community member passes away")
            NtCard {
                let steps = [
                    "Inform the committee immediately. They will stay with the family through every step.",
                    "Post \"Demise News\" in this app. Once approved, every member gets the janaza alert.",
                    "Call the Indian Consulate (Dubai & Northern Emirates) or Embassy (Abu Dhabi) death-registration number above.",
                    "Keep passport, Emirates ID and visa copy ready.",
                    "For help with transport home to Kerala, contact NORKA Roots.",
                ]
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 0) {
                        Text("\(i + 1)").font(.nt(size: 14, weight: .bold)).foregroundColor(.brandText).frame(width: fit(24), alignment: .leading)
                        Text(steps[i]).font(.nt(size: 14)).foregroundColor(.ink)
                    }
                }
                Pill(text: "Post Demise News", filled: true, expand: true) { nav.go(.create(cat: Cat.demise.rawValue, share: false, edit: nil)) }
            }
            // 2.0.4: emergency alerts (urgent, notify every member) are for FCB Dubai admins only
            if session.state.isAdmin {
                Heading("Emergency alert (admins)")
                NtCard {
                    Note("Sends an URGENT post that notifies every member. Only FCB Dubai admins can send it.")
                    Pill(text: "Send an emergency alert", filled: true, expand: true) { nav.go(.create(cat: nil, share: false, edit: nil, urgent: true)) }
                }
            }
            Note("Numbers checked against official mission pages, Dec 2026.")
        }
    }
}

// =====================================================================================
// Support Thekkepuram (GTC)
// =====================================================================================
struct SupportScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm = FeedModel(cats: [Cat.support.rawValue])

    var body: some View {
        Screen("Support Thekkepuram", onBack: { nav.back() }) {
            NtCard {
                Text("Global Thekkepuram Care (GTC), Calicut: \"Together for Thekkepuram\". Working since 2016 for education, housing and welfare back home. Our UAE family can stand behind it.")
                    .foregroundColor(.ink)
            }
            let gtc = [
                ("GTC Housing Scheme", "Budget homes for zakat-eligible Thekkepuram families, about ₹8.5 lakh per house, built with support from Thekkepuram expat groups."),
                ("Padanaveedu", "15 study centres lifting children's learning, with a focus on language skills."),
                ("Centre for Change Thekkepuram (CCT)", "An information hub: government schemes, careers, health, legal help, digital literacy, PSC helpdesk."),
            ]
            ForEach(gtc.indices, id: \.self) { i in
                let item = gtc[i]
                NtCard {
                    Text(item.0).font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
                    Text(item.1).font(.nt(size: 14)).foregroundColor(.ink)
                }
            }
            let wa = session.state.config.committeeWhatsApp
            if !wa.isBlank {
                PrimaryButton("I want to support (WhatsApp the committee)") {
                    Outbound.whatsApp(wa, "Assalamu Alaikum. I am a Thekkepuram member in the UAE (Nammale Thekkepuram app). I would like to support / sponsor GTC projects. Please share details.\n\(Links.host)")
                }
            }
            Heading("GTC, Calicut")
            NtCard {
                Text("Sabah Masjid Compound, South Beach Road, Calicut 673001").font(.nt(size: 14)).foregroundColor(.ink)
                HStack(spacing: fit(10)) {
                    Pill(text: "Office", icon: "phone", filled: false, expand: true) { Outbound.call("+914953131610") }
                    Pill(text: "Mobile", icon: "phone", filled: false, expand: true) { Outbound.call("+918921264942") }
                }
            }
            PagedList(vm.posts ?? []) { p in
                PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { callIfAny(p) }, onWhatsApp: { waIntro(p) })
            }
        }
        .fab(session.state.isAdmin ? "create?cat=\(Cat.support.rawValue)" : nil)
    }
}
