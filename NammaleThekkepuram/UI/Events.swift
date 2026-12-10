import SwiftUI

// Port of ui/Events.kt (2.0.4): event registration on an approved event, and the admin attendee screen.

private let ATTENDING = "Attending"
private let NOT_ATTENDING = "Not attending"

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

    init(p: Post, isAdmin: Bool, onAttendees: @escaping () -> Void) {
        self.p = p; self.isAdmin = isAdmin; self.onAttendees = onAttendees
        let ref = Graph.events.mineRef(p.id) ?? Graph.events.regs(p.id).document("-")
        _mine = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
    }

    private func loadFrom(_ r: Registration?) {
        guard let r = r else { return }
        choice = r.attending ? ATTENDING : NOT_ATTENDING
        people = String(max(r.people, 1)); food = r.food.ifBlank(Food.nonveg); notes = r.foodNotes
    }

    var body: some View {
        NtCard {
            Heading("Event registration")
            let r = mine.value
            if let r = r, !editing {
                Text(r.attending ? "You are attending with \(r.people) \(r.people == 1 ? "person" : "people")" : "You said you are not attending")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(.indigo)
                if r.attending { Note("Food: \(Food.label(r.food))" + (r.foodNotes.isBlank ? "" : " · \(r.foodNotes)")) }
                SecondaryButton("Change my reply") { loadFrom(r); editing = true }
            } else {
                ChipRow(options: [ATTENDING, NOT_ATTENDING], selected: choice) { choice = $0 }
                if choice == ATTENDING {
                    Field("How many people (including you)", Binding(get: { people }, set: { people = String($0.filter { $0.isNumber }.prefix(2)) }),
                          keyboard: .numberPad)
                    Text("Food").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: Food.labels.map { $0.1 }, selected: Food.label(food)) { l in
                        food = Food.labels.first { $0.1 == l }?.0 ?? food
                    }
                    Field("Food needs or preferences (optional, e.g. 1 child, no spicy)",
                          Binding(get: { notes }, set: { notes = String($0.prefix(200)) }))
                }
                if let e = error { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }
                let n = Int(people) ?? 0
                PrimaryButton(r == nil ? "Send my reply" : "Save changes", enabled: choice == NOT_ATTENDING || (1...50).contains(n), busy: busy) {
                    busy = true; error = nil
                    let isNew = r == nil
                    launch {
                        do {
                            try await Graph.events.save(p.id, attending: choice == ATTENDING, people: n, food: food, foodNotes: notes, isNew: isNew)
                            editing = false; Toast.show("Thank you. Your reply is saved.")
                        } catch { self.error = "Could not save your reply: \(error.localizedDescription)" }
                        busy = false
                    }
                }
                if r != nil { SecondaryButton("Cancel") { editing = false } }
                Note("Only FCB Dubai admins see the attendee list.")
            }
            if isAdmin {
                Divider().background(Color.line)
                Pill(text: "Attendee list, totals and log (admin)", filled: false, expand: true, onClick: onAttendees)
            }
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
    @State private var tab = 0

    init(postId: String) {
        self.postId = postId
        _post = StateObject(wrappedValue: LiveDoc(Graph.posts.doc(postId)) { Post.from(id: $0.documentID, data: $0.data()) })
        // Listeners on admin-only collections: a non-admin gets a permission error and an empty list (the screen is blocked anyway).
        _regs = StateObject(wrappedValue: LiveList(Graph.events.allQuery(postId), map: EventsRepo.mapAll))
        _log = StateObject(wrappedValue: LiveList(Graph.events.logQuery(postId), map: EventsRepo.mapLog))
    }

    var body: some View {
        Screen("Attendees", onBack: { nav.back() }) {
            if !session.state.isAdmin {
                Empty("Only FCB Dubai admins can see the attendee list.")
            } else {
                if let t = post.value?.title, !t.isBlank { Text(t).font(.system(size: 18, weight: .bold)).foregroundColor(.ink) }
                if !regs.loaded {
                    ProgressView().tint(.violet)
                } else {
                    let list = regs.items
                    let yes = list.filter { $0.attending }
                    let no = list.filter { !$0.attending }
                    GradientCard {
                        Text("Headcount").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                        Text("\(yes.reduce(0) { $0 + $1.people }) people").font(.system(size: 30, weight: .bold)).foregroundColor(.white)
                        Text("\(yes.count) attending replies · \(no.count) not attending").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                    }
                    NtCard {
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
                    }
                    PillTabs(labels: ["Attending", "Not attending", "Log"], index: tab) { tab = $0 }
                    switch tab {
                    case 0:
                        if yes.isEmpty { Empty("No one has registered yet.") }
                        ForEach(yes) { r in
                            NtCard {
                                Text(r.name.ifBlank("Member")).font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                                Text("\(r.people) \(r.people == 1 ? "person" : "people") · \(Food.label(r.food))").font(.system(size: 13)).foregroundColor(.violet)
                                if !r.foodNotes.isBlank { Note(r.foodNotes) }
                                Note("Updated \(fmtDateTime(r.updatedAt))")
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
                                         (e.attending ? "attending, \(e.people) · \(Food.label(e.food))" : "not attending"))
                                        .font(.system(size: 13)).foregroundColor(.ink)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
