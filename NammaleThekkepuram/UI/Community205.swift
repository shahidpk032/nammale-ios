import SwiftUI

// Port of ui/Community205.kt (Android 2.0.5): Volunteer, UAE Govt Announcements, Walkers, Saved.

/// Date + time chooser used by the admin / member forms (Android: date dialog then time dialog).
private struct DateTimeRow: View {
    @Binding var at: Int64
    var defaultHour = 9
    var body: some View {
        DatePicker("Date and time", selection: Binding(
            get: { at > 0 ? dateOf(at) : (Calendar.current.date(bySettingHour: defaultHour, minute: 0, second: 0, of: Date()) ?? Date()) },
            set: { at = Int64($0.timeIntervalSince1970 * 1000) }), displayedComponents: [.date, .hourAndMinute])
            // 2.3.0 #51: start with the shown default (today at defaultHour) so Create is enabled at once
            .onAppear { if at == 0 { at = Int64((Calendar.current.date(bySettingHour: defaultHour, minute: 0, second: 0, of: Date()) ?? Date()).timeIntervalSince1970 * 1000) } }
            .font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).tint(.brandText)
    }
}

private func whenText(_ ms: Int64) -> String {
    let t = fmtDateTime(ms)
    return "\(fmtDate(ms)), \(t.components(separatedBy: ", ").last ?? t)"
}

// =====================================================================================
// Volunteer
// =====================================================================================
struct VolunteerScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var needs = LiveList<VolunteerNeed>(Graph.volunteer.needsQuery, map: VolunteerRepo.map)
    @State private var creating = false
    @State private var openList: VolunteerNeed? = nil
    @State private var pushTarget: PushTarget289? = nil

    var body: some View {
        Screen("Volunteer", onBack: { nav.back() }, subtitle: sectionSubtitle("volunteer")) {
            GradientCard {
                Text("Lend a hand").font(.nt(size: 20, weight: .bold)).foregroundColor(.white)
                Text("Events, iftar distribution, hospital visits and more. Tap \"I'll volunteer\" to join.")
                    .font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            if session.state.isAdmin { PrimaryButton("Post a volunteer need") { creating = true } }
            if !needs.loaded { ProgressView().tint(.accentText) }
            else if needs.items.isEmpty { Empty("No volunteer needs right now.") }
            else { PagedList(needs.items) { n in VolunteerCard(n: n, admin: session.state.isAdmin, onList: { openList = n }, onPush: { pushTarget = PushTarget289(kind: "volunteer", id: n.id, title: n.title, count: n.count) }) } }
        }
        .onAppear { Graph.local205.markOpened("volunteer") }
        .sheet(isPresented: $creating) { VolunteerCreateSheet() }
        .sheet(item: $openList) { n in VolunteerListSheet(n: n, isAdmin: session.state.isAdmin) { openList = nil; pushTarget = PushTarget289(kind: "volunteer", id: n.id, title: n.title, count: n.count) } }
        .sheet(item: $pushTarget) { t in OrganiserPushSheet(target: t) }
    }
}

private struct VolunteerCard: View {
    let n: VolunteerNeed
    let admin: Bool
    let onList: () -> Void
    let onPush: () -> Void
    @StateObject private var mine: LiveDoc<Bool>
    @State private var confirmSpec: ConfirmSpec? = nil

    init(n: VolunteerNeed, admin: Bool, onList: @escaping () -> Void, onPush: @escaping () -> Void) {
        self.n = n; self.admin = admin; self.onList = onList; self.onPush = onPush
        let ref = Graph.volunteer.mineRef(n.id) ?? Graph.db.collection("volunteerNeeds").document(n.id).collection("signups").document("_")
        _mine = StateObject(wrappedValue: LiveDoc(ref) { $0.exists ? true : nil })
    }

    var body: some View {
        NtCard {
            HStack(spacing: fit(6)) {
                TagChip(n.typeLabel, bg: Color(argb: 0xFFBFE6F7).opacity(0.6))
                if n.full { TagChip("Full") }
                Spacer()
                Text(n.slots > 0 ? "\(n.count) of \(n.slots)" : "\(n.count) joined").font(.nt(size: 12)).foregroundColor(.muted)
            }
            Text(n.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            if n.startAt > 0 { Text("\(whenText(n.startAt))").font(.nt(size: 13, weight: .medium)).foregroundColor(.accentText) }
            if !n.place.isBlank { Text("\(n.place)").font(.nt(size: 13)).foregroundColor(.muted).onTapGesture { Outbound.openAddress(n.place) } }   // 2.3.2 #78
            if !n.notes.isBlank { Text(n.notes).font(.nt(size: 14)).foregroundColor(Color.bodyInk) }
            if mine.value == true {
                Pill(text: "Withdraw", filled: false, expand: true) { launch { try? await Graph.volunteer.withdraw(n) } }
            } else {
                Pill(text: "I'll volunteer", filled: true, enabled: !n.full, expand: true) {
                    launch { do { try await Graph.volunteer.signUp(n) } catch { Toast.show("Could not sign up. It may be full.") } }
                }
            }
            if OrganiserLogic.canManage(ownerUid: n.createdBy, myUid: Graph.uid ?? "", isAdmin: admin) {
                HStack(spacing: fit(8)) {
                    Pill(text: "Volunteers (\(n.count))", filled: false, expand: true) { onList() }
                    Pill(text: "Notify joined", icon: "bell", filled: true, enabled: n.count > 0, expand: true) { onPush() }
                }
                if admin {
                    Pill(text: "Delete", filled: false, expand: true) {
                        confirmSpec = ConfirmSpec(title: "Delete this need?", text: "Volunteers who signed up will no longer see it.", confirm: "Delete") {
                            launch { try? await Graph.volunteer.delete(n) }
                        }
                    }
                }
            }
        }
        .confirm($confirmSpec)
    }
}

private struct VolunteerListSheet: View {
    let n: VolunteerNeed
    let isAdmin: Bool
    let onPush: () -> Void
    @StateObject private var list: LiveList<VolunteerSignup>
    @State private var serverList: [JoinedMember]? = nil
    @State private var removing: JoinedMember? = nil
    @Environment(\.dismiss) private var dismiss
    init(n: VolunteerNeed, isAdmin: Bool, onPush: @escaping () -> Void) {
        self.n = n; self.isAdmin = isAdmin; self.onPush = onPush
        _list = StateObject(wrappedValue: LiveList(Graph.volunteer.signupsQuery(n.id), map: VolunteerRepo.mapSignups))
    }
    var body: some View {
        let items: [JoinedMember] = serverList ?? list.items.map { JoinedMember(uid: $0.uid, name: $0.name, phone: $0.phone) }
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(10)) {
                Heading("\(items.count) volunteer\(items.count == 1 ? "" : "s")")
                if !items.isEmpty {
                    Pill(text: "Notify all joined (\(items.count))", icon: "bell", filled: true, expand: true) { onPush() }
                }
                if items.isEmpty { Text("No one yet.").foregroundColor(.muted) }
                ForEach(items) { v in
                    JoinedMemberRow(member: v, kind: "volunteer", title: n.title, showCall: true) {
                        removing = v
                    }
                }
                SecondaryButton("Close") { dismiss() }
            }.padding(fit(20))
        }
        .background(Color.lavender.ignoresSafeArea())
        .task { serverList = await V289Api.joined(kind: "volunteer", id: n.id) }
        .confirmationDialog("Remove joiner?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let v = removing {
                    Task {
                        let ok = await V289Api.removeJoiner(kind: "volunteer", id: n.id, targetUid: v.uid)
                        if ok {
                            serverList = items.filter { $0.uid != v.uid }
                            Toast.show("Removed \(v.name).")
                        } else {
                            Toast.show("Could not remove. Please try again.")
                        }
                    }
                }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            if let v = removing {
                Text("Remove \(v.name) from \"\(n.title)\"? They can join again if a spot is open.")
            }
        }
    }
}

private struct VolunteerCreateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var type = VolunteerRepo.types[0].1
    @State private var place = ""
    @State private var slots = ""
    @State private var notes = ""
    @State private var at: Int64 = 0 // set in onAppear (2.3.0 #51)
    @State private var busy = false
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading("Volunteer need")
                Field("Title", Binding(get: { title }, set: { title = String($0.prefix(120)) }))
                ChipRow(options: VolunteerRepo.types.map { $0.1 }, selected: type) { type = $0 }
                DateTimeRow(at: $at, defaultHour: 9)
                Field("Place", Binding(get: { place }, set: { place = String($0.prefix(120)) }))
                Field("Volunteers needed (slots)", Binding(get: { slots }, set: { slots = String($0.filter(\.isNumber).prefix(4)) }), keyboard: .numberPad)
                Field("Notes (optional)", Binding(get: { notes }, set: { notes = String($0.prefix(500)) }), singleLine: false, minLines: 2)
                PrimaryButton("Post", enabled: !busy && title.trimmed.count >= 3 && at > 0, busy: busy) {
                    busy = true
                    let need = VolunteerNeed(title: title, type: VolunteerRepo.types.first { $0.1 == type }?.0 ?? "other",
                                             startAt: at, place: place, slots: Int(slots) ?? 0, notes: notes)
                    launch {
                        do { try await Graph.volunteer.create(need); Toast.show("Posted. Members will be notified."); dismiss() }
                        catch { Toast.show("Could not post: \(error.localizedDescription)") }
                        busy = false
                    }
                }
                SecondaryButton("Cancel") { dismiss() }
            }.padding(fit(20))
        }.background(Color.lavender.ignoresSafeArea())
    }
}

// =====================================================================================
// UAE Govt Announcements (official feeds via the worker; member posts wait for an admin)
// =====================================================================================
struct GovtScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var items = GovCacheList()
    @StateObject private var mine = LiveList<GovItem>(Graph.gov.minePendingQuery(), map: GovRepo.map)
    @StateObject private var pending = LiveList<GovItem>(nil, map: GovRepo.map)
    @State private var submitting = false

    var body: some View {
        Screen("UAE Govt", onBack: { nav.back() }) {
            RuleAlerts300()   // 3.0.0: rule changes found by the server
            Note("Updates from official UAE government sources. Each item links to the official page.")
            Pill(text: "Share an official announcement", filled: false, expand: true) { submitting = true }
            if session.state.isAdmin && !pending.items.isEmpty {
                Heading("Waiting for approval")
                PagedList(pending.items) { g in
                    GovCard(g: g) {
                        HStack(spacing: fit(10)) {
                            Pill(text: "Approve", filled: true, expand: true) { launch { try? await Graph.gov.approve(g) } }
                            Pill(text: "Decline", filled: false, expand: true) { launch { try? await Graph.gov.reject(g) } }
                        }
                    }
                }
            }
            PagedList(mine.items) { g in GovCard(g: g) { TagChip("Waiting for approval", bg: Color(argb: 0xFFFDD95E).opacity(0.5)) } }
            if !items.loaded { ProgressView().tint(.accentText) }
            else if items.items.isEmpty { Empty("No announcements yet.") }
            else { PagedList(items.items) { g in GovCard(g: g) { EmptyView() } } }
        }
        .onAppear {
            Graph.local205.markOpened("govt")
            if session.state.isAdmin { pending.attach(Graph.gov.pendingQuery) }
        }
        .sheet(isPresented: $submitting) { GovSubmitSheet() }
    }
}

private struct GovCard<Extra: View>: View {
    let g: GovItem
    @ViewBuilder var extra: () -> Extra
    var body: some View {
        NtCard {
            HStack(spacing: fit(6)) {
                TagChip(g.source.ifBlank("Official"), bg: Color(argb: 0xFFF7C6DA).opacity(0.5))
                Spacer()
                if g.publishedAt > 0 { Text(fmtDate(g.publishedAt)).font(.nt(size: 12)).foregroundColor(.muted) }
            }
            Text(g.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            // 2.0.7: headline only (the summary is not shown); the official link stays
            if !g.auto && !g.submittedByName.isBlank { Text("Shared by \(g.submittedByName)").font(.nt(size: 12)).foregroundColor(.muted) }
            if !g.url.isBlank { Pill(text: "Official link", filled: false, expand: true) { Outbound.openUrl(g.url) } }
            extra()
        }
    }
}

private struct GovSubmitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var source = ""
    @State private var url = ""
    @State private var summary = ""
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading("Share an announcement")
                Field("Title", Binding(get: { title }, set: { title = String($0.prefix(200)) }))
                Field("Source (e.g. ICP, MOHRE, RTA)", Binding(get: { source }, set: { source = String($0.prefix(80)) }))
                Field("Official link (https://...)", Binding(get: { url }, set: { url = String($0.trimmed.prefix(500)) }), keyboard: .URL)
                Field("Short summary", Binding(get: { summary }, set: { summary = String($0.prefix(1000)) }), singleLine: false, minLines: 3)
                Note("FCB Dubai checks it before it appears. Please share only official government sources.")
                PrimaryButton("Send", enabled: title.trimmed.count >= 3 && url.hasPrefix("https://")) {
                    launch {
                        do { try await Graph.gov.submit(title: title, source: source, url: url, summary: summary)
                             Toast.show("Sent to FCB Dubai for approval"); dismiss() }
                        catch { Toast.show("Could not send: \(error.localizedDescription)") }
                    }
                }
                SecondaryButton("Cancel") { dismiss() }
            }.padding(fit(20))
        }.background(Color.lavender.ignoresSafeArea())
    }
}

// =====================================================================================
// Walkers: today's steps, daily goal, weekly history, opt-in leaderboard, walking groups
// =====================================================================================
struct WalkersScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @ObservedObject private var steps = Steps.shared
    @State private var goal = Graph.local205.stepGoal
    @State private var optIn = Graph.local205.leaderboardOptIn
    @State private var tab = "My steps"
    @State private var days: [String: Int] = Graph.local205.stepDays()
    @StateObject private var rows = LiveList<WalkerRow>(Graph.walkers.leaderboardQuery, map: WalkersRepo.mapRows)
    @Environment(\.scenePhase) private var phase

    private func n(_ v: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
    private func dayLetter(_ key: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: key) else { return "" }
        let g = DateFormatter(); g.locale = Locale(identifier: "en_US"); g.dateFormat = "EEE"
        return String(g.string(from: d).prefix(2))
    }

    var body: some View {
        Screen("Walkers", onBack: { nav.back() }, subtitle: sectionSubtitle("walkers")) {
            WalkersInterestedPill()   // 2.3.0 #52
            ChipRow(options: ["My steps", "Leaderboard", "Walking groups"], selected: tab) { tab = $0 }
            switch tab {
            case "My steps":
                if !steps.healthAvailable && !steps.motionAvailable { Note("This phone has no step counter.") }
                else if !steps.granted {
                    NtCard {
                        Text("Count your steps").font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                        Text("Walkers reads your step count from Apple Health (your iPhone's pedometer). Steps only. No location is used.")
                            .font(.nt(size: 13)).foregroundColor(.muted)
                        PrimaryButton("Allow step count") { launch { await steps.requestAccess(); days = Graph.local205.stepDays() } }
                    }
                }
                GradientCard {
                    Text("Today").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                    Text(n(steps.today)).font(.nt(size: 34, weight: .bold)).foregroundColor(.white)
                    ProgressView(value: min(max(Double(steps.today) / Double(max(goal, 1)), 0), 1)).tint(.white)
                    Text("Goal \(n(goal)) steps").font(.nt(size: 12)).foregroundColor(.white.opacity(0.85)).padding(.top, fit(4))
                    if steps.granted && !steps.source.isEmpty { Text("From \(steps.source)").font(.nt(size: 11)).foregroundColor(.white.opacity(0.7)) }
                }
                NtCard {
                    Heading("Daily goal")
                    ChipRow(options: ["4000", "6000", "8000", "10000"], selected: String(goal)) { v in goal = Int(v) ?? 6000; Graph.local205.stepGoal = goal }
                }
                NtCard {
                    Heading("This week")
                    let week = WalkersRepo.weekDays()
                    let top = max(goal, week.map { days[$0] ?? 0 }.max() ?? 0, 1)
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(week, id: \.self) { d in
                            let v = days[d] ?? 0
                            VStack(spacing: fit(4)) {
                                RoundedRectangle(cornerRadius: fit(6)).fill(v >= goal ? Color.indigo : Color.lavenderChip)
                                    .frame(width: 18, height: CGFloat(max(90 * v / top, 2)))
                                Text(dayLetter(d)).font(.nt(size: 11)).foregroundColor(.muted)
                            }.frame(maxWidth: .infinity)
                        }
                    }.frame(height: fit(120), alignment: .bottom)
                    Text("Week total \(n(week.reduce(0) { $0 + (days[$1] ?? 0) })) steps").font(.nt(size: 12)).foregroundColor(.muted)
                }
                NtCard {
                    SwitchRow(label: "Join the weekly leaderboard", checked: optIn, sub: "Shares only your name and daily step totals with members") { on in
                        optIn = on; Graph.local205.leaderboardOptIn = on
                        launch {
                            if on { try? await Graph.walkers.upload(Graph.local205.stepDays(), goal: goal) } else { await Graph.walkers.optOut() }
                        }
                    }
                }
                Note("Steps come from your iPhone's own count, so nothing is lost while the app is closed.")
            case "Leaderboard":
                if !optIn { Note("Join the leaderboard on My steps to appear here.") }
                if rows.items.isEmpty { Empty("No walkers this week yet.") }
                PagedList(indexed: rows.items) { i, r in
                    NtCard {
                        HStack {
                            Text("\(i + 1)").font(.nt(size: 13, weight: .bold)).foregroundColor(i < 3 ? .white : .brandText)
                                .frame(width: fit(30), height: fit(30)).background(Circle().fill(i < 3 ? Color.indigo : Color.lavenderChip))
                            Text(r.name).font(.nt(size: 15, weight: .semibold)).padding(.leading, fit(10))
                            Spacer()
                            Text("\(n(r.weekTotal)) steps").font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                        }
                    }
                }
            default:
                WalkGroups(canLadies: session.state.user?.isFemale == true || session.state.isAdmin, admin: session.state.isAdmin)
            }
        }
        .onAppear { Graph.local205.markOpened("walkers") }
        .task { await steps.refresh(); days = Graph.local205.stepDays() }
        .onChange(of: phase) { p in if p == .active { launch { await steps.refresh(); days = Graph.local205.stepDays() } } }
    }
}

private struct WalkGroups: View {
    let canLadies: Bool
    let admin: Bool
    @State private var ladies = false
    @State private var creating = false
    @StateObject private var groups = LiveList<WalkGroup>(Graph.walkers.groupsQuery(ladies: false), map: WalkersRepo.mapGroups)
    var body: some View {
        if canLadies {
            ChipRow(options: ["Everyone", "Ladies only"], selected: ladies ? "Ladies only" : "Everyone") { v in
                ladies = v == "Ladies only"; groups.attach(Graph.walkers.groupsQuery(ladies: ladies))
            }
        }
        (Text("Walkers group alerts go only to members who tapped ") + Text("Interested").bold())
            .font(.nt(size: 12)).foregroundColor(.muted)
        PrimaryButton("Start a walking group") { creating = true }
        if groups.items.isEmpty { Empty("No walking groups yet. Start one!") }
        PagedList(groups.items, resetKey: ladies ? "1" : "0") { g in
            WalkGroupCardV230(g: g, joined: g.members.contains(Graph.uid ?? ""), canDelete: g.createdBy == (Graph.uid ?? "") || admin)   // 2.3.0 #50 #52
        }
        Color.clear.frame(height: 0).sheet(isPresented: $creating) { WalkGroupSheetV230(canLadies: canLadies) }   // 2.3.0 #51 #52
    }
}

private struct WalkGroupSheet: View {
    let canLadies: Bool
    init(canLadies: Bool) { self.canLadies = canLadies }
    @Environment(\.dismiss) private var dismiss
    @State private var park = ""
    @State private var gname = ""
    @State private var daily = "10000"
    @State private var milestone = ""
    @State private var note = ""
    @State private var ladies = false
    @State private var at: Int64 = 0 // set in onAppear (2.3.0 #51)
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading("Walking group")
                Field("Group name (e.g. Thekkepuram 10K Club)", Binding(get: { gname }, set: { gname = String($0.prefix(60)) }))
                HStack(spacing: fit(8)) {
                    Field("Daily steps", Binding(get: { daily }, set: { daily = String($0.filter { $0.isNumber }.prefix(6)) }), keyboard: .numberPad)
                    Field("Group milestone", Binding(get: { milestone }, set: { milestone = String($0.filter { $0.isNumber }.prefix(9)) }), keyboard: .numberPad)
                }
                Field("Park or place (optional, walk anytime anywhere)", Binding(get: { park }, set: { park = String($0.prefix(80)) }))
                DateTimeRow(at: $at, defaultHour: 18)
                if canLadies { SwitchRow(label: "Ladies only", checked: ladies) { ladies = $0 } }
                Field("Note (optional)", Binding(get: { note }, set: { note = String($0.prefix(300)) }), singleLine: false, minLines: 2)
                PrimaryButton("Create", enabled: gname.trimmed.count >= 2 || park.trimmed.count >= 2) {
                    launch {
                        var g = WalkGroup(park: park.trimmed, time: park.trimmed.isEmpty ? nowMs() + 30 * 86_400_000 : max(at, nowMs()), ladiesOnly: ladies, note: note)
                        g.name = gname.trimmed; g.daily = Int(daily) ?? 0; g.milestone = Int(milestone) ?? 0
                        do { try await Graph.walkers.createGroup(g); dismiss() }
                        catch { Toast.show("Could not create: \(error.localizedDescription)") }
                    }
                }
                SecondaryButton("Cancel") { dismiss() }
            }.padding(fit(20))
        }.background(Color.lavender.ignoresSafeArea())
    }
}

// =====================================================================================
// Saved posts (More > Saved)
// =====================================================================================
struct SavedScreen: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var st = V205State.shared
    @State private var posts: [Post]? = nil
    var body: some View {
        Screen("Saved", onBack: { nav.back() }) {
            if let list = posts {
                let visible = list.filter { !st.blocked.keys.contains($0.posterUid) }
                if visible.isEmpty { Empty("Nothing saved yet. Tap Save on any post.") }
                else {
                    PagedList(visible) { p in
                        PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) },
                                 onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) }, showStatus: true)
                    }
                }
            } else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
        }
        .task(id: st.saved) { posts = await Graph.engage.posts(st.saved) }
    }
}

// =====================================================================================
// Blocked members (More > Blocked members), 2.0.6
// =====================================================================================
struct BlockedScreen: View {
    @EnvironmentObject var nav: Nav
    @ObservedObject private var st = V205State.shared
    var body: some View {
        Screen("Blocked members", onBack: { nav.back() }) {
            if st.blocked.isEmpty { Empty("You have not blocked anyone. Open a post and tap Block this member.") }
            ForEach(st.blocked.keys.sorted(), id: \.self) { uid in
                NtCard {
                    HStack(spacing: fit(10)) {
                        Text((st.blocked[uid] ?? "").ifBlank("Member")).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Pill(text: "Unblock", filled: false) { launch { await Graph.engage.unblock(uid) } }
                    }
                }
            }
            Note("Posts from blocked members are hidden from you. FCB Dubai admins are told when you block someone.")
        }
    }
}
