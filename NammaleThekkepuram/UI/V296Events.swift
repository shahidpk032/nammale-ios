import SwiftUI

// =====================================================================================
// 2.9.6 Event Details & 2-Tap Registration + Organizer Cash Collection + Numbered Receipts + WhatsApp
// (100% parity with Android ui/V296Events.kt)
// =====================================================================================

struct EventCashCollector296: Identifiable {
    let uid: String
    let name: String
    let total: Double
    let count: Int
    var id: String { uid }
}

struct EventCashRow296: Identifiable {
    let uid: String
    let name: String
    let phone: String
    let emirate: String
    let people: Int
    let adults: Int
    let kids: Int
    let freeKids: Int
    let due: Double
    let paid: Bool
    let amount: Double
    let receiptNo: String
    let paymentId: String
    let byName: String
    let byUid: String
    let paidAt: Int64
    var id: String { uid }
}

struct EventCashSummary296 {
    let postId: String
    let eventTitle: String
    let eventDate: String
    let venue: String
    let feeAmount: Double
    let isAdmin: Bool
    let collected: Double
    let pending: Double
    let paidCount: Int
    let unpaidCount: Int
    let paidSeats: Int
    let totalSeats: Int
    let collectors: [EventCashCollector296]
    let rows: [EventCashRow296]
}

struct EventReceipt296: Identifiable {
    let receiptNo: String
    let eventTitle: String
    let memberName: String
    let phone: String
    let emirate: String
    let seats: Int
    let adults: Int
    let kids: Int
    let amount: Double
    let byName: String
    let paidAt: Int64
    var id: String { receiptNo + "_" + memberName }
}

struct MyEventReceipt296 {
    let registered: Bool
    let paid: Bool
    let receipt: EventReceipt296?
    let due: Double
}

enum EventCashApi296 {
    private static func numD(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
    private static func numI(_ v: Any?, _ def: Int = 0) -> Int { (v as? NSNumber)?.intValue ?? def }
    private static func num64(_ v: Any?) -> Int64 { (v as? NSNumber)?.int64Value ?? 0 }
    private static func str(_ v: Any?, _ def: String = "") -> String { (v as? String) ?? def }

    static func loadCash(postId: String) async -> EventCashSummary296? {
        guard let o = await V221Api.get("/v296/event/cash?postId=" + V221Api.enc(postId)),
              (o["ok"] as? Bool) == true else { return nil }
        let colArr = (o["collectors"] as? [[String: Any]]) ?? []
        let collectors = colArr.map { c in
            EventCashCollector296(uid: str(c["uid"]), name: str(c["name"]), total: numD(c["total"]), count: numI(c["count"]))
        }
        let rowArr = (o["rows"] as? [[String: Any]]) ?? []
        let rows = rowArr.map { r in
            EventCashRow296(
                uid: str(r["uid"]),
                name: str(r["name"]),
                phone: str(r["phone"]),
                emirate: str(r["emirate"]),
                people: numI(r["people"], 1),
                adults: numI(r["adults"], 1),
                kids: numI(r["kids"], 0),
                freeKids: numI(r["freeKids"], 0),
                due: numD(r["due"]),
                paid: (r["paid"] as? Bool) == true,
                amount: numD(r["amount"]),
                receiptNo: str(r["receiptNo"]),
                paymentId: str(r["paymentId"]),
                byName: str(r["byName"]),
                byUid: str(r["byUid"]),
                paidAt: num64(r["paidAt"])
            )
        }
        return EventCashSummary296(
            postId: str(o["postId"], postId),
            eventTitle: str(o["eventTitle"], "Event"),
            eventDate: str(o["eventDate"]),
            venue: str(o["venue"]),
            feeAmount: numD(o["feeAmount"]),
            isAdmin: (o["isAdmin"] as? Bool) == true,
            collected: numD(o["collected"]),
            pending: numD(o["pending"]),
            paidCount: numI(o["paidCount"]),
            unpaidCount: numI(o["unpaidCount"]),
            paidSeats: numI(o["paidSeats"]),
            totalSeats: numI(o["totalSeats"]),
            collectors: collectors,
            rows: rows
        )
    }

    static func markPaid(postId: String, uid: String, amount: Double) async -> [String: Any]? {
        await V221Api.post("/v296/event/mark-paid", body: ["postId": postId, "uid": uid, "amount": amount])
    }

    static func undoPaid(postId: String, uid: String) async -> Bool {
        let res = await V221Api.post("/v296/event/undo-paid", body: ["postId": postId, "uid": uid])
        return (res?["ok"] as? Bool) == true
    }

    static func myReceipt(postId: String) async -> MyEventReceipt296? {
        guard let o = await V221Api.get("/v296/event/my-receipt?postId=" + V221Api.enc(postId)),
              (o["ok"] as? Bool) == true else { return nil }
        let paid = (o["paid"] as? Bool) == true
        let rec: EventReceipt296? = paid ? EventReceipt296(
            receiptNo: str(o["receiptNo"]),
            eventTitle: str(o["eventTitle"]),
            memberName: str(o["memberName"]),
            phone: str(o["phone"]),
            emirate: str(o["emirate"]),
            seats: numI(o["seats"], 1),
            adults: numI(o["adults"], 1),
            kids: numI(o["kids"], 0),
            amount: numD(o["amount"]),
            byName: str(o["byName"]),
            paidAt: num64(o["paidAt"])
        ) : nil
        return MyEventReceipt296(
            registered: (o["registered"] as? Bool) == true,
            paid: paid,
            receipt: rec,
            due: numD(o["due"])
        )
    }
}

enum EventWhatsApp296 {
    static func fmtDubai(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)
        df.dateFormat = "dd MMM yyyy, h:mm a"
        return df.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0)) + " GST"
    }

    static func fmtAed(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        if r == Double(Int64(r)) { return "AED \(Int64(r))" }
        return String(format: "AED %.2f", r)
    }

    static func seatSummary(adults: Int, kids: Int, total: Int) -> String {
        if kids > 0 {
            return "\(adults) Adult\(adults == 1 ? "" : "s"), \(kids) Kid\(kids == 1 ? "" : "s") (\(total) seats)"
        }
        return "\(total) seat\(total == 1 ? "" : "s")"
    }

    static func inviteText(_ p: Post) -> String {
        let dateStr = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venueRaw = (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(p.emirate) : venueRaw
        let feeLine = p.collectsFee ? "Fee: \(fmtAed(p.feeAmount)) per person (Cash at counter)" : "Entry: Free"
        var lines: [String] = ["🎉 *\(p.title.trimmed)*"]
        if !dateStr.isEmpty { lines.append("📅 Date: \(dateStr)") }
        if !venue.isEmpty { lines.append("📍 Venue: \(venue)") }
        lines.append("🎟️ \(feeLine)")
        lines.append("")
        lines.append("Register in 2 taps on NAMMALE THEKKEPURAM:")
        lines.append(Links.post(p.id))
        return lines.joined(separator: "\n")
    }

    static func receiptText(_ r: EventReceipt296) -> String {
        var lines: [String] = [
            "🧾 *NAMMALE THEKKEPURAM — Official Cash Receipt*",
            "Receipt No: *\(r.receiptNo)*",
            "Status: *PAID ✓*",
            "Event: \(r.eventTitle)",
            "Member: \(r.memberName)",
            "Seats: \(seatSummary(adults: r.adults, kids: r.kids, total: r.seats))",
            "Amount Paid: *\(fmtAed(r.amount))* (Cash)",
            "Collected By: \(r.byName)",
        ]
        let dt = fmtDubai(r.paidAt)
        if !dt.isEmpty { lines.append("Date & Time: \(dt)") }
        lines.append("")
        lines.append("Thank you for supporting our community 💜")
        return lines.joined(separator: "\n")
    }

    static func remindUnpaidText(eventTitle: String, eventDate: String, row: EventCashRow296) -> String {
        var lines: [String] = [
            "Assalamu Alaikum \(row.name),",
            "",
            "Friendly reminder for *\(eventTitle)*\(eventDate.isEmpty ? "" : " (\(eventDate))").",
            "Your registration: \(seatSummary(adults: row.adults, kids: row.kids, total: row.people))",
        ]
        if row.due > 0 { lines.append("Amount due: *\(fmtAed(row.due))* (Cash at the event counter)") }
        lines.append("")
        lines.append("Please hand over the cash to any organiser to receive your numbered NAMMALE receipt. JazakAllah Khair!")
        return lines.joined(separator: "\n")
    }

    static func committeeSummaryText(_ s: EventCashSummary296) -> String {
        var lines: [String] = [
            "📊 *NAMMALE Event Cash Summary*",
            "Event: *\(s.eventTitle)*\(s.eventDate.isEmpty ? "" : " (\(s.eventDate))")",
            "Collected: *\(fmtAed(s.collected))* (\(s.paidCount) paid · \(s.paidSeats) seats)",
            "Pending: *\(fmtAed(s.pending))* (\(s.unpaidCount) unpaid · \(s.totalSeats - s.paidSeats) seats)",
            "Total Registered: \(s.paidCount + s.unpaidCount) members (\(s.totalSeats) seats)",
        ]
        if !s.collectors.isEmpty {
            lines.append("")
            lines.append("*Collected by:*")
            for c in s.collectors {
                lines.append("• \(c.name): \(fmtAed(c.total)) (\(c.count) receipt\(c.count == 1 ? "" : "s"))")
            }
        }
        return lines.joined(separator: "\n")
    }
}

/// 2.9.6: Clean NAMMALE-styled Event Details & 2-Tap Registration Card (shown on Event detail screen).
struct EventDetails296Card: View {
    let p: Post
    let isAdmin: Bool
    let onAttendees: () -> Void
    var onCashCollection: (() -> Void)? = nil

    @EnvironmentObject var session: Session
    @StateObject private var mineDoc: LiveDoc<Registration>
    @StateObject private var countObs: LiveList<RsvpRow>
    @State private var myRec: MyEventReceipt296? = nil
    @State private var showRegSheet = false
    @State private var showReceipt: EventReceipt296? = nil

    init(p: Post, isAdmin: Bool, onAttendees: @escaping () -> Void, onCashCollection: (() -> Void)? = nil) {
        self.p = p
        self.isAdmin = isAdmin
        self.onAttendees = onAttendees
        self.onCashCollection = onCashCollection
        let uid = Graph.uid ?? "_"
        let ref = Graph.events.mineRef(p.id) ?? Graph.events.regs(p.id).document("-")
        _mineDoc = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _countObs = StateObject(wrappedValue: LiveList(Graph.family.rowsQuery(p.id), map: FamilyRepo.mapRows))
    }

    var body: some View {
        let me = session.state.user
        let mine = mineDoc.value
        let goingTotal = Headcount.of(countObs.items).total
        let canCollect = isAdmin || (me?.uid == p.posterUid && !p.posterUid.isEmpty)
        let dateStr = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venueRaw = (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(p.emirate) : venueRaw

        let fmtDate = formatEventDate296(dateStr, fallback: "Upcoming")

        VStack(alignment: .leading, spacing: 12) {
            // Purple Hero Banner matching approved Event Details design
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color(argb: 0xFFFDD95E).opacity(0.28))
                    .frame(width: 120, height: 120)
                    .blur(radius: 18)
                    .offset(x: 24, y: -24)

                VStack(alignment: .leading, spacing: 10) {
                    Text(p.collectsFee ? "COMMUNITY EVENT · \(EventWhatsApp296.fmtAed(p.feeAmount))" : "COMMUNITY EVENT")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.5)
                        .foregroundColor(Color(argb: 0xFF20025A))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFFDD95E)))

                    Text(p.title)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar").font(.system(size: 11, weight: .semibold))
                            Text(fmtDate).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))

                        if !venue.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: 11, weight: .semibold))
                                Text(venue).font(.system(size: 11.5, weight: .semibold)).lineLimit(1)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(argb: 0xFF20025A), Color(argb: 0xFF5E17EB)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

            NtCard {
                // Status + Going + Fee pills
                HStack(spacing: 8) {
                    Text("● Upcoming")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFF1E7E45))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFE8F7EE)))

                    if goingTotal > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "person.2.fill").font(.system(size: 10.5))
                            Text("\(goingTotal) going").font(.system(size: 11.5, weight: .bold))
                        }
                        .foregroundColor(Color(argb: 0xFF20025A))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFEDE6FA)))
                    }

                    Text(p.collectsFee ? "\(EventWhatsApp296.fmtAed(p.feeAmount)) / seat" : "Free entry")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.muted)
                    Spacer(minLength: 0)
                }

                // Date & Venue info rows
                if !dateStr.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(argb: 0xFF20025A))
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFEDE6FA)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fmtDate).font(.system(size: 14, weight: .bold)).foregroundColor(.ink)
                            Text("Community Event").font(.system(size: 11.5)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if !venue.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(argb: 0xFF20025A))
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFEDE6FA)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(venue).font(.system(size: 14, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                            Text("Tap View Map for directions").font(.system(size: 11.5)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let r = mine, r.attending {
                    let isPaid = (myRec?.paid == true) && (myRec?.receipt != nil)
                    let due = p.collectsFee ? ((myRec?.due ?? 0) > 0 ? (myRec?.due ?? 0) : Double(max(1, r.people)) * p.feeAmount) : 0
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: isPaid ? "checkmark.circle.fill" : "calendar")
                                .font(.system(size: 14)).foregroundColor(isPaid ? Color(argb: 0xFF1E7E45) : .indigo)
                            Text(
                                isPaid ? "Paid ✓ · \(myRec?.receipt?.receiptNo ?? "")"
                                : (p.collectsFee ? "Registered — Pay Cash at Counter (\(EventWhatsApp296.fmtAed(due)))" : "Registered ✓ (\(r.people) seat\(r.people == 1 ? "" : "s"))")
                            )
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(isPaid ? Color(argb: 0xFF1E7E45) : .indigo)
                        }
                        HStack(spacing: 8) {
                            if isPaid, let rec = myRec?.receipt {
                                Pill(text: "View Receipt", icon: "doc.text.fill", filled: true, expand: true) { showReceipt = rec }
                            } else {
                                Pill(text: "Update Seats", filled: false, expand: true) { showRegSheet = true }
                            }
                            if !venue.isEmpty {
                                Pill(text: "View Map", icon: "map.fill", filled: false, expand: true) { Outbound.openAddress(venue) }
                            }
                        }
                        Pill(text: "Share Invite", icon: "square.and.arrow.up", filled: false, expand: true) {
                            Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p))
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(isPaid ? Color(argb: 0xFFE8F7EE) : (p.collectsFee ? Color(argb: 0xFFFFF7DC) : Color(argb: 0xFFE8F7EE))))
                } else {
                    HStack(spacing: 8) {
                        Pill(text: "Register", icon: "person.badge.plus", filled: true, expand: true) { showRegSheet = true }
                        if !venue.isEmpty {
                            Pill(text: "View Map", icon: "map.fill", filled: false, expand: true) { Outbound.openAddress(venue) }
                        }
                    }
                    Pill(text: "Share Invite", icon: "square.and.arrow.up", filled: false, expand: true) {
                        Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p))
                    }
                }

                if canCollect || isAdmin {
                    HStack(spacing: 8) {
                        if canCollect, let openCash = onCashCollection {
                            Pill(text: "Cash Collection", icon: "banknote.fill", filled: true, expand: true, onClick: openCash)
                        }
                        if isAdmin {
                            Pill(text: "Guest List", filled: false, expand: true, onClick: onAttendees)
                        }
                    }
                }
            }
        }
        .task(id: mineDoc.value?.updatedAt ?? 0) {
            if p.collectsFee && mineDoc.value?.attending == true {
                myRec = await EventCashApi296.myReceipt(postId: p.id)
            }
        }
        .sheet(isPresented: $showRegSheet) {
            TwoTapRegisterSheet296(
                p: p,
                existing: mineDoc.value,
                memberName: me?.fullName ?? "",
                memberPhone: me?.phone ?? "",
                memberEmirate: emirateName(me?.emirate)
            ) {
                showRegSheet = false
                Toast.show("You're registered!")
            }
        }
        .sheet(item: $showReceipt) { rec in
            CashReceiptSheet296(receipt: rec)
        }
    }
}

private struct TwoTapRegisterSheet296: View {
    let p: Post
    let existing: Registration?
    let memberName: String
    let memberPhone: String
    let memberEmirate: String
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var seats: Int = 1
    @State private var note: String = ""
    @State private var busy = false
    @State private var err: String? = nil

    var body: some View {
        let totalAed = p.collectsFee ? Double(seats) * p.feeAmount : 0
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    GradientCard {
                        Text(p.title).font(.system(size: 15, weight: .bold)).foregroundColor(.white).lineLimit(2)
                        let meta = [
                            (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                            (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                        ].compactMap { ($0 ?? "").isEmpty ? nil : $0 }.joined(separator: " · ")
                        if !meta.isEmpty {
                            Text(meta).font(.system(size: 12)).foregroundColor(.white.opacity(0.9))
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Your details are pre-filled from your Profile ✓").font(.system(size: 12, weight: .semibold)).foregroundColor(.indigo)
                        Text(memberName.isEmpty ? "Member" : memberName).font(.system(size: 15, weight: .bold)).foregroundColor(.ink)
                        let line2 = [memberPhone, memberEmirate].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !line2.isEmpty { Text(line2).font(.system(size: 12)).foregroundColor(.muted) }
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.lavender))

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Seats (1–10)").font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
                            if p.collectsFee {
                                Text("Total: \(EventWhatsApp296.fmtAed(totalAed)) (Cash at counter)").font(.system(size: 12, weight: .semibold)).foregroundColor(.violet)
                            } else {
                                Text("Free community event").font(.system(size: 12)).foregroundColor(.muted)
                            }
                        }
                        Spacer()
                        HStack(spacing: 12) {
                            Button { if seats > 1 { seats -= 1 } } label: {
                                Text("−").font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
                                    .frame(width: 34, height: 34).background(Circle().fill(Color.white))
                            }.buttonStyle(.plain).disabled(seats <= 1)
                            Text("\(seats)").font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
                            Button { if seats < 10 { seats += 1 } } label: {
                                Text("+").font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                                    .frame(width: 34, height: 34).background(Circle().fill(Color.indigo))
                            }.buttonStyle(.plain).disabled(seats >= 10)
                        }
                    }
                    .padding(14).background(RoundedRectangle(cornerRadius: 14).fill(Color.lavender))

                    Field("Short note (optional)", Binding(get: { note }, set: { note = String($0.prefix(200)) }))
                    if let e = err { Text(e).font(.system(size: 13)).foregroundColor(.urgentRed) }

                    let btnLabel = busy ? "Saving…" : "Confirm Registration · \(seats) seat\(seats == 1 ? "" : "s")" + (p.collectsFee ? " (\(EventWhatsApp296.fmtAed(totalAed)))" : "")
                    PrimaryButton(btnLabel, enabled: !busy) {
                        launch {
                            busy = true; err = nil
                            do {
                                try await Graph.events.save(
                                    p.id,
                                    attending: true,
                                    people: seats,
                                    food: p.asksFood ? Food.nonveg : Food.none,
                                    foodNotes: note,
                                    isNew: existing == nil
                                )
                                busy = false
                                onSaved()
                            } catch {
                                busy = false
                                err = "Could not save registration. Please try again."
                            }
                        }
                    }

                    if existing?.attending == true {
                        HStack {
                            Spacer()
                            Button("Cancel my registration") {
                                launch {
                                    busy = true
                                    try? await Graph.events.save(p.id, attending: false, people: 0, food: Food.none, foodNotes: "", isNew: false)
                                    busy = false
                                    dismiss()
                                }
                            }
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(.urgentRed)
                            Spacer()
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Register for this event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.foregroundColor(.indigo)
                }
            }
            .onAppear {
                seats = min(10, max(1, existing?.people ?? 1))
                note = existing?.foodNotes ?? ""
            }
        }
    }
}

/// 2.9.6: Organizer Cash Collection screen (Admins & Event Organizers).
struct EventCashCollectionScreen296: View {
    let postId: String
    @EnvironmentObject var nav: Nav
    @State private var summary: EventCashSummary296? = nil
    @State private var loading = true
    @State private var error: String? = nil
    @State private var filter = "Unpaid"
    @State private var search = ""
    @State private var busyUid: String? = nil
    @State private var openReceipt: EventReceipt296? = nil
    @State private var undoTarget: EventCashRow296? = nil

    private func reload() {
        Task {
            if summary == nil { loading = true }
            error = nil
            let s = await EventCashApi296.loadCash(postId: postId)
            loading = false
            if let s = s { summary = s } else { error = "Only the event organiser and admins can open Cash Collection." }
        }
    }

    var body: some View {
        Screen("Cash Collection", onBack: { nav.back() }) {
            if loading {
                ProgressView().tint(.violet).padding(32)
            } else if let s = summary {
                GradientCard {
                    Text("EVENT" + (s.eventDate.isEmpty ? "" : " · \(s.eventDate)"))
                        .font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(0.8))
                    Text(s.eventTitle).font(.system(size: 18, weight: .bold)).foregroundColor(.white).lineLimit(2)
                    HStack(spacing: 8) {
                        CashStat296(label: "Collected", value: EventWhatsApp296.fmtAed(s.collected))
                        CashStat296(label: "Pending", value: EventWhatsApp296.fmtAed(s.pending))
                        CashStat296(label: "Seats", value: "\(s.paidSeats)/\(s.totalSeats) paid")
                    }
                    if !s.collectors.isEmpty {
                        let breakdown = s.collectors.map { "\($0.name) (\(EventWhatsApp296.fmtAed($0.total)))" }.joined(separator: " · ")
                        Text("Collected by: \(breakdown)").font(.system(size: 12)).foregroundColor(.white.opacity(0.92))
                    }
                }

                Field("Search member name", Binding(get: { search }, set: { search = String($0.prefix(60)) }))

                HStack(spacing: 8) {
                    filterChip("All", "All (\(s.rows.count))")
                    filterChip("Unpaid", "Unpaid (\(s.unpaidCount))")
                    filterChip("Paid", "Paid (\(s.paidCount))")
                }

                let q = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let visible = s.rows.filter { r in
                    let matchFilter = filter == "Unpaid" ? !r.paid : (filter == "Paid" ? r.paid : true)
                    let matchSearch = q.isEmpty || r.name.lowercased().contains(q)
                    return matchFilter && matchSearch
                }

                if visible.isEmpty {
                    Empty(filter == "Unpaid" ? "Everyone registered has paid!" : (filter == "Paid" ? "No cash payments collected yet." : "No matching members found."))
                } else {
                    ForEach(visible) { row in
                        cashRowCard(s: s, row: row)
                    }
                }

                PrimaryButton("Share Committee Summary on WhatsApp") {
                    Outbound.whatsAppGroup(EventWhatsApp296.committeeSummaryText(s))
                }
            } else {
                Empty(error ?? "Could not load cash collection list.")
            }
        }
        .onAppear { reload() }
        .sheet(item: $openReceipt) { rec in CashReceiptSheet296(receipt: rec) }
        .alert("Undo Cash Payment?", isPresented: Binding(get: { undoTarget != nil }, set: { if !$0 { undoTarget = nil } })) {
            Button("Undo", role: .destructive) {
                if let u = undoTarget?.uid {
                    undoTarget = nil
                    Task {
                        let ok = await EventCashApi296.undoPaid(postId: postId, uid: u)
                        if ok { Toast.show("Payment undone"); reload() } else { Toast.show("Could not undo payment") }
                    }
                }
            }
            Button("Cancel", role: .cancel) { undoTarget = nil }
        } message: {
            Text("Mark \(undoTarget?.name ?? "member")'s payment (\(undoTarget?.receiptNo ?? "")) as unpaid? Use this only for an accidental tap.")
        }
    }

    private func filterChip(_ key: String, _ label: String) -> some View {
        let active = filter == key
        return Button { filter = key } label: {
            Text(label).font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? .white : .indigo)
                .frame(maxWidth: .infinity).padding(.vertical, 9)
                .background(Capsule().fill(active ? Color.indigo : Color.white))
        }.buttonStyle(.plain)
    }

    private func cashRowCard(s: EventCashSummary296, row: EventCashRow296) -> some View {
        let isBusy = busyUid == row.uid
        let initials = row.name.split(separator: " ").prefix(2).compactMap { $0.first.map { String($0).uppercased() } }.joined()
        return NtCard {
            HStack(spacing: 10) {
                Text(initials.isEmpty ? "M" : initials)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(row.paid ? Color(argb: 0xFF1E7E45) : .indigo)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(row.paid ? Color(argb: 0xFFE8F7EE) : Tint.lav.color))
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(.system(size: 15, weight: .bold)).foregroundColor(.ink)
                    let sub1 = [emirateName(row.emirate), EventWhatsApp296.seatSummary(adults: row.adults, kids: row.kids, total: row.people)]
                        .filter { !$0.isEmpty }.joined(separator: " · ")
                    Text(sub1).font(.system(size: 12)).foregroundColor(.muted)
                    if row.paid && !row.byName.isEmpty {
                        Text("Cash · Collected by \(row.byName)").font(.system(size: 11, weight: .medium)).foregroundColor(Color(argb: 0xFF1E7E45))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(EventWhatsApp296.fmtAed(row.paid ? row.amount : row.due)).font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
                    TagChip(
                        row.paid ? "Paid ✓ · \(row.receiptNo)" : "Unpaid",
                        bg: row.paid ? Color(argb: 0xFFE8F7EE) : Tint.yellow.color.opacity(0.55),
                        fg: row.paid ? Color(argb: 0xFF1E7E45) : .indigo
                    )
                }
            }

            if !row.paid {
                HStack(spacing: 8) {
                    Pill(text: isBusy ? "Saving…" : "Mark Paid (Cash)", icon: "checkmark.circle.fill", filled: true, enabled: !isBusy, expand: true) {
                        Task {
                            busyUid = row.uid
                            let amt = row.due > 0 ? row.due : max(1, s.feeAmount)
                            let res = await EventCashApi296.markPaid(postId: postId, uid: row.uid, amount: amt)
                            busyUid = nil
                            if (res?["ok"] as? Bool) == true {
                                openReceipt = EventReceipt296(
                                    receiptNo: (res?["receiptNo"] as? String) ?? "",
                                    eventTitle: s.eventTitle,
                                    memberName: row.name,
                                    phone: row.phone,
                                    emirate: row.emirate,
                                    seats: row.people,
                                    adults: row.adults,
                                    kids: row.kids,
                                    amount: (res?["amount"] as? NSNumber)?.doubleValue ?? amt,
                                    byName: (res?["byName"] as? String) ?? "",
                                    paidAt: (res?["paidAt"] as? NSNumber)?.int64Value ?? Int64(Date().timeIntervalSince1970 * 1000)
                                )
                                reload()
                            } else {
                                Toast.show("Could not mark paid. Please try again.")
                            }
                        }
                    }
                    Pill(text: "Remind", icon: "paperplane.fill", filled: false, expand: true) {
                        Outbound.whatsApp(row.phone, EventWhatsApp296.remindUnpaidText(eventTitle: s.eventTitle, eventDate: s.eventDate, row: row))
                    }
                }
            } else {
                let rec = EventReceipt296(
                    receiptNo: row.receiptNo,
                    eventTitle: s.eventTitle,
                    memberName: row.name,
                    phone: row.phone,
                    emirate: row.emirate,
                    seats: row.people,
                    adults: row.adults,
                    kids: row.kids,
                    amount: row.amount,
                    byName: row.byName,
                    paidAt: row.paidAt
                )
                HStack(spacing: 8) {
                    Pill(text: "View Receipt", icon: "doc.text.fill", filled: false, expand: true) { openReceipt = rec }
                    Pill(text: "WhatsApp Receipt", icon: "paperplane.fill", filled: true, expand: true) {
                        Outbound.whatsApp(row.phone, EventWhatsApp296.receiptText(rec))
                    }
                }
                if s.isAdmin {
                    HStack {
                        Spacer()
                        Button("Undo payment") { undoTarget = row }
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(.urgentRed)
                    }
                }
            }
        }
    }
}

/// 2.9.6: Numbered NAMMALE Digital Cash Receipt sheet (visible to both organizer and member).
struct CashReceiptSheet296: View {
    let receipt: EventReceipt296
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("NAMMALE THEKKEPURAM").font(.system(size: 11, weight: .semibold)).foregroundColor(.white.opacity(0.85))
                                Text("PAYMENT RECEIPT").font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                                Text("Official Cash Receipt").font(.system(size: 12)).foregroundColor(.white.opacity(0.8))
                            }
                            Spacer()
                            TagChip("PAID ✓", bg: Color(argb: 0xFF1E7E45), fg: .white)
                        }
                        .padding(16).background(Color.indigo)

                        VStack(alignment: .leading, spacing: 10) {
                            receiptRow("Receipt No", receipt.receiptNo, bold: true)
                            receiptRow("Event", receipt.eventTitle)
                            receiptRow("Member", receipt.memberName)
                            let contactLine = [receipt.phone, emirateName(receipt.emirate)].filter { !$0.isEmpty }.joined(separator: " · ")
                            if !contactLine.isEmpty { receiptRow("Contact", contactLine) }
                            receiptRow("Seats", EventWhatsApp296.seatSummary(adults: receipt.adults, kids: receipt.kids, total: receipt.seats))
                            receiptRow("Method", "Cash")
                            receiptRow("Collected By", receipt.byName.isEmpty ? "Organiser" : receipt.byName)
                            let dt = EventWhatsApp296.fmtDubai(receipt.paidAt)
                            if !dt.isEmpty { receiptRow("Date & Time", dt) }

                            HStack {
                                Text("Amount Paid").font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
                                Spacer()
                                Text(EventWhatsApp296.fmtAed(receipt.amount)).font(.system(size: 20, weight: .bold)).foregroundColor(.indigo)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.lavender))

                            Text("Thank you for supporting our community 💜")
                                .font(.system(size: 12)).foregroundColor(.muted)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .padding(16).background(Color.white)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                    PrimaryButton("Send Receipt on WhatsApp") {
                        if !receipt.phone.isEmpty {
                            Outbound.whatsApp(receipt.phone, EventWhatsApp296.receiptText(receipt))
                        } else {
                            Outbound.whatsAppGroup(EventWhatsApp296.receiptText(receipt))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color.lavender.ignoresSafeArea())
            .navigationTitle("Cash Receipt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.foregroundColor(.indigo)
                }
            }
        }
    }

    private func receiptRow(_ label: String, _ value: String, bold: Bool = false) -> some View {
        HStack(alignment: .top) {
            Text(label).font(.system(size: 13)).foregroundColor(.muted).frame(width: 105, alignment: .leading)
            Text(value).font(.system(size: 14, weight: bold ? .bold : .semibold)).foregroundColor(bold ? .indigo : .ink)
            Spacer(minLength: 0)
        }
    }
}

private struct CashStat296: View {
    let label: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundColor(.white.opacity(0.8)).lineLimit(1)
            Text(value).font(.system(size: 14, weight: .bold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.16)))
    }
}
