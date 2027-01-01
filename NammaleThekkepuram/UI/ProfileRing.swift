import SwiftUI

// 2.1.1 port of ui/ProfileRing.kt: Home profile ring, My profile progress card, family details card, reminders.

let PROFILE_FINISHED = "Your profile finished."

/// Home: small profile completion ring beside the bell (same 42 pt white circle as the bell). Green fills to 100%.
struct ProfileRing: View {
    let pct: Int
    let onTap: () -> Void
    @State private var shown: Double = 0
    @State private var pulse: CGFloat = 1
    var body: some View {
        let done = pct >= 100
        Button(action: onTap) {
            ZStack {
                Circle().fill(Color.white).frame(width: fit(42), height: fit(42))
                Circle().stroke(Color.lavenderChip, lineWidth: 3.5).frame(width: fit(33), height: fit(33))
                Circle().trim(from: 0, to: shown).stroke(Color.onlineGreen, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90)).frame(width: fit(33), height: fit(33))
                if done { Text("✓").font(.nt(size: 15, weight: .bold)).foregroundColor(.onlineGreen) }
                else { Text("\(pct)%").font(.nt(size: 10, weight: .bold)).foregroundColor(.brandText).lineLimit(1).minimumScaleFactor(0.7) }
            }
            .scaleEffect(pulse)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Profile complete" : "Profile \(pct)% done")
        .onAppear { withAnimation(.easeOut(duration: 0.7)) { shown = Double(min(max(pct, 0), 100)) / 100 } }
        .onChange(of: pct) { v in
            withAnimation(.easeOut(duration: 0.7)) { shown = Double(min(max(v, 0), 100)) / 100 }
            if v >= 100 {
                withAnimation(.easeOut(duration: 0.22)) { pulse = 1.15 }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.4).delay(0.22)) { pulse = 1 }
            }
        }
    }
}

/// My profile: progress bar card at the top (existing white card, green fill).
struct ProfileCompletionCard: View {
    let pct: Int
    @State private var pulse: CGFloat = 1
    var body: some View {
        let done = pct >= 100
        NtCard {
            HStack {
                Text(done ? PROFILE_FINISHED : "Your profile is \(pct)% done").font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                Spacer()
                if done {
                    Text("✓").font(.nt(size: 14, weight: .bold)).foregroundColor(.white)
                        .frame(width: fit(26), height: fit(26)).background(Circle().fill(Color.onlineGreen)).scaleEffect(pulse)
                } else {
                    Text("\(pct)%").font(.nt(size: 14, weight: .bold)).foregroundColor(.onlineGreen)
                }
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.lavenderChip)
                    Capsule().fill(Color.onlineGreen).frame(width: g.size.width * CGFloat(min(max(pct, 0), 100)) / 100)
                }
            }
            .frame(height: fit(8))
            .animation(.easeOut(duration: 0.7), value: pct)
            if let u = Graph.session.state.user {
                if u.hasCompleteProfileBadge {
                    CompleteProfileBadge306()
                } else {
                    let n = u.completeProfileMissing.count
                    Note("Add \(n) more \(n == 1 ? "detail" : "details") (\(u.completeProfileMissing.prefix(3).joined(separator: ", "))) to earn your Complete Profile badge.")
                }
            } else if !done {
                Note("Optional details such as family and spouse link count too.")
            }
        }
        .onChange(of: done) { d in
            guard d else { return }
            withAnimation(.easeOut(duration: 0.24)) { pulse = 1.25 }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.35).delay(0.24)) { pulse = 1 }
        }
    }
}

/// Family details (optional) card for My profile.
struct FamilyDetailsCard: View {
    @Binding var p: UserProfile
    let linkStatus: SpouseLink?

    private var spouseWord: String { p.gender == "female" ? "Husband" : p.gender == "male" ? "Wife" : "Spouse (wife / husband)" }
    private var who: String { spouseWord.lowercased().components(separatedBy: " (").first ?? "spouse" }

    var body: some View {
        let f = p.family ?? FamilyInfo()
        NtCard {
            Text("Family details (optional)").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            Note("Only you and the FCB Dubai admins see these. When you reply \"Attending\" to an event, your family can be counted automatically.")
            SwitchRow(label: spouseWord, checked: f.hasSpouse, sub: "Comes with you to events") { v in var n = f; n.hasSpouse = v; p.family = n }
            Dropdown(label: "Number of kids", value: String(f.kids.count), options: (0...FamilyInfo.maxKids).map { String($0) }) { s in
                let k = Int(s) ?? 0
                var n = f
                n.kids = k <= f.kids.count ? Array(f.kids.prefix(k)) : f.kids + Array(repeating: FamilyKid(), count: k - f.kids.count)
                p.family = n
            }
            ForEach(Array(f.kids.enumerated()), id: \.offset) { i, kid in
                Text("Child \(i + 1)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                ChipRow(options: ["Daughter", "Son"], selected: kid.gender == Kid.son ? "Son" : "Daughter") { g in
                    var n = f; n.kids[i].gender = g == "Son" ? Kid.son : Kid.daughter; p.family = n
                }
                ChipRow(options: ["Child", "Adult"], selected: kid.ageGroup == Kid.adult ? "Adult" : "Child") { a in
                    var n = f; n.kids[i].ageGroup = a == "Adult" ? Kid.adult : Kid.child; p.family = n
                }
            }
            if f.hasSpouse {
                Field("Link spouse: \(who)'s email (optional)",
                      Binding(get: { p.spouseEmail }, set: { p.family = f; p.spouseEmail = String($0.trimmed.prefix(120)) }), keyboard: .emailAddress)
                SpouseSuggestions295(typed: p.spouseEmail) { e in p.family = f; p.spouseEmail = e }   // 2.9.5
                switch linkStatus {
                case .linked?: Note("✓ Linked with your \(who). Your family is counted only once at events.")
                case .waiting?: Note("Waiting for your \(who) to add your email in their profile.")
                case .notFound?: Note("No member found with this email yet. Ask your \(who) to join and open the app.")
                default: Note("When you both add each other's email, your profiles are linked and your family is never counted twice.")
                }
            }
        }
    }
}

/// Counts app opens; on the 10th open (then every 5 more) a gentle reminder while the profile is not complete,
/// and once, when the saved profile reaches 100%, the "Your profile finished." message with a short check animation.
struct ProfileNudges: ViewModifier {
    @EnvironmentObject var session: Session
    let onOpenProfile: () -> Void
    @State private var remind = false
    @State private var celebrate = false
    @State private var scale: CGFloat = 0.4
    private static var openCounted = false

    private var pct: Int { session.state.user.map { ProfileScore.percent($0) } ?? 0 }

    func body(content: Content) -> some View {
        content
            .overlay {
                if celebrate {
                    ZStack {
                        Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { celebrate = false }
                        VStack(spacing: Compact.gap) {
                            Text("✓").font(.nt(size: 32, weight: .bold)).foregroundColor(.white)
                                .frame(width: fit(64), height: fit(64)).background(Circle().fill(Color.onlineGreen)).scaleEffect(scale)
                            Text(PROFILE_FINISHED).font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText)
                            Button("OK") { celebrate = false }.font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                        }
                        .padding(fit(16)).frame(maxWidth: fit(300))
                        .background(RoundedRectangle(cornerRadius: Corner.card).fill(Color.cardBg))
                        .onAppear { scale = 0.4; withAnimation(.spring(response: 0.5, dampingFraction: 0.45)) { scale = 1 } }
                    }
                }
            }
            .alert("Complete your profile", isPresented: $remind) {
                Button("Complete profile") { onOpenProfile() }
                Button("Later", role: .cancel) {}
            } message: {
                Text("Your profile is \(pct)% done. Adding the missing details (and your family, if you like) helps the community reach you and count your family at events.")
            }
            .onAppear {
                #if SCREENSHOTS
                if UserDefaults.standard.bool(forKey: "ntCelebrate") { celebrate = true }
                return
                #endif
                if !ProfileNudges.openCounted {
                    ProfileNudges.openCounted = true          // once per app start
                    let l = Graph.profileLocal
                    l.opens += 1
                    if pct < 100 && ProfileScore.remindAt(l.opens) { remind = true }
                }
                check(pct)
            }
            .onChange(of: pct) { check($0) }
    }

    private func check(_ v: Int) {
        #if SCREENSHOTS
        return
        #endif
        guard session.state.user != nil else { return }
        let l = Graph.profileLocal
        if v >= 100 && !l.celebrated { l.celebrated = true; remind = false; celebrate = true }
        if v < 100 && l.celebrated { l.celebrated = false }
    }
}

/// 3.0.6: Sleek "Complete Profile" badge shown on Profile, Member Card, and Side Drawer.
struct CompleteProfileBadge306: View {
    var onDark: Bool = false
    var body: some View {
        HStack(spacing: fit(4)) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: fit(11.5), weight: .bold))
            Text("Complete Profile")
                .font(.nt(size: 11, weight: .bold))
                .lineLimit(1)
        }
        .foregroundColor(onDark ? Color(argb: 0xFF064E3B) : Color(argb: 0xFF14532D))
        .padding(.horizontal, fit(9))
        .padding(.vertical, fit(4))
        .background(Capsule().fill(onDark ? Color(argb: 0xFFA7F3D0) : Color(argb: 0xFFDCFCE7)))
    }
}
