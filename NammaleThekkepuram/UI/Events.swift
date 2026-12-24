import SwiftUI

// Port of ui/Events.kt (2.0.4): event registration on an approved event, and the admin attendee screen.

func adultsKids(_ a: Int, _ k: Int) -> String { "\(a) \(a == 1 ? "adult" : "adults"), \(k) \(k == 1 ? "kid" : "kids")" }

/// "you, your wife, 1 adult child and 2 kids"
func familyWords(_ f: FamilyInfo, female: Bool) -> String {
    var parts = ["you"]
    if f.hasSpouse { parts.append(female ? "your husband" : "your wife") }
    if f.adultKids > 0 { parts.append("\(f.adultKids) adult \(f.adultKids == 1 ? "child" : "children")") }
    if f.childKids > 0 { parts.append("\(f.childKids) \(f.childKids == 1 ? "kid" : "kids")") }
    return parts.count == 1 ? parts[0] : parts.dropLast().joined(separator: ", ") + " and " + parts.last!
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
        Screen("Guest list", onBack: { nav.back() }) {
            if !post.loaded && !session.state.isAdmin {
                ProgressView().tint(.violet)
            } else if !canManage {
                Empty("Only the event organiser and FCB Dubai admins can see the attendee list.")
            } else {
                if let t = post.value?.title, !t.isBlank { Text(t).font(.nt(size: 18, weight: .bold)).foregroundColor(.ink) }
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
                        Text("Headcount").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                        Text("\(hc.total) people").font(.nt(size: 30, weight: .bold)).foregroundColor(.white)
                        Text(adultsKids(hc.adults, hc.kids).replacingOccurrences(of: ", ", with: " · ")).font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                        Text("\(yes.count) attending replies · \(no.count) not attending").font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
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
                            Text("Food notes").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                            ForEach(withNotes) { r in Text("\(r.name): \(r.foodNotes)").font(.nt(size: 14)).foregroundColor(.ink) }
                        }
                    } }
                    AttendancePanel(store: att, uids: yes.map { $0.uid }, people: hc.total)   // 2.3.0 #45
                    if session.state.isAdmin { GuestListExcel300(post: post.value, list: list, members: phoneMap, attendance: att.map, askFood: askFood) }   // 3.0.0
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
                                HStack(spacing: 8) {
                                    if !r.regNumberLabel.isEmpty {
                                        Text(r.regNumberLabel)
                                            .font(.nt(size: 13, weight: .heavy))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 8).padding(.vertical, 3)
                                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.indigo))
                                    }
                                    Text(jm.name).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                                    Spacer()
                                }
                                let aN = max(r.adults > 0 ? r.adults : max(r.people - r.kids, 1), 1)
                                let kN = max(r.kids, r.kidDetails.count)
                                let vegN = r.coupons.filter { $0.isVeg }.count
                                let nonVegN = r.coupons.count - vegN
                                let foodSummary = !r.coupons.isEmpty
                                    ? "\(nonVegN) Non-Veg · \(vegN) Veg"
                                    : Food.label(r.food)
                                Text("\(aN) Adult\(aN == 1 ? "" : "s")\(kN > 0 ? ", \(kN) Kid\(kN == 1 ? "" : "s")" : "")" + (askFood ? " · \(foodSummary)" : ""))
                                    .font(.nt(size: 13)).foregroundColor(.violet)
                                if !r.kidDetails.isEmpty {
                                    Note("Kids: " + r.kidDetails.map { "\($0.relation) (\($0.ageGroup), \($0.food == Food.veg ? "Veg" : "Non-Veg"))" }.joined(separator: ", "))
                                }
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
                                }
                            }
                        }
                    case 1:
                        if no.isEmpty { Empty("No one has said they are not attending.") }
                        ForEach(no) { r in
                            NtCard {
                                Text(r.name.ifBlank("Member")).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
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
                                        .font(.nt(size: 13)).foregroundColor(.ink)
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
