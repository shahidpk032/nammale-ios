import SwiftUI

// Port of ui/Admin.kt. FCB Dubai admin tools. Every write is also enforced by firestore.rules.
// Private-member screens use `.secureScreen()` (iOS cannot block screenshots; content hides while recording).

private struct AdminScreen<Content: View>: View {
    let title: String
    var secure = false
    @ViewBuilder var content: () -> Content
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    var body: some View {
        let s = Screen(title, onBack: { nav.back() }) {
            if !session.state.isAdmin { Empty("This section is for FCB Dubai admins only.") } else { content() }
        }
        if secure { s.secureScreen() } else { s }
    }
}


// =====================================================================================
// Admin panel
// =====================================================================================
struct AdminPanelScreen: View {
    @EnvironmentObject var session: Session
    @EnvironmentObject var nav: Nav
    @StateObject private var pendingUsers = LiveList<UserProfile>(Graph.admin.pendingUsersQuery) { $0.users() }
    @StateObject private var podPending = LiveList<Episode>(Graph.db.collection("podcasts").whereField("status", isEqualTo: "pending")) { $0.documents.map { Episode.from($0) } }   // 2.5.0 #93
    @StateObject private var pendingPosts = LiveList<Post>(Graph.admin.postsByStatus("pending")) { $0.posts() }
    @StateObject private var reports = LiveList<Report>(Graph.admin.reportsQuery, map: AdminRepo.mapReports)
    @StateObject private var flagged = LiveList<Post>(Graph.admin.aiFlaggedQuery) { $0.posts() }
    @StateObject private var hidden = LiveList<Post>(Graph.admin.flaggedPostsQuery) { $0.posts() }
    var body: some View {
        AdminScreen(title: "Admin panel") {
            GradientCard {
                Text(S.managedBy).font(.nt(size: 20, weight: .bold)).foregroundColor(.white)
                Text("New members and important posts need an admin's approval. General posts go live at once.").font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            waiting
            people
            safety
            NtCard { BloodInstantSwitch300() }
            if AdsConfig305.isOwner(session.state.user?.uid) {
                NtCard { AdsToggleSwitch305() }
            }
            AdminAppVersionsSection()   // next update: app versions breakdown (admins only)
            Note("To block a member or mark a verified parent, open Members. To mark a notification important, open the post.")
        }
    }

    private func n(_ c: Int) -> String? { c > 0 ? String(c) : nil }

    @ViewBuilder private var waiting: some View {
        let flags = hidden.items.count + reports.items.count + flagged.items.filter { $0.status != "rejected" }.count
        SectionHead("Waiting for you")
        RowList {
            ListRow("join", "Join approvals", tag: n(pendingUsers.items.count)) { nav.go(.adminApprovals) }
                ListRow("members", "Name & Tharavadu requests") { nav.go(.adminProfileChanges) }
            ListRow("postok", "Post approvals", tag: n(pendingPosts.items.count)) { nav.go(.adminPosts) }
            ListRow("podok", "Podcast approvals", tag: n(podPending.items.count)) { nav.go(.podcast) }
            ListRow("flag", "Flagged and reported posts", tag: n(flags), last: true) { nav.go(.adminReports) }
        }
    }

    @ViewBuilder private var people: some View {
        SectionHead("People")
        RowList {
            ListRow("members", "Members") { nav.go(.adminMembers) }
            ListRow("admins", "Manage admins") { nav.go(.adminAdmins) }
            ListRow("committee", "Committee", "Private notes between admins") { nav.go(.committee) }
            ListRow("top", "Weekly top member") { nav.go(.adminTopMember) }
            ListRow("bulk", "Bulk WhatsApp") { nav.go(.adminBulk) }
            ListRow("invite", "Invite log") { nav.go(.adminInvites) }
            ListRow("feedback", "Feedback inbox", last: true) { nav.go(.adminFeedback) }
        }
    }

    @ViewBuilder private var safety: some View {
        SectionHead("Safety and content")
        RowList {
            ListRow("spam", "Spam guard") { nav.go(.adminSpam) }
            ListRow("aimod", "AI moderation") { nav.go(.adminAiMod) }
            ListRow("dup", "Possible duplicates") { nav.go(.adminDuplicates) }
            ListRow("rates", "Rates editor", last: true) { nav.go(.adminRates) }
        }
    }
}

/// 3.0.5: Owner-only Ads On/Off toggle (zero Firebase reads).
private struct AdsToggleSwitch305: View {
    @ObservedObject private var cfg = AdsConfig305.shared
    @State private var pending: Bool? = nil
    var body: some View {
        let on = pending ?? cfg.enabled
        SwitchRow(label: "Show banner ads", checked: on,
                  sub: on ? "Banner ads are visible on inner pages." : "All banner ads are hidden across the app.") { v in
            pending = v
            launch {
                let ok = await cfg.setEnabled(v)
                pending = nil
                if !ok { Toast.show("Could not update setting. Please try again.") }
            }
        }
        .task { await cfg.refresh() }
    }
}

/// 3.0.0: blood requests wait for an admin (default), or go live at once. The rules read the same setting.
private struct BloodInstantSwitch300: View {
    @EnvironmentObject var session: Session
    /// shown while the change is being saved
    @State private var pending: Bool? = nil
    var body: some View {
        let on = pending ?? session.state.config.bloodInstant
        SwitchRow(label: "Blood requests go live at once", checked: on,
                  sub: on ? "No admin check. Matching donors are alerted straight away." : "An admin approves each blood request first.") { v in
            pending = v
            launch {
                do { try await Graph.db.document("config/app").updateData(["bloodInstant": v]) }
                catch { pending = nil; Toast.show("Could not change it. Please try again.") }
            }
        }
        .onChange(of: session.state.config.bloodInstant) { _ in pending = nil }
    }
}

private struct ProfileBlock: View {
    let u: UserProfile
    var body: some View {
        KeyValue("Tharavad Name", u.houseName)
        KeyValue("Profession", u.profession)
        KeyValue("Phone", u.phone)
        KeyValue("Email", u.email)
        KeyValue("Lives in", [u.area, emirateName(u.emirate)].filter { !$0.isBlank }.joined(separator: ", "))
        KeyValue("Company", u.workplace)
        KeyValue("Business", u.hasBusiness ? "\(u.businessName) (\(u.businessType))" : "No")
        KeyValue("Gender", u.gender.capitalizedFirst)
        KeyValue("Blood group", u.bloodGroup + (u.donor ? " · donor" : ""))
        if !u.maritalStatus.isBlank { KeyValue("Marital status", u.maritalStatus) }
        if !u.emergencyContactName.isBlank || !u.emergencyContactPhone.isBlank {
            let ecText = [[u.emergencyContactName, u.emergencyContactRelation.isBlank ? "" : "(\(u.emergencyContactRelation))"].filter { !$0.isBlank }.joined(separator: " "), u.emergencyContactPhone].filter { !$0.isBlank }.joined(separator: " · ")
            HStack(alignment: .center, spacing: fit(8)) {
                KeyValue("Emergency contact", ecText)
                if !u.emergencyContactPhone.isBlank {
                    Pill(text: "Call", icon: "phone", filled: true) { Outbound.call(u.emergencyContactPhone) }
                }
            }
        }
        KeyValue("Skills", u.skills.joined(separator: ", "))
        KeyValue("Invited by", u.invitedByName.ifBlank(u.invitedBy.isBlank ? "Nobody (signed up directly)" : u.invitedBy))
        KeyValue("Joined", fmtDate(u.createdAt))
    }
}

// ---------- Join approvals: full private profile + who invited them ----------
struct AdminApprovalsScreen: View {
    @StateObject private var users = LiveList<UserProfile>(Graph.admin.pendingUsersQuery) { $0.users() }
    @State private var rejecting: UserProfile? = nil   // 2.8.5 Reject request (3 chances, optional reason)
    var body: some View {
        AdminScreen(title: "Join approvals", secure: true) {
            if !users.loaded { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
            else if users.items.isEmpty { Empty("No one is waiting for approval.") }
            else {
            PagedList(users.items) { u in
                NtCard {
                    Text(u.fullName).font(.nt(size: 17, weight: .bold)).foregroundColor(.ink)
                    ProfileBlock(u: u)
                    HStack(spacing: fit(10)) {
                        Pill(text: "Reject", filled: false, expand: true) { rejecting = u }   // 2.8.5: confirm + reason + chances
                        Pill(text: "Approve", filled: true, expand: true) { launch { try? await Graph.admin.setUserStatus(u, "approved") } }
                    }
                }
            }
            }
        }
        .rejectRequestAlert($rejecting)
    }
}

private struct AdminPostCard<Actions: View>: View {
    let p: Post
    @ViewBuilder var actions: () -> Actions
    @EnvironmentObject var nav: Nav
    var body: some View {
        NtCard(onClick: { nav.go(.post(p.id)) }) {
            HStack(spacing: fit(6)) {
                TagChip(p.cat.label, bg: p.cat.tint.color.opacity(0.45))
                if p.isUrgent { UrgentBadge(p: p) }
                if p.aiFlagged { TagChip("AI flag", bg: Color(argb: 0xFFFDD95E)) }
                if p.status == "pending" && HomeImportant.requestedImportant(p) { TagChip("Requested Important", bg: Color(argb: 0xFFE58A86), fg: .white) }
            }
            Text(p.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            if !p.description.isBlank { Text(p.description.take(240)).font(.nt(size: 14)).foregroundColor(Color.bodyInk) }
            let facts = postFacts(p)
            if !facts.isBlank { Text(facts).font(.nt(size: 13)).foregroundColor(.accentText) }
            Text("By \(p.posterName) · \(fmtDateTime(p.createdAt))").font(.nt(size: 12)).foregroundColor(.muted)
            if !p.aiDuplicateOf.isBlank { Note("AI: looks like a duplicate of an earlier post by the same member.") }
            if p.aiSpamScore >= 0.6 { Note("AI: spam score \(fmt2(p.aiSpamScore)) (1 = spam).") }
            HStack(spacing: fit(8)) { actions() }
        }
    }
}

// ---------- Post approvals ----------
struct AdminPostsScreen: View {
    @State private var confirmSpec303: ConfirmSpec? = nil
    @StateObject private var posts = LiveList<Post>(Graph.admin.postsByStatus("pending")) { $0.posts() }
    var body: some View {
        AdminScreen(title: "Post approvals") {
            if !posts.loaded { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
            else if posts.items.isEmpty { Empty("No posts are waiting for approval.") }
            else {
            PagedList(posts.items) { p in
                AdminPostCard(p: p) {
                    Pill(text: "Reject", filled: false, expand: true) { confirmSpec303 = ConfirmSpec(title: "Are you sure?", text: "Reject \"\(p.title)\"?", confirm: "Reject") { launch { try? await Graph.admin.rejectPost(p) } } }
                    if HomeImportant.eligible(p.cat) {
                    Pill(text: "Important", filled: false, expand: true) {
                        launch { try? await Graph.admin.setImportant(p, true); try? await Graph.admin.approvePost(p) }
                    }
                    }
                    Pill(text: "Approve", filled: true, expand: true) { confirmSpec303 = ConfirmSpec(title: "Are you sure?", text: "Approve and publish \"\(p.title)\"?", confirm: "Approve") { launch { try? await Graph.admin.approvePost(p) } } }
                }
            }
            }
            Note("\"Important\" approves the post and marks its notification important, so members cannot skip it.")
        }
        .confirm($confirmSpec303)
    }
}

// ---------- Reported + AI-flagged posts: Keep / Remove ----------
struct AdminReportsScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var confirmSpec303: ConfirmSpec? = nil
    @StateObject private var reports = LiveList<Report>(Graph.admin.reportsQuery, map: AdminRepo.mapReports)
    @StateObject private var flagged = LiveList<Post>(Graph.admin.aiFlaggedQuery) { $0.posts() }
    @StateObject private var hidden = LiveList<Post>(Graph.admin.flaggedPostsQuery) { $0.posts().sorted { $0.flaggedAt > $1.flaggedAt } }
    var body: some View {
        AdminScreen(title: "Reported and flagged") {
            // 2.0.5: hidden after 3 reports from different members
            RulesFlaggedSection()   // 2.3.0 #57
            Heading("Hidden by 3 reports")
            if hidden.items.isEmpty { Empty("No hidden posts.") }
            PagedList(hidden.items) { p in
                AdminPostCard(p: p) {
                    Pill(text: "Keep", filled: false, expand: true) { confirmSpec303 = ConfirmSpec(title: "Are you sure?", text: "Keep \"\(p.title)\" live?", confirm: "Keep") { launch { try? await Graph.admin.keepFlagged(p) } } }
                    Pill(text: "Remove", filled: true, expand: true) { confirmSpec303 = ConfirmSpec(title: "Are you sure?", text: "Remove \"\(p.title)\" from the live feed?", confirm: "Remove") { launch { try? await Graph.admin.rejectPost(p) } } }
                }
                FlagReasons(postId: p.id)
            }
            Heading("Reported by members")
            if reports.items.isEmpty { Empty("No open reports.") }
            PagedList(reports.items) { r in
                NtCard(onClick: { nav.go(.post(r.postId)) }) {
                    Text(r.postTitle.ifBlank("Post")).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    Text(r.reason.ifBlank("No reason given")).font(.nt(size: 14)).foregroundColor(.ink)
                    Text(fmtDateTime(r.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
                    HStack(spacing: fit(10)) {
                        Pill(text: "Keep", filled: false, expand: true) { launch { try? await Graph.admin.resolveReport(r, remove: false) } }
                        Pill(text: "Remove", filled: true, expand: true) { launch { try? await Graph.admin.resolveReport(r, remove: true) } }
                    }
                }
            }
            Heading("Flagged by AI (duplicate or spam)")
            let open = flagged.items.filter { $0.status != "rejected" }
            if open.isEmpty { Empty("Nothing flagged.") }
            PagedList(open) { p in
                AdminPostCard(p: p) {
                    Pill(text: "Keep", filled: false, expand: true) { launch { try? await Graph.admin.clearFlag(p) } }
                    Pill(text: "Remove", filled: true, expand: true) { confirmSpec303 = ConfirmSpec(title: "Are you sure?", text: "Remove \"\(p.title)\" from the live feed?", confirm: "Remove") { launch { try? await Graph.admin.rejectPost(p); try? await Graph.admin.clearFlag(p) } } }
                }
            }
        }
        .confirm($confirmSpec303)
    }
}

// ---------- Manage admins ----------
struct AdminAdminsScreen: View {
    @EnvironmentObject var session: Session
    @State private var email = ""
    var body: some View {
        AdminScreen(title: "Manage admins") {
            NtCard {
                ForEach(session.state.config.admins, id: \.self) { a in
                    HStack {
                        Text(a).foregroundColor(.ink)
                        Spacer()
                        if a != session.state.email {
                            Button("Remove") { launch { try? await Graph.admin.removeAdmin(a) } }.foregroundColor(.urgentRed)
                        } else { Text("You").font(.nt(size: 12)).foregroundColor(.muted) }
                    }
                }
            }
            NtCard {
                Field("Add admin by email", Binding(get: { email }, set: { email = $0.trimmed }), keyboard: .emailAddress)
                PrimaryButton("Add admin", enabled: email.contains("@")) { let e = email; launch { try? await Graph.admin.addAdmin(e); email = "" } }
                Note("An admin must sign in with this email, and the email must be verified (Google accounts count as verified).")
            }
        }
    }
}

// ---------- Bulk WhatsApp: free assisted sender ----------
struct AdminBulkScreen: View {
    @State private var members: [UserProfile]? = nil
    @State private var queue: BulkMessage? = nil
    @State private var text = ""
    @State private var emirate = "All emirates"
    @State private var type = "All members"
    @State private var busy = false

    private func mark(_ q: BulkMessage, _ uid: String) {
        var n = q; n.sentTo.append(uid); queue = n
        launch { try? await Graph.admin.markBulkSent(q.id, uid: uid) }
    }

    var body: some View {
        AdminScreen(title: "Bulk WhatsApp", secure: true) {
            if let q = queue {
                let remaining = q.recipients.filter { !q.sentTo.contains($0.str("uid")) }
                NtCard {
                    Heading("Sending: \(q.sentTo.count) of \(q.recipients.count)")
                    ProgressView(value: q.recipients.isEmpty ? 0 : Double(q.sentTo.count) / Double(q.recipients.count)).tint(.brandText)
                    Text(q.text).font(.nt(size: 14)).foregroundColor(.muted)
                    if let next = remaining.first {
                        Text("Next: \(next.str("name"))").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                        PrimaryButton("Open WhatsApp for \(next.str("name").take(24))") {
                            Outbound.whatsApp(next.str("phone"), q.text); mark(q, next.str("uid"))
                        }
                        SecondaryButton("Skip this member") { mark(q, next.str("uid")) }
                        Button("Stop and start a new message") { queue = nil }.font(.nt(size: 13)).foregroundColor(.muted).padding(fit(6))
                    } else {
                        Text("All done.").font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                        SecondaryButton("New message") { queue = nil }
                    }
                }
                Note("Each tap opens WhatsApp with the message ready for the next member. Send it there, come back, and tap again. Progress is saved.")
            } else if let all = members {
                let recipients = all.filter { u in
                    (emirate == "All emirates" || emirateName(u.emirate) == emirate) &&
                    (type == "All members" || (u.hasBusiness && u.businessType == type))
                }
                NtCard {
                    Field("Message", Binding(get: { text }, set: { text = String($0.prefix(1500)) }), singleLine: false, minLines: 4)
                    Dropdown(label: "Emirate", value: emirate, options: ["All emirates"] + EMIRATES.map { $0.name }) { emirate = $0 }
                    Dropdown(label: "Business type", value: type, options: ["All members"] + BUSINESS_TYPES) { type = $0 }
                    Text("\(recipients.count) approved member\(recipients.count == 1 ? "" : "s") will be in the queue")
                        .font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                    Note("The app link is always added at the end of the message.")
                    PrimaryButton("Start sending", enabled: text.trimmed.count >= 3 && !recipients.isEmpty, busy: busy) {
                        busy = true
                        let full = text.trimmed + "\n\nNammale Thekkepuram app: \(Links.host)"
                        launch {
                            if let id = try? await Graph.admin.createBulk(full, recipients: recipients) {
                                queue = BulkMessage(id: id, text: full, recipients: recipients.map { ["uid": $0.uid, "name": $0.fullName, "phone": $0.phone] as Doc })
                            } else { Toast.show("Could not start the queue") }
                            busy = false
                        }
                    }
                }
                Note("This is a free assisted sender, not the paid WhatsApp Business API: you send each message yourself with one tap.")
            } else {
                ProgressView().tint(.accentText)
            }
        }
        .task {
            members = ((try? await Graph.admin.members()) ?? []).filter { $0.isApproved && !$0.phone.isBlank }
            // resume an unfinished queue
            if let b = try? await Graph.admin.latestBulk(), b.sentTo.count < b.recipients.count { queue = b }
        }
    }
}

// ---------- Feedback inbox ----------
struct AdminFeedbackScreen: View {
    @StateObject private var items = LiveList<Feedback>(Graph.admin.feedbackQuery, map: AdminRepo.mapFeedback)
    var body: some View {
        AdminScreen(title: "Feedback inbox") {
            if !items.loaded { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
            else if items.items.isEmpty { Empty("No feedback yet.") }
            else {
            PagedList(items.items) { f in
                NtCard {
                    Text(f.text).foregroundColor(.ink)
                    Text((f.anonymous ? "Anonymous" : f.senderName.ifBlank("Member")) + " · " + fmtDateTime(f.createdAt))
                        .font(.nt(size: 12)).foregroundColor(.muted)
                }
            }
            }
        }
    }
}

// ---------- Rates editor: the primary source for gold and petrol ----------
struct AdminRatesScreen: View {
    @StateObject private var rates = LiveList<Rate>(Graph.rates.query, map: RatesRepo.mapRates)
    @State private var k22 = ""
    @State private var k24 = ""
    @State private var s98 = ""
    @State private var s95 = ""
    @State private var e91 = ""
    @State private var diesel = ""
    @State private var inr = ""

    private func num(_ s: String) -> Double? { Double(s.trimmed).flatMap { $0 > 0 ? $0 : nil } }
    private func clean(_ b: Binding<String>, _ label: String) -> some View {
        Field(label, Binding(get: { b.wrappedValue }, set: { b.wrappedValue = String($0.filter { $0.isNumber || $0 == "." }.prefix(10)) }), keyboard: .decimalPad)
    }
    private func save(_ type: String, _ value: Double, _ values: [String: Double]) {
        launch {
            do { try await Graph.rates.setRate(type, value: value, values: values, source: "FCB Dubai"); Toast.show("Saved") }
            catch { Toast.show("Could not save") }
        }
    }

    var body: some View {
        let byType = Dictionary(rates.items.map { ($0.type, $0) }, uniquingKeysWith: { a, _ in a })
        AdminScreen(title: "Rates editor") {
            NtCard {
                Heading("Gold (AED per gram)")
                if let g = byType["gold"] { Note("Current: 22K \(fmt2(g.values["k22"] ?? g.value)) · 24K \(fmt2(g.values["k24"] ?? 0)) · \(fmtDateTime(g.updatedAt))") }
                HStack(alignment: .top, spacing: fit(8)) { clean($k22, "22K"); clean($k24, "24K") }
                PrimaryButton("Save gold", enabled: num(k22) != nil && num(k24) != nil) {
                    save("gold", num(k22)!, ["k22": num(k22)!, "k24": num(k24)!])
                }
            }
            NtCard {
                Heading("Petrol (AED per litre, monthly)")
                if let p = byType["petrol"] {
                    Note("Current: Super 98 \(fmt2(p.values["super98"] ?? 0)) · Special 95 \(fmt2(p.values["special95"] ?? p.value)) · E-Plus \(fmt2(p.values["eplus91"] ?? 0))")
                }
                HStack(alignment: .top, spacing: fit(8)) { clean($s98, "Super 98"); clean($s95, "Special 95") }
                HStack(alignment: .top, spacing: fit(8)) { clean($e91, "E-Plus 91"); clean($diesel, "Diesel") }
                PrimaryButton("Save petrol", enabled: num(s98) != nil && num(s95) != nil && num(e91) != nil) {
                    var m: [String: Double] = ["super98": num(s98)!, "special95": num(s95)!, "eplus91": num(e91)!]; if let d = num(diesel) { m["diesel"] = d }; save("petrol", num(s95)!, m)
                }
            }
            NtCard {
                Heading("INR (for 1 AED)")
                if let r = byType["inr"] { Note("Current: \(fmt2(r.value)) · \(fmtDateTime(r.updatedAt)) · \(r.source)") }
                Note("Admin phones refresh this automatically every 3 hours from a free exchange-rate service. You can also set it by hand.")
                clean($inr, "INR for 1 AED")
                PrimaryButton("Save INR", enabled: num(inr) != nil) { save("inr", num(inr)!, ["INR": num(inr)!]) }
                SecondaryButton("Fetch INR now") {
                    launch {
                        Graph.local.lastInrFetchMs = 0
                        await Graph.rates.refreshInrIfDue()
                        Toast.show("Requested the latest INR rate")
                    }
                }
            }
        }
    }
}

// ---------- Invite log: who invited whom ----------
struct AdminInvitesScreen: View {
    @StateObject private var items = LiveList<Invite>(Graph.admin.inviteLogQuery) { $0.invites() }
    var body: some View {
        AdminScreen(title: "Invite log", secure: true) {
            if !items.loaded { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
            else if items.items.isEmpty { Empty("No invites yet.") }
            else {
            PagedList(items.items) { i in
                NtCard {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.email).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                            Text("Invited by \(i.invitedByName.ifBlank(i.invitedBy)) · \(fmtDate(i.createdAt))").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Spacer()
                        TagChip(i.status.capitalizedFirst)
                    }
                }
            }
            }
        }
    }
}

// ---------- Members (admins only). No print, export, share or PDF. ----------
struct AdminMembersScreen: View {
    @State private var members: [UserProfile]? = nil
    @State private var query = ""
    @State private var status = "All"
    @State private var emirate = "All emirates"
    @State private var type = "Any business type"
    @State private var openUid: String? = nil
    @State private var rejecting: UserProfile? = nil   // 2.8.5 Reject request

    private func reload(force: Bool = false) async { members = (try? await Graph.admin.members(force: force)) ?? [] }

    var body: some View {
        AdminScreen(title: "Members", secure: true) {
            if let all = members {
                let shown = all.filter { u in
                    (status == "All" || (status == "Blocked" && u.blocked) || u.status.caseInsensitiveCompare(status) == .orderedSame) &&
                    (emirate == "All emirates" || emirateName(u.emirate) == emirate) &&
                    (type == "Any business type" || (u.hasBusiness && u.businessType == type)) &&
                    (query.isBlank || [u.fullName, u.houseName, u.email, u.phone, u.profession, u.businessName]
                        .contains { $0.localizedCaseInsensitiveContains(query.trimmed) })
                }
                Field("Search name, house, email, phone", $query)
                HStack(alignment: .top, spacing: fit(8)) {
                    Dropdown(label: "Status", value: status, options: ["All", "Approved", "Pending", "Rejected", "Blocked"]) { status = $0 }
                    Dropdown(label: "Emirate", value: emirate, options: ["All emirates"] + EMIRATES.map { $0.name }) { emirate = $0 }
                }
                Dropdown(label: "Business type", value: type, options: ["Any business type"] + BUSINESS_TYPES) { type = $0 }
                Text("\(shown.count) of \(all.count) members").font(.nt(size: 12)).foregroundColor(.muted)
                Note("This list cannot be printed, exported or saved. It is hidden while the screen is being recorded.")
                PagedList(shown, pageSize: 20, spacing: 10, resetKey: "\(query)|\(status)|\(emirate)|\(type)") { u in
                        NtCard(onClick: { openUid = openUid == u.uid ? nil : u.uid }) {
                            HStack(spacing: fit(6)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(u.fullName.ifBlank(u.email)).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                                    Text([u.houseName, emirateName(u.emirate)].filter { !$0.isBlank }.joined(separator: " · "))
                                        .font(.nt(size: 12)).foregroundColor(.muted)
                                }
                                Spacer()
                                if u.blocked { TagChip("Blocked", bg: .urgentRed, fg: .white) }
                                if u.needsApproval { TagChip("Check posts") }
                                TagChip(u.status.ifBlank("new").capitalizedFirst)
                            }
                            if openUid == u.uid {
                                ProfileBlock(u: u)
                                MakeAdminRow(email: u.email)   // 2.3.1 #65
                                SwitchRow(label: "Verified parent (school pick-up & drop)", checked: u.verifiedParent) { v in
                                    launch { try? await Graph.admin.setVerifiedParent(u.uid, v); await reload() }
                                }
                                // 2.0.5: repeat offenders; cleared automatically when their next post is approved
                                SwitchRow(label: "Next post needs approval", checked: u.needsApproval,
                                          sub: "Set automatically after 2 removed or hidden posts in 30 days") { v in
                                    launch { try? await Graph.admin.setNeedsApproval(u.uid, v); await reload() }
                                }
                                HStack(spacing: fit(10)) {
                                    if u.status != "approved" {
                                        Pill(text: "Approve", filled: true, expand: true) { launch { try? await Graph.admin.setUserStatus(u, "approved"); await reload() } }
                                    }
                                    // 2.8.5: decline a pending join request without blocking (3 chances); same pill style
                                    if u.status == "pending" && !u.blocked {
                                        Pill(text: "Reject request", filled: false, expand: true) { rejecting = u }
                                    }
                                    Pill(text: u.blocked ? "Unblock" : "Block user", filled: false, expand: true) {
                                        launch { try? await Graph.admin.setBlocked(u.uid, !u.blocked); await reload() }
                                    }
                                }
                            }
                        }
                    }
            } else {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24))
            }
        }
        .refreshable { await reload(force: true) }
        .task { await reload() }
        .rejectRequestAlert($rejecting) { launch { await reload(force: true) } }
    }
}

/// 2.0.5: report reasons on a post hidden by 3 reports ("Spam ×2 · Offensive ×1").
private struct FlagReasons: View {
    let postId: String
    @State private var reasons: [String: Int] = [:]
    var body: some View {
        Group {
            if !reasons.isEmpty {
                Text(reasons.sorted { $0.key < $1.key }.map { k, n in
                    "\(EngageRepo.reasons.first { $0.0 == k }?.1 ?? k) ×\(n)" }.joined(separator: " · "))
                    .font(.nt(size: 12)).foregroundColor(.muted)
            }
        }.task { reasons = await Graph.admin.flagReasons(postId) }
    }
}


/// 3.0.2: Admin approval screen for locked Full Name & Tharavadu change requests.
struct AdminProfileChangesScreen302: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var items: [ProfileChangeRequest302] = []
    @State private var loading = true

    var body: some View {
        Screen("Name & Tharavadu requests", onBack: { nav.back() }) {
            if !session.state.isAdmin {
                Empty("Admins only.")
            } else if loading {
                Note("Loading requests…")
            } else if items.isEmpty {
                Empty("No pending Name or Tharavadu change requests.")
            } else {
                PagedList(items) { req in
                    NtCard {
                        Text("Current: \(req.currentName) · \(req.currentTharavad.isBlank ? "—" : req.currentTharavad)")
                            .font(.nt(size: 12.5)).foregroundColor(.muted)
                        Text("Requested: \(req.requestedName.isBlank ? req.currentName : req.requestedName) · \(req.requestedTharavad.isBlank ? req.currentTharavad : req.requestedTharavad)")
                            .font(.nt(size: 15, weight: .bold)).foregroundColor(.headingInk)
                        if !req.reason.isBlank {
                            Text("Reason: \(req.reason)").font(.nt(size: 13.5)).foregroundColor(.ink)
                        }
                        HStack(spacing: fit(8)) {
                            Pill(text: "Approve", filled: true, expand: true) {
                                launch {
                                    try? await ProfileChangeRepo302.approve(req)
                                    Toast.show("Approved & updated")
                                    items = await ProfileChangeRepo302.pending()
                                }
                            }
                            Pill(text: "Reject", filled: false, expand: true) {
                                launch {
                                    try? await ProfileChangeRepo302.reject(req)
                                    Toast.show("Request rejected")
                                    items = await ProfileChangeRepo302.pending()
                                }
                            }
                        }
                    }
                }
            }
        }
        .task {
            loading = true
            items = await ProfileChangeRepo302.pending()
            loading = false
        }
    }
}
