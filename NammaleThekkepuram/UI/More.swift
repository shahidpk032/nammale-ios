import SwiftUI

// Port of ui/More.kt: More, Invite, Feedback, Ask AI, Our Businesses, Settings, Notification settings.





// =====================================================================================
// More
// =====================================================================================
struct MoreScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }

    var body: some View {
        Screen("More", onBack: { nav.back() }) {
            // 3.0.3: More stays clean — the Member Card and Exclusive Member Offers live inside the Member Card screen (Member Card row below)
            profile
            // 3.0.2: My Tharavadu lives only in the Home header pill; the Dark mode switch moved into Settings
            SlimAchievementsCard()   // 2.3.0 (5) #60 + 2.8.3 medals
            SectionHead("My account")
            RowList {
                ListRow("card", "Member Card") { nav.go(.memberCard) }
                ListRow("myposts", "My posts") { nav.go(.myposts) }
                ListRow("saved", "Saved") { nav.go(.saved) }
                ListRow("card", "My documents", last: true) { nav.go(.documents) }
            }
            SectionHead("Community")
            RowList {
                ListRow("medal", "Daily 60-Second Challenge", "5 daily questions & Tharavadu leaderboard") { nav.go(.dailyQuiz) }
                ListRow("support", "Support Thekkepuram") { nav.go(.support) }
                ListRow("invite", "Invite", "Share your personal link on WhatsApp") { nav.go(.invite) }
                ListRow("feedback", "Feedback") { nav.go(.feedback) }
                ListRow("rules", "House rules", last: true) { nav.go(.rules) }
            }
            if session.state.isAdmin { admin }
            SectionHead("App")
            RowList {
                ListRow("bell", "Notifications") { nav.go(.notifications) }
                ListRow("blocked", "Blocked members") { nav.go(.blocked) }
                ListRow("settings", "Settings", last: true) { nav.go(.settings) }
            }
            Note("An initiative by FCB Dubai · v" + version)
        }
        .refreshable { try? await Task.sleep(nanoseconds: 400_000_000) }
        .fab(Route?.none)
    }

    private var profile: some View {
        let me = session.state.user
        let pct = me?.profilePercent ?? 0
        return Button { nav.go(.profile) } label: {
            HStack(spacing: fit(14)) {
                ProfileRing(pct: pct) { nav.go(.profile) }
                VStack(alignment: .leading, spacing: 2) {
                    Text((me?.fullName ?? "").ifBlank("Your profile")).font(.head(19)).foregroundColor(.white)
                    Text([me?.houseName ?? "", "Profile \(pct)% done"].filter { !$0.isBlank }.joined(separator: " · ")).font(.nt(size: 14)).foregroundColor(.onDark)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: fit(14), weight: .semibold)).foregroundColor(.white)
            }
            .padding(fit(16)).background(RoundedRectangle(cornerRadius: Corner.card).fill(Color.indigo)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var admin: some View {
        SectionHead("Admin")
        RowList {
            ListRow("committee", "Committee", "Private, between admins") { nav.go(.committee) }
            ListRow("members", "Members") { nav.go(.adminMembers) }
            ListRow("admin", "Admin panel", last: true) { nav.go(.admin) }
        }
    }
}

// =====================================================================================
// Invite by email (with the WhatsApp fallback when the Spark email quota is used up)
// =====================================================================================
struct InviteScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var invites = LiveList<Invite>(Graph.invites.mineQuery()) { $0.invites() }
    @State private var email = ""
    @State private var bulk = ""
    @State private var busy = false
    @State private var message: String? = nil
    /// emails whose invite is saved but still has to go out through WhatsApp
    @State private var viaWhatsApp: [String] = []

    private func sendAll(_ emails: [String]) {
        busy = true; message = nil
        launch {
            var sent = 0; var quotaHit = false
            var failed: [String] = []; var wa: [String] = []
            for e in emails {
                switch await Graph.invites.send(e, sendEmail: !quotaHit) {
                case .emailSent: sent += 1
                case .quotaExceeded: quotaHit = true; wa.append(e.trimmed.lowercased())
                case .saved: wa.append(e.trimmed.lowercased())
                case .failed(let r): failed.append("\(e): \(r)")
                }
            }
            viaWhatsApp = unique(viaWhatsApp + wa)
            var m = ""
            if sent > 0 { m += "\(sent) invite email\(sent == 1 ? "" : "s") sent. " }
            if !wa.isEmpty { m += "\(wa.count) saved: today's email limit is used up, so send \(wa.count == 1 ? "it" : "them") through WhatsApp below. " }
            if !failed.isEmpty { m += failed.joined(separator: "; ") }
            message = m.trimmed
            busy = false
        }
    }

    var body: some View {
        let myUid = Graph.uid ?? ""
        let myName = Graph.me.fullName.trimmed
        let encUid = myUid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? myUid
        let encName = myName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? myName
        let personalLink = "https://nammale-live-rates.mshahid.workers.dev/invite?ref=\(encUid)&by=\(encName)"
        let personalShareText = "Assalamu Alaikum! Join me on NAMMALE THEKKEPURAM — our Thekkepuram community app in the UAE.\n\nTap my invite link to join:\n\(personalLink)"
        Screen("Invite", onBack: { nav.back() }) {
            NtCard(bg: .lavenderChip) {
                Heading("Your personal invite link")
                Text("Share your link directly on WhatsApp — no email needed. When someone joins through your link, you are recorded as their inviter.")
                    .font(.nt(size: 13)).foregroundColor(.muted)
                Text(personalLink).font(.nt(size: 12, weight: .medium)).foregroundColor(.brandText)
                PrimaryButton("Share on WhatsApp") { Outbound.whatsAppGroup(personalShareText) }
                HStack(spacing: fit(8)) {
                    Pill(text: "Copy link", filled: false, expand: true) {
                        UIPasteboard.general.string = personalLink
                        Toast.show("Invite link copied")
                    }
                    Pill(text: "More apps", filled: false, expand: true) {
                        let av = UIActivityViewController(activityItems: [personalShareText], applicationActivities: nil)
                        UIApplication.shared.connectedScenes
                            .compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }
                            .first?.present(av, animated: true)
                    }
                }
            }
            NtCard {
                Heading("Invite by email")
                Field("Invitee's email", Binding(get: { email }, set: { email = $0.trimmed }), keyboard: .emailAddress)
                PrimaryButton("Send", enabled: email.contains("@"), busy: busy) { let e = email; email = ""; sendAll([e]) }
                Note("The invitee gets a sign-in link by email. After they fill in their details, FCB Dubai admins approve them. Your name is recorded as the inviter.")
            }
            if session.state.isAdmin {
                NtCard {
                    Heading("Bulk invite (admins)")
                    Field("Paste emails (comma, space or new line)", $bulk, singleLine: false, minLines: 3)
                    let list = unique(bulk.components(separatedBy: CharacterSet(charactersIn: ",; \n\t\r")).map { $0.trimmed.lowercased() }.filter { $0.contains("@") })
                    PrimaryButton("Invite \(list.count) people", enabled: !list.isEmpty, busy: busy) { bulk = ""; sendAll(list) }
                    Note("Email links are sent up to the remaining daily limit (5 a day on the free plan). The rest are saved and can be sent through WhatsApp.")
                }
            }
            if let m = message, !m.isBlank { Text(m).font(.nt(size: 13)).foregroundColor(.brandText) }
            if !viaWhatsApp.isEmpty {
                NtCard {
                    Heading("Send through WhatsApp")
                    ForEach(viaWhatsApp, id: \.self) { e in
                        HStack {
                            Text(e).font(.nt(size: 14)).foregroundColor(.ink)
                            Spacer()
                            Pill(text: "WhatsApp", filled: true) { Outbound.whatsAppGroup(Graph.invites.whatsAppText(e)) }
                        }
                    }
                    Note("WhatsApp opens so you can pick the person. The message has the app link and tells them which email to sign in with.")
                }
            }
            Heading("My invites")
            if invites.items.isEmpty { Empty("You have not invited anyone yet.") }
            ForEach(invites.items) { i in
                NtCard {
                    HStack(spacing: fit(6)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.email).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                            Text(fmtDate(i.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Spacer()
                        TagChip(i.status.capitalizedFirst, bg: i.status == "approved" ? Color(argb: 0xFFBFE8C5)
                                : i.status == "joined" ? Color(argb: 0xFFFDD95E).opacity(0.6) : .lavenderChip)
                        if i.status == "sent" { Pill(text: "WhatsApp", filled: false) { Outbound.whatsAppGroup(Graph.invites.whatsAppText(i.email)) } }
                    }
                }
            }
        }
    }
}

// =====================================================================================
// Feedback
// =====================================================================================
struct FeedbackScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var text = ""
    @State private var anonymous = true
    @State private var busy = false
    var body: some View {
        Screen("Feedback", onBack: { nav.back() }) {
            NtCard {
                Field("Your feedback about the app or the community", Binding(get: { text }, set: { text = String($0.prefix(2000)) }),
                      singleLine: false, minLines: 5)
                ChipRow(options: ["Anonymous", "Send with my name"], selected: anonymous ? "Anonymous" : "Send with my name") { anonymous = $0 == "Anonymous" }
                Note(anonymous ? "Nothing that identifies you is stored with anonymous feedback." : "Your name will be shown to FCB Dubai with this feedback.")
                PrimaryButton("Send", enabled: text.trimmed.count >= 3, busy: busy) {
                    busy = true
                    launch {
                        do {
                            try await Graph.users.sendFeedback(text, anonymous: anonymous)
                            text = ""; Toast.show("Thank you. Your feedback was sent to FCB Dubai.")
                        } catch { Toast.show("Could not send right now. Please try again.") }
                        busy = false
                    }
                }
            }
            Note(S.feedbackNote)
        }
    }
}

// =====================================================================================
// Ask AI: answers only from the app's own posts and businesses, with tappable sources
// =====================================================================================
struct AskAiScreen: View {
    var start: String = ""   // 3.0.0: a question typed in Search
    @EnvironmentObject var nav: Nav
    @State private var question = ""
    @State private var busy = false
    @State private var answer: String? = nil
    @State private var sources: [Candidate] = []
    @State private var notice: String? = nil

    private func ask() {
        let q = question.trimmed
        if q.count < 3 || busy { return }
        busy = true; answer = nil; sources = []; notice = nil
        launch {
            // candidates come from Firestore first; with zero candidates there is no AI call at all
            var seenIds = Set<String>()
            // 2.3.0 (5) #61: live posts first, then older / expired posts from the Worker memory (with their age)
            let live = await Retrieval.candidates(q)
            let community = await communityCandidates(q)
            let memory = await memoryCandidates(q)
            let candidates = Array((live + community + memory).filter { seenIds.insert($0.id).inserted }.prefix(30))
            if candidates.isEmpty {
                busy = false; answer = "I could not find anything in the app about that yet. Try other words, or post a Help request."
                return
            }
            switch await AI.ask(q, candidates: candidates) {
            case let .ok(a, _):
                answer = a.answer; sources = candidates.filter { a.citedIds.contains($0.id) }
            case let .limit(m), let .error(m):
                // AI not available: still show the matching posts so the member is not left empty-handed
                notice = m; answer = "These posts and businesses match your question:"; sources = Array(candidates.filter { !$0.id.hasPrefix("member_") }.prefix(8))
            }
            busy = false
        }
    }

    var body: some View {
        Screen("Smart Helper", onBack: { nav.back() }) {
            NtCard {
                Field("Ask the community", Binding(get: { question }, set: { question = String($0.prefix(300)) }), singleLine: false, minLines: 2,
                      placeholder: "e.g. Is there a bed space near Al Nahda? Who does typing services in Sharjah?")
                PrimaryButton("Ask", enabled: question.trimmed.count >= 3, busy: busy) { ask() }
            }
            if let n = notice { Note(n) }
            if let a = answer {
                NtCard { Heading("Answer"); Text(a).foregroundColor(.ink) }
            }
            if !sources.isEmpty { Heading("From the app") }
            ForEach(sources, id: \.id) { c in
                NtCard(onClick: { if c.isBusiness { nav.go(.biz) } else { nav.go(.post(c.id)) } }) {
                    Text(c.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text(c.snippet.take(160)).font(.nt(size: 13)).foregroundColor(.muted)
                    Text(c.isBusiness ? "Open Our Businesses" : "Open post").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
                }
            }
        }
        .onAppear { if !start.isBlank && question.isBlank { question = start.take(300); ask() } }
    }
}

// =====================================================================================
// Our Businesses: business-type search over the public projection (no phone numbers shown)
// =====================================================================================
struct BusinessSearchScreen: View {
    var map = false   // 3.0.0: Community Map opens on the map
    @EnvironmentObject var nav: Nav
    @State private var type = "All types"
    @State private var query = ""
    @State private var mapTab = 0
    @State private var started = false
    @StateObject private var entries = LiveList<BusinessEntry>(Graph.users.directoryQuery(type: nil)) { s in
        s.documents.compactMap { BusinessEntry.from(id: $0.documentID, data: $0.data()) }
    }
    @StateObject private var vm = FeedModel(cats: [Cat.ourBusinesses.rawValue])

    private func contact(_ b: BusinessEntry, whatsApp: Bool) {
        launch {
            let phone = await Graph.users.businessPhone(b.uid)       // one document, fetched only on tap
            if phone.isBlank { Toast.show("Contact not available"); return }
            if whatsApp {
                Outbound.whatsApp(phone, "Assalamu Alaikum, I'm \(Graph.me.fullName) from the Nammale Thekkepuram app. I found \(b.businessName) in Our Businesses.\n\(Links.host)")
            } else { Outbound.call(phone) }
        }
    }

    var body: some View {
        let shown = entries.items.filter { b in
            (type != "Other" || !BUSINESS_TYPES.contains(b.businessType)) &&
            (query.isBlank || [b.businessName, b.businessType, b.area].contains { $0.localizedCaseInsensitiveContains(query.trimmed) })
        }
        Screen(mapTab == 1 ? "Community Map" : "Our Businesses", onBack: { nav.back() }) {
            PillTabs(labels: ["Directory", "Live map"], index: mapTab) { mapTab = $0 }
            if mapTab == 1 {
                CommunityMapSection(
                    businesses: entries.items,
                    onCallBusiness: { contact($0, whatsApp: false) },
                    onWhatsAppBusiness: { contact($0, whatsApp: true) }
                )
            } else {
            NtCard {
                Dropdown(label: "Business type", value: type, options: ["All types"] + BUSINESS_TYPES) { type = $0 }
                Field("Search by name or area", $query)
            }
            if shown.isEmpty { Empty("No member businesses found for this type yet.") }
            PagedList(shown, resetKey: "\(type)|\(query)") { b in
                NtCard {
                    TagChip(b.businessType.ifBlank("Business"), bg: Color(argb: 0xFFFDD95E).opacity(0.5))
                    Text(b.businessName).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text([b.area, emirateName(b.emirate)].filter { !$0.isBlank }.joined(separator: ", ")).font(.nt(size: 13)).foregroundColor(.muted)
                    if !b.displayName.isBlank { Text("Run by \(b.displayName)").font(.nt(size: 12)).foregroundColor(.muted) }
                    CallWhatsAppRow(onCall: { contact(b, whatsApp: false) }, onWhatsApp: { contact(b, whatsApp: true) })
                }
            }
            let list = vm.posts ?? []
            if !list.isEmpty { Heading("Business posts") }
            PagedList(list) { p in
                PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) },
                         onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) })
            }
            }
        }
        .onAppear { if !started { started = true; if map { mapTab = 1 } } }
        .fab("create?cat=\(Cat.ourBusinesses.rawValue)")
        .onChange(of: type) { t in
            entries.attach(Graph.users.directoryQuery(type: (t == "All types" || t == "Other") ? nil : t))
        }
    }
}

// =====================================================================================
// Settings and notification settings
// =====================================================================================
struct SettingsScreen: View {
    @ObservedObject private var theme302 = ThemePref302.shared   // 3.0.2 Dark mode switch (moved here from More)
    @ObservedObject private var auto304 = AutoScroll304.shared   // 3.0.4
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @EnvironmentObject var auth: AuthManager
    @State private var confirmSpec: ConfirmSpec? = nil
    @State private var message: String? = nil

    var body: some View {
        let me = session.state.user
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        // 3.2.0: grouped by what a member looks for. Everything that was here is still here.
        Screen("Settings", onBack: { nav.back() }) {
            Group {
                SectionHead("Account")
                NtCard {
                    HStack(spacing: fit(8)) { Text(me?.fullName ?? "").font(.nt(size: 17, weight: .bold)).foregroundColor(.ink); VisitorChip() }
                    Text([me?.houseName ?? "", me?.email ?? ""].filter { !$0.isBlank }.joined(separator: " · ")).font(.nt(size: 13)).foregroundColor(.muted)
                    SecondaryButton("Edit my profile") { nav.go(.profile) }
                    Note("Your profile is visible only to you and the FCB Dubai admins.")
                }
                SectionHead("Look and language")
                NtCard {
                    SwitchRow(label: "Dark mode", checked: theme302.dark, sub: "Switch between the light and the dark look") { on in
                        theme302.dark = on
                    }
                    SwitchRow(label: "Auto scroll on Home", checked: auto304.on, sub: "Events and posts move by themselves") { on in auto304.on = on }.padding(.top, fit(8))
                    Text("Language").font(.nt(size: 15)).foregroundColor(.ink).padding(.top, fit(8))
                    Note("The app is in English. Posts can be written in English or Malayalam.")
                }
            }
            Group {
                SectionHead("Alerts")
                RowList {
                    ListRow("bell", "Notifications", "Choose what you are alerted about") { nav.go(.notifications) }
                    ListRow("rates", "Rate alerts", "Gold, petrol and INR prices", last: true) { nav.go(.rate("gold")) }
                }
                SectionHead("Data and privacy")
                RowList {
                    ListRow("blocked", "Blocked members", "See and unblock") { nav.go(.blocked) }
                    ListRow("privacy", "Privacy policy", last: true) { Outbound.openUrl(Links.privacy) }
                }
                SectionHead("Leave the app")
            }
            SecondaryButton("Sign out") { auth.signOut() }
            Button("Delete account") {
                confirmSpec = ConfirmSpec(title: "Delete your account?",
                                          text: "Your profile, your posts and your sign-in will be removed. This cannot be undone.",
                                          confirm: "Delete account") { launch { message = await auth.deleteAccount() } }
            }.font(.nt(size: 15, weight: .semibold)).foregroundColor(.emergencyTint).padding(fit(8))
            if let m = message { Text(m).font(.nt(size: 13)).foregroundColor(.urgentRed) }
            Note("NAMMALE THEKKEPURAM · v\(version) · \(S.initiatedBy)")
        }
        .confirm($confirmSpec)
    }
}

struct NotificationSettingsScreen: View {
    @ObservedObject private var tips302 = DailyTips302.shared
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var version = 0       // bumps the view after a change
    private let local = Graph.local

    private func set(_ key: String, _ on: Bool) {
        local.setNotif(key, on); version += 1
        Task { await Graph.users.saveNotificationSettings() }
        Push.syncTopics()      // 2.0.5: one push topic per tab follows the switch
    }

    var body: some View {
        Screen("Notifications", onBack: { nav.back() }) {
            ForYouCard()   // 2.2.1 matched alerts inbox
            let _ = version
            NtCard {
                Heading("Always on")
                SwitchRow(label: "Urgent posts", checked: true, enabled: false, sub: "Important, always on") { _ in }
                SwitchRow(label: "Janaza notices", checked: true, enabled: false, sub: "Important, always on") { _ in }
                Note("Urgent and janaza notifications go to every member and cannot be switched off. FCB Dubai can also mark another notification as important.")
            }
            NtCard {
                Heading("Events")
                SwitchRow(label: "Events", checked: EVENTS_LOCKED || local.notif(NotifKeys.events), enabled: !EVENTS_LOCKED,
                          sub: "Go to everybody. Events that FCB Dubai marks important are always delivered.") { set(NotifKeys.events, $0) }
            }
            NtCard {
                Heading("Topics")
                ForEach(NotifKeys.choices.indices, id: \.self) { i in
                    let c = NotifKeys.choices[i]
                    SwitchRow(label: c.0, checked: local.notif(c.1)) { set(c.1, $0) }
                }
                if Access.canSeeLadies() { SwitchRow(label: "Ladies Only", checked: local.notif(NotifKeys.ladies)) { set(NotifKeys.ladies, $0) } }
            }
            NtCard {
                Heading("Rates")
                SwitchRow(label: "Rate alerts", checked: local.notif(NotifKeys.rates), sub: "Gold, petrol and INR targets you set") { set(NotifKeys.rates, $0) }
                SwitchRow(label: "Big rate moves", checked: local.notif(NotifKeys.bigmove), sub: "Gold or exchange rate moves more than 5% in a day, up or down") { set(NotifKeys.bigmove, $0) }   // 2.5.0 #94
            }
            NtCard {
                Heading("Summaries and reminders")
                DriveNudgeSwitch()   // 2.5.1 #98 long-drive podcast suggestion (on by default)
                SwitchRow(label: "Daily morning digest", checked: local.notif(NotifKeys.digest), sub: "One summary around 7:30 am") { set(NotifKeys.digest, $0) }
                // 2.8.0 quiet alerts
                SwitchRow(label: "Bundle quiet alerts", checked: V280Quiet.bundle,
                          sub: "Classifieds, Offers, Innovation, News and Govt come together in the morning digest. Urgent alerts stay instant.") { on in
                    V280Quiet.bundle = on; version += 1; Push.syncTopics()
                }
                if session.state.isAdmin {
                    SwitchRow(label: "New members", checked: local.notif(NotifKeys.members), sub: "Admins: a member is waiting for approval") { set(NotifKeys.members, $0) }
                }
            }
            // 2.0.5 quiet hours
            QuietHoursCard()
            Note("Category alerts are smart: blood requests match your blood group, jobs match your skills, rooms match your emirate. " +
                 "iPhone checks for new posts when you open the app and from time to time in the background, so alerts can arrive a little later than on Android. " +
                 "You can also manage notifications in the iPhone Settings app; the app itself never switches Important off.")
        }
    }
}
