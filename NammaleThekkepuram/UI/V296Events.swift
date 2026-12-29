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
        let goingTotal = countObs.count.total
        let dateStr = (p.x["eventDate"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venueRaw = (p.x["venue"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let venue = venueRaw.isEmpty ? emirateName(p.emirate) : venueRaw

        let fmtDate = formatEventDate296(dateStr, fallback: "Upcoming")
        let needReg = p.needsReg304   // 3.0.4: an event can be posted without registration

        VStack(alignment: .leading, spacing: fit(12)) {
            // Purple Hero Banner matching approved Event Details design (3.0.4: not when the event has its own poster, shown whole above)
            if !p.hasPhoto304 { ZStack(alignment: .topTrailing) {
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
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous)) }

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

                    if needReg && goingTotal > 0 {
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
                if needReg && !closeDate302.isEmpty {
                    Text(regClosed302 ? "Registration closed" : "Registration closes on \(formatEventDate296(closeDate302))")
                        .font(.nt(size: 12.5, weight: .semibold))
                        .foregroundColor(regClosed302 ? .urgentRed : .brandText)
                }

                Group {
                    if !needReg {
                        Text("No registration needed. Everyone is welcome.").font(.nt(size: 14)).foregroundColor(.muted)
                    } else if let r = mine, r.attending {
                        MyNumberCard304(p: p, r: r)
                        if EventSafeguards302.isRegistrationLocked(p) {
                            InfoLine304(text: "Registration is locked. It cannot be changed in the last 7 days before the event.", lock: true)
                        } else {
                            SecondaryButton("Change registration") { showRegSheet = true }
                            if !EventRules304.lastChange(dateStr).isEmpty { Note("You can change it until \(EventRules304.lastChange(dateStr)).") }
                        }
                    } else if regClosed302 {
                        Note("Registration closed")   // 3.0.2: no new registrations after the registration close date
                    } else {
                        PrimaryButton("Register now") { showRegSheet = true }
                    }
                }

                Group {
                    if !venue.isEmpty { Pill(text: "View Map", icon: "map.fill", filled: false, expand: true) { Outbound.openAddress(venue) } }
                    if !needReg { CalendarButton304(p: p, number: 0) }
                    Pill(text: "Share Invite", icon: "square.and.arrow.up", filled: false, expand: true) {
                        Outbound.whatsAppGroup(EventWhatsApp296.inviteText(p))
                    }
                    if isAdmin && needReg {   // 3.0.4: the guest list is for admins only
                        Pill(text: "Guest list", filled: false, expand: true, onClick: onAttendees)
                    }
                }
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
