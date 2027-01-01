import SwiftUI
import FirebaseFirestore

// Port of ui/V205Ui.kt (Android 2.0.5). Only new elements, built from the existing components and colours.

extension Color { static let onlineGreen = Color(argb: 0xFF2E9E4F) }

/// Shared 2.0.5 state the views observe: saved ids, top badges, Ameen taps.
@MainActor
final class V205State: ObservableObject {
    static let shared = V205State()
    @Published var saved: [String] = Graph.local205.savedIds()
    @Published var badgeTops: [String: String] = [:]
    @Published var tick = 0
    private var savedReg: ListenerRegistration?
    private var blockedReg: ListenerRegistration?
    @Published var blocked: [String: String] = Graph.local205.blockedNames()
    private var badgesLoadedAt: Int64 = 0

    func start() {
        if savedReg == nil, let d = Graph.engage.savedDoc() {
            savedReg = d.addSnapshotListener { [weak self] s, _ in
                let ids = (s?.data() ?? [:]).strList("ids")
                Graph.local205.setSavedIds(ids)
                self?.saved = ids
            }
        }
        if blockedReg == nil, let d = Graph.engage.blockedDoc() {
            blockedReg = d.addSnapshotListener { [weak self] s, _ in
                let m = EngageRepo.blockedMap(s?.data() ?? [:])
                Graph.local205.setBlocked(m)
                self?.blocked = m
            }
        }
        if nowMs() - badgesLoadedAt > 10 * 60_000 {
            badgesLoadedAt = nowMs()
            launch { self.badgeTops = await Graph.community.badgeTops() }
        }
    }
    func stop() { savedReg?.remove(); savedReg = nil; blockedReg?.remove(); blockedReg = nil }

    func toggleSave(_ id: String) {
        saved = saved.contains(id) ? saved.filter { $0 != id } : [id] + saved
        launch { await Graph.engage.toggleSave(id) }
    }
    func ameen(_ p: Post) { launch { _ = await Graph.engage.ameen(p); self.tick += 1 } }
}

// ---------------------------------------------------------------------------------------------
// Header pill: "1,248 members | ● 86 online" (Ask AI pill style, left of the bell)
// ---------------------------------------------------------------------------------------------
struct MembersPill: View {
    @State private var members: Int? = OnlineCache295.members
    @State private var online: Int? = OnlineCache295.online
    /// false while Home is covered by another screen (NavigationStack keeps Home alive underneath)
    @State private var homeShown = true
    @Environment(\.scenePhase) private var scenePhase
    private func f(_ n: Int?) -> String {
        guard let n = n else { return "–" }
        if n < 1_000 { return "\(n)" }
        if n < 10_000 {
            let tenths = n / 100
            return tenths % 10 == 0 ? "\(tenths / 10)K" : "\(tenths / 10).\(tenths % 10)K"
        }
        if n < 1_000_000 { return "\(n / 1_000)K" }
        let tenthsM = n / 100_000
        return tenthsM % 10 == 0 ? "\(tenthsM / 10)M" : "\(tenthsM / 10).\(tenthsM % 10)M"
    }
    var body: some View {
        HStack(spacing: 0) {
            Text("\(f(members))").font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText).lineLimit(1)
            Rectangle().fill(Color.line).frame(width: 1, height: fit(14)).padding(.horizontal, fit(8))
            Circle().fill(Color.onlineGreen).frame(width: fit(7), height: fit(7))
            Text(" \(f(online.map { max($0, 1) }))").font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText).lineLimit(1)
        }
        .padding(.horizontal, Compact.card).padding(.vertical, fit(8)).background(Capsule().fill(Color.cardBg))
        .onAppear { homeShown = true }
        .onDisappear { homeShown = false }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                if homeShown {
                    await Graph.community.ping()
                    if let m = await Graph.community.membersCount() { members = m; OnlineCache295.members = m }
                    if let o = await Graph.community.onlineCount() { let c = max(o, 1); online = c; OnlineCache295.online = c }
                }
                try? await Task.sleep(nanoseconds: 180_000_000_000)   // 2.9.1 battery/data: refresh every 3 min (matches 3-min ping throttle & 5-min online window), paused in background
            }
        }
    }
}

/// Small red unread count on a home tile ("9+" above 9).
struct UnreadBadge: View {
    let n: Int
    var body: some View {
        if n > 0 {
            Text(n > 9 ? "9+" : "\(n)").font(.nt(size: 10, weight: .bold)).foregroundColor(.white)
                .padding(.horizontal, fit(4)).frame(minWidth: fit(18), minHeight: fit(18)).background(Capsule().fill(Color.urgentRed))
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Badges: one (the top) badge beside a name; tapping lists every achievement
// ---------------------------------------------------------------------------------------------
struct NameWithBadge: View {
    let prefix: String
    let name: String
    let uid: String
    var size: CGFloat = 12
    @ObservedObject private var st = V205State.shared
    @State private var open = false
    var body: some View {
        HStack(spacing: 0) {
            Text("\(prefix)\(name)").font(.nt(size: size)).foregroundColor(.muted)
            if FirstMember.isFirst(uid) { FirstPill() }
            if let b = Badge.of(st.badgeTops[uid]), b != .creator {
                Button { open = true } label: { Text(" \(b.emoji)").font(.nt(size: size)) }.buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $open) { AchievementsSheet(uid: uid, name: name) }
    }
}

struct AchievementsSheet: View {
    let uid: String
    let name: String
    @Environment(\.dismiss) private var dismiss
    @State private var list: [Badge]? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Heading(name.isBlank ? "Achievements" : "\(name)'s achievements")
            if FirstMember.isFirst(uid) { FirstAchievementRow() }
            if let l0 = list {
                let l = l0.filter { $0 != .creator }
                if l.isEmpty && !FirstMember.isFirst(uid) { Text("No achievements yet.").foregroundColor(.muted) }
                ForEach(l, id: \.self) { AchievementRow(b: $0) }
            } else { ProgressView().tint(.accentText) }
            Spacer()
            SecondaryButton("Close") { dismiss() }
        }
        .padding(fit(16)).background(Color.lavender.ignoresSafeArea())
        .presentationDetents([.medium])
        .task { list = await Graph.community.badgesOf(uid) }
    }
}

struct AchievementRow: View {
    let b: Badge
    var body: some View {
        HStack(spacing: Compact.gap) {
            Text(b.emoji).font(.nt(size: 16)).frame(width: fit(36), height: fit(36)).background(Circle().fill(Color.lavenderChip))
            VStack(alignment: .leading, spacing: 2) {
                Text(b.label).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                Text(b.how).font(.nt(size: 12)).foregroundColor(.muted)
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------
// Post card extras: pinned, resolved, days left, seen by, Ameen, bookmark
// ---------------------------------------------------------------------------------------------
struct PostTopChips: View {
    let p: Post
    var body: some View {
        if p.pinned { TagChip("Pinned") }
        if p.resolved { TagChip("Resolved ✓", bg: Color(argb: 0xFFDFF3E4), fg: Color(argb: 0xFF1E6B34)) }
    }
}

func daysLeftText(_ p: Post) -> String? {
    if p.status != "approved" || p.closed { return nil }
    if p.noExpiry && p.isSeeker { return "No expiry" }   // 2.8.4: seekers stay until they get a job
    guard let d = p.daysLeft(), d > 0 else { return nil }
    return d == 1 ? "1 day left" : "\(d) days left"
}

struct PostFooterLine: View {
    let p: Post
    /// 3.0.9: in the feed card the days left are beside the photo, and this line stands beside the reactions
    var compact = false
    @ObservedObject private var st = V205State.shared
    @ObservedObject private var seen308 = SeenBy308.shared
    var body: some View {
        let seenN = seen308.count(for: p.id, baseline: p.views)
        HStack(spacing: fit(8)) {
            if !compact, let t = daysLeftText(p) { Text(t).font(.nt(size: 12)).foregroundColor(.muted) }
            if seenN > 0 { Text("Seen by \(seenN)").font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1).fixedSize(horizontal: true, vertical: false) }
            if p.cat == .demise {
                let mine = st.tick >= 0 && Graph.local205.ameened(p.id)
                Button { st.ameen(p) } label: {
                    Text("🤲 Ameen" + (p.ameen > 0 ? " · \(p.ameen)" : "")).font(.nt(size: 12, weight: .semibold)).foregroundColor(.brandText)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, fit(8)).padding(.vertical, 2).background(Capsule().fill(mine ? Color.lavenderChip : Color.clear))
                }.buttonStyle(.plain).disabled(mine)
            }
            if !compact { Spacer() }
            let on = st.saved.contains(p.id)
            Button { st.toggleSave(p.id) } label: {
                Text(on ? "Saved" : "Save").font(.nt(size: 12, weight: .semibold)).foregroundColor(on ? .brandText : .muted)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, fit(8)).padding(.vertical, fit(3)).background(Capsule().fill(on ? Color.lavenderChip : Color.clear)).contentShape(Capsule())
            }.buttonStyle(.plain)
        }
        .modifier(SeenOnPause(p: p))   // 2.3.1 #67
    }
}

/// "New since your last visit" divider in each feed.
struct NewSinceDivider: View {
    var body: some View {
        HStack(spacing: 0) {
            Rectangle().fill(Color.violet.opacity(0.4)).frame(height: 1)
            Text("  New since your last visit  ").font(.nt(size: 12, weight: .semibold)).foregroundColor(.accentText).fixedSize()
            Rectangle().fill(Color.violet.opacity(0.4)).frame(height: 1)
        }.padding(.vertical, 2)
    }
}

/// Index of the divider in a newest-first list (-1 = none).
func dividerIndex(_ list: [Post], since: Int64) -> Int {
    func at(_ p: Post) -> Int64 { p.approvedAt > 0 ? p.approvedAt : p.createdAt }
    guard let idx = list.firstIndex(where: { at($0) <= since && !$0.pinned }) else { return -1 }
    let newCount = list.filter { at($0) > since && !$0.pinned }.count
    return (newCount == 0 || idx <= 0) ? -1 : idx
}

// ---------------------------------------------------------------------------------------------
// Post detail: 2.0.5 actions
// ---------------------------------------------------------------------------------------------
struct PostDetail205: View {
    let p: Post
    let mine: Bool
    let isAdmin: Bool
    let onConfirm: (ConfirmSpec) -> Void
    let onGone: () -> Void
    var adminAtBottom: Bool = true   // 3.0.0 (build 46)
    @ObservedObject private var st = V205State.shared
    @ObservedObject private var seen308 = SeenBy308.shared
    @StateObject private var helping: LiveDoc<Bool>
    @State private var showUntil = false

    init(p: Post, mine: Bool, isAdmin: Bool, onConfirm: @escaping (ConfirmSpec) -> Void, onGone: @escaping () -> Void) {
        self.p = p; self.mine = mine; self.isAdmin = isAdmin; self.onConfirm = onConfirm; self.onGone = onGone
        let ref = Graph.engage.helpingRef(p) ?? Graph.db.collection("posts").document(p.id).collection("helpers").document("_")
        _helping = StateObject(wrappedValue: LiveDoc(ref) { $0.exists ? true : nil })
    }

    var body: some View {
        Group {
            if p.status == "approved" && p.cat == .demise {
                let done = st.tick >= 0 && Graph.local205.ameened(p.id)
                Pill(text: "🤲 Ameen" + (done || p.ameen > 0 ? " · \(p.ameen)" : ""), filled: !done, enabled: !done, expand: true) { st.ameen(p) }
            }
            if p.status == "approved" && !mine && !p.resolved && (p.cat == .blood || p.cat == .help) {
                let h = helping.value == true
                Pill(text: h ? "You offered to help ✓" : "I can help", filled: false, enabled: !h, expand: true) {
                    launch { try? await Graph.engage.offerHelp(p); Toast.show("Thank you. Please call or WhatsApp them too.") }
                }
            }
            HStack(spacing: Compact.gap) {
                if let t = daysLeftText(p) { Text(t).font(.nt(size: 13)).foregroundColor(.muted) }
                let seenN = seen308.count(for: p.id, baseline: p.views)
                if seenN > 0 { Text("Seen by \(seenN)").font(.nt(size: 13)).foregroundColor(.muted) }
            }

            // the poster: resolve, extend (max twice = 30 days), let it go
            // 2.2.1: hidden on Demise News and whenever there is no button to show
            if mine && p.cat != .demise && ["approved", "expired"].contains(p.status) && !p.closed
                && ((p.cat.canResolve && !p.resolved) || (!p.noExpiry && !p.cat.isTravel) || (p.stillPingAt > 0 && p.stillOpenAt < p.stillPingAt)) {
                NtCard {
                    Heading("Keep or close")
                    StillAvailableActions(p: p, onGone: onGone)
                    let left = p.daysLeft()
                    if !p.noExpiry, let l = left {
                        Note(p.status == "expired" ? "This post has ended." : "Stays in the app for \(l) more day\(l == 1 ? "" : "s").")
                    }
                    if p.cat.canResolve && !p.resolved {
                        Pill(text: "Mark as resolved", filled: false, expand: true) { launch { try? await Graph.engage.resolve(p) } }
                    }
                    if !p.noExpiry && !p.cat.isTravel {
                        let canExtend = p.extendCount < Expiry.MAX_EXTENDS || isAdmin
                        HStack(spacing: Compact.gap) {
                            Pill(text: "Extend 5 days", filled: true, enabled: canExtend, expand: true) {
                                launch {
                                    do { try await Graph.engage.extend(p) } catch { Toast.show("Could not extend. Please try again.") }
                                }
                            }
                            Pill(text: "Let it go", filled: false, expand: true) {
                        onConfirm(ConfirmSpec(
                            title: "Let this post go?",
                            text: "Are you sure you want to close this post now? It will be removed from the live feed immediately.",
                            confirm: "Yes, let it go"
                        ) {
                            launch {
                                do { try await Graph.posts.close(p); onGone() }
                                catch { Toast.show("Could not close this post. Please try again.") }   // next update: show the error instead of failing silently
                            }
                        })
                    }
                        }
                        if !canExtend { Note("A post can be extended once (+5 days, 10 days in all). Ask FCB Dubai if it needs longer.") }
                    }
                }
            }

            // admins: pin one post per tab, and "Show until"
            // 3.0.0 (build 46): admin display options moved into the single Admin section at the very bottom (PostAdminSection300)
            if !adminAtBottom && isAdmin && p.status == "approved" {
                NtCard {
                    Heading("Admin · display")
                    SwitchRow(label: "Pin to the top of \(Tabs.forCat(p.cat).label)", checked: p.pinned, sub: "One pinned post per tab") { on in
                        launch { try? await Graph.engage.pin(p, on) }
                    }
                    // 3.0.2: "Pin to Upcoming Events on Home" toggle removed; Home shows all open upcoming events automatically
                    HStack {
                        Text(p.noExpiry ? "Show until: No expiry" : "Show until: \(fmtDateTime(p.expiresAt))")
                            .font(.nt(size: 13)).foregroundColor(.muted)
                        Spacer()
                        Pill(text: "Change", filled: false) { showUntil = true }
                    }
                    if p.extendCount >= Expiry.MAX_EXTENDS {
                        Pill(text: "Extend 10 more days", filled: false, expand: true) {
                            launch { try? await Graph.engage.setShowUntil(p, max(p.expiresAt, nowMs()) + Expiry.DAYS * Expiry.DAY) }
                        }
                    }
                }
            }
        }
        .task { if p.status == "approved" { await Graph.engage.markSeen(p) } }
        .sheet(isPresented: $showUntil) {
            ShowUntilSheet(current: (!p.noExpiry && p.expiresAt > 0) ? p.expiresAt : nil) { ms in
                showUntil = false
                launch { try? await Graph.engage.setShowUntil(p, ms) }
            }
        }
    }
}

/// Admin "Show until" date picker with a No expiry option. onPick(nil) = no expiry.
struct ShowUntilSheet: View {
    let current: Int64?
    let onPick: (Int64?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    var body: some View {
        VStack(spacing: Compact.gap) {
            Heading("Show until")
            DatePicker("", selection: $date, in: Date()..., displayedComponents: .date).datePickerStyle(.graphical).labelsHidden().tint(.brandText)
            PrimaryButton("Show until this date") {
                let end = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: date) ?? date
                onPick(Int64(end.timeIntervalSince1970 * 1000))
            }
            SecondaryButton("No expiry") { onPick(nil) }
            SecondaryButton("Cancel") { dismiss() }
        }
        .padding(fit(16)).background(Color.lavender.ignoresSafeArea())
        .onAppear { date = dateOf(current ?? (nowMs() + Expiry.DAYS * Expiry.DAY)) }
    }
}

/// Report a post: reason chips; one report per member; 3 reports hide the post until an admin reviews it.
struct ReportSheet: View {
    let p: Post
    @Environment(\.dismiss) private var dismiss
    @State private var reason: String? = nil
    @State private var note = ""
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Heading("Report this post")
            ChipRow(options: EngageRepo.reasons.map { $0.1 }, selected: reason) { reason = $0 }
            Field("Anything to add? (optional)", Binding(get: { note }, set: { note = String($0.prefix(300)) }), singleLine: false, minLines: 2)
            PrimaryButton("Send", enabled: reason != nil, busy: busy) {
                let key = EngageRepo.reasons.first { $0.1 == reason }?.0 ?? "other"
                busy = true
                launch {
                    do { try await Graph.engage.flag(p, reason: key, note: note); Toast.show("Thank you. FCB Dubai admins will review it.") }
                    catch { Toast.show("You have already reported this post.") }
                    busy = false; dismiss()
                }
            }
            SecondaryButton("Cancel") { dismiss() }
            Spacer()
        }
        .padding(fit(16)).background(Color.lavender.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }
}

// ---------------------------------------------------------------------------------------------
// Welcome & house rules (full screen, no skip). Text from config/welcome, with the in-app default.
// ---------------------------------------------------------------------------------------------
struct HouseRulesScreen: View {
    let me: UserProfile?
    var onAgreed: (() -> Void)? = nil
    var onBack: (() -> Void)? = nil
    @StateObject private var live = LiveDoc<WelcomeText>(Graph.community.welcomeRef) { WelcomeText.from($0.data()) }
    @State private var busy = false
    @State private var err: String? = nil

    var body: some View {
        let text = live.value ?? WelcomeText()
        VStack(spacing: 0) {
            LogoHeader()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    GradientCard {
                        if !text.bismillah.isBlank {
                            Text(text.bismillah).font(.nt(size: 14)).foregroundColor(.white.opacity(0.92))
                                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                            Spacer().frame(height: fit(6))
                        }
                        Text(text.title.replacingOccurrences(of: "{firstName}", with: (me?.firstName).flatMap { $0.isBlank ? nil : $0 } ?? "friend"))
                            .font(.nt(size: 24, weight: .bold)).foregroundColor(.white)
                        Spacer().frame(height: fit(6))
                        Text(text.body).font(.nt(size: 14)).foregroundColor(.white.opacity(0.92))
                    }
                    NtCard {
                        Heading("Our house rules")
                        ForEach(text.rules.indices, id: \.self) { i in
                            HStack(alignment: .top, spacing: Compact.gap) {
                                Text("\(i + 1)").font(.nt(size: 12, weight: .bold)).foregroundColor(.brandText)
                                    .frame(width: fit(26), height: fit(26)).background(Circle().fill(Color.lavenderChip))
                                Text(text.rules[i]).font(.nt(size: 14)).foregroundColor(.ink).padding(.top, fit(3))
                            }
                        }
                    }
                    Text(text.closing).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    if let e = err { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }
                    if let onAgreed = onAgreed {
                        PrimaryButton(text.button, busy: busy) {
                            busy = true; err = nil
                            launch {
                                do { try await Graph.community.agreeRules(text.version); onAgreed() }
                                catch { err = "Could not save. Please check your connection and try again." }
                                busy = false
                            }
                        }
                    } else if let onBack = onBack { SecondaryButton("Back") { onBack() } }
                    Spacer().frame(height: fit(24))
                }.padding(.horizontal, Compact.card)
            }
        }
        .background(Color.lavender.ignoresSafeArea())
    }
}

/// "Your profile is N% done" until it is complete.
struct ProfileProgressRow: View {
    let me: UserProfile?
    let onOpen: () -> Void
    var body: some View {
        if let pct = me?.profilePercent, pct < 100 {
            NtCard(onClick: onOpen) {
                Text("Your profile is \(pct)% done").font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                ProgressView(value: Double(pct) / 100).tint(.brandText)
                Text("Tap to complete it").font(.nt(size: 12)).foregroundColor(.muted)
            }
        }
    }
}

/// Quiet hours: a member-set night window; notifications arrive silently.
struct QuietHoursCard: View {
    @State private var on = Graph.local205.quietOn
    @State private var start = Graph.local205.quietStart
    @State private var end = Graph.local205.quietEnd
    private func hm(_ m: Int) -> String {
        let h = (m / 60) % 12
        return String(format: "%d:%02d %@", h == 0 ? 12 : h, m % 60, m / 60 < 12 ? "am" : "pm")
    }
    private func dateFor(_ m: Int) -> Date { Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date() }
    private func minutes(_ d: Date) -> Int { let c = Calendar.current.dateComponents([.hour, .minute], from: d); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }
    var body: some View {
        NtCard {
            Heading("Quiet hours")
            SwitchRow(label: "Quiet hours", checked: on, sub: "Notifications arrive silently during this time") { v in
                on = v; Graph.local205.quietOn = v
            }
            if on {
                HStack(spacing: Compact.gap) {
                    DatePicker("From \(hm(start))", selection: Binding(get: { dateFor(start) }, set: { start = minutes($0); Graph.local205.quietStart = start }),
                               displayedComponents: .hourAndMinute).font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).tint(.brandText)
                }
                HStack(spacing: Compact.gap) {
                    DatePicker("To \(hm(end))", selection: Binding(get: { dateFor(end) }, set: { end = minutes($0); Graph.local205.quietEnd = end }),
                               displayedComponents: .hourAndMinute).font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).tint(.brandText)
                }
            }
        }
    }
}
