import SwiftUI

// Port of ui/Events.kt (2.0.4): event registration on an approved event, and the admin attendee screen.

private let ATTENDING = "Attending"
private let NOT_ATTENDING = "Not attending"
private let FAMILY_YES = "Yes, my family is coming"
private let FAMILY_NO = "No, just me"

func adultsKids(_ a: Int, _ k: Int) -> String { "\(a) \(a == 1 ? "adult" : "adults"), \(k) \(k == 1 ? "kid" : "kids")" }

/// "you, your wife, 1 adult child and 2 kids"
func familyWords(_ f: FamilyInfo, female: Bool) -> String {
    var parts = ["you"]
    if f.hasSpouse { parts.append(female ? "your husband" : "your wife") }
    if f.adultKids > 0 { parts.append("\(f.adultKids) adult \(f.adultKids == 1 ? "child" : "children")") }
    if f.childKids > 0 { parts.append("\(f.childKids) \(f.childKids == 1 ? "kid" : "kids")") }
    return parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts.last!
}

/// Shown on an approved event's detail screen. Members register; admins also get the attendee list.
struct EventRegistrationCard: View {
    let p: Post
    let isAdmin: Bool
    let onAttendees: () -> Void
    @StateObject private var mine: LiveDoc<Registration>
    @State private var editing = false
    @State private var choice = ATTENDING
    @State private var people = "1"
    @State private var food = Food.nonveg
    @State private var notes = ""
    @State private var busy = false
    @State private var error: String? = nil
    // 2.1.1 family attendance: asked for members with family details or an earning profile
    @EnvironmentObject var session: Session
    @State private var familyChoice: String? = nil
    // 2.3.0 (5) #63 edited adults / kids (nil = the profile's numbers)
    @State private var editAdults: Int? = nil
    @State private var editKids: Int? = nil
    @State private var editFree = 0   // 2.4.1 #84 small kids under the organiser's age (free)
    @StateObject private var counts: LiveList<RsvpRow>
    @StateObject private var spouseRow: LiveDoc<RsvpRow>

    init(p: Post, isAdmin: Bool, onAttendees: @escaping () -> Void) {
        self.p = p; self.isAdmin = isAdmin; self.onAttendees = onAttendees
        let ref = Graph.events.mineRef(p.id) ?? Graph.events.regs(p.id).document("-")
        _mine = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _counts = StateObject(wrappedValue: LiveList(Graph.family.rowsQuery(p.id), map: FamilyRepo.mapRows))
        #if SCREENSHOTS
        _familyChoice = State(initialValue: FAMILY_YES)
        #endif
        let spouse = Session.shared.state.user?.linkedSpouseUid ?? ""
        _spouseRow = StateObject(wrappedValue: LiveDoc(Graph.family.counts(p.id).document(spouse.isEmpty ? "-" : spouse)) {
            RsvpRow.from(id: $0.documentID, data: $0.data())
        })
    }

    private var family: FamilyInfo? { session.state.user?.family.flatMap { $0.hasMembers ? $0 : nil } }
    private var earning: Bool { session.state.user.map { Earning.isEarning($0) } ?? false }
    private var female: Bool { session.state.user?.isFemale == true }

    private func loadFrom(_ r: Registration?) {
        guard let r = r else { return }
        choice = r.attending ? ATTENDING : NOT_ATTENDING
        people = String(max(r.people, 1)); food = r.food.ifBlank(Food.nonveg); notes = r.foodNotes
        familyChoice = family == nil ? nil : (r.familyComing ? FAMILY_YES : FAMILY_NO)
        if r.familyComing && r.adults >= 1 { editAdults = r.adults; editKids = p.collectsFee ? max(r.kids - r.freeKids, 0) : r.kids } else { editAdults = nil; editKids = nil }
        editFree = r.freeKids
    }

    var body: some View {
        NtCard {
            Heading("Event registration")
            // 2.1.1: total people + adults vs kids, for every member (numbers only, no names)
            let hc = Headcount.of(counts.items)
            if hc.total > 0 { Text(hc.line).font(.system(size: 14, weight: .semibold)).foregroundColor(.violet) }
            let r = mine.value
            if let r = r, !editing {
                Text(r.attending ? "You are attending with \(r.people) \(r.people == 1 ? "person" : "people")" : "You said you are not attending")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                if r.attending && r.familyComing {
                    Note("Your family is counted: \(max(r.adults, 1)) \(r.adults == 1 ? "adult" : "adults"), \(r.kids) \(r.kids == 1 ? "kid" : "kids")")
                }
                if r.attending && p.collectsFee {   // 2.4.1 #84
                    let fr = V241.clampFree(r.people, r.freeKids)
                    Note("You pay " + Pay.aed(V241.due(p.feeAmount, r.people, r.freeKids)) + " for " + V241.payWords(r.people - fr, fr))
                }
                if r.attending && p.asksFood { Note("Food: \(Food.label(r.food))" + (r.foodNotes.isBlank ? "" : " · \(r.foodNotes)")) }
                SecondaryButton("Change my reply") { loadFrom(r); editing = true }
            } else {
                ChipRow(options: [ATTENDING, NOT_ATTENDING], selected: choice) { choice = $0 }
                let familyYes = choice == ATTENDING && family != nil && familyChoice == FAMILY_YES
                if choice == ATTENDING, let fam = family {
                    Text("Is your family coming?").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: [FAMILY_YES, FAMILY_NO], selected: familyChoice) { familyChoice = $0 }
                    if familyYes {
                        Note("Added from your profile: \(familyWords(fam, female: female)) = \(fam.size) people " +
                             "(\(adultsKids(1 + (fam.hasSpouse ? 1 : 0) + fam.adultKids, fam.childKids))).")
                        if p.collectsFee { FeeFamilyCountsEditor(fam: fam, freeUnder: V241.freeUnder(p), adults: $editAdults, kids: $editKids, free: $editFree) }   // 2.4.1 #84
                        else { FamilyCountsEditor(fam: fam, adults: $editAdults, kids: $editKids) }
                    }
                    if let sr = spouseRow.value, sr.attending, sr.familyComing, !sr.coupleKey.isEmpty {
                        Note("Your \(female ? "husband" : "wife") has already added your family. Your family is counted only once.")
                    }
                } else if choice == ATTENDING && earning {
                    Note("Is your family coming? Add your family details in My profile and they are counted automatically when you reply.")
                }
                if choice == ATTENDING {
                    if !familyYes {
                        Field("How many people (including you)", Binding(get: { people }, set: { people = String($0.filter { $0.isNumber }.prefix(2)) }),
                              keyboard: .numberPad)
                        if p.collectsFee {   // 2.4.1 #84
                            CountStepper(label: "Small kids (under \(V241.freeUnder(p)), free)", value: $editFree, range: 0...max(min((Int(people) ?? 1) - 1, 49), 0))
                        }
                    }
                    if p.collectsFee {   // 2.4.1 #84 "You pay AED X", same line style as the headcount
                        let baseA = family.map { 1 + ($0.hasSpouse ? 1 : 0) + $0.adultKids } ?? 1
                        let tot = familyYes ? (editAdults ?? baseA) + (editKids ?? family?.childKids ?? 0) + editFree : max(Int(people) ?? 1, 1)
                        let fr = V241.clampFree(tot, editFree)
                        Text("You pay " + Pay.aed(V241.due(p.feeAmount, tot, fr)) + " for " + V241.payWords(tot - fr, fr)).font(.system(size: 14, weight: .semibold)).foregroundColor(.violet)
                    }
                    if p.asksFood {   // 2.3.2 #77
                        Text("Food").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                        ChipRow(options: Food.labels.map { $0.1 }, selected: Food.label(food)) { l in
                            food = Food.labels.first { $0.1 == l }?.0 ?? food
                        }
                        Field("Food needs or preferences (optional, e.g. 1 child, no spicy)",
                              Binding(get: { notes }, set: { notes = String($0.prefix(200)) }))
                    }
                }
                if let e = error { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
                let n = Int(people) ?? 0
                let needsFamilyAnswer = choice == ATTENDING && family != nil && familyChoice == nil
                PrimaryButton(r == nil ? "Send my reply" : "Save changes",
                              enabled: !needsFamilyAnswer && (choice == NOT_ATTENDING || familyYes || (1...50).contains(n)), busy: busy) {
                    busy = true; error = nil
                    let isNew = r == nil
                    launch {
                        do {
                            try await Graph.events.save(p.id, attending: choice == ATTENDING, people: n, food: p.asksFood ? food : Food.none, foodNotes: p.asksFood ? notes : "", isNew: isNew,
                                                        familyComing: familyYes,
                                                        adultsOverride: familyYes ? (p.collectsFee && editFree > 0 ? (editAdults ?? (1 + (family?.hasSpouse == true ? 1 : 0) + (family?.adultKids ?? 0))) : editAdults) : nil,
                                                        kidsOverride: familyYes ? (p.collectsFee ? ((editKids != nil || editFree > 0) ? (editKids ?? family?.childKids ?? 0) + editFree : nil) : editKids) : nil,
                                                        freeKids: p.collectsFee && choice == ATTENDING ? editFree : 0)
                            editing = false
                            let opted = choice == ATTENDING
                            Task { await EventAlerts.syncOne(p, optedIn: opted) }
                            Toast.show("Thank you. Your reply is saved.")
                        } catch { self.error = "Could not save your reply: \(error.localizedDescription)" }
                        busy = false
                    }
                }
                if r != nil { SecondaryButton("Cancel") { editing = false } }
                Note("Only FCB Dubai admins see the attendee list.")
            }
            AutoAttendanceRows(p: p, isAdmin: isAdmin, attending: mine.value?.attending == true)   // 2.7.0 #103
            if OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: isAdmin) {
                Divider().background(Color.line)
                Pill(text: isAdmin ? "Attendee list, totals and log (admin)" : "Joined attendees (organiser)", filled: false, expand: true, onClick: onAttendees)
            }
        }
        .task(id: mine.value?.attending) {
            await EventAlerts.syncOne(p, optedIn: mine.value?.attending == true)
        }
    }
}

/// Admin screen: attendee list, headcount and food totals, and the registration log.
struct EventAttendeesScreen: View {
    let postId: String
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var post: LiveDoc<Post>
    @StateObject private var regs: LiveList<Registration>
    @StateObject private var log: LiveList<RegistrationLog>
    @StateObject private var att: AttendanceStore
    @State private var tab = 0
    @State private var feeRows: [String: EventAttendee] = [:]   // 2.4.1 #84 #85 (from the Worker)
    @State private var feeReload = 0
    @State private var search = ""
    @State private var enriched: [JoinedMember]? = nil
    @State private var reloadKey = 0
    @State private var pushTarget: PushTarget289? = nil
    @State private var removing: JoinedMember? = nil

    init(postId: String) {
        self.postId = postId
        _post = StateObject(wrappedValue: LiveDoc(Graph.posts.doc(postId)) { Post.from(id: $0.documentID, data: $0.data()) })
        // Listeners on admin-only collections: a non-admin gets a permission error and an empty list (the screen is blocked anyway).
        _regs = StateObject(wrappedValue: LiveList(Graph.events.allQuery(postId), map: EventsRepo.mapAll))
        _log = StateObject(wrappedValue: LiveList(Graph.events.logQuery(postId), map: EventsRepo.mapLog))
        _att = StateObject(wrappedValue: AttendanceStore(postId: postId))   // 2.3.0 #45
    }

    var body: some View {
        let me = Graph.uid ?? ""
        let canManage = OrganiserLogic.canManage(ownerUid: post.value?.posterUid ?? "", myUid: me, isAdmin: session.state.isAdmin)
        let eventTitle = (post.value?.title ?? "").ifBlank("Event")
        Screen("Attendees", onBack: { nav.back() }) {
            if !post.loaded && !session.state.isAdmin {
                ProgressView().tint(.violet)
            } else if !canManage {
                Empty("Only the event organiser and FCB Dubai admins can see the attendee list.")
            } else {
                if let t = post.value?.title, !t.isBlank { Text(t).font(.system(size: 18, weight: .bold)).foregroundColor(.ink) }
                if (session.state.isAdmin && !regs.loaded) || (!session.state.isAdmin && enriched == nil) {
                    ProgressView().tint(.violet)
                } else {
                    let list: [Registration] = session.state.isAdmin ? regs.items : (enriched ?? []).map {
                        Registration(uid: $0.uid, name: $0.name, attending: $0.attending, people: $0.people, food: $0.food,
                                     foodNotes: $0.foodNotes, createdAt: $0.updatedAt, updatedAt: $0.updatedAt,
                                     familyComing: $0.familyComing, adults: $0.adults, kids: $0.kids, coupleKey: $0.coupleKey)
                    }
                    let phoneMap = Dictionary((enriched ?? []).map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a })
                    let yes = list.filter { $0.attending }
                    let no = list.filter { !$0.attending }
                    // 2.1.1: couples' shared family counted once; adults vs kids
                    let hc = Headcount.of(yes.map { $0.row() })
                    GradientCard {
                        Text("Headcount").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                        Text("\(hc.total) people").font(.system(size: 30, weight: .bold)).foregroundColor(.white)
                        Text(adultsKids(hc.adults, hc.kids).replacingOccurrences(of: ", ", with: " · ")).font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                        Text("\(yes.count) attending replies · \(no.count) not attending").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                    }
                    let askFood = post.value?.asksFood != false   // 2.3.2 #77
                    if askFood { NtCard {
                        Heading("Food totals (people)")
                        ForEach(Food.labels.indices, id: \.self) { i in
                            let item = Food.labels[i]
                            KeyValue(item.1, String(yes.filter { $0.food == item.0 }.reduce(0) { $0 + $1.people }))
                        }
                        let other = yes.filter { r in !Food.labels.contains { $0.0 == r.food } }.reduce(0) { $0 + $1.people }
                        if other > 0 { KeyValue("Not given", String(other)) }
                        let withNotes = yes.filter { !$0.foodNotes.isBlank }
                        if !withNotes.isEmpty {
                            Divider().background(Color.line)
                            Text("Food notes").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                            ForEach(withNotes) { r in Text("\(r.name): \(r.foodNotes)").font(.system(size: 14)).foregroundColor(.ink) }
                        }
                    } }
                    AttendancePanel(store: att, uids: yes.map { $0.uid }, people: hc.total)   // 2.3.0 #45
                        .task(id: feeReload) {   // 2.4.1 #84 #85: due per family + "I paid" to confirm (fee events)
                            if post.value?.collectsFee == true, let f = await V240Api.eventFees(postId) { feeRows = Dictionary(f.attending.map { ($0.uid, $0) }, uniquingKeysWith: { a, _ in a }) }
                        }
                    Pill(text: "Notify all joined (\(yes.count))", icon: "bell.fill", filled: true, enabled: !yes.isEmpty, expand: true) {
                        pushTarget = PushTarget289(kind: "event", id: postId, title: eventTitle, count: yes.count)
                    }
                    let yesMembers = yes.map { r -> JoinedMember in
                        let e = phoneMap[r.uid]
                        return JoinedMember(uid: r.uid, name: r.name.ifBlank(e?.name ?? "Member"), phone: e?.phone ?? "", tharavad: e?.tharavad ?? "")
                    }
                    let filteredYes = OrganiserLogic.filterJoined(yesMembers, query: search)
                    let filteredIds = Set(filteredYes.map { $0.uid })
                    if tab == 0 && !yes.isEmpty {
                        OrganiserSearchBar(query: $search, matchCount: filteredYes.count)
                    }
                    PillTabs(labels: session.state.isAdmin ? ["Attending", "Not attending", "Log"] : ["Attending", "Not attending"], index: tab) { tab = $0 }
                    switch tab {
                    case 0:
                        if yes.isEmpty { Empty("No one has registered yet.") }
                        else if filteredYes.isEmpty { Empty("No attendees match '\(search)'.") }
                        ForEach(yes.filter { filteredIds.contains($0.uid) }) { r in
                            let em = phoneMap[r.uid]
                            let jm = JoinedMember(uid: r.uid, name: r.name.ifBlank(em?.name ?? "Member"), phone: em?.phone ?? "", tharavad: em?.tharavad ?? "")
                            NtCard {
                                Text(jm.name).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                                Text("\(r.people) \(r.people == 1 ? "person" : "people")" + (askFood ? " · \(Food.label(r.food))" : "")).font(.system(size: 13)).foregroundColor(.violet)
                                if r.familyComing {
                                    Note("With family: \(adultsKids(max(r.adults, 1), r.kids))" + (r.coupleKey.isEmpty ? "" : " (linked couple, counted once)"))
                                }
                                let infoParts = [jm.tharavad.isBlank ? nil : "Tharavad: \(jm.tharavad)", jm.phone.isBlank ? nil : jm.phone].compactMap { $0 }
                                if !infoParts.isEmpty { Note(infoParts.joined(separator: " · ")) }
                                if askFood && !r.foodNotes.isBlank { Note(r.foodNotes) }
                                HStack(spacing: 8) {
                                    if !jm.phone.isBlank {
                                        Pill(text: "WhatsApp", icon: "paperplane.fill", filled: true, expand: true) {
                                            Outbound.whatsApp(jm.phone, OrganiserLogic.whatsAppGreeting(kind: "event", memberName: jm.name, title: eventTitle))
                                        }
                                    }
                                    SoftDangerPill(text: "Remove") { removing = jm }
                                }
                                Note("Updated \(fmtDateTime(r.updatedAt))")
                                if session.state.isAdmin {
                                    AttendanceToggles(store: att, uid: r.uid)
                                    if let a = feeRows[r.uid] {   // 2.4.1 #84 #85
                                        Note("Pays " + Pay.aed(a.due) + " for " + V241.payWords(a.payers, a.freeKids) + " · " + (a.status == "received" ? "✓ Received" : a.status == "pending" ? "says paid, to confirm" : "unpaid"))
                                        FeeDecisionPills(eventId: postId, uid: r.uid, status: a.status) { feeReload += 1 }
                                    }
                                }
                            }
                        }
                    case 1:
                        if no.isEmpty { Empty("No one has said they are not attending.") }
                        ForEach(no) { r in
                            NtCard {
                                Text(r.name.ifBlank("Member")).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                                Note("Updated \(fmtDateTime(r.updatedAt))")
                            }
                        }
                    default:
                        if !log.loaded { ProgressView().tint(.violet) }
                        else if log.items.isEmpty { Empty("No activity yet.") }
                        else {
                            NtCard {
                                ForEach(log.items) { e in
                                    Text("\(fmtDateTime(e.at)) · \(e.name.ifBlank("Member")) \(e.action == "registered" ? "registered" : "updated"): " +
                                         (e.attending ? "attending, \(e.people)" + (askFood ? " · \(Food.label(e.food))" : "") : "not attending"))
                                        .font(.system(size: 13)).foregroundColor(.ink)
                                }
                            }
                        }
                    }
                }
            }
        }
        .task(id: "\(canManage)_\(reloadKey)") {
            if canManage { enriched = await V289Api.joined(kind: "event", id: postId) }
        }
        .sheet(item: $pushTarget) { t in OrganiserPushSheet(target: t) }
        .confirmationDialog("Remove joiner?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let m = removing {
                    Task {
                        let ok = await V289Api.removeJoiner(kind: "event", id: postId, targetUid: m.uid)
                        if ok {
                            enriched = enriched?.filter { $0.uid != m.uid }
                            reloadKey += 1
                            Toast.show("Removed \(m.name).")
                        } else {
                            Toast.show("Could not remove. Please try again.")
                        }
                    }
                }
                removing = nil
            }
            Button("Cancel", role: .cancel) { removing = nil }
        } message: {
            if let m = removing {
                Text("Remove \(m.name) from \"\(eventTitle)\"? They can join again if a spot is open.")
            }
        }
    }
}
