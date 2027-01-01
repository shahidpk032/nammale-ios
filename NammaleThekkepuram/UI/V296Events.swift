import SwiftUI
import CoreImage.CIFilterBuiltins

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
        lines.append(p.needsReg304 ? "Register in 2 taps on NAMMALE THEKKEPURAM:" : "See it on NAMMALE THEKKEPURAM:")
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
    @StateObject private var countObs: EventHeadcount304
    @State private var showRegSheet = false

    init(p: Post, isAdmin: Bool, onAttendees: @escaping () -> Void) {
        self.p = p
        self.isAdmin = isAdmin
        self.onAttendees = onAttendees
        let ref = Graph.events.mineRef(p.id) ?? Graph.events.regs(p.id).document("-")
        _mineDoc = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _countObs = StateObject(wrappedValue: EventHeadcount304(postId: p.id))
    }

    var body: some View {
        let me = session.state.user
        let mine = mineDoc.value
        let dateStr = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let needReg = p.needsReg304   // 3.0.4: an event can be posted without registration
        let regClosed302 = EventSafeguards302.isRegistrationClosed(p)
        let locked = EventSafeguards302.isRegistrationLocked(p)

        // Build 78: compact Event detail. Right below the post: Register + WhatsApp (before), or the compact Event Pass
        // with Share Pass / Edit RSVP / WhatsApp (after). The date, venue and register-by stay inside the post card.
        VStack(alignment: .leading, spacing: Compact.gap) {
            if p.autoAttendance && mine?.attending == true { NtCard { AutoAttendanceRows(p: p, isAdmin: false, attending: true, showAdminSwitch: false) } }

            if !needReg {
                Note("No registration needed. Everyone is welcome.")
                HStack(spacing: Compact.gap) {
                    EventActionPill78(title: "WhatsApp", icon: "message.fill", style: .whatsapp) { Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p)) }
                    EventActionPill78(title: "Share", icon: "square.and.arrow.up", style: .soft) { Outbound.shareToWhatsApp(p) }
                    EventSavePill78(postId: p.id)
                }
                CalendarButton304(p: p, number: 0)
            } else if let r = mine, r.attending {
                CompactEventPass78(p: p, r: r)
                HStack(spacing: fit(8)) {
                    EventSharePassPill78(p: p, r: r)
                    if !locked {
                        EventActionPill78(title: "Edit RSVP", icon: "pencil", style: .soft) { showRegSheet = true }
                    }
                    EventActionPill78(title: "WhatsApp", icon: "message.fill", style: .whatsapp) { Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p)) }
                }
                if locked {
                    InfoLine304(text: "Registration is locked. It cannot be changed in the last 7 days before the event.", lock: true)
                }
            } else {
                if regClosed302 {
                    Note("Registration closed")   // 3.0.2: no new registrations after the registration close date
                    HStack(spacing: Compact.gap) {
                        EventActionPill78(title: "WhatsApp", icon: "message.fill", style: .whatsapp) { Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p)) }
                    }
                } else {
                    HStack(spacing: Compact.gap) {
                        Button { showRegSheet = true } label: {
                            HStack(spacing: fit(6)) {
                                Image(systemName: "checkmark").font(.system(size: fit(14), weight: .bold))
                                Text("Register").font(.nt(size: 16, weight: .bold)).lineLimit(1)
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: fit(48))
                            .background(Capsule().fill(Color.indigo))
                        }
                        .buttonStyle(PressStyle320())
                        .accessibilityLabel("Register")
                        EventActionPill78(title: "WhatsApp", icon: "message.fill", style: .whatsapp, tall: true) { Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p)) }
                    }
                }
                HStack(spacing: fit(18)) {
                    Spacer(minLength: 0)
                    Button { Outbound.shareToWhatsApp(p) } label: {
                        Label("Share", systemImage: "square.and.arrow.up").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                    }.buttonStyle(.plain)
                    EventSaveText78(postId: p.id)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, fit(2))
            }

            if isAdmin && needReg {   // 3.0.4: the guest list is for admins only
                Pill(text: "Guest list", filled: false, expand: true, onClick: onAttendees)
            }
        }
        .task(id: mineDoc.value?.updatedAt ?? 0) {   // reminder on this phone, set as soon as the reply is known
            await EventAlerts.syncOne(p, optedIn: mineDoc.value?.attending == true)
        }
        .sheet(isPresented: $showRegSheet) {
            RegisterSheet304(p: p, existing: mineDoc.value, profileEmail: me?.email ?? "", profilePhone: me?.phone ?? "")
        }
    }
}

// =====================================================================================
// Build 78: compact Event detail pieces (Register + WhatsApp row, compact Event Pass, 3 quick actions)
// =====================================================================================

enum EventPillStyle78 { case soft, whatsapp }

/// Compact rounded quick-action pill used on the Event detail.
struct EventActionPill78: View {
    let title: String
    let icon: String
    var style: EventPillStyle78 = .soft
    var tall = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: fit(6)) {
                Image(systemName: icon).font(.system(size: fit(14), weight: .semibold))
                Text(title).font(.nt(size: tall ? 15 : 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundColor(style == .whatsapp ? Color(argb: 0xFF12703A) : .brandText)
            .padding(.horizontal, fit(12))
            .frame(maxWidth: .infinity, minHeight: fit(tall ? 48 : 42))
            .background(Capsule().fill(style == .whatsapp ? Color(argb: 0xFFEAF8EF) : Color.lavenderChip))
            .overlay(Capsule().stroke(style == .whatsapp ? Color(argb: 0xFFBFE6CC) : Color.clear, lineWidth: 1))
        }
        .buttonStyle(PressStyle320())
        .accessibilityLabel(title)
    }
}

struct EventSavePill78: View {
    let postId: String
    @ObservedObject private var st = V205State.shared
    var body: some View {
        let on = st.saved.contains(postId)
        EventActionPill78(title: on ? "Saved" : "Save", icon: on ? "bookmark.fill" : "bookmark", style: .soft) { st.toggleSave(postId) }
    }
}

struct EventSaveText78: View {
    let postId: String
    @ObservedObject private var st = V205State.shared
    var body: some View {
        let on = st.saved.contains(postId)
        Button { st.toggleSave(postId) } label: {
            Label(on ? "Saved" : "Save", systemImage: on ? "bookmark.fill" : "bookmark").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
        }.buttonStyle(.plain)
    }
}

/// "Share Pass": renders the full Official Event Pass image (EventPassCard304, unchanged) and opens the share sheet.
struct EventSharePassPill78: View {
    let p: Post
    let r: Registration
    @EnvironmentObject var session: Session
    @State private var busy = false
    var body: some View {
        let number = r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
        let adults = r.adults > 0 ? r.adults : max(r.people - r.kids, 1)
        let name = (r.name.trimmed.isEmpty ? (session.state.user?.fullName ?? "") : r.name).trimmed
        EventActionPill78(title: busy ? "Preparing…" : "Share Pass", icon: "square.and.arrow.up", style: .soft) {
            guard !busy, number > 0 else { if number <= 0 { Toast.show("Your pass will be ready soon.") }; return }
            busy = true
            launch {
                async let poster = EventPassCard304.loadPoster(for: p)
                async let logo = EventPassCard304.loadOrganizerLogo(for: p)
                let (pi, li) = await (poster, logo)
                let img = EventPassCard304.render(post: p, memberName: name.isEmpty ? "Member" : name, regNumber: number, adults: adults, kids: r.kids, poster: pi, orgLogo: li, tharavadu: Graph.me.houseName)
                busy = false
                EventPassCard304.share(img, regNumber: number)
            }
        }
    }
}

/// Compact Event Pass shown on the Event detail once the member is registered. Shows the real registration number.
struct CompactEventPass78: View {
    let p: Post
    let r: Registration
    @EnvironmentObject var session: Session
    @State private var qr: UIImage? = nil

    private static func qrImage(_ payload: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    var body: some View {
        let number = r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
        let adults = r.adults > 0 ? r.adults : max(r.people - r.kids, 1)
        let name = (r.name.trimmed.isEmpty ? (session.state.user?.fullName ?? "") : r.name).trimmed
        let dateStr = p.xs("eventDate")
        let dateText = p.eventDisplayDate(formatEventDate296(dateStr, fallback: "Upcoming"))
        let note = p.eventDateNote()
        let venueRaw = p.xs("venue")
        let venue = venueRaw.isEmpty ? emirateName(p.emirate) : venueRaw
        let total = adults + r.kids

        VStack(alignment: .leading, spacing: fit(10)) {
            HStack {
                HStack(spacing: fit(5)) {
                    Image(systemName: "checkmark").font(.system(size: fit(11), weight: .bold))
                    Text(number > 0 ? "Registered · Reg #\(String(number))" : "Registered").font(.nt(size: 12.5, weight: .bold)).lineLimit(1)
                }
                .foregroundColor(.white)
                .padding(.horizontal, fit(10)).padding(.vertical, fit(5))
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                Spacer(minLength: 0)
            }
            HStack(alignment: .center, spacing: fit(12)) {
                VStack(alignment: .leading, spacing: fit(4)) {
                    Text("EVENT PASS").font(.nt(size: 11, weight: .heavy)).tracking(1).foregroundColor(Color(argb: 0xFFFDD95E))
                    Text(name.isEmpty ? "Member" : name).font(.nt(size: 20, weight: .bold)).foregroundColor(.white).lineLimit(2)
                    HStack(spacing: fit(5)) {
                        Image(systemName: "person.2").font(.system(size: fit(12)))
                        Text("Adults: \(adults) · Kids: \(r.kids)").font(.nt(size: 13, weight: .medium)).lineLimit(1)
                    }.foregroundColor(.white.opacity(0.9))
                }
                Spacer(minLength: 0)
                if let q = qr, number > 0 {
                    Image(uiImage: q).interpolation(.none).resizable().scaledToFit()
                        .frame(width: fit(72), height: fit(72))
                        .padding(fit(5))
                        .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.white))
                        .accessibilityLabel("Event pass code")
                }
            }
            Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: fit(12)) {
                    if !dateStr.isEmpty {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "calendar").font(.system(size: fit(12), weight: .semibold))
                            Text(dateText).font(.nt(size: 13, weight: .semibold)).lineLimit(1)
                        }
                    }
                    if !venue.isEmpty {
                        HStack(spacing: fit(5)) {
                            Image(systemName: "mappin.and.ellipse").font(.system(size: fit(12), weight: .semibold))
                            Text(venue).font(.nt(size: 13, weight: .semibold)).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .foregroundColor(.white)
                if !note.isEmpty { Text(note).font(.nt(size: 11.5)).foregroundColor(.white.opacity(0.8)) }
            }
        }
        .padding(Compact.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandGloss())
        .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
        .task(id: "\(p.id)_\(number)_\(total)") {
            let payload = "NT-PASS|\(p.id)|#\(number)|\(name.isEmpty ? "Member" : name)|\(total)"
            qr = Self.qrImage(payload)
        }
    }
}
