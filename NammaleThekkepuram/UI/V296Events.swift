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
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14)).foregroundColor(Color(argb: 0xFF1E7E45))
                            Text("Registered (\(r.people) seat\(r.people == 1 ? "" : "s"))")
                                .font(.nt(size: 13, weight: .bold))
                                .foregroundColor(Color(argb: 0xFF1E7E45))
                        }
                        HStack(spacing: 8) {
                            Pill(text: "Update Seats", filled: false, expand: true) { showRegSheet = true }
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
    @State private var food: String = Food.nonveg   // 3.0.0: asked again, the guest list needs it
    @State private var busy = false
    @State private var err: String? = nil

    var body: some View {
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
                        Text("Your details are pre-filled from your Profile ✓").font(.nt(size: 12, weight: .semibold)).foregroundColor(.indigo)
                        Text(memberName.isEmpty ? "Member" : memberName).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                        let line2 = [memberPhone, memberEmirate].filter { !$0.isEmpty }.joined(separator: " · ")
                        if !line2.isEmpty { Text(line2).font(.nt(size: 12)).foregroundColor(.muted) }
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.lavender))

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Seats (1–10)").font(.nt(size: 15, weight: .bold)).foregroundColor(.indigo)
                            Text("Including you").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Spacer()
                        HStack(spacing: 12) {
                            Button { if seats > 1 { seats -= 1 } } label: {
                                Text("−").font(.nt(size: 18, weight: .bold)).foregroundColor(.indigo)
                                    .frame(width: 44, height: 44).background(Circle().fill(Color.white))
                            }.buttonStyle(.plain).disabled(seats <= 1)
                            Text("\(seats)").font(.nt(size: 18, weight: .bold)).foregroundColor(.indigo)
                            Button { if seats < 10 { seats += 1 } } label: {
                                Text("+").font(.nt(size: 18, weight: .bold)).foregroundColor(.white)
                                    .frame(width: 44, height: 44).background(Circle().fill(Color.indigo))
                            }.buttonStyle(.plain).disabled(seats >= 10)
                        }
                    }
                    .padding(14).background(RoundedRectangle(cornerRadius: 14).fill(Color.lavender))

                    if p.asksFood {
                        Text("Food").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                        ChipRow(options: Food.labels.map { $0.1 }, selected: Food.label(food)) { l in food = Food.labels.first { $0.1 == l }?.0 ?? food }
                    }
                    Field(p.asksFood ? "Food needs or a short note (optional)" : "Short note (optional)", Binding(get: { note }, set: { note = String($0.prefix(200)) }))
                    if let e = err { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }

                    let btnLabel = busy ? "Saving…" : "Confirm Registration · \(seats) seat\(seats == 1 ? "" : "s")"
                    PrimaryButton(btnLabel, enabled: !busy) {
                        launch {
                            busy = true; err = nil
                            do {
                                try await Graph.events.save(
                                    p.id,
                                    attending: true,
                                    people: seats,
                                    food: p.asksFood ? food : Food.none,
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
                seats = min(10, max(1, existing?.people ?? 1))
                note = existing?.foodNotes ?? ""
                if let f = existing?.food, !f.isBlank, f != Food.none { food = f }
            }
        }
    }
}
