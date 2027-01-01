import SwiftUI

/// 2.8.3: which medals this member has already seen celebrated, on this device.
enum MedalSeen {
    private static func key(_ uid: String) -> String { "v283_medals_seen_" + uid }
    static func has(_ uid: String) -> Bool { UserDefaults.standard.object(forKey: key(uid)) != nil }
    static func get(_ uid: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: key(uid)) ?? []) }
    static func put(_ uid: String, _ keys: Set<String>) { UserDefaults.standard.set(Array(keys), forKey: key(uid)) }
}

/// 2.8.3: runs inside the Achievements card (More). Works out newly earned medals (server badges + Frequent Visitor tiers)
/// and plays each medal animation once, one after another. Same as Android ui/Medals.kt.
struct MedalCelebrations: View {
    let visitDays: Int
    @State private var queue: [Medal] = []
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .task(id: visitDays) { await load() }
            .sheet(isPresented: Binding(get: { !queue.isEmpty }, set: { if !$0, !queue.isEmpty { queue.removeFirst() } })) {
                if let m = queue.first {
                    MedalSheet(m: m) { if !queue.isEmpty { queue.removeFirst() } }
                        .id(m.key)
                        .presentationDetents([.medium])
                }
            }
    }
    private func load() async {
        guard let uid = Graph.uid else { return }
        let badges = await Graph.community.badgesOf(uid)
        let earned = badges.map { MedalLogic.fromBadge(key: $0.rawValue, emoji: $0.emoji, label: $0.label, how: $0.how) }
            + MedalLogic.visitMedals(days: visitDays, tiers: VISIT_TIERS.map { (name: $0.name, emoji: $0.emoji, days: $0.days) })
        let r = MedalLogic.toCelebrate(earned: earned, seen: MedalSeen.get(uid), firstRun: !MedalSeen.has(uid))
        MedalSeen.put(uid, r.seen)   // remembered now, so each medal plays only once
        for m in r.play where !queue.contains(where: { $0.key == m.key }) { queue.append(m) }
    }
}

/// Medal pop-up: animated medal, the achievement, a filled Pill to close (existing Heading / TagChip / Pill).
struct MedalSheet: View {
    let m: Medal
    let onDone: () -> Void
    var body: some View {
        VStack(spacing: fit(8)) {
            AnimatedMedal(m: m)
            Heading("You earned a medal!")
            TagChip("\(m.tier.label) medal")
            Text("\(m.emoji) \(m.label)").font(.nt(size: 16, weight: .semibold)).foregroundColor(.brandText).multilineTextAlignment(.center)
            Text(m.how).font(.nt(size: 13)).foregroundColor(.muted).multilineTextAlignment(.center)
            Pill(text: "Alhamdulillah!", filled: true, expand: true) { onDone() }
        }
        .padding(fit(16)).frame(maxWidth: .infinity)
        .background(Color.pageBg.ignoresSafeArea())
    }
}

/// Bronze pops in; Silver pops in and swings; Gold pops in, spins once and bursts sparkles. A lavender glow pulses behind.
struct AnimatedMedal: View {
    let m: Medal
    @State private var scale: CGFloat = 0
    @State private var spin: Double = 0
    @State private var swing: Double = 0
    @State private var burst: CGFloat = 0
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(Color.lavenderChip).frame(width: fit(110), height: fit(110)).scaleEffect(pulse ? 1.1 : 0.85)
            if m.tier == .gold {
                ForEach(0..<8, id: \.self) { i in
                    let a = Double(i) * .pi / 4
                    let r = 30 + 40 * burst
                    Text("✨").font(.nt(size: 14))
                        .offset(x: CGFloat(cos(a)) * r, y: CGFloat(sin(a)) * r)
                        .opacity(burst > 0 ? Double(1 - burst) : 0)
                }
            }
            Text(m.tier.emoji).font(.nt(size: 64))
                .scaleEffect(scale)
                .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0))
                .rotationEffect(.degrees(swing))
        }
        .frame(width: fit(140), height: fit(140))
        .onAppear { play() }
    }
    private func play() {
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.5)) { scale = 1 }
        switch m.tier {
        case .gold:
            withAnimation(.easeInOut(duration: 0.9).delay(0.5)) { spin = 360 }
            withAnimation(.linear(duration: 0.8).delay(1.4)) { burst = 1 }
        case .silver:
            withAnimation(.easeInOut(duration: 0.18).delay(0.5)) { swing = 14 }
            withAnimation(.easeInOut(duration: 0.22).delay(0.68)) { swing = -10 }
            withAnimation(.easeInOut(duration: 0.2).delay(0.9)) { swing = 6 }
            withAnimation(.easeInOut(duration: 0.18).delay(1.1)) { swing = 0 }
        case .bronze: break
        }
    }
}
