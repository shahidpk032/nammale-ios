import SwiftUI
import UserNotifications
import FirebaseAuth

// =====================================================================================
// 2.9.5: My Relatives, Zakat Calculator, Friday Sunnah Card, On-device Online Count Cache
// Locked UI: existing NAMMALE components and #20025A / pastel circle styling only.
// =====================================================================================

enum OnlineCache295 {
    private static let kMembers = "v295_last_members"
    private static let kOnline = "v295_last_online"
    static var members: Int? {
        get {
            let v = UserDefaults.standard.integer(forKey: kMembers)
            return v > 0 ? v : nil
        }
        set {
            if let v = newValue, v > 0 { UserDefaults.standard.set(v, forKey: kMembers) }
        }
    }
    static var online: Int {
        get { max(1, UserDefaults.standard.integer(forKey: kOnline)) }
        set { if newValue > 0 { UserDefaults.standard.set(newValue, forKey: kOnline) } }
    }
}

/// Compact Tharavad autocomplete chips for Father's / Mother's House Name (no public browse).
struct TharavadSuggestionsRow: View {
    let typed: String
    let onPick: (String) -> Void
    @State private var tharavads: [TharavadItem] = Tharavads.bundled

    var body: some View {
        let chips = TharavadMatch.match(typed, tharavads)
        Group {
            if !chips.isEmpty {
                MultiChipRow(options: chips, selected: []) { onPick($0) }
            }
        }
        .task { tharavads = await Tharavads.list() }
    }
}

// MARK: - 1. My Relatives
enum RelativesApi295 {
    static func search(fatherHouse: String, motherHouse: String) async -> RelativesLogic295.RelativesResult {
        let fh = V221Api.enc(fatherHouse.trimmed)
        let mh = V221Api.enc(motherHouse.trimmed)
        guard let obj = await V221Api.get("/v295/relatives?fh=\(fh)&mh=\(mh)") else {
            return RelativesLogic295.RelativesResult(fatherSide: [], motherSide: [])
        }
        func parse(_ key: String) -> [RelativesLogic295.MatchedRelative] {
            guard let arr = obj[key] as? [[String: Any]] else { return [] }
            return arr.map { o in
                RelativesLogic295.MatchedRelative(
                    uid: o["uid"] as? String ?? "",
                    fullName: o["fullName"] as? String ?? "",
                    emirate: o["emirate"] as? String ?? "",
                    area: o["area"] as? String ?? "",
                    phone: o["phone"] as? String ?? "",
                    matchNote: o["matchNote"] as? String ?? ""
                )
            }
        }
        return RelativesLogic295.RelativesResult(fatherSide: parse("fatherSide"), motherSide: parse("motherSide"))
    }
}

struct MyRelativesScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session

    @State private var fatherName = ""
    @State private var fatherHouse = ""
    @State private var motherName = ""
    @State private var motherHouse = ""
    @State private var hideRoots = false
    @State private var initialized = false

    @State private var busy = false
    @State private var searched = false
    @State private var statusMsg: String? = nil
    @State private var result: RelativesLogic295.RelativesResult? = nil

    private func saveIfChanged() async {
        guard let uid = Graph.uid else { return }
        if !RelativesLogic295.hasFamilyRootsChanged(
            old: session.state.user,
            fatherName: fatherName,
            fatherHouseName: fatherHouse,
            motherName: motherName,
            motherHouseName: motherHouse,
            hideFamilyRoots: hideRoots
        ) { return }
        try? await Graph.db.collection("users").document(uid).updateData([
            "fatherName": fatherName.trimmed,
            "fatherHouseName": fatherHouse.trimmed,
            "motherName": motherName.trimmed,
            "motherHouseName": motherHouse.trimmed,
            "hideFamilyRoots": hideRoots,
        ])
    }

    private func runSearch(save: Bool) {
        if fatherHouse.isBlank && motherHouse.isBlank {
            statusMsg = "Enter your Father's House Name or Mother's House Name to find relatives."
            return
        }
        Task {
            busy = true; statusMsg = nil
            if save { await saveIfChanged() }
            result = await RelativesApi295.search(fatherHouse: fatherHouse, motherHouse: motherHouse)
            searched = true
            busy = false
        }
    }

    var body: some View {
        Screen("My Relatives", onBack: { nav.back() }) {
            GradientCard {
                Text("My Relatives").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                Text("Enter your Father's and Mother's house names to discover matched relatives in the community. Only matched relatives can see each other.")
                    .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }

            NtCard {
                Heading("Family Roots")
                Field("Father's Name", Binding(get: { fatherName }, set: { fatherName = String($0.prefix(60)) }))
                Field("Father's House Name (Tharavad)", Binding(get: { fatherHouse }, set: { fatherHouse = String($0.prefix(60)) }))
                TharavadSuggestionsRow(typed: fatherHouse) { fatherHouse = String($0.prefix(60)) }
                Field("Mother's Name", Binding(get: { motherName }, set: { motherName = String($0.prefix(60)) }))
                Field("Mother's House Name (Tharavad)", Binding(get: { motherHouse }, set: { motherHouse = String($0.prefix(60)) }))
                TharavadSuggestionsRow(typed: motherHouse) { motherHouse = String($0.prefix(60)) }
                SwitchRow(
                    label: "Keep my Family Roots hidden",
                    checked: hideRoots,
                    sub: "When on, you will not appear in anyone else's relatives list"
                ) { v in
                    hideRoots = v
                    Task { await saveIfChanged() }
                }
                Note("Your Family Roots are saved to your Profile and shown only to matched relatives — never in public lists.")
                if let msg = statusMsg {
                    Text(msg).font(.system(size: 13)).foregroundColor(.urgentRed)
                }
                Pill(text: busy ? "Searching…" : "Find My Relatives", icon: "magnifyingglass", filled: true, enabled: !busy, expand: true) {
                    runSearch(save: true)
                }
            }

            if busy {
                ProgressView().tint(.violet).frame(maxWidth: .infinity).padding(16)
            } else if searched, let r = result {
                if r.fatherSide.isEmpty && r.motherSide.isEmpty {
                    NtCard {
                        Text("No matched relatives found yet.").font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                        Note("As more members add their Family Roots, your matches will appear here automatically.")
                    }
                } else {
                    if !r.fatherSide.isEmpty {
                        Heading("Father's Side (\(r.fatherSide.count))")
                        ForEach(r.fatherSide) { rel in RelativeCard295(rel: rel, side: "Father's Side") }
                    }
                    if !r.motherSide.isEmpty {
                        Heading("Mother's Side (\(r.motherSide.count))")
                        ForEach(r.motherSide) { rel in RelativeCard295(rel: rel, side: "Mother's Side") }
                    }
                }
            }
        }
        .task {
            if !initialized, let me = session.state.user {
                initialized = true
                fatherName = me.fatherName
                fatherHouse = me.fatherHouseName
                motherName = me.motherName
                motherHouse = me.motherHouseName
                hideRoots = me.hideFamilyRoots
                if !fatherHouse.isBlank || !motherHouse.isBlank {
                    busy = true
                    result = await RelativesApi295.search(fatherHouse: fatherHouse, motherHouse: motherHouse)
                    searched = true
                    busy = false
                }
            }
        }
    }
}

private struct RelativeCard295: View {
    let rel: RelativesLogic295.MatchedRelative
    let side: String

    var body: some View {
        NtCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(rel.fullName).font(.system(size: 15, weight: .bold)).foregroundColor(.ink)
                let loc = [rel.area, emirateName(rel.emirate)].filter { !$0.isBlank }.joined(separator: ", ")
                if !loc.isEmpty {
                    Text(loc).font(.system(size: 12)).foregroundColor(.muted)
                }
                Text("\(side) · \(rel.matchNote)").font(.system(size: 12, weight: .medium)).foregroundColor(.indigo)
            }
            if !rel.phone.isBlank {
                HStack(spacing: 8) {
                    Pill(text: "Call", icon: "phone.fill", filled: false) { Outbound.call(rel.phone) }
                    Pill(text: "WhatsApp", filled: true) {
                        Outbound.whatsApp(rel.phone, "Assalamu Alaikum \(rel.fullName), we matched as relatives on Nammale Thekkepuram!")
                    }
                }
            }
        }
    }
}

// MARK: - 2. Zakat Calculator & Yearly Reminder (Ad-Free, Zero Firebase Writes)
private enum RatesSessionCache295 {
    static var gold24k: Double? = nil
    static var aedToInr: Double? = nil
}

enum ZakatReminder295 {
    static let id = "zakat_yearly_295"
    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "v295_zakat_rem_on") }
        set { UserDefaults.standard.set(newValue, forKey: "v295_zakat_rem_on") }
    }
    static var month: Int {
        get {
            let m = UserDefaults.standard.integer(forKey: "v295_zakat_rem_month")
            return (1...12).contains(m) ? m : 3
        }
        set { UserDefaults.standard.set(min(12, max(1, newValue)), forKey: "v295_zakat_rem_month") }
    }
    static var day: Int {
        get {
            let d = UserDefaults.standard.integer(forKey: "v295_zakat_rem_day")
            return (1...31).contains(d) ? d : 1
        }
        set { UserDefaults.standard.set(min(31, max(1, newValue)), forKey: "v295_zakat_rem_day") }
    }

    static func sync() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard enabled, Graph.auth.currentUser != nil else { return }
        let c = UNMutableNotificationContent()
        c.title = "Yearly Zakat Reminder"
        c.body = "It's your yearly Zakat date. Open the Zakat Calculator in Prayer to review."
        c.sound = .default
        c.threadIdentifier = "prayer"
        c.userInfo = ["route": "zakat"]
        var comps = DateComponents()
        comps.month = month
        comps.day = day
        comps.hour = 9
        comps.minute = 0
        let trig = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: id, content: c, trigger: trig))
    }
}

struct ZakatCalculatorCard295: View {
    let onOpen: () -> Void
    var body: some View {
        NtCard(onClick: onOpen) {
            HStack(spacing: 14) {
                Image(systemName: "function").font(.system(size: 18, weight: .semibold)).foregroundColor(.indigo)
                    .frame(width: 44, height: 44).background(Circle().fill(Tint.lav.color))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Zakat Calculator").font(.system(size: 17, weight: .semibold)).foregroundColor(.ink)
                    Text("Gold, salary & yearly reminder").font(.system(size: 12)).foregroundColor(.muted)
                }
                Spacer()
                Text("›").font(.system(size: 22)).foregroundColor(.muted)
            }
        }
    }
}

private let MONTHS_295 = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]

private func fmtMoney295(_ v: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.locale = Locale(identifier: "en_US")
    f.minimumFractionDigits = 2
    f.maximumFractionDigits = 2
    return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f", v)
}

struct ZakatScreen295: View {
    @EnvironmentObject var nav: Nav
    @State private var tab = "Gold Zakat"

    // Live UAE rates (cached once per session; manual override supported)
    @State private var rate24kStr = RatesSessionCache295.gold24k.map { String(format: "%.2f", $0) } ?? ""
    @State private var aedToInr = RatesSessionCache295.aedToInr ?? 23.0
    @State private var rateLoaded = RatesSessionCache295.gold24k != nil

    // Gold Zakat ephemeral inputs
    @State private var karatLabel = "22K"
    @State private var gramsStr = ""

    // Salary & Expenses ephemeral inputs (NEVER persisted anywhere!)
    @State private var salaryStr = ""
    @State private var expenseStr = ""
    @State private var savingsStr = ""
    @State private var debtsStr = ""

    // Private on-device yearly reminder
    @State private var remOn = ZakatReminder295.enabled
    @State private var remMonth = ZakatReminder295.month
    @State private var remDay = ZakatReminder295.day

    private var karat: Int {
        switch karatLabel { case "24K": return 24; case "22K": return 22; case "21K": return 21; default: return 18 }
    }
    private var rate24k: Double { Double(rate24kStr) ?? 0.0 }

    private func cleanDecimal(_ s: String, limit: Int) -> String {
        String(s.filter { $0.isNumber || $0 == "." }.prefix(limit))
    }

    var body: some View {
        Screen("Zakat Calculator", onBack: { nav.back() }) {
            GradientCard {
                Text("Zakat Calculator").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                Text("Calculate Gold Zakat and Salary Zakat privately on your phone using live UAE gold and exchange rates.")
                    .font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }

            ChipRow(options: ["Gold Zakat", "Salary & Expenses"], selected: tab) { tab = $0 }

            if tab == "Gold Zakat" {
                NtCard {
                    Heading("Gold Zakat")
                    Field("24K Gold Rate (AED / gram)", Binding(get: { rate24kStr }, set: { rate24kStr = cleanDecimal($0, limit: 10) }), keyboard: .decimalPad)
                    Note(rateLoaded ? "Pre-filled with today's UAE 24K gold rate. You can adjust it if needed." : "Loading live UAE gold rate…")
                    Text("Purity").font(.system(size: 14, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: ["24K", "22K", "21K", "18K"], selected: karatLabel) { karatLabel = $0 }
                    Field("Gold weight (grams)", Binding(get: { gramsStr }, set: { gramsStr = cleanDecimal($0, limit: 10) }), keyboard: .decimalPad)

                    let grams = Double(gramsStr) ?? 0.0
                    if grams > 0.0 && rate24k > 0.0 {
                        let res = ZakatLogic295.calculateGoldZakat(grams: grams, karat: karat, rate24kAedPerGram: rate24k, aedToInr: aedToInr)
                        Divider().background(Color.line)
                        KeyValue("Pure 24K equivalent", String(format: "%.2f g", res.pure24kGrams))
                        KeyValue("Nisab threshold", "85.00 g (AED \(fmtMoney295(res.nisabAed)))")
                        KeyValue("Total gold value", "AED \(fmtMoney295(res.totalAed)) · ₹\(fmtMoney295(res.totalInr))")
                        if res.isEligible {
                            Text("Zakat Due (2.5%): AED \(fmtMoney295(res.zakatAed))")
                                .font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
                            Text("≈ ₹\(fmtMoney295(res.zakatInr))").font(.system(size: 13)).foregroundColor(.muted)
                        } else {
                            Text("Below Nisab (85g of 24K gold) — No Zakat due.")
                                .font(.system(size: 14, weight: .medium)).foregroundColor(.muted)
                        }
                    }
                }
            } else {
                NtCard {
                    Heading("Salary & Monthly Expenses Zakat")
                    Text("Your salary and expenses are not saved anywhere — nobody can see them.")
                        .font(.system(size: 13, weight: .semibold)).foregroundColor(.indigo)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(Tint.lav.color))
                    Field("Monthly Salary (AED)", Binding(get: { salaryStr }, set: { salaryStr = cleanDecimal($0, limit: 12) }), keyboard: .decimalPad)
                    Field("Monthly Expenses (AED)", Binding(get: { expenseStr }, set: { expenseStr = cleanDecimal($0, limit: 12) }), keyboard: .decimalPad)
                    Field("Existing Cash / Savings (AED, optional)", Binding(get: { savingsStr }, set: { savingsStr = cleanDecimal($0, limit: 12) }), keyboard: .decimalPad)
                    Field("Debts Due (AED, optional)", Binding(get: { debtsStr }, set: { debtsStr = cleanDecimal($0, limit: 12) }), keyboard: .decimalPad)
                    if rate24k <= 0.0 {
                        Field("24K Gold Rate for Nisab (AED / gram)", Binding(get: { rate24kStr }, set: { rate24kStr = cleanDecimal($0, limit: 10) }), keyboard: .decimalPad)
                    }
                    let sal = Double(salaryStr) ?? 0.0
                    let exp = Double(expenseStr) ?? 0.0
                    let sav = Double(savingsStr) ?? 0.0
                    let debt = Double(debtsStr) ?? 0.0
                    if (sal > 0.0 || sav > 0.0) && rate24k > 0.0 {
                        let res = ZakatLogic295.calculateSalaryZakat(
                            monthlySalaryAed: sal, monthlyExpensesAed: exp,
                            existingSavingsAed: sav, debtsDueAed: debt,
                            rate24kAedPerGram: rate24k, aedToInr: aedToInr
                        )
                        Divider().background(Color.line)
                        KeyValue("Monthly surplus", "AED \(fmtMoney295(res.monthlySurplusAed))")
                        KeyValue("Yearly net savings", "AED \(fmtMoney295(res.yearlyNetAed))")
                        KeyValue("Nisab (85g 24K gold)", "AED \(fmtMoney295(res.nisabAed))")
                        if res.isEligible {
                            Text("Zakat Due (2.5%): AED \(fmtMoney295(res.zakatAed))")
                                .font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
                            Text("≈ ₹\(fmtMoney295(res.zakatInr))").font(.system(size: 13)).foregroundColor(.muted)
                        } else {
                            Text("Below Nisab — No Zakat due.")
                                .font(.system(size: 14, weight: .medium)).foregroundColor(.muted)
                        }
                    }
                }
            }

            // Private on-device Yearly Zakat Reminder
            NtCard {
                Heading("Yearly Zakat Reminder")
                SwitchRow(
                    label: "Remind me every year",
                    checked: remOn,
                    sub: remOn ? "Private reminder on \(MONTHS_295[remMonth - 1]) \(remDay) at 9:00 AM" : "Set your yearly Zakat payment date"
                ) { v in
                    remOn = v
                    ZakatReminder295.enabled = v
                    Task {
                        if v { _ = await Notifier.requestPermission() }
                        await ZakatReminder295.sync()
                    }
                }
                if remOn {
                    let maxDays: Int = (remMonth == 2) ? 28 : ([4, 6, 9, 11].contains(remMonth) ? 30 : 31)
                    HStack(spacing: 8) {
                        Dropdown(label: "Month", value: MONTHS_295[remMonth - 1], options: MONTHS_295) { m in
                            if let idx = MONTHS_295.firstIndex(of: m) {
                                remMonth = idx + 1
                                let md = (remMonth == 2) ? 28 : ([4, 6, 9, 11].contains(remMonth) ? 30 : 31)
                                if remDay > md { remDay = md; ZakatReminder295.day = md }
                                ZakatReminder295.month = remMonth
                                Task { await ZakatReminder295.sync() }
                            }
                        }
                        Dropdown(label: "Day", value: "\(min(remDay, maxDays))", options: (1...maxDays).map { "\($0)" }) { d in
                            let n = Int(d) ?? 1
                            remDay = n
                            ZakatReminder295.day = n
                            Task { await ZakatReminder295.sync() }
                        }.frame(width: 100)
                    }
                }
                Note("Stored privately on this phone only.")
            }
        }
        .task {
            if RatesSessionCache295.gold24k == nil || RatesSessionCache295.aedToInr == nil {
                let all = (try? await Graph.rates.allOnce()) ?? [:]
                let gold = all["gold"]
                let k24 = (gold?.values["k24"]).flatMap { $0 > 0 ? $0 : nil }
                    ?? (gold?.values["k22"]).flatMap { $0 > 0 ? $0 * 24.0 / 22.0 : nil }
                    ?? gold.flatMap { $0.value > 0 ? $0.value * 24.0 / 22.0 : nil }
                let inr = all["inr"].flatMap { $0.value > 0 ? $0.value : nil }
                if let k24 = k24 {
                    RatesSessionCache295.gold24k = k24
                    if rate24kStr.isBlank { rate24kStr = String(format: "%.2f", k24) }
                }
                if let inr = inr {
                    RatesSessionCache295.aedToInr = inr
                    aedToInr = inr
                }
                rateLoaded = true
            }
        }
    }
}

// MARK: - 3. Friday Sunnah Card (Fridays Only, Private On-Device)
struct FridaySunnahCard295: View {
    @EnvironmentObject var nav: Nav
    @State private var checked: [String: Bool] = [:]
    private var todayKey: String { FridaySunnahLogic295.dateKey() }

    private func storageKey(_ id: String) -> String { "v295_sunnah_\(todayKey)_\(id)" }

    var body: some View {
        Group {
            if FridaySunnahLogic295.isFriday() {
                let doneCount = FridaySunnahLogic295.items.filter { checked[$0.id] == true }.count
                NtCard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Friday Sunnah").font(.system(size: 17, weight: .bold)).foregroundColor(.indigo)
                        Text("Jumu'ah Mubarak · \(doneCount) of \(FridaySunnahLogic295.items.count) completed")
                            .font(.system(size: 12)).foregroundColor(.muted)
                    }
                    ForEach(FridaySunnahLogic295.items) { item in
                        let isDone = checked[item.id] == true
                        HStack(spacing: 10) {
                            Image(systemName: isDone ? "checkmark.square.fill" : "square")
                                .font(.system(size: 20)).foregroundColor(isDone ? .indigo : .muted)
                            Text(item.label)
                                .font(.system(size: 14))
                                .foregroundColor(isDone ? .muted : .ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if item.id == "kahf" {
                                Pill(text: "Open Surah", filled: false) { nav.go(.knowledgeSurah(18, 0)) }
                            }
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            let next = !isDone
                            checked[item.id] = next
                            UserDefaults.standard.set(next, forKey: storageKey(item.id))
                        }
                    }
                    Note("Private checklist on your phone — resets automatically every Friday.")
                }
                .onAppear {
                    var m: [String: Bool] = [:]
                    for item in FridaySunnahLogic295.items {
                        m[item.id] = UserDefaults.standard.bool(forKey: storageKey(item.id))
                    }
                    checked = m
                }
            }
        }
    }
}
