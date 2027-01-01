import SwiftUI
import PhotosUI
import FirebaseFirestore

// =====================================================================================
// 3.0.0 Cars: a car advert is a Classifieds post with itemType "car", so older versions still show it as an item.
// =====================================================================================
func editRoute300(_ p: Post) -> Route { CarLogic.isCar(p) ? .carSell(p.id) : .create(cat: nil, share: false, edit: p.id) }

struct CarsScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var vm = FeedModel(cats: [Cat.classifieds.rawValue])
    @State private var q = ""
    @State private var searchOpen = false
    @State private var price = 0

    var body: some View {
        Screen("Cars", onBack: { nav.back() }, showGlobalSearch: false, actions: {
            HeaderSearchLensButton308(isOpen: $searchOpen, query: $q)
        }) {
            ExpandableSearchBar308(placeholder: "Search make, model or year", text: Binding(get: { q }, set: { q = $0.take(60) }), isOpen: $searchOpen)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(8)) {
                    ForEach(CarLogic.prices.indices, id: \.self) { i in ChoiceChip(text: CarLogic.prices[i].label, on: i == price) { price = i } }
                }
            }
            list
            Note("Cars are sold between members. Check the car and its mulkiya (registration card) before you pay.")
        }
        .fab(Route.carSell(nil))
    }

    @ViewBuilder private var list: some View {
        if let posts = vm.posts {
            let cars = posts.filter { !Moderation.hidden($0) && CarLogic.matches($0, q, CarLogic.prices[price]) }
            if cars.isEmpty {
                NtCard(bg: .soft) {
                    NtIcon("cars", 44)
                    Text(q.isBlank && price == 0 ? "No cars for sale right now." : "No car matches. Try another make or price.").font(.nt(size: 15)).foregroundColor(.ink)
                    PrimaryButton("Sell your car") { nav.go(.carSell(nil)) }
                }
            } else {
                PagedList(cars, resetKey: "\(q)|\(price)") { p in CarCard300(p: p) { nav.go(.post(p.id)) } }
            }
        } else {
            ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16))
        }
    }
}

private struct CarCard300: View {
    let p: Post
    let onOpen: () -> Void
    private var money: String { let n = CarLogic.price(p); return n > 0 ? "AED " + CarLogic.group(n) : "Ask for the price" }
    private var line: String {
        let s = p.xs("carSpecs")
        return [CarLogic.km(p), p.xs("carGear"), p.xs("carFuel"), s.isBlank || s == "Not sure" ? "" : s + " specs"].filter { !$0.isBlank }.joined(separator: " · ")
    }
    private var place: String {
        dedupPlace(p.area, p.emirate) + " · " + timeAgo(p.approvedAt > 0 ? p.approvedAt : p.createdAt)
    }
    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                Thumb300(p: p).frame(maxWidth: .infinity).frame(height: fit(Fit320.width - 32) / Fit320.phi).clipped()
                VStack(alignment: .leading, spacing: fit(4)) {
                    Text(money).font(.head(19)).foregroundColor(.brandText)
                    Text(p.title).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink).lineLimit(2)
                    Text(line).font(.nt(size: 14)).foregroundColor(.accentText)
                    Text(place).font(.nt(size: 13)).foregroundColor(.muted)
                }
                .multilineTextAlignment(.leading).padding(Compact.card)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: Corner.card))
            .overlay(RoundedRectangle(cornerRadius: Corner.card).stroke(Color.line, lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

/// All photos of a car, side by side; a tap opens one full screen. The extra photos load only on this page.
struct CarPhotos300: View {
    let p: Post
    @State private var list: [UIImage] = []
    @State private var open: Int? = nil

    var body: some View {
        let n = min(max(CarLogic.photoCount(p) ?? 1, 1), CarLogic.maxPhotos)
        if n <= 1 { PostPhoto(p: p) } else {
            VStack(alignment: .leading, spacing: fit(6)) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: fit(8)) {
                        ForEach(list.indices, id: \.self) { i in
                            Button { open = i } label: {
                                Color.soft.frame(width: fit(280), height: fit(210)).overlay(Image(uiImage: list[i]).resizable().scaledToFill())
                                    .clipShape(RoundedRectangle(cornerRadius: fit(16))).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Car photo \(i + 1), tap to see it full screen")
                        }
                        if list.count < n { ProgressView().tint(.accentText).frame(width: fit(120), height: fit(210)) }
                    }
                }
                Note("\(n) photos. Swipe to see all.")
            }
            .task(id: "\(p.id)_\(n)_\(p.editedAt)") { await load(n) }
            .fullScreenCover(isPresented: Binding(get: { open != nil }, set: { if !$0 { open = nil } })) {
                if let i = open, list.indices.contains(i) { PhotoViewer(img: list[i]) { open = nil } }
            }
        }
    }

    private func load(_ n: Int) async {
        var out: [UIImage] = []
        if let i = await PhotoStore.load(p) { out.append(i); list = out }
        for k in 2...max(n, 2) where k <= n {
            if let b = await Graph.posts.photoBytes(p.id + "_\(k)"), let i = UIImage(data: b) { out.append(i); list = out }
        }
    }
}

/// One photo slot of the form.
private struct Shot300: Identifiable { let id = UUID(); let bytes: Data; let image: UIImage }

@MainActor
private final class SellCarModel: ObservableObject {
    @Published var x: [String: String] = ["carGear": "Automatic", "carFuel": "Petrol", "carSpecs": "GCC"]
    @Published var details = ""
    @Published var area = ""
    @Published var emirate = "DXB"
    @Published var phone = ""
    @Published var shots: [Shot300] = []
    @Published var loading = false
    @Published var busy = false
    @Published var error: String? = nil
    @Published var limit = false
    @Published var done = false
    private var before: Post? = nil
    private var started = false

    func f(_ k: String) -> String { x[k] ?? "" }
    func text(_ k: String, _ max: Int) -> Binding<String> { Binding(get: { self.x[k] ?? "" }, set: { self.x[k] = $0.take(max) }) }
    func digits(_ k: String, _ max: Int) -> Binding<String> { Binding(get: { self.x[k] ?? "" }, set: { self.x[k] = String($0.filter { $0.isASCII && $0.isNumber }.prefix(max)) }) }

    func start(_ editId: String) {
        if started { return }
        started = true
        emirate = Graph.me.emirate.ifBlank("DXB"); phone = Graph.me.phone
        if !editId.isBlank { loading = true; launch { await self.load(editId) }; return }
        if let w = Draft300.take() {
            for k in ["carMake", "carModel", "carYear", "carKm", "price"] where !w.f(k).isBlank { x[k] = w.f(k) }
            details = w.text
            if !w.f("emirate").isBlank { emirate = w.f("emirate") }
            if PhoneRules295.isUaeMobile(w.f("phone")) { phone = w.f("phone") }
        }
    }

    private func load(_ id: String) async {
        guard let p = await Graph.posts.get(id), p.posterUid == Graph.uid || Graph.isAdmin else { error = "This advert cannot be edited."; loading = false; return }
        before = p; details = p.description; area = p.area; emirate = p.emirate.ifBlank(emirate); phone = p.contactPhone
        var m: [String: String] = [:]
        for k in CarLogic.keys { let v = anyText(p.x[k]); if !v.isBlank { m[k] = v } }
        x = m
        let n = CarLogic.photoCount(p) ?? (p.inlinePhoto || !p.photoUrl.isBlank ? 1 : 0)
        for i in stride(from: 1, through: n, by: 1) {
            if let b = await ClassifiedPhotos.load(p, index: i), let img = UIImage(data: b) { shots.append(Shot300(bytes: b, image: img)) }
        }
        loading = false
    }

    func add(_ items: [PhotosPickerItem]) async {
        for i in items where shots.count < CarLogic.maxPhotos {
            if let d = try? await i.loadTransferable(type: Data.self), let b = Images.compress(d), let img = UIImage(data: b) { shots.append(Shot300(bytes: b, image: img)) }
            else { Toast.show("One photo could not be read.") }
        }
    }

    private func problem() -> String? {
        let year = Calendar(identifier: .gregorian).component(.year, from: Date())
        if let e = CarLogic.error(make: f("carMake"), model: f("carModel"), year: f("carYear"), km: f("carKm"), price: f("price"), thisYear: year) { return e }
        if !Phone.isValid(Phone.normalise(phone)) { return "Enter a valid contact number" }
        if !Graph.isAdmin && !PhoneRules295.isUaeMobile(phone) { return PhoneRules295.uaeOnlyMessage }
        return nil
    }

    private func post(car: Bool) -> Post {
        var m: Doc = [:]
        for k in CarLogic.keys { m[k] = f(k).trimmed.take(60) }
        m["itemType"] = CarLogic.type
        m["price"] = String(CarLogic.digits(f("price")))
        m["carKm"] = String(CarLogic.digits(f("carKm")))
        m["photoCount"] = NSNumber(value: Int64(shots.count))
        var p = Post(id: before?.id ?? "", category: Cat.classifieds.rawValue)
        p.title = CarLogic.title(year: f("carYear"), make: f("carMake"), model: f("carModel")).take(140)
        p.description = details; p.area = area; p.emirate = emirate
        p.contactPhone = Phone.normalise(phone)
        p.expiresAt = Graph.posts.expiryFor(.classifieds, dateMs: nil, car: car)
        p.x = m
        p.audience = NotifyRules.audienceFor(.classifieds, emirate: emirate, area: area, x: m)
        return p
    }

    func submit() {
        if let e = problem() { error = e; return }
        busy = true; error = nil
        launch {
            do { try await self.send() } catch { self.busy = false; self.error = "Could not send the advert: \(error.localizedDescription)" }
        }
    }

    private func send() async throws {
        let uid = Graph.uid ?? ""
        let old = before
        if old == nil && !Graph.isAdmin {
            let mine = (try? await Graph.posts.mineOnce()) ?? []
            let today = max(PostLimit290.countToday(posts: mine, uid: uid), PostLimit290.localTodayCount(uid: uid))
            if !PostLimitLogic290.canPost(todayCount: today, isAdmin: false) { busy = false; limit = true; return }
        }
        let first = shots.first?.bytes
        let id: String
        if let o = old {
            try await Graph.posts.update(post(car: true), photo: first, before: o, removePhoto: first == nil)
            id = o.id
        } else {
            // 30 days needs the 3.0.0 rules on the server; with the older rules the advert still goes up for the usual time
            do { id = try await Graph.posts.create(post(car: true), photo: first) }
            catch let e as NSError where e.domain == FirestoreErrorDomain { id = try await Graph.posts.create(post(car: false), photo: first) }
            PostLimit290.recordLocalPost(uid: uid)
        }
        // photos 2 to 6 follow one by one; a photo that fails is left out and the count is corrected
        var saved = first == nil ? 0 : 1
        for s in shots.dropFirst() { if (try? await Graph.posts.saveExtra(id, "\(saved + 1)", s.bytes, owner: old?.posterUid)) != nil { saved += 1 } }
        if let o = old {
            let had = CarLogic.photoCount(o) ?? 1
            for i in stride(from: max(saved + 1, 2), through: had, by: 1) { _ = try? await Graph.posts.saveExtra(id, "\(i)", nil) }
        }
        if saved != shots.count {
            _ = try? await Graph.posts.setPhotoCount(id, saved)
            Toast.show("Posted with \(saved) of \(shots.count) photos. Edit the advert to add the rest.")
        } else { Toast.show(Graph.posts.publishesInstantly(post(car: true)) ? "Your car is live now" : "Sent to FCB Dubai for approval") }
        busy = false; done = true
    }
}

struct SellCarScreen: View {
    let editId: String
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm = SellCarModel()
    @State private var picks: [PhotosPickerItem] = []

    var body: some View {
        Screen(editId.isBlank ? "Sell your car" : "Edit your car", onBack: { nav.back() }) {
            if vm.loading { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(16)) } else {
                photos
                car
                history
                contact
                if let e = vm.error { Text(e).font(.nt(size: 14)).foregroundColor(.urgentRed) }
                PrimaryButton(editId.isBlank ? "Post my car" : "Save", busy: vm.busy) { vm.submit() }
                Note("Your advert stays up for \(CarLogic.days) days. Tap Mark as sold when it is gone." + (session.state.user?.needsApproval == true ? " FCB Dubai checks it first." : ""))
            }
        }
        .fab(Route?.none)
        .onAppear { vm.start(editId) }
        .onChange(of: picks) { items in
            if items.isEmpty { return }
            picks = []
            launch { await vm.add(items) }
        }
        .onChange(of: vm.done) { d in if d { nav.back() } }
        .alert(PostLimitLogic290.limitMessage, isPresented: $vm.limit) { Button("Got it", role: .cancel) {} } message: {
            Text("Members can share up to 5 posts per day across all categories. Your next posting slot opens tomorrow.")
        }
    }

    private func label(_ s: String) -> some View { Text(s).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink) }
    private func chips(_ title: String, _ key: String, _ options: [String]) -> some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            label(title)
            ChipRow(options: options, selected: vm.f(key).isBlank ? nil : vm.f(key)) { v in vm.x[key] = v }
        }
    }

    private var photos: some View {
        NtCard {
            Heading("Photos (\(vm.shots.count) of \(CarLogic.maxPhotos))")
            if !vm.shots.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Compact.gap) { ForEach(vm.shots) { s in shot(s) } }
                }
            }
            if vm.shots.count < CarLogic.maxPhotos {
                PhotosPicker(selection: $picks, maxSelectionCount: CarLogic.maxPhotos - vm.shots.count, matching: .images) {
                    Text("Add photos").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: fit(44)).background(Capsule().fill(Color.lavenderChip))
                }
            }
            Note("Front, back, both sides, inside and the odometer sell best. Cover the plate number if you prefer.")
        }
    }

    private func shot(_ s: Shot300) -> some View {
        Color.soft.frame(width: fit(120), height: fit(92)).overlay(Image(uiImage: s.image).resizable().scaledToFill()).clipShape(RoundedRectangle(cornerRadius: fit(14)))
            .overlay(alignment: .bottomLeading) {
                if s.id == vm.shots.first?.id {
                    Text("Main").font(.nt(size: 12)).foregroundColor(.white).padding(.horizontal, fit(7)).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: fit(8)).fill(Color.indigo)).padding(fit(6))
                }
            }
            .overlay(alignment: .topTrailing) {
                Button { vm.shots.removeAll { $0.id == s.id } } label: {
                    Image(systemName: "xmark").font(.system(size: fit(11), weight: .bold)).foregroundColor(.white).frame(width: fit(26), height: fit(26)).background(Circle().fill(Color.indigo))
                        .frame(width: fit(44), height: fit(44)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Remove this photo")
            }
    }

    private var car: some View {
        let make = vm.f("carMake")
        return NtCard {
            Heading("The car")
            Dropdown(label: "Make", value: make, options: CarLogic.makes + ["Other"]) { v in vm.x["carMake"] = v }
            if !make.isBlank && !CarLogic.makes.contains(make) {
                Field("Make name", Binding(get: { make == "Other" ? "" : make }, set: { vm.x["carMake"] = $0.take(30).ifBlank("Other") }))
            }
            Field("Model, for example Sunny", vm.text("carModel", 40))
            HStack(alignment: .top, spacing: Compact.gap) {
                Field("Year", vm.digits("carYear", 4), keyboard: .numberPad)
                Field("Kilometres", vm.digits("carKm", 7), keyboard: .numberPad)
            }
            Field("Price (AED)", vm.digits("price", 8), keyboard: .numberPad)
            chips("Gearbox", "carGear", CarLogic.gearbox)
            chips("Fuel", "carFuel", CarLogic.fuel)
            chips("Specs", "carSpecs", CarLogic.specs)
        }
    }

    private var history: some View {
        NtCard {
            Heading("History")
            chips("Owners", "carOwners", CarLogic.owners)
            chips("Accidents", "carAccident", CarLogic.accident)
            Field("Registered until, for example Aug 2027", vm.text("carRegUntil", 30))
            Field("Details (English or Malayalam)", Binding(get: { vm.details }, set: { vm.details = $0.take(4000) }), singleLine: false, minLines: 3)
        }
    }

    private var contact: some View {
        NtCard {
            Heading("Contact")
            Dropdown(label: "Emirate", value: emirateName(vm.emirate), options: EMIRATES.map { $0.name }) { n in
                if let e = EMIRATES.first(where: { $0.name == n }) { vm.emirate = e.code }
            }
            Field("Area (e.g. Deira, Al Nahda)", Binding(get: { vm.area }, set: { vm.area = $0.take(80) }))
            Field("Contact number (WhatsApp)", Binding(get: { vm.phone }, set: { vm.phone = $0.take(22) }), keyboard: .phonePad, placeholder: "050 123 4567")
        }
    }
}

// =====================================================================================
// 3.0.0 Paste a WhatsApp message: the phone reads it (no internet, nothing is sent) and fills the right form
// =====================================================================================
@MainActor
enum Draft300 {
    private static var next: WaMessage? = nil
    static func put(_ w: WaMessage) { next = w }
    static func take() -> WaMessage? { let w = next; next = nil; return w }
}

struct PasteScreen: View {
    private static let kinds: [(id: String, name: String)] = [("demise", "Demise News"), ("blood", "Blood Needed"), ("rooms", "Rooms"), ("jobs", "Jobs"), ("car", "Car for sale"),
        ("classifieds", "Item for sale"), ("carpool_offer", "Ride"), ("events", "Event"), ("news", "News"), ("help", "Help")]
    private static let names: [(id: String, name: String)] = [("name", "Name"), ("masjid", "Masjid"), ("time", "Janaza prayer"), ("bloodGroup", "Blood group"), ("hospital", "Hospital"), ("unitsNeeded", "Units"),
        ("carMake", "Make"), ("carModel", "Model"), ("carYear", "Year"), ("carKm", "Kilometres"), ("price", "Price (AED)"), ("phone", "Phone"), ("map", "Map link")]
    @EnvironmentObject var nav: Nav
    @State private var text = ""
    @State private var read: WaMessage? = nil
    @State private var kind = ""

    private func change(_ s: String) {
        text = s.take(4000)
        read = text.trimmed.count < 8 ? nil : WaReader.read(text)
        kind = read?.kind ?? ""
    }

    var body: some View {
        Screen("Paste a message", onBack: { nav.back() }, subtitle: "From WhatsApp") {
            NtCard {
                Text("Copy the message in WhatsApp, then paste it here. The app finds the name, masjid, time, place, price and phone.").font(.nt(size: 14)).foregroundColor(.muted)
                Field("WhatsApp message", Binding(get: { text }, set: { change($0) }), singleLine: false, minLines: 5)
                Pill(text: "Paste", filled: false, expand: true) {
                    let t = UIPasteboard.general.string ?? ""
                    if t.isBlank { Toast.show("Nothing is copied yet.") } else { change(t) }
                }
            }
            if let r = read { found(r) }
            Note("Tip: in WhatsApp you can also press Share on a message and choose this app.")
        }
        .fab(Route?.none)
    }

    @ViewBuilder private func found(_ r: WaMessage) -> some View {
        NtCard {
            Heading("Found in the message")
            Dropdown(label: "Type of post", value: PasteScreen.kinds.first { $0.id == kind }?.name ?? "", options: PasteScreen.kinds.map { $0.name }) { l in
                kind = PasteScreen.kinds.first { $0.name == l }?.id ?? kind
            }
            ForEach(PasteScreen.names.indices, id: \.self) { i in
                if !r.f(PasteScreen.names[i].id).isBlank { KeyValue(PasteScreen.names[i].name, r.f(PasteScreen.names[i].id)) }
            }
            if !r.f("emirate").isBlank { KeyValue("Emirate", emirateName(r.f("emirate"))) }
            if kind == "demise" && r.f("name").isBlank { Text("No name found. You can type it on the next page.").font(.nt(size: 13)).foregroundColor(.urgentRed) }
            Note("You check and change everything on the next page before posting.")
        }
        PrimaryButton("Continue") {
            var w = r
            w.kind = kind
            Draft300.put(w)
            nav.swap(kind == "car" ? "cars/sell" : "create?cat=" + kind)
        }
    }
}
