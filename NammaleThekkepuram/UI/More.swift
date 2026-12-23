import SwiftUI

// Port of ui/More.kt: More, Invite, Feedback, Ask AI, Our Businesses, Settings, Notification settings.

struct MoreRow: View {
    let emoji: String
    let label: String
    var sub: String? = nil
    let onClick: () -> Void
    init(_ emoji: String, _ label: String, _ sub: String? = nil, onClick: @escaping () -> Void) {
        self.emoji = emoji; self.label = label; self.sub = sub; self.onClick = onClick
    }
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 0) {
                Text(emoji).font(.system(size: 18)).frame(width: 40, height: 40).background(Circle().fill(Color.lavenderChip))
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                    if let s = sub { Text(s).font(.system(size: 12)).foregroundColor(.muted) }
                }.padding(.horizontal, 12)
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(.muted)
            }
            .padding(14).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
        }.buttonStyle(.plain)
    }
}

// =====================================================================================
// More
// =====================================================================================
struct MoreScreen: View {
    // 2.8.3 compact More (owner approved preview 16 Dec 19:46): slim Achievements card, grouped cards with small section labels,
    // single-line rows (no subtitles). Innovation, Ladies Only, History and Ask AI are on Home; Tools and Member Match moved to Fun & Fitness.
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    var body: some View {
        Screen("More", onBack: nil) {
            SlimAchievementsCard()   // 2.3.0 (5) #60 + 2.8.3 medals
            MoreSection("MY ACCOUNT") {
                CompactRow("👤", "Your profile") { nav.go(.profile) }
                CompactRow("🪪", "Member Card") { nav.go(.memberCard) }   // 2.4.0 #29
                CompactRow("💰", "My payments") { nav.go(.payments) }   // 2.4.0 #80
                CompactRow("📝", "My posts") { nav.go(.myposts) }
                CompactRow("🔖", "Saved", last: true) { nav.go(.saved) }
            }
            MoreSection("COMMUNITY") {
                CompactRow("💜", "Support Thekkepuram") { nav.go(.support) }
                CompactRow("✉️", "Invite") { nav.go(.invite) }
                CompactRow("💬", "Feedback") { nav.go(.feedback) }
                CompactRow("📖", "House rules", last: true) { nav.go(.rules) }
            }
            if session.state.isAdmin {
                MoreSection("ADMIN") {
                    CompactRow("👥", "Committee") { nav.go(.cat(Cat.committee.rawValue)) }
                    CompactRow("🚫", "Blocked members") { nav.go(.blocked) }
                    CompactRow("📋", "Members") { nav.go(.adminMembers) }
                    CompactRow("🛡", "Admin panel", last: true) { nav.go(.admin) }
                }
            }
            MoreSection("APP") {
                CompactRow("⚙️", "Settings", last: true) { nav.go(.settings) }
            }
        }
    }
}

/// 2.8.3: small grey uppercase label + one white rounded card (same radius / colours as the More rows).
struct MoreSection<Rows: View>: View {
    let label: String
    @ViewBuilder var rows: () -> Rows
    init(_ label: String, @ViewBuilder rows: @escaping () -> Rows) { self.label = label; self.rows = rows }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12, weight: .bold)).foregroundColor(.muted).tracking(0.6).padding(.leading, 10)
            VStack(spacing: 0) { rows() }
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
                .clipShape(RoundedRectangle(cornerRadius: 18))
        }
    }
}

/// 2.8.3: compact single-line row (about 44 pt): small lavender icon circle, title, chevron, thin divider below unless last.
struct CompactRow: View {
    let emoji: String
    let label: String
    var last = false
    let onClick: () -> Void
    init(_ emoji: String, _ label: String, last: Bool = false, onClick: @escaping () -> Void) {
        self.emoji = emoji; self.label = label; self.last = last; self.onClick = onClick
    }
    var body: some View {
        VStack(spacing: 0) {
            Button(action: onClick) {
                HStack(spacing: 0) {
                    Text(emoji).font(.system(size: 16)).frame(width: 32, height: 32).background(Circle().fill(Color.lavenderChip))
                    Text(label).font(.system(size: 16, weight: .semibold)).foregroundColor(.ink).lineLimit(1).padding(.horizontal, 12)
                    Spacer()
                    Image(systemName: "chevron.right").foregroundColor(.muted)
                }
                .padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if !last { Rectangle().fill(Color.line).frame(height: 1).padding(.leading, 58) }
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
                    .font(.system(size: 13)).foregroundColor(.muted)
                Text(personalLink).font(.system(size: 12, weight: .medium)).foregroundColor(.indigo)
                PrimaryButton("Share on WhatsApp") { Outbound.whatsAppGroup(personalShareText) }
                HStack(spacing: 8) {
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
            if let m = message, !m.isBlank { Text(m).font(.system(size: 13)).foregroundColor(.indigo) }
            if !viaWhatsApp.isEmpty {
                NtCard {
                    Heading("Send through WhatsApp")
                    ForEach(viaWhatsApp, id: \.self) { e in
                        HStack {
                            Text(e).font(.system(size: 14)).foregroundColor(.ink)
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
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.email).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                            Text(fmtDate(i.createdAt)).font(.system(size: 12)).foregroundColor(.muted)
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
        Screen("Ask AI", onBack: { nav.back() }) {
            NtCard {
                Field("Ask the community", Binding(get: { question }, set: { question = String($0.prefix(300)) }), singleLine: false, minLines: 2,
                      placeholder: "e.g. Is there a bed space near Al Nahda? Who does typing services in Sharjah?")
                PrimaryButton("Ask", enabled: question.trimmed.count >= 3, busy: busy) { ask() }
                Note(S.aiFreeTierNote)
            }
            if let n = notice { Note(n) }
            if let a = answer {
                NtCard { Heading("Answer"); Text(a).foregroundColor(.ink) }
            }
            if !sources.isEmpty { Heading("From the app") }
            ForEach(sources, id: \.id) { c in
                NtCard(onClick: { if c.isBusiness { nav.go(.biz) } else { nav.go(.post(c.id)) } }) {
                    Text(c.title).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text(c.snippet.take(160)).font(.system(size: 13)).foregroundColor(.muted)
                    Text(c.isBusiness ? "Open Our Businesses" : "Open post").font(.system(size: 13, weight: .semibold)).foregroundColor(.violet)
                }
            }
        }
    }
}

// =====================================================================================
// Our Businesses: business-type search over the public projection (no phone numbers shown)
// =====================================================================================
struct BusinessSearchScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var type = "All types"
    @State private var query = ""
    @State private var mapTab = 0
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
        Screen("Our Businesses", onBack: { nav.back() }, subtitle: "Directory, live traffic & member spots") {
            PillTabs(labels: ["📋 Directory List", "🗺️ Live Map"], index: mapTab) { mapTab = $0 }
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
            ForEach(shown) { b in
                NtCard {
                    TagChip(b.businessType.ifBlank("Business"), bg: Color(argb: 0xFFFDD95E).opacity(0.5))
                    Text(b.businessName).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text([b.area, emirateName(b.emirate)].filter { !$0.isBlank }.joined(separator: ", ")).font(.system(size: 13)).foregroundColor(.muted)
                    if !b.displayName.isBlank { Text("Run by \(b.displayName)").font(.system(size: 12)).foregroundColor(.muted) }
                    CallWhatsAppRow(onCall: { contact(b, whatsApp: false) }, onWhatsApp: { contact(b, whatsApp: true) })
                }
            }
            let list = vm.posts ?? []
            if !list.isEmpty { Heading("Business posts") }
            ForEach(list) { p in
                PostCard(p: p, onOpen: { nav.go(.post(p.id)) }, onCall: { Outbound.call(Outbound.contactFor(p)) },
                         onWhatsApp: { Outbound.whatsApp(Outbound.contactFor(p), Outbound.introFor(p)) })
            }
            }
        }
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
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @EnvironmentObject var auth: AuthManager
    @State private var confirmSpec: ConfirmSpec? = nil
    @State private var message: String? = nil

    var body: some View {
        let me = session.state.user
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        Screen("Settings", onBack: { nav.back() }) {
            NtCard {
                HStack(spacing: 8) { Text(me?.fullName ?? "").font(.system(size: 17, weight: .bold)).foregroundColor(.ink); VisitorChip() }
                Text([me?.houseName ?? "", me?.email ?? ""].filter { !$0.isBlank }.joined(separator: " · ")).font(.system(size: 13)).foregroundColor(.muted)
                SecondaryButton("Edit my profile") { nav.go(.profile) }
                Note("Your profile is visible only to you and the FCB Dubai admins.")
            }
            MoreRow("🔔", "Notifications", "Choose what you are alerted about") { nav.go(.notifications) }
            MoreRow("📈", "Rate alerts", "Gold, petrol and INR price alerts") { nav.go(.rate("gold")) }
            NtCard {
                Text("Language").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                Note("The app is in English. Posts can be written in English or Malayalam.")
            }
            MoreRow("🔒", "Privacy policy") { Outbound.openUrl(Links.privacy) }
            SecondaryButton("Sign out") { auth.signOut() }
            Button("Delete account") {
                confirmSpec = ConfirmSpec(title: "Delete your account?",
                                          text: "Your profile, your posts and your sign-in will be removed. This cannot be undone.",
                                          confirm: "Delete account") { launch { message = await auth.deleteAccount() } }
            }.font(.system(size: 15, weight: .semibold)).foregroundColor(.urgentRed).padding(8)
            if let m = message { Text(m).font(.system(size: 13)).foregroundColor(.urgentRed) }
            Note("NAMMALE THEKKEPURAM · v\(version) · \(S.initiatedBy)")
        }
        .confirm($confirmSpec)
    }
}

struct NotificationSettingsScreen: View {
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
                Heading("My choices")
                ForEach(NotifKeys.choices.indices, id: \.self) { i in
                    let c = NotifKeys.choices[i]
                    SwitchRow(label: c.0, checked: local.notif(c.1)) { set(c.1, $0) }
                }
                if Access.canSeeLadies() { SwitchRow(label: "Ladies Only", checked: local.notif(NotifKeys.ladies)) { set(NotifKeys.ladies, $0) } }
                Divider().background(Color.line)
                SwitchRow(label: "Rate alerts", checked: local.notif(NotifKeys.rates), sub: "Gold, petrol and INR targets you set") { set(NotifKeys.rates, $0) }
                SwitchRow(label: "Big rate moves", checked: local.notif(NotifKeys.bigmove), sub: "Gold or exchange rate moves more than 5% in a day, up or down") { set(NotifKeys.bigmove, $0) }   // 2.5.0 #94
                DriveNudgeSwitch()   // 2.5.1 #98 long-drive podcast suggestion (on by default)
                SwitchRow(label: "Daily morning digest", checked: local.notif(NotifKeys.digest), sub: "One summary around 7:30 am") { set(NotifKeys.digest, $0) }
                // 2.8.0 quiet alerts
                SwitchRow(label: "Bundle low-priority alerts into morning digest", checked: V280Quiet.bundle,
                          sub: "Classifieds, Offers, Innovation, News and Govt come in the 7:30 am digest. Urgent alerts stay instant.") { on in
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
