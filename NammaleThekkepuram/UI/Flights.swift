import SwiftUI
import FirebaseFirestore

// Port of ui/Flights.kt (2.0.4): origin chips, then one card per destination (Calicut, Kannur, Kochi, Mangalore)
// with the cheapest cached one-way fare, Book and Price alert.

@MainActor
final class FlightsModel: ObservableObject {
    @Published var routes: [FlightRoute]? = nil
    @Published var alerts: [FlightAlert] = []
    private var regs: [ListenerRegistration] = []
    private var alertReg: ListenerRegistration?
    private var got: [String: FlightRoute] = [:]

    init() {
        alertReg = Graph.flights.alertsDoc()?.addSnapshotListener { [weak self] s, _ in
            Task { @MainActor in self?.alerts = FlightsRepo.parse(s?.data()) }
        }
    }

    /// The four destination routes for one origin, live.
    func watch(_ from: String) {
        regs.forEach { $0.remove() }; regs = []; got = [:]; routes = nil
        for d in FLIGHT_DESTS {
            let to = d.code
            let r = Graph.flights.doc(from, to).addSnapshotListener { [weak self] s, _ in
                Task { @MainActor in
                    guard let self = self else { return }
                    self.got[to] = FlightRoute.from(s?.data(), from: from, to: to)
                    if self.got.count == FLIGHT_DESTS.count { self.routes = FLIGHT_DESTS.compactMap { self.got[$0.code] } }
                }
            }
            regs.append(r)
        }
    }

    deinit { regs.forEach { $0.remove() }; alertReg?.remove() }
}

struct FlightsScreen: View {
    let startFrom: String?
    @EnvironmentObject var nav: Nav
    @StateObject private var vm = FlightsModel()
    @State private var from = ""
    @State private var alertFor: FlightRoute? = nil
    // 2.0.5: one way / return and date ranges; the cheapest fare in the range per destination
    @State private var trip = "One way"
    @State private var depart: (Int64, Int64)? = nil
    @State private var ret: (Int64, Int64)? = nil
    @State private var picking: String? = nil
    @State private var results: [String: RangeFare]? = nil
    @State private var searching = false
    @State private var searchError: String? = nil
    private var isReturn: Bool { trip == "Return" }
    private var searchKey: String {
        "\(from)|\(trip)|\(depart.map { "\($0.0)-\($0.1)" } ?? "")|\(ret.map { "\($0.0)-\($0.1)" } ?? "")"
    }

    private func runSearch() async {
        results = nil; searchError = nil
        guard let d = depart, !from.isEmpty else { return }
        var r: (Int64, Int64)? = nil
        if isReturn { guard let x = ret else { return }; r = x }
        searching = true
        do { results = try await FlightSearch.search(from: from, departFrom: d.0, departTo: d.1, returnFrom: r?.0, returnTo: r?.1) }
        catch { searchError = "Could not search these dates right now. Showing the latest cached fares." }
        searching = false
    }

    private func rangeText(_ r: (Int64, Int64)) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "d MMM"
        return FlightSearch.iso(r.0) == FlightSearch.iso(r.1) ? f.string(from: dateOf(r.0))
            : "\(f.string(from: dateOf(r.0)))–\(f.string(from: dateOf(r.1)))"
    }

    private func initialFrom() -> String {
        let ok = { (s: String) in FLIGHT_ORIGINS.contains { $0.code == s } }
        if let s = startFrom, ok(s) { return s }
        if ok(Graph.local.flightOrigin) { return Graph.local.flightOrigin }
        return FlightsRepo.originFor(Loc.current().code)
    }

    var body: some View {
        Screen("Flights", onBack: { nav.back() }) {
            ChipRow(options: FLIGHT_ORIGINS.map { $0.chip }, selected: FLIGHT_ORIGINS.first { $0.code == from }?.chip) { c in
                if let o = FLIGHT_ORIGINS.first(where: { $0.chip == c }) {
                    from = o.code; Graph.local.flightOrigin = o.code; vm.watch(o.code)
                }
            }
            ChipRow(options: ["One way", "Return"], selected: trip) { trip = $0 }
            HStack(spacing: 8) {
                Pill(text: depart.map { "Depart \(rangeText($0))" } ?? "Departure dates", filled: false, expand: true) { picking = "depart" }
                if isReturn { Pill(text: ret.map { "Return \(rangeText($0))" } ?? "Return dates", filled: false, expand: true) { picking = "return" } }
            }
            if searching { ProgressView().tint(.violet).frame(maxWidth: .infinity) }
            if let e = searchError { Note(e) }
            if let list = vm.routes {
                ForEach(list) { r in
                    let rf = results?[r.to]
                    FlightCard(r: r, hasAlert: vm.alerts.contains { $0.from == r.from && $0.to == r.to && $0.on },
                               onBook: {
                                   let url: String
                                   // 2.7.0 #108: book on the airline's own website when the fare's airline is known
                                   if let own = AirlineSites.url(rf?.airline ?? r.best?.airline ?? "") { url = own }
                                   else if let rf = rf { url = FlightSearch.bookUrl(r.from, r.to, departIso: rf.departAt, returnIso: isReturn ? rf.returnAt : nil) }
                                   else if let d = depart {
                                       url = FlightSearch.bookUrl(r.from, r.to, departIso: FlightSearch.iso(d.0),
                                                                  returnIso: isReturn ? ret.map { FlightSearch.iso($0.0) } : nil)
                                   } else { url = FlightsRepo.bookUrl(r.from, r.to, r.best) }
                                   Outbound.openUrl(url)
                               },
                               onAlert: { alertFor = r }, range: rf, searched: results != nil, isReturn: isReturn)
                }
                if !list.contains(where: { $0.available }) { Note("Fares appear here once they have been fetched. You can still tap Book to search.") }
            } else {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(24)
            }
            Note("Prices are indicative and may change")
        }
        .onAppear { if from.isEmpty { from = initialFrom(); vm.watch(from) } }
        .task(id: searchKey) { await runSearch() }
        .sheet(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } })) {
            RangePickerSheet(title: picking == "return" ? "Return between" : "Departure between") { a, b in
                if picking == "return" { ret = (a, b) } else { depart = (a, b) }
                picking = nil
            }
        }
        .sheet(item: $alertFor) { r in
            FlightAlertSheet(r: r, existing: vm.alerts.filter { $0.from == r.from && $0.to == r.to }) { alertFor = nil }
        }
    }
}

private struct FlightCard: View {
    let r: FlightRoute
    let hasAlert: Bool
    let onBook: () -> Void
    let onAlert: () -> Void
    var range: RangeFare? = nil
    var searched = false
    var isReturn = false
    var body: some View {
        NtCard {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(FlightsRepo.city(r.from)) → \(FlightsRepo.city(r.to)) (\(r.to))").font(.system(size: 16, weight: .bold)).foregroundColor(.ink)
                    if let rf = range {
                        HStack(alignment: .lastTextBaseline, spacing: 0) {
                            Text("\(rf.currency) \(Int(rf.price))").font(.system(size: 20, weight: .bold)).foregroundColor(.indigo)
                            Text(isReturn ? " return" : " one-way").font(.system(size: 12)).foregroundColor(.muted)
                        }
                        let back = isReturn && !FlightsRepo.fmtDay(rf.returnAt).isBlank ? "back \(FlightsRepo.fmtDay(rf.returnAt))" : ""
                        Text([Airlines.name(rf.airline), FlightsRepo.stops(rf.transfers), FlightsRepo.fmtDay(rf.departAt), back]
                                .filter { !$0.isBlank }.joined(separator: " · "))
                            .font(.system(size: 13, weight: .medium)).foregroundColor(.violet)
                    } else if searched {
                        Text("No fare found for these dates").font(.system(size: 14)).foregroundColor(.muted)
                    } else if let f = r.best {
                        HStack(alignment: .lastTextBaseline, spacing: 0) {
                            Text("\(r.currency) \(Int(f.price))").font(.system(size: 20, weight: .bold)).foregroundColor(.indigo)
                            Text(" one-way").font(.system(size: 12)).foregroundColor(.muted)
                        }
                        Text([Airlines.name(f.airline), FlightsRepo.stops(f.transfers), FlightsRepo.fmtDay(f.departAt)]
                                .filter { !$0.isBlank }.joined(separator: " · "))
                            .font(.system(size: 13, weight: .medium)).foregroundColor(.violet)
                        if r.updatedAt > 0 { Text("Updated \(timeAgo(r.updatedAt))").font(.system(size: 12)).foregroundColor(.muted) }
                    } else {
                        Text("Fare not available yet").font(.system(size: 14)).foregroundColor(.muted)
                    }
                    // 2.7.0 #108: say where Book goes (same muted 12 pt line)
                    let code = range?.airline ?? r.best?.airline ?? ""
                    if AirlineSites.has(code) && (range != nil || (!searched && r.best != nil)) {
                        Text("Book opens " + Airlines.name(code) + "'s own website").font(.system(size: 12)).foregroundColor(.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 8) {
                    Pill(text: "Book", filled: true, expand: true, onClick: onBook)
                    Pill(text: hasAlert ? "Alert on" : "Price alert", icon: "bell.fill", filled: false, expand: true, onClick: onAlert)
                }
                .frame(width: 138)
            }
        }
    }
}

/// Android shows this as a dialog; on iPhone it is a sheet with the same content and buttons.
private struct FlightAlertSheet: View {
    let r: FlightRoute
    let existing: [FlightAlert]
    let onDismiss: () -> Void
    @State private var below = false
    @State private var target = ""

    var body: some View {
        let title = "\(FlightsRepo.city(r.from)) → \(FlightsRepo.city(r.to))"
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(existing) { a in
                        HStack {
                            Text(a.mode == "target" ? "Below AED \(Int(a.target))" : "Any price drop").foregroundColor(.ink)
                            Spacer()
                            Toggle("", isOn: Binding(get: { a.on }, set: { on in
                                var c = a; c.on = on
                                launch { try? await Graph.flights.saveAlert(c, currentPrice: r.best?.price) }
                            })).labelsHidden().tint(.indigo)
                            Button("Delete") { launch { try? await Graph.flights.deleteAlert(a.id) } }.foregroundColor(.urgentRed)
                        }
                    }
                    if !existing.isEmpty { Divider().background(Color.line) }
                    Text("New alert").font(.system(size: 16, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: ["Any price drop", "Below a price"], selected: below ? "Below a price" : "Any price drop") { below = $0 == "Below a price" }
                    if below {
                        Field("Alert me below (AED)", Binding(get: { target }, set: { target = String($0.filter { $0.isNumber }.prefix(5)) }), keyboard: .numberPad)
                    }
                    Note("The app checks fares every few hours and notifies you once. Fares are cached prices seen by travellers, not a guaranteed seat.")
                }
                .padding(20)
            }
            .navigationTitle("Price alert: \(title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", action: onDismiss) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save alert") {
                        let a = FlightAlert(from: r.from, to: r.to, mode: below ? "target" : "drop", target: below ? Double(target) ?? 0 : 0)
                        launch {
                            do { try await Graph.flights.saveAlert(a, currentPrice: r.best?.price); Toast.show("Price alert saved") }
                            catch { Toast.show("Could not save the alert") }
                        }
                        onDismiss()
                    }.disabled(below && (Int(target) ?? 0) <= 0)
                }
            }
        }
        .onAppear { if let p = r.best?.price { target = String(max(Int(p) - 25, 1)) } }
        .presentationDetents([.medium, .large])
    }
}

/// Date range picker (Android: DateRangePicker dialog). Up to 31 days, from today to about 11 months ahead.
private struct RangePickerSheet: View {
    let title: String
    let onPick: (Int64, Int64) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var a = Date()
    @State private var b = Date()
    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let last = Calendar.current.date(byAdding: .day, value: 330, to: today)!
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Heading(title)
                DatePicker("From", selection: $a, in: today...last, displayedComponents: .date).tint(.indigo)
                DatePicker("To", selection: $b, in: a...min(last, Calendar.current.date(byAdding: .day, value: 30, to: a)!), displayedComponents: .date).tint(.indigo)
                PrimaryButton("OK") {
                    func noon(_ d: Date) -> Int64 {
                        Int64((Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d).timeIntervalSince1970 * 1000)
                    }
                    onPick(noon(a), noon(max(a, b)))
                }
                SecondaryButton("Cancel") { dismiss() }
            }.padding(20)
        }
        .background(Color.lavender.ignoresSafeArea())
        .presentationDetents([.medium])
        .onChange(of: a) { v in if b < v { b = v } }
    }
}
