import SwiftUI

// =====================================================================================
// 2.9.6 event details, registration in 2 taps and the WhatsApp invite (3.0.0: money collection removed)
// =====================================================================================

enum EventWhatsApp296 {
    static func inviteText(_ p: Post) -> String {
        let dateStr = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venueRaw = (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(p.emirate) : venueRaw
        var lines: [String] = ["*\(p.title.trimmed)*"]
        if !dateStr.isEmpty { lines.append("Date: \(EventCardPainter.niceDate(dateStr))") }
        if !venue.isEmpty { lines.append("Venue: \(venue)") }
        lines.append("")
        lines.append("Register in 2 taps on NAMMALE THEKKEPURAM:")
        lines.append(Links.post(p.id))
        return lines.joined(separator: "\n")
    }
}

/// 2.9.6: Clean NAMMALE-styled Event Details & 2-Tap Registration Card (shown on Event detail screen).
struct EventDetails296Card: View {
    let p: Post
    let isAdmin: Bool
    let onAttendees: () -> Void

    @EnvironmentObject var session: Session
    @StateObject private var mineDoc: LiveDoc<Registration>
    @StateObject private var countObs: LiveList<RsvpRow>
    @State private var showRegSheet = false

    init(p: Post, isAdmin: Bool, onAttendees: @escaping () -> Void) {
        self.p = p
        self.isAdmin = isAdmin
        self.onAttendees = onAttendees
        let ref = Graph.events.mineRef(p.id) ?? Graph.events.regs(p.id).document("-")
        _mineDoc = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _countObs = StateObject(wrappedValue: LiveList(Graph.family.rowsQuery(p.id), map: FamilyRepo.mapRows))
    }

    var body: some View {
        let me = session.state.user
        let mine = mineDoc.value
        let goingTotal = Headcount.of(countObs.items).total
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
                    Text("COMMUNITY EVENT")
                        .font(.nt(size: 10, weight: .heavy))
                        .tracking(0.5)
                        .foregroundColor(Color(argb: 0xFF20025A))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFFDD95E)))

                    Text(p.title)
                        .font(.nt(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar").font(.system(size: 11, weight: .semibold))
                            Text(fmtDate).font(.nt(size: 11.5, weight: .semibold)).lineLimit(1)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))

                        if !venue.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: 11, weight: .semibold))
                                Text(venue).font(.nt(size: 11.5, weight: .semibold)).lineLimit(1)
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

            // 3.0.0: the automatic attendance switch was no longer reachable; admins turn it on here, members of such an event are asked for location
            if isAdmin || p.autoAttendance { NtCard { AutoAttendanceRows(p: p, isAdmin: isAdmin, attending: mine?.attending == true) } }

            NtCard {
                // Status + Going
                HStack(spacing: 8) {
                    Text("● Upcoming")
                        .font(.nt(size: 11.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFF1E7E45))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFE8F7EE)))

                    if goingTotal > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "person.2.fill").font(.system(size: 10.5))
                            Text("\(goingTotal) going").font(.nt(size: 11.5, weight: .bold))
                        }
                        .foregroundColor(Color(argb: 0xFF20025A))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(Color(argb: 0xFFEDE6FA)))
                    }

                    Spacer(minLength: 0)
                }

                // Date & Venue info rows
                if !dateStr.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar").font(.system(size: 15, weight: .semibold)).foregroundColor(Color(argb: 0xFF20025A))
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFEDE6FA)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fmtDate).font(.nt(size: 14, weight: .bold)).foregroundColor(.ink)
                            Text("Community Event").font(.nt(size: 11.5)).foregroundColor(.muted)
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
                            Text(venue).font(.nt(size: 14, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                            Text("Tap View Map for directions").font(.nt(size: 11.5)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let r = mine, r.attending {
                    let regNo = r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
                    let regBadge = regNo > 0 ? String(format: "#%02d", regNo) : ""
                    let aCount = max(r.adults > 0 ? r.adults : max(r.people - r.kids, 1), 1)
                    let kCount = max(r.kids, r.kidDetails.count)
                    let coupons = r.resolvedCoupons(postId: p.id)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16)).foregroundColor(Color(argb: 0xFF1E7E45))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Registered · \(aCount) Adult\(aCount == 1 ? "" : "s")\(kCount > 0 ? ", \(kCount) Kid\(kCount == 1 ? "" : "s")" : "")")
                                    .font(.nt(size: 13.5, weight: .bold))
                                    .foregroundColor(Color(argb: 0xFF1E7E45))
                                if !regBadge.isEmpty {
                                    Text("Write \(regBadge) on your envelope for the collection box")
                                        .font(.nt(size: 11.5)).foregroundColor(.muted)
                                }
                            }
                            Spacer(minLength: 4)
                            if !regBadge.isEmpty {
                                Text(regBadge)
                                    .font(.nt(size: 18, weight: .heavy))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.indigo))
                            }
                        }

                        if p.asksFood && !coupons.isEmpty {
                            let vegN = coupons.filter { $0.isVeg }.count
                            let nonVegN = coupons.count - vegN
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Food Coupons (\(nonVegN) Non-Veg · \(vegN) Veg)")
                                        .font(.nt(size: 13, weight: .bold)).foregroundColor(.indigo)
                                    Spacer()
                                    Text("Scratch at counter").font(.nt(size: 11, weight: .semibold)).foregroundColor(.muted)
                                }
                                ForEach(coupons) { c in
                                    ScratchFoodCouponCard300(postId: p.id, coupon: c, allCoupons: coupons)
                                }
                            }
                            .padding(.top, 4)
                        }

                        HStack(spacing: 8) {
                            Pill(text: "Update Registration", filled: false, expand: true) { showRegSheet = true }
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
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(argb: 0xFFE8F7EE)))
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

                if OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: isAdmin) {
                    Pill(text: "Guest list", filled: false, expand: true, onClick: onAttendees)   // 3.0.0: the organiser too
                }
            }
        }
        .task(id: mineDoc.value?.updatedAt ?? 0) {   // reminder on this phone, set as soon as the reply is known
            await EventAlerts.syncOne(p, optedIn: mineDoc.value?.attending == true)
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
    }
}

/// 3.0.0: One-time scratch-to-redeem individual food coupon. Once scratched, permanently locked as Redeemed with timestamp.
private struct ScratchFoodCouponCard300: View {
    let postId: String
    let coupon: EventFoodCoupon
    let allCoupons: [EventFoodCoupon]

    @State private var localRedeemedAt: Int64 = 0
    @State private var scratchDistance: CGFloat = 0
    @State private var scratchPoints: [CGPoint] = []
    @State private var locking = false

    private var redeemedAt: Int64 {
        max(coupon.redeemedAt, localRedeemedAt, EventCouponLocalStore.redeemedMs(postId: postId, uid: Graph.uid ?? "", couponId: coupon.id))
    }

    private func timeLabel(_ ms: Int64) -> String {
        guard ms > 0 else { return "" }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(identifier: "Asia/Dubai")
        df.dateFormat = "h:mm a"
        return df.string(from: Date(timeIntervalSince1970: Double(ms) / 1000.0)) + " GST"
    }

    private func lockNow() {
        guard redeemedAt <= 0 && !locking else { return }
        locking = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            let ts = await Graph.events.redeemCoupon(postId, couponId: coupon.id, coupons: allCoupons)
            await MainActor.run {
                localRedeemedAt = ts
                locking = false
            }
        }
    }

    var body: some View {
        let isVeg = coupon.isVeg
        let done = redeemedAt > 0
        let accent: Color = isVeg ? Color(argb: 0xFF15803D) : Color(argb: 0xFFB45309)
        let badgeBg: Color = isVeg ? Color(argb: 0xFFDCFCE7) : Color(argb: 0xFFFEF3C7)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(coupon.holderLabel)
                    .font(.nt(size: 13.5, weight: .bold))
                    .foregroundColor(.ink)
                Spacer()
                Text(isVeg ? "Veg" : "Non-Veg")
                    .font(.nt(size: 11.5, weight: .bold))
                    .foregroundColor(accent)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 8).fill(badgeBg))
            }

            if done {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Color(argb: 0xFF15803D))
                    Text("Redeemed ✓")
                        .font(.nt(size: 13.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFF15803D))
                    Spacer()
                    Text(timeLabel(redeemedAt))
                        .font(.nt(size: 11.5, weight: .semibold))
                        .foregroundColor(.muted)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(argb: 0xFFF0FDF4)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(argb: 0xFF86EFAC), lineWidth: 1))
            } else {
                let progress = min(1.0, scratchDistance / 110.0)
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(LinearGradient(colors: [Color(argb: 0xFFD6CBE8), Color(argb: 0xFFB8A6D9)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Path { path in
                        for (idx, pt) in scratchPoints.enumerated() {
                            if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                    }
                    .stroke(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))

                    HStack(spacing: 6) {
                        Image(systemName: "hand.draw.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(progress > 0.05 ? "Keep scratching… \(Int(progress * 100))%" : "Scratch here at food counter")
                            .font(.nt(size: 12.5, weight: .bold))
                    }
                    .foregroundColor(.indigo)
                }
                .frame(height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.indigo.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { val in
                            if let last = scratchPoints.last {
                                scratchDistance += hypot(val.location.x - last.x, val.location.y - last.y)
                            }
                            scratchPoints.append(val.location)
                            if scratchDistance >= 110 {
                                lockNow()
                            }
                        }
                )
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line, lineWidth: 1))
    }
}

private struct TwoTapRegisterSheet296: View {
    let p: Post
    let existing: Registration?
    let memberName: String
    let memberPhone: String
    let memberEmirate: String
    let onSaved: () -> Void
    @Environment(.dismiss) private var dismiss

    @State private var adults: Int = 1
    @State private var adultFoods: [String] = [Food.nonveg]
    @State private var kids: [EventKidDetail] = []
    @State private var note: String = ""
    @State private var busy = false
    @State private var err: String? = nil

    private func syncAdults(_ count: Int) {
        let clamped = min(10, max(1, count))
        adults = clamped
        while adultFoods.count < clamped { adultFoods.append(Food.nonveg) }
        if adultFoods.count > clamped { adultFoods = Array(adultFoods.prefix(clamped)) }
    }

    private func syncKids(_ count: Int) {
        let clamped = min(10, max(0, count))
        while kids.count < clamped {
            kids.append(EventKidDetail(id: "kid_\(kids.count + 1)", relation: "Son", ageGroup: "5–10", food: Food.nonveg))
        }
        if kids.count > clamped { kids = Array(kids.prefix(clamped)) }
    }

    var body: some View {
        let totalSeats = adults + kids.count
        let nonVegCount = adultFoods.filter { $0 != Food.veg }.count + kids.filter { $0.food != Food.veg }.count
        let vegCount = totalSeats - nonVegCount

        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    GradientCard {
                        Text(p.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.white).lineLimit(2)
                        let meta = [
                            (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                            (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                        ].compactMap { ($0 ?? "").isEmpty ? nil : $0 }.joined(separator: " · ")
                        if !meta.isEmpty {
                            Text(meta).font(.nt(size: 12)).foregroundColor(.white.opacity(0.9))
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Your details are pre-filled from your Profile").font(.nt(size: 11.5, weight: .semibold)).foregroundColor(.muted)
                        Text(memberName.isBlank ? "Member" : memberName).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                        let sub = [memberPhone, memberEmirate].filter { !$0.isBlank }.joined(separator: " · ")
                        if !sub.isEmpty { Text(sub).font(.nt(size: 12.5)).foregroundColor(.muted) }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color.soft))

                    // Adults stepper + per-adult centered Non-Veg / Veg buttons
                    NtCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Adults").font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                                Text("Including you").font(.nt(size: 11.5)).foregroundColor(.muted)
                            }
                            Spacer()
                            HStack(spacing: 12) {
                                Button { syncAdults(adults - 1) } label: {
                                    Image(systemName: "minus.circle.fill").font(.system(size: 26)).foregroundColor(adults > 1 ? .indigo : .line)
                                }.disabled(adults <= 1)
                                Text("\(adults)").font(.nt(size: 18, weight: .bold)).foregroundColor(.ink).frame(minWidth: 24)
                                Button { syncAdults(adults + 1) } label: {
                                    Image(systemName: "plus.circle.fill").font(.system(size: 26)).foregroundColor(adults < 10 ? .indigo : .line)
                                }.disabled(adults >= 10)
                            }
                        }

                        if p.asksFood {
                            ForEach(0..<adultFoods.count, id: \.self) { idx in
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(idx == 0 ? "Your meal choice" : "Adult \(idx + 1) meal choice")
                                        .font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                                    HStack(spacing: 8) {
                                        RectOptionCard(text: "Non-Veg", on: adultFoods[idx] != Food.veg) { adultFoods[idx] = Food.nonveg }
                                        RectOptionCard(text: "Veg", on: adultFoods[idx] == Food.veg) { adultFoods[idx] = Food.veg }
                                    }
                                }
                            }
                        }
                    }

                    // Kids stepper + Son/Daughter, Age Group, centered Non-Veg/Veg
                    NtCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Kids").font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                                Text("Son or Daughter, age group & meal").font(.nt(size: 11.5)).foregroundColor(.muted)
                            }
                            Spacer()
                            HStack(spacing: 12) {
                                Button { syncKids(kids.count - 1) } label: {
                                    Image(systemName: "minus.circle.fill").font(.system(size: 26)).foregroundColor(kids.count > 0 ? .indigo : .line)
                                }.disabled(kids.isEmpty)
                                Text("\(kids.count)").font(.nt(size: 18, weight: .bold)).foregroundColor(.ink).frame(minWidth: 24)
                                Button { syncKids(kids.count + 1) } label: {
                                    Image(systemName: "plus.circle.fill").font(.system(size: 26)).foregroundColor(kids.count < 10 ? .indigo : .line)
                                }.disabled(kids.count >= 10)
                            }
                        }

                        ForEach(kids.indices, id: \.self) { idx in
                            VStack(alignment: .leading, spacing: 8) {
                                Divider()
                                Text("Kid \(idx + 1)").font(.nt(size: 13, weight: .bold)).foregroundColor(.indigo)
                                HStack(spacing: 8) {
                                    ForEach(EventKidDetail.relations, id: \.self) { rel in
                                        RectOptionCard(text: rel, on: kids[idx].relation == rel) { kids[idx].relation = rel }
                                    }
                                }
                                HStack(spacing: 8) {
                                    ForEach(EventKidDetail.ageGroups, id: \.self) { ag in
                                        RectOptionCard(text: ag, on: kids[idx].ageGroup == ag) { kids[idx].ageGroup = ag }
                                    }
                                }
                                if p.asksFood {
                                    HStack(spacing: 8) {
                                        RectOptionCard(text: "Non-Veg", on: kids[idx].food != Food.veg) { kids[idx].food = Food.nonveg }
                                        RectOptionCard(text: "Veg", on: kids[idx].food == Food.veg) { kids[idx].food = Food.veg }
                                    }
                                }
                            }
                        }
                    }

                    if p.asksFood {
                        Note("\(totalSeats) individual one-time scratch food coupon\(totalSeats == 1 ? "" : "s") will be generated (\(nonVegCount) Non-Veg · \(vegCount) Veg).")
                    }

                    Field(p.asksFood ? "Food needs or a short note (optional)" : "Short note (optional)", Binding(get: { note }, set: { note = String($0.prefix(200)) }))
                    if let e = err { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }

                    let btnLabel = busy ? "Saving…" : "Confirm Registration · \(totalSeats) seat\(totalSeats == 1 ? "" : "s")"
                    PrimaryButton(btnLabel, enabled: !busy) {
                        launch {
                            busy = true; err = nil
                            let primaryFood = nonVegCount >= vegCount ? Food.nonveg : Food.veg
                            do {
                                try await Graph.events.save(
                                    p.id,
                                    attending: true,
                                    people: totalSeats,
                                    food: p.asksFood ? primaryFood : Food.none,
                                    foodNotes: note,
                                    isNew: existing == nil,
                                    adultsOverride: adults,
                                    kidsOverride: kids.count,
                                    adultFoods: adultFoods,
                                    kidDetails: kids,
                                    existingRegNumber: existing?.regNumber ?? 0,
                                    existingCoupons: existing?.coupons ?? []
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
                            .font(.nt(size: 13, weight: .semibold)).foregroundColor(.urgentRed)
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
                if let ex = existing, ex.attending {
                    let a = max(ex.adults > 0 ? ex.adults : max(ex.people - ex.kids, 1), 1)
                    adults = min(10, a)
                    if !ex.adultFoods.isEmpty {
                        adultFoods = ex.adultFoods
                        syncAdults(adults)
                    } else {
                        let defF = ex.food == Food.veg ? Food.veg : Food.nonveg
                        adultFoods = Array(repeating: defF, count: adults)
                    }
                    if !ex.kidDetails.isEmpty {
                        kids = ex.kidDetails
                    } else if ex.kids > 0 {
                        let defF = ex.food == Food.veg ? Food.veg : Food.nonveg
                        kids = (0..<min(10, ex.kids)).map { i in EventKidDetail(id: "kid_\(i + 1)", relation: "Son", ageGroup: "5–10", food: defF) }
                    }
                    note = ex.foodNotes
                }
            }
        }
    }
}
