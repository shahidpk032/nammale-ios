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
    @ObservedObject private var sharedCoupons302 = SharedCoupons302.shared
    @State private var shareTarget302: SharedCoupon302? = nil
    @State private var showClaim302 = false
    @State private var claimCode302 = ""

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

        VStack(alignment: .leading, spacing: fit(12)) {
            // Purple Hero Banner matching approved Event Details design
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color(argb: 0xFFFDD95E).opacity(0.28))
                    .frame(width: fit(120), height: fit(120))
                    .blur(radius: 18)
                    .offset(x: 24, y: -24)

                VStack(alignment: .leading, spacing: fit(10)) {
                    Text("COMMUNITY EVENT")
                        .font(.nt(size: 10, weight: .heavy))
                        .tracking(0.5)
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(10))
                        .padding(.vertical, fit(4))
                        .background(Capsule().fill(Color(argb: 0xFFFDD95E)))

                    Text(p.title)
                        .font(.nt(size: 20, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: fit(8)) {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "calendar").font(.system(size: fit(11), weight: .semibold))
                            Text(fmtDate).font(.nt(size: 11.5, weight: .semibold)).lineLimit(1)
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, fit(10)).padding(.vertical, fit(5))
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))

                        if !venue.isEmpty {
                            HStack(spacing: fit(5)) {
                                Image(systemName: "mappin.and.ellipse").font(.system(size: fit(11), weight: .semibold))
                                Text(venue).font(.nt(size: 11.5, weight: .semibold)).lineLimit(1)
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, fit(10)).padding(.vertical, fit(5))
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                            .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                        }
                    }
                }
                .padding(fit(16))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                BrandGloss()
            )
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))

            // 3.0.0: the automatic attendance switch was no longer reachable; admins turn it on here, members of such an event are asked for location
            // 3.0.0 (build 46): the admin switch moved to the bottom Admin section; only the member's own attendance note stays here
            if p.autoAttendance && mine?.attending == true { NtCard { AutoAttendanceRows(p: p, isAdmin: false, attending: true, showAdminSwitch: false) } }

            NtCard {
                // Status + Going
                HStack(spacing: fit(8)) {
                    Text("● Upcoming")
                        .font(.nt(size: 11.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFF1E7E45))
                        .padding(.horizontal, fit(10)).padding(.vertical, fit(4))
                        .background(Capsule().fill(Color(argb: 0xFFE8F7EE)))

                    if goingTotal > 0 {
                        HStack(spacing: fit(4)) {
                            Image(systemName: "person.2").font(.system(size: fit(10.5)))
                            Text("\(goingTotal) going").font(.nt(size: 11.5, weight: .bold))
                        }
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(10)).padding(.vertical, fit(4))
                        .background(Capsule().fill(Color.lavenderChip))
                    }

                    Spacer(minLength: 0)
                }

                // Date & Venue info rows
                if !dateStr.isEmpty {
                    HStack(spacing: fit(10)) {
                        Image(systemName: "calendar").font(.system(size: fit(15), weight: .semibold)).foregroundColor(.brandText)
                            .frame(width: fit(34), height: fit(34))
                            .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.lavenderChip))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(fmtDate).font(.nt(size: 14, weight: .bold)).foregroundColor(.ink)
                            Text("Community Event").font(.nt(size: 11.5)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if !venue.isEmpty {
                    HStack(spacing: fit(10)) {
                        Image(systemName: "mappin.and.ellipse").font(.system(size: fit(15), weight: .semibold)).foregroundColor(.brandText)
                            .frame(width: fit(34), height: fit(34))
                            .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.lavenderChip))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(venue).font(.nt(size: 14, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                            Text("Tap View Map for directions").font(.nt(size: 11.5)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                // 3.0.2: registration close date (registrationLastDate, else event day); closes after 23:59:59 GST on that date
                let closeDate302 = EventSafeguards302.registrationCloseDate(p)
                let regClosed302 = EventSafeguards302.isRegistrationClosed(p)
                if !closeDate302.isEmpty {
                    Text(regClosed302 ? "Registration closed" : "Registration closes on \(formatEventDate296(closeDate302))")
                        .font(.nt(size: 12.5, weight: .semibold))
                        .foregroundColor(regClosed302 ? .urgentRed : .brandText)
                }

                if let r = mine, r.attending {
                    let regNo = r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
                    let regBadge = regNo > 0 ? String(format: "#%02d", regNo) : ""
                    let aCount = max(r.adults > 0 ? r.adults : max(r.people - r.kids, 1), 1)
                    let kCount = max(r.kids, r.kidDetails.count)
                    let coupons = r.resolvedCoupons(postId: p.id)

                    VStack(alignment: .leading, spacing: fit(10)) {
                        HStack(spacing: fit(8)) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: fit(16))).foregroundColor(Color(argb: 0xFF1E7E45))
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
                                    .padding(.horizontal, fit(12)).padding(.vertical, fit(6))
                                    .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.indigo))
                            }
                        }

                        if p.asksFood && !coupons.isEmpty {
                            let vegN = coupons.filter { $0.isVeg }.count
                            let nonVegN = coupons.count - vegN
                            VStack(alignment: .leading, spacing: fit(8)) {
                                HStack {
                                    Text("Food Coupons (\(coupons.count))")
                                        .font(.nt(size: 13, weight: .bold)).foregroundColor(.brandText)
                                    Spacer()
                                    Text("Scratch at counter").font(.nt(size: 11, weight: .semibold)).foregroundColor(.muted)
                                }
                                ForEach(coupons) { c in
                                    // 3.0.2: a coupon shared away is no longer usable on the sender's phone
                                    if let sharedOut = sharedCoupons302.sentFor(postId: p.id, couponId: c.id) {
                                        if !sharedOut.claimed { SharedAwayCouponCard302(sc: sharedOut) { shareTarget302 = sharedOut } }
                                        // claimed: permanently moved to the other member, no longer shown here
                                    } else {
                                        ScratchFoodCouponCard300(postId: p.id, coupon: c, allCoupons: coupons, locked: EventSafeguards302.isCouponLocked(p), unlockLabel: EventSafeguards302.couponUnlockLabel(p),
                                                                 onShare: c.redeemedAt > 0 ? nil : {
                                                                     Task {
                                                                         if let sc = await sharedCoupons302.share(postId: p.id, eventTitle: p.title, regName: r.name, regNumber: regBadge, coupon: c) { shareTarget302 = sc }
                                                                         else { Toast.show("Could not share this coupon. Please try again.") }
                                                                     }
                                                                 })
                                    }
                                }
                                ForEach(sharedCoupons302.received[p.id] ?? []) { rc in
                                    ReceivedCouponCard302(sc: rc, locked: EventSafeguards302.isCouponLocked(p), unlockLabel: EventSafeguards302.couponUnlockLabel(p))
                                }
                            }
                            .padding(.top, fit(4))
                        }

                        HStack(spacing: fit(8)) {
                            if EventSafeguards302.isRegistrationLocked(p) {
                        Note("Registrations are locked within 7 days of the event so organisers can finalise arrangements.")
                    } else {
                        Pill(text: "Update Registration", filled: false, expand: true) { showRegSheet = true }
                    }
                            if !venue.isEmpty {
                                Pill(text: "View Map", icon: "map.fill", filled: false, expand: true) { Outbound.openAddress(venue) }
                            }
                        }
                        Pill(text: "Share Invite", icon: "square.and.arrow.up", filled: false, expand: true) {
                            Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p))
                        }
                    }
                    .padding(fit(12))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color(argb: 0xFFE8F7EE)))
                } else {
                    HStack(spacing: fit(8)) {
                        if regClosed302 {
                            // 3.0.2: no new registrations after the registration close date
                            Note("Registration closed")
                        } else {
                            Pill(text: "Register", icon: "person.badge.plus", filled: true, expand: true) { showRegSheet = true }
                        }
                        if !venue.isEmpty {
                            Pill(text: "View Map", icon: "map.fill", filled: false, expand: true) { Outbound.openAddress(venue) }
                        }
                    }
                    Pill(text: "Share Invite", icon: "square.and.arrow.up", filled: false, expand: true) {
                        Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p))
                    }
                }

                // 3.0.2: food coupons other members shared with this member (also shown when this member is not registered)
                if !(mine?.attending ?? false) && !(sharedCoupons302.received[p.id] ?? []).isEmpty {
                    VStack(alignment: .leading, spacing: fit(8)) {
                        Text("Food Coupons").font(.nt(size: 13, weight: .bold)).foregroundColor(.brandText)
                        ForEach(sharedCoupons302.received[p.id] ?? []) { rc in
                            ReceivedCouponCard302(sc: rc, locked: EventSafeguards302.isCouponLocked(p), unlockLabel: EventSafeguards302.couponUnlockLabel(p))
                        }
                    }
                }
                if p.asksFood {
                    Pill(text: "Claim Food Coupon", icon: "qrcode.viewfinder", filled: false, expand: true) { showClaim302 = true }
                }

                if OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: isAdmin) {
                    Pill(text: "Guest list", filled: false, expand: true, onClick: onAttendees)   // 3.0.0: the organiser too
                }
            }
        }
        .task(id: p.id) {
            await sharedCoupons302.refresh(postId: p.id)
            if let code = sharedCoupons302.pendingCode { sharedCoupons302.pendingCode = nil; claimCode302 = code; showClaim302 = true }
        }
        .onChange(of: sharedCoupons302.pendingCode) { code in
            if let code = code { sharedCoupons302.pendingCode = nil; claimCode302 = code; showClaim302 = true }
        }
        .sheet(item: $shareTarget302) { sc in ShareCouponSheet302(sc: sc) }
        .sheet(isPresented: $showClaim302) {
            ClaimCouponSheet302(postId: p.id, myName: session.state.user?.fullName ?? "", initialCode: claimCode302) { sc in
                Task { await sharedCoupons302.refresh(postId: sc.postId) }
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
    var locked: Bool = false
    var unlockLabel: String = ""
    var onShare: (() -> Void)? = nil   // 3.0.2: share this coupon with another member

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
        let done = redeemedAt > 0
        let accent: Color = Color.violet
        let badgeBg: Color = Color.lavenderChip

        VStack(alignment: .leading, spacing: fit(8)) {
            HStack(spacing: fit(8)) {
                Text(coupon.holderLabel)
                    .font(.nt(size: 13.5, weight: .bold))
                    .foregroundColor(.ink)
                Spacer()
                Text("FOOD COUPON")
                    .font(.nt(size: 11.5, weight: .bold))
                    .foregroundColor(accent)
                    .padding(.horizontal, fit(9)).padding(.vertical, fit(3))
                    .background(RoundedRectangle(cornerRadius: fit(8)).fill(badgeBg))
            }

            if let onShare = onShare, !done {
                HStack {
                    Spacer()
                    Button(action: onShare) {
                        HStack(spacing: fit(4)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: fit(12), weight: .semibold))
                            Text("Share").font(.nt(size: 12.5, weight: .semibold))
                        }
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(12)).frame(minHeight: fit(32))
                        .background(Capsule().fill(Color.lavenderChip))
                    }.buttonStyle(.plain)
                }
            }
            if locked && !done {
                HStack(spacing: fit(6)) {
                    Text("🔒 Unlocks on \(unlockLabel.isBlank ? "event day" : unlockLabel)")
                        .font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                    Spacer()
                }
                .padding(.horizontal, fit(12)).padding(.vertical, fit(10))
                .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.soft))
            } else if done {
                HStack(spacing: fit(8)) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: fit(16)))
                        .foregroundColor(Color(argb: 0xFF15803D))
                    Text("Redeemed ✓")
                        .font(.nt(size: 13.5, weight: .bold))
                        .foregroundColor(Color(argb: 0xFF15803D))
                    Spacer()
                    Text(timeLabel(redeemedAt))
                        .font(.nt(size: 11.5, weight: .semibold))
                        .foregroundColor(.muted)
                }
                .padding(.horizontal, fit(12)).padding(.vertical, fit(10))
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color(argb: 0xFFF0FDF4)))
                .overlay(RoundedRectangle(cornerRadius: fit(10)).stroke(Color(argb: 0xFF86EFAC), lineWidth: 1))
            } else {
                let progress = min(1.0, scratchDistance / 110.0)
                ZStack {
                    RoundedRectangle(cornerRadius: fit(10))
                        .fill(LinearGradient(colors: [Color(argb: 0xFFD6CBE8), Color(argb: 0xFFB8A6D9)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Path { path in
                        for (idx, pt) in scratchPoints.enumerated() {
                            if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                    }
                    .stroke(Color.white.opacity(0.65), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))

                    HStack(spacing: fit(6)) {
                        Image(systemName: "hand.draw.fill")
                            .font(.system(size: fit(13), weight: .semibold))
                        Text(progress > 0.05 ? "Keep scratching… \(Int(progress * 100))%" : "Scratch here at food counter")
                            .font(.nt(size: 12.5, weight: .bold))
                    }
                    .foregroundColor(.brandText)
                }
                .frame(height: fit(44))
                .clipShape(RoundedRectangle(cornerRadius: fit(10)))
                .overlay(RoundedRectangle(cornerRadius: fit(10)).stroke(Color.indigo.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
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
        .padding(fit(11))
        .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.cardBg))
        .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(Color.line, lineWidth: 1))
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

    @State private var adults: Int = 1
    @State private var adultFoods: [String] = [Food.nonveg]
    @State private var kids: [EventKidDetail] = []
    @State private var note: String = ""
    @State private var busy = false
    @State private var err: String? = nil

    private var totalSeats: Int { adults + kids.count }
    private var nonVegCount: Int { adultFoods.filter { $0 != Food.veg }.count + kids.filter { $0.food != Food.veg }.count }
    private var vegCount: Int { totalSeats - nonVegCount }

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

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: fit(14)) {
            GradientCard {
                Text(p.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.white).lineLimit(2)
                let d = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let v = (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let meta = [d, v].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.nt(size: 12)).foregroundColor(.white.opacity(0.9))
                }
            }
            VStack(alignment: .leading, spacing: fit(3)) {
                Text("Your details are pre-filled from your Profile").font(.nt(size: 11.5, weight: .semibold)).foregroundColor(.muted)
                Text(memberName.isBlank ? "Member" : memberName).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                let sub = [memberPhone, memberEmirate].filter { !$0.isBlank }.joined(separator: " · ")
                if !sub.isEmpty { Text(sub).font(.nt(size: 12.5)).foregroundColor(.muted) }
            }
            .padding(fit(12))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.soft))
        }
    }

    private var adultsSection: some View {
        NtCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Adults").font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                    Text("Including you").font(.nt(size: 11.5)).foregroundColor(.muted)
                }
                Spacer()
                HStack(spacing: fit(12)) {
                    Button { syncAdults(adults - 1) } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: fit(26))).foregroundColor(adults > 1 ? .brandText : .line)
                    }.disabled(adults <= 1)
                    Text("\(adults)").font(.nt(size: 18, weight: .bold)).foregroundColor(.ink).frame(minWidth: fit(24))
                    Button { syncAdults(adults + 1) } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: fit(26))).foregroundColor(adults < 10 ? .brandText : .line)
                    }.disabled(adults >= 10)
                }
            }

        }
    }

    private var kidsSection: some View {
        NtCard {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kids").font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                    Text("Son or Daughter & age group").font(.nt(size: 11.5)).foregroundColor(.muted)
                }
                Spacer()
                HStack(spacing: fit(12)) {
                    Button { syncKids(kids.count - 1) } label: {
                        Image(systemName: "minus.circle.fill").font(.system(size: fit(26))).foregroundColor(kids.count > 0 ? .brandText : .line)
                    }.disabled(kids.isEmpty)
                    Text("\(kids.count)").font(.nt(size: 18, weight: .bold)).foregroundColor(.ink).frame(minWidth: fit(24))
                    Button { syncKids(kids.count + 1) } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: fit(26))).foregroundColor(kids.count < 10 ? .brandText : .line)
                    }.disabled(kids.count >= 10)
                }
            }
            ForEach(0..<kids.count, id: \.self) { idx in
                VStack(alignment: .leading, spacing: fit(8)) {
                    Divider()
                    Text("Kid \(idx + 1)").font(.nt(size: 13, weight: .bold)).foregroundColor(.brandText)
                    HStack(spacing: fit(8)) {
                        ForEach(EventKidDetail.relations, id: \.self) { rel in
                            RectOptionCard(text: rel, on: kids[idx].relation == rel) { kids[idx].relation = rel }
                        }
                    }
                    HStack(spacing: fit(8)) {
                        ForEach(EventKidDetail.ageGroups, id: \.self) { ag in
                            RectOptionCard(text: ag, on: kids[idx].ageGroup == ag) { kids[idx].ageGroup = ag }
                        }
                    }

                }
            }
        }
    }

    private var submitSection: some View {
        VStack(alignment: .leading, spacing: fit(12)) {
            if p.asksFood {
                let plural = totalSeats == 1 ? "" : "s"
                Note("\(totalSeats) individual one-time scratch food coupon\(plural) will be generated.")
            }
            Field(p.asksFood ? "Food needs or a short note (optional)" : "Short note (optional)", Binding(get: { note }, set: { note = String($0.prefix(200)) }))
            if let e = err { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }
            let seatWord = totalSeats == 1 ? "seat" : "seats"
            let btnLabel = busy ? "Saving…" : "Confirm Registration · \(totalSeats) \(seatWord)"
            PrimaryButton(btnLabel, enabled: !busy) {
                launch {
                    busy = true; err = nil
                    if existing?.attending != true && EventSafeguards302.isRegistrationClosed(p) {
                        busy = false; err = "Registration closed"
                        return
                    }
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
    }

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: fit(14)) {
                    headerSection
                    adultsSection
                    kidsSection
                    submitSection
                }
                .padding(fit(16))
            }
            .navigationTitle("Register for this event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }.foregroundColor(.brandText)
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


/// 3.0.2: a coupon this member shared away. It can no longer be scratched here. No take-back.
private struct SharedAwayCouponCard302: View {
    let sc: SharedCoupon302
    let onShowQr: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            HStack {
                Text(sc.label.isEmpty ? "Food coupon" : sc.label).font(.nt(size: 13.5, weight: .bold)).foregroundColor(.ink)
                Spacer()
                Text("FOOD COUPON").font(.nt(size: 11.5, weight: .bold)).foregroundColor(.accentText)
                    .padding(.horizontal, fit(9)).padding(.vertical, fit(3)).background(RoundedRectangle(cornerRadius: fit(8)).fill(Color.lavenderChip))
            }
            HStack(spacing: fit(8)) {
                Image(systemName: sc.redeemedAt > 0 ? "checkmark.seal.fill" : "square.and.arrow.up").foregroundColor(.muted)
                Text(sc.redeemedAt > 0 ? "Used by \(sc.claimedByName.isEmpty ? "the other member" : sc.claimedByName)"
                     : sc.claimed ? "Shared with \(sc.claimedByName.isEmpty ? "another member" : sc.claimedByName)"
                     : "Shared · waiting to claim")
                    .font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.muted)
                Spacer()
                if !sc.claimed && sc.redeemedAt <= 0 {
                    Button(action: onShowQr) {
                        Text("Show QR").font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.brandText)
                            .padding(.horizontal, fit(12)).frame(minHeight: fit(32)).background(Capsule().fill(Color.lavenderChip))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, fit(12)).padding(.vertical, fit(8))
            .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.soft))
        }
        .padding(fit(11))
        .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.cardBg))
        .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(Color.line, lineWidth: 1))
    }
}
