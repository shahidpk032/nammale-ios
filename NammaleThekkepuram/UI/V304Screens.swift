import SwiftUI
import PhotosUI
import EventKit
import EventKitUI

// 3.0.4 screens: registration, my number, Share a ride, event photo album, My documents, auto scroll on Home. Same as Android ui/V304.kt.

private let green304 = Color(argb: 0xFF12703A)
private let greenInk304 = Color(argb: 0xFF14532D)

/// Grey line with a lock or a short fact.
struct InfoLine304: View {
    let text: String
    var lock = false
    var body: some View {
        HStack(alignment: .top, spacing: fit(8)) {
            if lock { Image(systemName: "lock").font(.system(size: fit(14), weight: .semibold)).foregroundColor(.brandText).padding(.top, 2).accessibilityHidden(true) }
            Text(text).font(.nt(size: 14)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Compact.card)
        .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.soft))
    }
}

private struct GreenButton304: View {
    let text: String
    let onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            HStack(spacing: fit(8)) {
                Image(systemName: "paperplane.fill").font(.system(size: fit(14)))
                Text(text).font(.nt(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundColor(.white).frame(maxWidth: .infinity, minHeight: fit(48)).background(Capsule().fill(green304))
        }.buttonStyle(PressStyle320())
    }
}

private struct Stepper304: View {
    let label: String
    @Binding var n: Int
    let range: ClosedRange<Int>
    var body: some View {
        HStack(spacing: 0) {
            Text(label).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            Spacer(minLength: 8)
            button("minus", n > range.lowerBound) { n -= 1 }
            Text("\(n)").font(.head(20)).foregroundColor(.brandText).frame(minWidth: fit(32))
            button("plus", n < range.upperBound) { n += 1 }
        }
        .padding(.leading, fit(16)).padding(.trailing, fit(8)).padding(.vertical, fit(4))
        .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.soft))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue("\(n)")
        .accessibilityAdjustableAction { d in
            if d == .increment, n < range.upperBound { n += 1 }
            if d == .decrement, n > range.lowerBound { n -= 1 }
        }
    }
    private func button(_ icon: String, _ on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: fit(16), weight: .bold)).foregroundColor(on ? .brandText : .muted)
                .frame(width: fit(48), height: fit(48)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on)
    }
}

// ------------------------------------------------------------------ phone calendar
/// The iPhone's own "New Event" page with the event filled in; the member saves it there.
struct CalendarSheet304: UIViewControllerRepresentable {
    let p: Post
    let number: Int
    @Environment(\.dismiss) private var dismiss

    /// iOS 17 and later ask for nothing; older versions need the calendar permission first.
    static func allowed() async -> Bool {
        if #available(iOS 17.0, *) { return true }
        return (try? await EKEventStore().requestAccess(to: .event)) == true
    }
    func makeCoordinator() -> Done { Done { dismiss() } }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore(), e = EKEvent(eventStore: store)
        e.title = p.title.trimmed
        e.location = p.venue304
        e.notes = (number > 0 ? "Your number: #\(number)\n" : "") + "Nammale Thekkepuram"
        e.isAllDay = true
        let day = DocRules304.day(p.xs("eventDate"), hour: 0) ?? Date()
        e.startDate = day; e.endDate = day
        let v = EKEventEditViewController()
        v.eventStore = store; v.event = e; v.editViewDelegate = context.coordinator
        return v
    }
    func updateUIViewController(_ v: EKEventEditViewController, context: Context) {}
    final class Done: NSObject, EKEventEditViewDelegate {
        let close: () -> Void
        init(_ close: @escaping () -> Void) { self.close = close }
        func eventEditViewController(_ c: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { close() }
    }
}

struct CalendarButton304: View {
    let p: Post
    let number: Int
    var text = "Add to my phone calendar"
    @State private var open = false
    var body: some View {
        Pill(text: text, icon: "calendar.badge.plus", filled: false, expand: true) {
            launch { if await CalendarSheet304.allowed() { open = true } else { Toast.show("Allow Calendars for this app in the iPhone Settings first") } }
        }
        .sheet(isPresented: $open) { CalendarSheet304(p: p, number: number).ignoresSafeArea() }
    }
}

@MainActor private func sendToMyWhatsApp304(_ p: Post, phone: String, number: Int, adults: Int, kids: Int) {
    Outbound.whatsApp(phone, EventRules304.whatsAppText(number: number, title: p.title, eventDate: p.xs("eventDate"), venue: p.venue304, adults: adults, kids: kids,
                                                       locked: EventSafeguards302.isRegistrationLocked(p)))
}

/// Green card: the member is registered. Big number, own WhatsApp copy, phone calendar.
struct MyNumberCard304: View {
    let p: Post
    let r: Registration
    @EnvironmentObject var session: Session
    var body: some View {
        let number = r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
        let adults = r.adults > 0 ? r.adults : max(r.people - r.kids, 1)
        VStack(alignment: .leading, spacing: Compact.gap) {
            HStack(spacing: fit(8)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You are registered").font(.nt(size: 16, weight: .bold)).foregroundColor(greenInk304)
                    Text(EventRules304.people(adults, r.kids)).font(.nt(size: 14)).foregroundColor(greenInk304)
                }
                Spacer(minLength: 4)
                if number > 0 {
                    VStack(spacing: 0) {
                        Text("Your number").font(.nt(size: 12)).foregroundColor(.white)
                        Text("#\(String(number))").font(.head(24)).foregroundColor(.white).lineLimit(1).fixedSize()
                    }
                    .padding(.horizontal, Compact.card).padding(.vertical, fit(6))
                    .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.indigo))
                    .accessibilityElement(children: .combine)
                }
            }
            Text(number > 0 ? "Show this number to the organiser at the event." : "Your number will show here soon.").font(.nt(size: 14)).foregroundColor(greenInk304).fixedSize(horizontal: false, vertical: true)
            if number > 0 {
                let displayName = (r.name.trimmed.isEmpty ? (session.state.user?.fullName ?? "") : r.name).trimmed
                EventPassCardPreview304(post: p, memberName: displayName.isEmpty ? "Member" : displayName, regNumber: number, adults: adults, kids: r.kids)
            }
            CalendarButton304(p: p, number: number)
        }
        .padding(Compact.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color(argb: 0xFFE8F7EE)))
    }
}

/// How many people are coming, email and WhatsApp number; then the number. The server gives the number and sends the email.
struct RegisterSheet304: View {
    let p: Post
    let existing: Registration?
    let profileEmail: String
    let profilePhone: String
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var adults = 1
    @State private var kids = 0
    @State private var email = ""
    @State private var phone = ""
    @State private var whatsapp = ""
    @State private var sameAsMobile = true
    @State private var emirate = "Dubai"
    @State private var saveEmailToProfile = true
    @State private var note = ""
    @State private var busy = false
    @State private var err: String? = nil
    @State private var done: RegResult304? = nil
    @State private var filled = false
    @State private var had = false

    private static let uaeEmirates = ["Dubai", "Sharjah", "Ajman", "Abu Dhabi", "Ras Al Khaimah", "Fujairah", "Umm Al Quwain"]
    private static func normEmirate(_ raw: String) -> String {
        let t = emirateName(raw).trimmed
        return uaeEmirates.first(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) ?? (t.isEmpty ? "Dubai" : t)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Compact.gap) {
                if let ok = done { finished(ok) } else { form }
            }
            .padding(.horizontal, Compact.card).padding(.top, fit(24)).padding(.bottom, fit(24))
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.cardBg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(busy)
        .task {
            guard !filled else { return }
            filled = true
            if let r = existing, r.attending {
                had = true
                adults = min(max(r.adults > 0 ? r.adults : r.people - r.kids, 1), EventRules304.maxPeople)
                kids = min(max(r.kids, 0), EventRules304.maxPeople)
                note = r.foodNotes
            }
            let profEm = session.state.user?.emirate ?? ""
            let c = await Api304.contact(p.id, profileEmail: profileEmail, profilePhone: profilePhone, profileEmirate: existing?.emirate.ifBlank(profEm) ?? profEm)
            if email.isBlank { email = c.email }
            if phone.isBlank { phone = c.phone }
            if whatsapp.isBlank { whatsapp = c.whatsapp.ifBlank(c.phone) }
            sameAsMobile = whatsapp.trimmed.isEmpty || whatsapp.trimmed == phone.trimmed
            emirate = Self.normEmirate(c.emirate.ifBlank(profEm))
        }
    }

    @ViewBuilder private var form: some View {
        let people = adults + kids
        let age = p.kidsFreeUnder305
        let feeStr = p.feeAmount > 0 ? "\(p.feeAmount.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(p.feeAmount)) : String(p.feeAmount)) Dhs per Head" : "Free"
        let needsPersonalEmail = profileEmail.trimmed.isEmpty || EventRules304.hiddenApple(profileEmail)
        Text("How many people are coming?").font(.head(20)).foregroundColor(.brandText).accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: Compact.gap) {
            VStack(alignment: .leading, spacing: fit(2)) {
                Text("Adult").font(.nt(size: 14, weight: .bold)).foregroundColor(.ink)
                Text("\(age) Years and Above (\(feeStr))").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.brandText)
                Stepper304(label: "Adult", n: $adults, range: 1...EventRules304.maxPeople)
            }
            VStack(alignment: .leading, spacing: fit(2)) {
                Text("Kids").font(.nt(size: 14, weight: .bold)).foregroundColor(.ink)
                Text("No. of Children below \(age) Years (Free)").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.brandText)
                Stepper304(label: "Children below \(age) yrs", n: $kids, range: 0...EventRules304.maxPeople)
            }
        }
        VStack(alignment: .leading, spacing: fit(6)) {
            Text("Coming From (Emirate)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: Self.uaeEmirates, selected: emirate) { emirate = $0 }
        }
        Field("Mobile number", Binding(get: { phone }, set: { v in
            phone = String(v.prefix(20)); err = nil
            if sameAsMobile { whatsapp = phone }
        }), keyboard: .phonePad)
        VStack(alignment: .leading, spacing: fit(6)) {
            SwitchRow(label: "WhatsApp same as mobile", checked: sameAsMobile) { v in
                sameAsMobile = v
                if v { whatsapp = phone }
            }
            if !sameAsMobile {
                Field("WhatsApp number", Binding(get: { whatsapp }, set: { whatsapp = String($0.prefix(20)); err = nil }), keyboard: .phonePad)
            }
        }
        VStack(alignment: .leading, spacing: fit(6)) {
            if needsPersonalEmail {
                InfoLine304(text: EventRules304.hiddenApple(profileEmail)
                    ? "Your profile uses a hidden Apple email. Please enter your personal email below so your registration pass reaches you."
                    : "Your profile has no email saved. Please enter your personal email below so your registration pass reaches you.")
            }
            Field("Personal email", Binding(get: { email }, set: { email = String($0.trimmed.prefix(120)); err = nil }), keyboard: .emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if needsPersonalEmail {
                SwitchRow(label: "Save this email to my profile", checked: saveEmailToProfile) { saveEmailToProfile = $0 }
            } else {
                Note("Check that this is right. Your registration number is sent here.")
            }
        }
        Group {
            Field("Short note (optional)", Binding(get: { note }, set: { note = String($0.prefix(200)) }))
            if EventSafeguards302.isRegistrationLocked(p) {
                InfoLine304(text: "The event is less than 7 days away. You cannot change this after you confirm.", lock: true)
            } else if !EventRules304.lastChange(p.xs("eventDate")).isEmpty {
                Note("You can change this until \(EventRules304.lastChange(p.xs("eventDate"))).")
            }
            if let e = err { Text(e).font(.nt(size: 14)).foregroundColor(.urgentRed).fixedSize(horizontal: false, vertical: true) }
            PrimaryButton("\(had ? "Save" : "Confirm"): \(people) \(people == 1 ? "person" : "people")", busy: busy) {
                let waToSend = sameAsMobile ? phone : whatsapp
                err = EventRules304.emailError(email) ?? EventRules304.phoneError(phone) ?? EventRules304.phoneError(waToSend)
                guard err == nil else { return }
                busy = true
                launch {
                    let r = await Api304.register(p.id, adults: adults, kids: kids, email: email, phone: phone, whatsapp: waToSend, emirate: emirate, note: note)
                    if r.error == nil, needsPersonalEmail, saveEmailToProfile, let uid = Graph.uid {
                        try? await Graph.db.collection("users").document(uid).updateData(["email": email.trimmed])
                    }
                    busy = false
                    if let e = r.error { err = e; return }
                    done = r
                    await EventAlerts.syncOne(p, optedIn: true)   // reminder set at once
                }
            }
            if had {
                Button {
                    busy = true
                    launch {
                        let e = await Api304.cancel(p.id)
                        busy = false
                        if let e = e { err = e } else { Toast.show("Registration cancelled"); dismiss() }
                    }
                } label: { Text("Cancel my registration").font(.nt(size: 15, weight: .semibold)).foregroundColor(.urgentRed).frame(maxWidth: .infinity, minHeight: fit(48)) }
                .disabled(busy)
            }
            Button { dismiss() } label: { Text("Close").font(.nt(size: 15, weight: .semibold)).foregroundColor(.accentText).frame(maxWidth: .infinity, minHeight: fit(44)) }.disabled(busy)
        }
    }

    @ViewBuilder private func finished(_ ok: RegResult304) -> some View {
        VStack(spacing: fit(8)) {
            Text(had ? "Registration changed" : "You are registered").font(.head(20)).foregroundColor(.brandText).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Text("Your number").font(.nt(size: 14)).foregroundColor(.muted)
                Text("#\(String(ok.number))").font(.head(60)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.6)
            }.accessibilityElement(children: .combine)
            Text(EventRules304.people(adults, kids)).font(.nt(size: 16)).foregroundColor(.ink)
            Text("Show this number to the organiser at the event.").font(.nt(size: 14)).foregroundColor(.ink).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
        if ok.email == "sent" { InfoLine304(text: "A copy is on its way to \(email.trimmed). If you do not see it, look in Junk.") }
        if ok.email == "failed" { InfoLine304(text: "The email could not be sent now. Share or save your pass card below to keep it.") }
        EventPassCardPreview304(post: p, memberName: Graph.me.fullName.trimmed.isEmpty ? "Member" : Graph.me.fullName.trimmed, regNumber: ok.number, adults: adults, kids: kids)
        CalendarButton304(p: p, number: ok.number)
        SecondaryButton("Done") { dismiss() }
    }
}

// ------------------------------------------------------------------ Share a ride
private struct RideKind304: Identifiable { let offer: Bool; var id: Bool { offer } }

struct RideCard304: View {
    let p: Post
    @StateObject private var rides: LiveList<Ride304>
    @State private var adding: RideKind304? = nil

    init(p: Post) { self.p = p; _rides = StateObject(wrappedValue: LiveList(Rides304.query(p.id), map: Rides304.map)) }

    var body: some View {
        let me = Graph.uid ?? ""
        NtCard {
            Heading("Share a ride")
            if !rides.items.contains(where: { $0.uid == me }) {
                HStack(spacing: fit(8)) {
                    Pill(text: "I have seats", filled: false, expand: true) { adding = RideKind304(offer: true) }
                    Pill(text: "I need a ride", filled: false, expand: true) { adding = RideKind304(offer: false) }
                }
            }
            if rides.items.isEmpty { Note("No rides yet. Offer your free seats or ask for one.") }
            section("Seats offered", rides.items.filter { $0.offer }, me)
            section("Need a ride", rides.items.filter { !$0.offer }, me)
        }
        .sheet(item: $adding) { k in RideSheet304(p: p, offer: k.offer) }
    }

    @ViewBuilder private func section(_ head: String, _ list: [Ride304], _ me: String) -> some View {
        if !list.isEmpty { Text(head).font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).padding(.top, fit(8)) }
        ForEach(list) { r in
            HStack(spacing: fit(8)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.name + (r.uid == me ? " (you)" : "")).font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink).lineLimit(1)
                    Text(r.area).font(.nt(size: 14)).foregroundColor(.ink).lineLimit(2)
                    let seats = "\(r.seats) \(r.seats == 1 ? "seat" : "seats")"
                    Text(r.offer ? seats + " free" + (r.leave.isBlank ? "" : ", leaves " + DateWords.time(r.leave)) : seats + " needed").font(.nt(size: 12)).foregroundColor(.muted)
                }
                Spacer(minLength: 4)
                if r.uid == me {
                    Pill(text: "Remove", filled: false) { launch { if !(await Rides304.remove(r.id)) { Toast.show("Could not remove. Please try again.") } } }
                } else {
                    Pill(text: r.offer ? "Ask for a seat" : "Offer a seat", filled: true) {
                        Outbound.whatsApp(r.phone, "Assalamu Alaikum \(r.name), " + (r.offer ? "do you still have a seat to \(p.title.trimmed)?" : "I can take you to \(p.title.trimmed).") + " (Nammale Thekkepuram)")
                    }
                }
            }
            .frame(minHeight: fit(48))
        }
    }
}

private struct RideSheet304: View {
    let p: Post
    let offer: Bool
    @EnvironmentObject var session: Session
    @Environment(\.dismiss) private var dismiss
    @State private var seats = 1
    @State private var area = ""
    @State private var leave = ""
    @State private var busy = false
    @State private var err: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Compact.gap) {
                Text(offer ? "I have seats" : "I need a ride").font(.head(20)).foregroundColor(.brandText)
                Stepper304(label: offer ? "Free seats" : "Seats needed", n: $seats, range: 1...6)
                Field("Pickup area", Binding(get: { area }, set: { area = String($0.prefix(40)); err = nil }), placeholder: "Al Nahda, Dubai")
                if offer { TimeField(label: "Leaving at", value: $leave) }
                Note("Members see your name and WhatsApp number. Your post is removed after the event.")
                if let e = err { Text(e).font(.nt(size: 14)).foregroundColor(.urgentRed) }
                PrimaryButton("Post", busy: busy) {
                    let u = session.state.user
                    err = area.isBlank ? "Enter the pickup area" : offer && leave.isBlank ? "Choose the time you leave"
                        : (u?.phone ?? "").filter { $0.isNumber }.count < 8 ? "Add your WhatsApp number in your profile first" : nil
                    guard err == nil else { return }
                    busy = true
                    launch {
                        let ok = await Rides304.save(p, name: u?.fullName ?? "", phone: u?.phone ?? "", offer: offer, area: area, leave: leave, seats: seats)
                        busy = false
                        if ok { dismiss() } else { err = "Could not save. Please try again." }
                    }
                }
                Button { dismiss() } label: { Text("Close").font(.nt(size: 15, weight: .semibold)).foregroundColor(.accentText).frame(maxWidth: .infinity, minHeight: fit(44)) }
            }
            .padding(.horizontal, Compact.card).padding(.vertical, fit(24))
        }
        .background(Color.cardBg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// ------------------------------------------------------------------ Event photo albums
/// Finished events in Diaries. Nothing at all when there is no album yet.
struct EventAlbumsList304: View {
    @EnvironmentObject var nav: Nav
    @State private var list: [Album304] = []
    var body: some View {
        let shown = Array(list.prefix(12))
        VStack(alignment: .leading, spacing: fit(8)) {
            if !shown.isEmpty {
                SectionHead("Event albums")
                RowList {
                    ForEach(shown) { a in ListRow("events", a.title, EventRules304.niceDate(a.date), last: a.id == shown.last?.id) { nav.go(.album(a.id)) } }
                }
            }
        }
        .task { if list.isEmpty { list = await Albums304.all() } }
    }
}

private struct Zoom304: Identifiable { let id = UUID(); let img: UIImage }

struct AlbumScreen304: View {
    let id: String
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var album: Album304? = nil
    @State private var photos: [EventPhoto304]? = nil
    @State private var loaded = false
    @State private var busy = false
    @State private var picked: [PhotosPickerItem] = []
    @State private var zoom: Zoom304? = nil
    @State private var confirmSpec: ConfirmSpec? = nil

    private var admin: Bool { session.state.isAdmin }
    private var free: [Int] { Albums304.freeSlots(id, have: photos ?? []) }

    private func load() async {
        if album == nil { album = await Albums304.one(id) }
        photos = await Albums304.load(id, admin: admin)
        loaded = true
    }

    var body: some View {
        Screen("Event album", onBack: { nav.back() }) {
            if !loaded { ProgressView().tint(.accentText) }
            else if let a = album { content(a) }
            else { Empty("This album is not open yet. It opens on the day of the event.") }
        }
        .task(id: admin) { await load() }
        .onChange(of: picked) { items in if !items.isEmpty { send(items) } }
        .fullScreenCover(item: $zoom) { z in PhotoViewer(img: z.img) { zoom = nil } }
        .confirm($confirmSpec)
    }

    @ViewBuilder private func content(_ a: Album304) -> some View {
        Text(a.title).font(.head(20)).foregroundColor(.brandText).fixedSize(horizontal: false, vertical: true)
        Note(EventRules304.niceDate(a.date))
        if !free.isEmpty {
            PhotosPicker(selection: $picked, maxSelectionCount: free.count, matching: .images) {
                ZStack { if busy { ProgressView().tint(.white) } else { Text("Add photos").font(.nt(size: 15, weight: .semibold)) } }
                    .foregroundColor(.white).frame(maxWidth: .infinity, minHeight: fit(50)).background(Capsule().fill(Color.primaryFill))
            }.disabled(busy)
        }
        Note("Up to \(Albums304.perMember) photos from each member. FCB Dubai checks every photo before it is shown.")
        if let all = photos {
            let wait = all.filter { !$0.approved }, shown = all.filter { $0.approved }
            if !wait.isEmpty { SectionHead(admin ? "Waiting for approval" : "Your photos waiting for approval") }
            ForEach(wait) { ph in
                NtCard {
                    AlbumPhoto304(ph: ph) { zoom = Zoom304(img: $0) }.frame(height: fit(224))
                    Note("By \(ph.name)")
                    HStack(spacing: fit(8)) {
                        if admin { Pill(text: "Approve", filled: true, expand: true) { launch { if await Albums304.approve(ph.id) { await load() } else { Toast.show("Could not save. Please try again.") } } } }
                        Pill(text: "Remove", filled: false, expand: true) { ask(ph) }
                    }
                }
            }
            if shown.isEmpty { Empty("No photos yet. Be the first to add one.") }
            else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: fit(8)), GridItem(.flexible())], spacing: fit(8)) {
                    ForEach(shown) { ph in
                        VStack(alignment: .leading, spacing: fit(4)) {
                            Color.clear.aspectRatio(1, contentMode: .fit).overlay(AlbumPhoto304(ph: ph) { zoom = Zoom304(img: $0) }).clipShape(RoundedRectangle(cornerRadius: fit(14)))
                            Text("By \(ph.name)").font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1)
                            if admin || ph.uid == Graph.uid {
                                Button { ask(ph) } label: { Text("Remove").font(.nt(size: 14)).foregroundColor(.accentText).frame(minHeight: fit(44)) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        } else { Empty("Could not load the photos. Check your internet and open the album again.") }
    }

    private func ask(_ ph: EventPhoto304) {
        confirmSpec = ConfirmSpec(title: "Remove this photo?", text: "This cannot be undone.", confirm: "Remove") {
            launch { if await Albums304.remove(ph.id) { await load() } else { Toast.show("Could not remove. Please try again.") } }
        }
    }

    private func send(_ items: [PhotosPickerItem]) {
        let slots = free, name = session.state.user?.fullName ?? ""
        busy = true
        launch {
            var ok = 0
            for (i, item) in items.prefix(slots.count).enumerated() {
                if let raw = try? await item.loadTransferable(type: Data.self), let jpg = Images.compress(raw), await Albums304.add(id, slot: slots[i], jpeg: jpg, name: name) { ok += 1 }
            }
            picked = []; busy = false
            if ok > 0 { await Api304.albumPing(id) }
            Toast.show(ok == 0 ? "Could not send the photos. Please try again." : ok < items.count ? "\(ok) of \(items.count) photos sent for approval" : ok == 1 ? "Photo sent for approval" : "\(ok) photos sent for approval")
            await load()
        }
    }
}

private struct AlbumPhoto304: View {
    let ph: EventPhoto304
    let onOpen: (UIImage) -> Void
    @State private var img: UIImage? = nil
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.lavenderChip
                if let i = img { Image(uiImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
        .contentShape(Rectangle())
        .onTapGesture { if let i = img { onOpen(i) } }
        .accessibilityLabel("Photo by \(ph.name)").accessibilityAddTraits(.isButton)
        .task(id: ph.url) { if let u = URL(string: ph.url), let d = await V301.photoData(from: u) { img = UIImage(data: d) } }
    }
}

// ------------------------------------------------------------------ My documents
struct DocumentsScreen304: View {
    @EnvironmentObject var nav: Nav
    @State private var docs = Docs304.load()
    @State private var edit: Doc304? = nil
    @State private var off = false

    private func keep(_ list: [Doc304]) { Docs304.save(list); docs = Docs304.load(); launch { await Docs304.schedule() } }

    var body: some View {
        Screen("My documents", onBack: { nav.back() }) {
            Text("We remind you 60, 30 and 7 days before each date.").font(.nt(size: 14)).foregroundColor(.ink)
            RowList {
                ForEach(docs) { d in
                    let left = DocRules304.daysLeft(d.date)
                    Button { edit = d } label: {
                        HStack(spacing: fit(8)) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(d.name).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
                                Text(d.date.isBlank ? "Add the expiry date" : DateWords.full(d.date)).font(.nt(size: 14)).foregroundColor(.muted)
                            }
                            Spacer(minLength: 4)
                            if let n = left { Text(DocRules304.leftText(n)).font(.nt(size: 14, weight: .semibold)).foregroundColor(n <= 30 ? .urgentRed : .brandText) }
                            else { Image(systemName: "chevron.right").foregroundColor(.muted) }
                        }
                        .padding(.horizontal, Compact.card).frame(minHeight: fit(64)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
            SecondaryButton("Add a document") { edit = Doc304(id: "", name: "", date: "") }
            Note("Only the names and dates you type are kept, and only on this iPhone. No document numbers or photos.")
            if off { InfoLine304(text: "Notifications are off for this app, so reminders cannot reach you. Turn them on in the iPhone Settings.") }
        }
        .sheet(item: $edit) { d in
            DocSheet304(doc: d, onSave: { n in keep(docs.filter { $0.id != n.id } + [n]); Toast.show("Saved. We will remind you.") },
                        onRemove: { own in keep(own ? docs.filter { $0.id != d.id } : docs.map { $0.id == d.id ? Doc304(id: d.id, name: d.name, date: "") : $0 }) })
        }
        .task { off = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }
}

private struct DocSheet304: View {
    let doc: Doc304
    let onSave: (Doc304) -> Void
    let onRemove: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var date = ""
    @State private var err: String? = nil
    private var own: Bool { !DocRules304.standard.contains { $0.0 == doc.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Text(doc.id.isEmpty ? "Add a document" : doc.name).font(.head(20)).foregroundColor(.brandText)
            if own { Field("Document name", Binding(get: { name }, set: { name = String($0.prefix(30)); err = nil })) }
            DateField(label: "Expiry date", value: $date)
            if let e = err { Text(e).font(.nt(size: 14)).foregroundColor(.urgentRed) }
            PrimaryButton("Save") {
                err = name.isBlank ? "Enter the document name" : date.isBlank ? "Choose the expiry date" : nil
                if err == nil { onSave(Doc304(id: doc.id.isEmpty ? "d\(nowMs())" : doc.id, name: name.trimmed, date: date)); dismiss() }
            }
            if !doc.id.isEmpty && (own || !doc.date.isBlank) {
                Button { onRemove(own); dismiss() } label: {
                    Text(own ? "Remove document" : "Clear date").font(.nt(size: 15, weight: .semibold)).foregroundColor(.urgentRed).frame(maxWidth: .infinity, minHeight: fit(48))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Compact.card).padding(.top, fit(24))
        .background(Color.cardBg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear { name = doc.name; date = doc.date }
    }
}

// ------------------------------------------------------------------ Auto scroll on Home
/// Upcoming events and Latest posts move by themselves on Home, one row at a time. On unless the member turns it off.
@MainActor
final class AutoScroll304: ObservableObject {
    static let shared = AutoScroll304()
    /// 3.0.9: the card that is in view, by row, for "2 of 5" in the heading
    @Published var at: [String: Int] = [:]
    @Published var on: Bool = (UserDefaults.standard.object(forKey: "auto_scroll_304") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(on, forKey: "auto_scroll_304") }
    }
    private var rows: [(id: String, move: @MainActor () -> Bool)] = []
    private var timer: Timer? = nil
    private var turn = 0
    private var observersInstalled = false

    private func installLifecycleObservers() {
        guard !observersInstalled else { return }
        observersInstalled = true
        NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AutoScroll304.shared.pauseTimer() }
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in AutoScroll304.shared.resumeTimerIfNeeded() }
        }
    }

    private func pauseTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func resumeTimerIfNeeded() {
        guard timer == nil, !rows.isEmpty, UIApplication.shared.applicationState == .active else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { _ in Task { @MainActor in AutoScroll304.shared.tick() } }
    }

    func add(_ id: String, _ move: @escaping @MainActor () -> Bool) {
        installLifecycleObservers()
        rows.removeAll { $0.id == id }
        rows.append((id: id, move: move)); rows.sort { $0.id < $1.id }
        resumeTimerIfNeeded()
    }
    func remove(_ id: String) {
        rows.removeAll { $0.id == id }
        if rows.isEmpty { pauseTimer() }
    }
    private func tick() {
        guard on, !rows.isEmpty, !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning, UIApplication.shared.applicationState == .active else { return }
        for k in 0..<rows.count {
            let i = (turn + k) % rows.count
            if rows[i].move() { turn = i + 1; return }
        }
    }
}

/// What the row knows about itself. A plain class, so scrolling does not redraw Home.
private final class RowBox304 { var x: CGFloat = 0; var content: CGFloat = 0; var view: CGFloat = 0; var midY: CGFloat = -1; var held = Date.distantPast; var autoUntil = Date.distantPast; var back = false; var index = 0 }

/// A swipe row that can move by itself. `ids` are the ids of its items in order; `step` is one item with its gap.
struct AutoRow304<Content: View>: View {
    let name: String
    let ids: [String]
    let itemWidth: CGFloat
    let gap: CGFloat
    @ViewBuilder var content: () -> Content
    @State private var box = RowBox304()

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                content().background(GeometryReader { g in
                    let f = g.frame(in: .named(name))
                    Color.clear.onAppear { box.x = f.minX; box.content = f.width }.onChange(of: f) { n in if abs(n.minX - box.x) > 1 && Date() > box.autoUntil { box.held = Date() }; box.x = n.minX; box.content = n.width; seen() }
                })
            }
            .modifier(Snap309())
            .coordinateSpace(name: name)
            .background(GeometryReader { g in
                let f = g.frame(in: .global)
                Color.clear.onAppear { box.view = f.width; box.midY = f.midY }.onChange(of: f) { n in box.view = n.width; box.midY = n.midY }
            })
            .onAppear { AutoScroll304.shared.add(name) { move(proxy) } }
            .onDisappear { AutoScroll304.shared.remove(name) }
            .onChange(of: ids) { _ in AutoScroll304.shared.add(name) { move(proxy) } }
        }
    }

    private func seen() {
        let i = min(max(Int((-box.x / max(itemWidth + gap, 1)).rounded()), 0), max(ids.count, 1))
        if i != box.index { box.index = i; AutoScroll304.shared.at[name] = i }
    }

    /// 3.0.9: glides slowly to the next card. At the end it goes back card by card, it does not jump to the first one. false = nothing moved.
    @MainActor private func move(_ proxy: ScrollViewProxy) -> Bool {
        let screen = UIScreen.main.bounds.height
        guard ids.count > 1, box.content > box.view + 8, box.midY > 100, box.midY < screen - 80, Date().timeIntervalSince(box.held) >= 8 else { return false }
        let now = Int((-box.x / (itemWidth + gap)).rounded())
        if now <= 0 { box.back = false } else if now >= ids.count - 1 || -box.x + box.view >= box.content - 8 { box.back = true }
        let next = min(max(now + (box.back ? -1 : 1), 0), ids.count - 1)
        let room = box.view - itemWidth
        box.autoUntil = Date().addingTimeInterval(1.8)
        withAnimation(.timingCurve(0.45, 0, 0.15, 1, duration: 1.4)) { proxy.scrollTo(ids[next], anchor: UnitPoint(x: room > 1 ? min(Compact.side / room, 1) : 0, y: 0.5)) }
        return true
    }
}

/// The row stops with a whole card at the edge (iOS 17 and later).
private struct Snap309: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) { content.scrollTargetBehavior(.viewAligned) } else { content }
    }
}

/// Section title on Home with a small pause button beside the action.
struct AutoHead304: View {
    let title: String
    let action: String
    var canMove = true
    /// 3.0.9: name and length of the row, for "2 of 5"
    var row = ""
    var of = 0
    let onAction: () -> Void
    @ObservedObject private var auto = AutoScroll304.shared
    var body: some View {
        HStack(spacing: fit(4)) {
            Text(title).font(.head(16)).foregroundColor(.brandText).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
            if canMove {
                Button { auto.on.toggle() } label: {
                    Image(systemName: auto.on ? "pause.fill" : "play.fill").font(.system(size: fit(12), weight: .bold)).foregroundColor(.brandText)
                        .frame(width: fit(26), height: fit(26)).background(Circle().fill(Color.lavenderChip))
                        .frame(width: fit(40), height: fit(32)).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle320())
                .accessibilityLabel(auto.on ? "Stop auto scroll" : "Start auto scroll")
            }
            Button(action: onAction) {
                Text(action).font(.nt(size: 13.5, weight: .semibold)).foregroundColor(.accentText).lineLimit(1).fixedSize(horizontal: true, vertical: false).padding(.horizontal, fit(6)).frame(minHeight: fit(34)).contentShape(Rectangle())
            }.buttonStyle(PressStyle320())
            if of > 1 { Text("\(min((auto.at[row] ?? 0) + 1, of)) of \(of)").font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1) }
            Spacer(minLength: 0)
        }
    }
}
