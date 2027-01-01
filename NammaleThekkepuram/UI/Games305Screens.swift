import SwiftUI
import AVFoundation

// 3.0.5 screens: event games. Admins are the host; registered members play with their registration number. Same as Android ui/Games305.kt.

private let yellow305 = Color(argb: 0xFFFDD95E)
private let greenInk305 = Color(argb: 0xFF14532D)
private let stageInk305 = Color(argb: 0xFFE5DBFA)
private let teamColors305 = [Color(argb: 0xFFFDD95E), Color(argb: 0xFF7FDCFD), Color(argb: 0xFFFAB8DC), Color(argb: 0xFFCDB9F7)]
private func teamColor305(_ k: Int) -> Color { teamColors305[min(max(k, 0), 3)] }

/// What every game page needs. Names are only there for the host.
private struct Play305 {
    let id: String, host: Bool, me: Int, info: HostInfo305?, busy: Bool
    let send: @MainActor (String, [String: Any]) -> Void
    func tag(_ no: Int) -> String { !host && no == me ? "You" : "#\(String(no))" }
    func name(_ no: Int) -> String? { host ? info?.names[no] : nil }
}

private func open305(_ p: Post) -> Bool {
    guard p.needsReg304 else { return false }
    guard let day = EventRules304.dayStart(p.xs("eventDate")) else { return true }
    return nowMs() < day + EventRules304.dayMs
}

/// On the event page, only for admins and the event organizer.
struct GamesCard305: View {
    let p: Post
    let admin: Bool
    @EnvironmentObject var nav: Nav

    init(p: Post, admin: Bool) {
        self.p = p; self.admin = admin
    }

    var body: some View {
        if open305(p) && OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: admin) {
            NtCard {
                HStack(spacing: Compact.gap) {
                    NtIcon("fun", 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Heading("Event games")
                        Text("Lucky draw, Tambola, quiz and team games, played together at the event.").font(.nt(size: 14)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                PrimaryButton("Open event games") { nav.go(.games(p.id, "")) }
            }
        }
    }
}

/// 3.0.9: on the event page of a registered member, on the day of the event and while a game is going on. This is how a member gets to the games.
struct MemberGamesCard309: View {
    let p: Post
    let admin: Bool
    @EnvironmentObject var nav: Nav
    @StateObject private var mine: LiveDoc<Registration>
    @StateObject private var live: LiveDoc<Games305>

    init(p: Post, admin: Bool) {
        self.p = p; self.admin = admin
        let id = p.id
        let ref = Graph.events.mineRef(id) ?? Graph.events.regs(id).document("-")
        _mine = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _live = StateObject(wrappedValue: LiveDoc(GamesApi305.ref(id)) { Games305.from($0.data()) })
    }

    private var me: Int {
        guard let r = mine.value, r.attending else { return 0 }
        return r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: p.id, uid: r.uid)
    }

    var body: some View {
        let host = OrganiserLogic.canManage(ownerUid: p.posterUid, myUid: Graph.uid ?? "", isAdmin: admin)
        let game = live.value?.playing(nowMs())
        let today = Upcoming300.day(p) == UpcomingEventsLogic296.dubaiTodayYmd()
        if open305(p) && !host && me > 0 && (game != nil || today) {
            NtCard {
                HStack(spacing: Compact.gap) {
                    NtIcon("fun", 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Heading(game.map { GameRules305.title($0) + " has started" } ?? "Event games")
                        Text("Your number is #\(String(me))." + (game == nil ? " You get a notification when a game starts." : ""))
                            .font(.nt(size: 14)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
                PrimaryButton(game != nil ? "Join now" : "Open event games") { nav.go(.games(p.id, game ?? "")) }
            }
        }
    }
}

/// games/{id} is the list, games/{id}/{game} is one game.
struct GamesScreen305: View {
    let id: String
    let game: String
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var post: LiveDoc<Post>
    @StateObject private var mine: LiveDoc<Registration>
    @StateObject private var live: LiveDoc<Games305>
    @State private var asPlayer = false
    @State private var busy = false
    @State private var info: HostInfo305? = nil

    init(id: String, game: String) {
        self.id = id; self.game = game
        _post = StateObject(wrappedValue: LiveDoc(Graph.posts.doc(id)) { Post.from(id: $0.documentID, data: $0.data()) })
        let ref = Graph.events.mineRef(id) ?? Graph.events.regs(id).document("-")
        _mine = StateObject(wrappedValue: LiveDoc(ref) { Registration.from(id: $0.documentID, data: $0.data()) })
        _live = StateObject(wrappedValue: LiveDoc(GamesApi305.ref(id)) { Games305.from($0.data()) })
    }

    private var admin: Bool { session.state.isAdmin }
    private var canHost: Bool { admin || (post.value.map { OrganiserLogic.canManage(ownerUid: $0.posterUid, myUid: Graph.uid ?? "", isAdmin: admin) } ?? false) }
    private var me: Int {
        guard let r = mine.value, r.attending else { return 0 }
        return r.regNumber > 0 ? r.regNumber : EventCouponLocalStore.loadRegNo(postId: id, uid: r.uid)
    }
    private var title: String { GameRules305.title(game) }

    @MainActor private func load() async { if canHost && !asPlayer && !game.isEmpty, let i = await GamesApi305.host(id) { info = i } }
    @MainActor private func send(_ act: String, _ more: [String: Any]) {
        if busy { return }
        busy = true
        // 3.0.9: the first step of a game also calls the members, when the host did not do it before
        let first = ["tamStart", "quizStart", "scoreNew", "teams"].contains(act) || (act == "draw" && (live.value?.lucky?.won ?? []).isEmpty)
        launch {
            let e = await GamesApi305.send(id, act, more)
            busy = false
            if let e = e { Toast.show(e); return }
            if first { _ = await GamesApi305.call(id, game) }
        }
    }

    var body: some View {
        Screen(title, onBack: { nav.back() }) {
            if !post.loaded || !live.loaded || !mine.loaded { ProgressView().tint(.accentText) }
            else if let p = post.value, open305(p) {
                if !canHost && me <= 0 { Empty("Register for this event first. Your number is your player number.") }
                else { content(p) }
            } else { Empty("The games of this event are finished.") }
        }
        .task(id: "\(asPlayer)-\(post.value?.posterUid ?? "")") { await load() }
        .onAppear { if !game.isEmpty { UIApplication.shared.isIdleTimerDisabled = true } }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @MainActor @ViewBuilder private func content(_ p: Post) -> some View {
        let play = Play305(id: id, host: canHost && !asPlayer, me: me, info: info, busy: busy, send: { send($0, $1) })
        let g = live.value ?? Games305()
        if canHost && me > 0 {
            HStack(spacing: fit(8)) {
                Pill(text: "Host", filled: !asPlayer, expand: true) { asPlayer = false }
                Pill(text: "Player", filled: asPlayer, expand: true) { asPlayer = true }
            }
        }
        if g.ladiesOnly && !game.isEmpty {
            HStack { TagChip("Ladies Only", bg: Color(argb: 0xFFFCE4EC), fg: Color(argb: 0xFF880E4F)); Spacer() }
        }
        if play.host && !game.isEmpty { CallMembers309(id: id, game: game) }
        switch game {
        case "lucky": LuckyGame305(play: play, l: g.lucky)
        case "tambola": TambolaGame305(play: play, t: g.tambola)
        case "quiz": QuizGame305(play: play, q: g.quiz, reload: { await load() })
        case "teams": TeamsGame305(play: play, teams: g.teams) { nav.go(.games(id, "score")) }
        case "score": ScoreGame305(play: play, s: g.score, teams: g.teams)
        default: list(p, play, g)
        }
    }

    @MainActor @ViewBuilder private func list(_ p: Post, _ play: Play305, _ g: Games305) -> some View {
        Stage305 {
            if g.ladiesOnly {
                Text("Ladies Only")
                    .font(.nt(size: 12, weight: .bold))
                    .foregroundColor(Color(argb: 0xFF7B1FA2))
                    .padding(.horizontal, fit(12)).padding(.vertical, fit(4))
                    .background(Capsule().fill(Color(argb: 0xFFFCE4EC)))
            }
            StageTitle305(p.title.trimmed)
            if play.host { StageText305("You are the host. Registered members get a notification when you start a game.") }
            else { StageText305("Your player number"); StageNumber305("#\(String(me))") }
        }
        if play.host {
            NtCard {
                SwitchRow(label: "Ladies Only", checked: g.ladiesOnly, sub: "Mark these event games as Ladies Only") { on in
                    play.send("setLadiesOnly", ["ladiesOnly": on])
                }
            }
        }
        RowList {
            ListRow("freebies", "Lucky draw", "Picks a winner from the registration numbers.") { nav.go(.games(id, "lucky")) }
            ListRow("tambola", "Tambola (Housie)", "A ticket on every phone. Numbers are called for you.") { nav.go(.games(id, "tambola")) }
            ListRow("dyk", "Live quiz", "Same question on all phones. A faster right answer gets more points.") { nav.go(.games(id, "quiz")) }
            ListRow("members", "Team maker", "Makes equal teams. Families stay together.") { nav.go(.games(id, "teams")) }
            ListRow("medal", "Scoreboard", "Points for tug of war, races and other games.", last: true) { nav.go(.games(id, "score")) }
        }
        Note("Only for fun. No money, no coins and no tickets to buy. The organiser gives the prizes.")
    }
}

// ------------------------------------------------------------------ shared parts
/// 3.0.9: the host tells the members that a game is about to start. Once in 10 minutes for each game.
private struct CallMembers309: View {
    let id: String
    let game: String
    @State private var busy = false
    var body: some View {
        SecondaryButton(busy ? "Calling members" : "Call members to join", enabled: !busy) {
            busy = true
            launch {
                let r = await GamesApi305.call(id, game)
                busy = false
                if let e = r.error { Toast.show(e) }
                else if r.sent < 0 { Toast.show("Members were called less than 10 minutes ago.") }
                else if r.sent == 0 { Toast.show("No registered member could be reached.") }
                else { Toast.show(r.sent == 1 ? "1 phone was notified." : "\(r.sent) phones were notified.") }
            }
        }
    }
}
private struct Stage305<Content: View>: View {
    var party = 0
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: fit(8)) { content() }
            .padding(.horizontal, Compact.card).padding(.vertical, fit(16)).frame(maxWidth: .infinity)
            .background(BrandGloss())
            .overlay { if party > 0 { Party305().id(party).allowsHitTesting(false).accessibilityHidden(true) } }
            .clipShape(RoundedRectangle(cornerRadius: Corner.card, style: .continuous))
    }
}
private struct StageTitle305: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.head(20)).foregroundColor(.white).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
}
private struct StageText305: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.nt(size: 14)).foregroundColor(stageInk305).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
}
private struct StageNumber305: View {
    let t: String
    init(_ t: String) { self.t = t }
    var body: some View { Text(t).font(.head(60)).monospacedDigit().foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.5) }
}

/// A few falling brand-colour pieces, once. Nothing with Reduce Motion.
private struct Party305: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var down = false
    @State private var bits: [[Double]] = (0..<28).map { _ in (0..<4).map { _ in Double.random(in: 0...1) } }
    var body: some View {
        GeometryReader { geo in
            if !still {
                ForEach(0..<bits.count, id: \.self) { i in
                    let b = bits[i]
                    RoundedRectangle(cornerRadius: 2).fill(teamColors305[i % 4]).frame(width: 8, height: 11)
                        .rotationEffect(.degrees(down ? 720 * (b[3] - 0.5) : 0))
                        .position(x: geo.size.width * b[0] + (down ? 40 * (b[3] - 0.5) : 0), y: down ? geo.size.height + 20 : -20)
                        .animation(.easeIn(duration: 1.3 + b[1]).delay(b[2] * 0.4), value: down)
                }
            }
        }
        .onAppear { down = true }
    }
}

private struct NumberRow305<Right: View>: View {
    let left: String
    let no: Int
    let play: Play305
    var hint: String? = nil
    @ViewBuilder var right: () -> Right
    var body: some View {
        HStack(spacing: fit(8)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(left).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink).fixedSize(horizontal: false, vertical: true)
                if let h = hint { Text(h).font(.nt(size: 12)).foregroundColor(.muted) }
            }
            Spacer(minLength: 4)
            if no > 0 {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(play.tag(no)).font(.head(16)).foregroundColor(!play.host && no == play.me ? .accentText : .brandText)
                    if let n = play.name(no) { Text(n).font(.nt(size: 12)).foregroundColor(.muted).lineLimit(1) }
                }
            }
            right()
        }
        .frame(minHeight: fit(56)).padding(.horizontal, Compact.card).padding(.vertical, fit(4))
    }
}
extension NumberRow305 where Right == EmptyView {
    init(left: String, no: Int, play: Play305, hint: String? = nil) { self.init(left: left, no: no, play: play, hint: hint) { EmptyView() } }
}

private struct Choice305: View {
    let items: [Int]
    @Binding var value: Int
    var body: some View { HStack(spacing: fit(8)) { ForEach(items, id: \.self) { k in Pill(text: "\(k)", filled: value == k, expand: true) { value = k } } } }
}

// ------------------------------------------------------------------ Lucky draw
private struct LuckyGame305: View {
    let play: Play305
    let l: Lucky305?
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var shown: Int64
    @State private var rolling = ""
    @State private var party = 0
    @State private var prize: String
    @State private var onlyHere = true
    @State private var confirmSpec: ConfirmSpec? = nil

    init(play: Play305, l: Lucky305?) {
        self.play = play; self.l = l
        _shown = State(initialValue: l?.at ?? 0)   // a draw that comes while the page is open rolls first, then shows the winner
        _prize = State(initialValue: GameRules305.nextPrize(l?.won.count ?? 0))
    }
    private var won: [Lucky305.Win] { l?.won ?? [] }
    private var at: Int64 { l?.at ?? 0 }
    private var roll: Bool { at != shown && !won.isEmpty }
    private var win: Bool { !play.host && !roll && won.last?.no == play.me }

    @MainActor private func reveal() async {
        if at == shown { return }
        let now = at
        if let last = won.last {
            if !still {
                for i in 0...26 {
                    rolling = "#" + String(1000 + Int.random(in: 0..<max(l?.all ?? 1, 10)))
                    try? await Task.sleep(nanoseconds: UInt64(45 + Double(i * i) * 0.42) * 1_000_000)
                    if Task.isCancelled { return }
                }
            }
            if play.host || last.no == play.me { party += 1 }
        }
        shown = now
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Stage305(party: party) {
                StageTitle305(won.last.map { win ? "You won the \($0.prize)" : $0.prize } ?? "Lucky draw")
                StageNumber305(roll ? (rolling.isEmpty ? "#····" : rolling) : won.last.map { "#\(String($0.no))" } ?? "#····")
                StageText305(line)
            }
            if play.host { hostCard }
            else {
                NtCard { HStack { Text("Your number").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink); Spacer(); Text("#\(String(play.me))").font(.head(24)).foregroundColor(.brandText) } }
            }
            winners
        }
        .task(id: at) { await reveal() }
        .onChange(of: won.count) { n in prize = GameRules305.nextPrize(n) }
        .confirm($confirmSpec)
    }

    private var line: String {
        guard let last = won.last else { return play.host ? "Type the prize and tap Draw a winner." : "The host will draw soon. Keep your number ready." }
        if roll { return "Picking a number" }
        if play.host { return play.name(last.no) ?? "" }
        return win ? "Go to the organiser and show your number." : "Is this your number? Go to the organiser."
    }

    @MainActor private var hostCard: some View {
        NtCard {
            Field("Prize", Binding(get: { prize }, set: { prize = String($0.prefix(40)) }))
            SwitchRow(label: "Only checked-in members", checked: onlyHere, sub: play.info.map { "\($0.here) of \($0.total) registrations have checked in" }) { onlyHere = $0 }
            PrimaryButton("Draw a winner", enabled: !roll, busy: play.busy) { play.send("draw", ["prize": prize.trimmed, "here": onlyHere, "seen": won.count]) }
            if let last = won.last, !roll {
                SecondaryButton("#\(String(last.no)) is not here, draw again", enabled: !play.busy) { play.send("draw", ["again": true, "here": onlyHere, "seen": won.count]) }
            }
        }
    }

    @MainActor @ViewBuilder private var winners: some View {
        let list = Array((roll ? Array(won.dropLast()) : won).reversed())
        if !list.isEmpty {
            SectionHead("Winners")
            RowList { ForEach(list.indices, id: \.self) { i in NumberRow305(left: list[i].prize, no: list[i].no, play: play) } }
        }
        Note(((l?.can ?? 0) > 0 && (l?.can ?? 0) < (l?.all ?? 0) ? "Only checked-in numbers can win. " : "") + "A number can win one time.")
        if play.host && !won.isEmpty && !roll {
            SecondaryButton("Clear and start again") {
                confirmSpec = ConfirmSpec(title: "Clear all winners?", text: "The list of winners is removed for everyone.", confirm: "Clear") { launch { play.send("drawClear", [:]) } }
            }
        }
    }
}

// ------------------------------------------------------------------ Tambola
@MainActor private final class Voice305: ObservableObject {
    private let s = AVSpeechSynthesizer()
    func say(_ t: String) {
        s.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = 0.45
        s.speak(u)
    }
    func stop() { s.stopSpeaking(at: .immediate) }
}

private struct TambolaGame305: View {
    let play: Play305
    let t: Tambola305?
    @StateObject private var voice = Voice305()
    @State private var auto = true
    @State private var secs = 6
    @State private var aloud = true
    @State private var party = 0
    @State private var confirmSpec: ConfirmSpec? = nil

    /// The host's phone calls the next number; the server makes sure no number is called twice.
    @MainActor private func callNext() async {
        guard play.host, auto, let t = t, t.on else { return }
        try? await Task.sleep(nanoseconds: UInt64(t.nums.isEmpty ? 1_500 : secs * 1_000) * 1_000_000)
        while !Task.isCancelled {
            if await GamesApi305.send(play.id, "tamCall", ["g": t.g, "n": t.nums.count]) == nil { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
        }
    }
    private var turn: String { t.map { "\($0.g)_\($0.nums.count)_\($0.on)_\(auto)_\(secs)_\(play.host)" } ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if let t = t { game(t) }
            else {
                Stage305 {
                    StageTitle305(play.host ? "Ready to start" : "The host will start soon")
                    StageText305(play.host ? "Every registered member gets a different ticket." : "Your ticket shows here when the game starts.")
                }
                if play.host { PrimaryButton("Start the game", busy: play.busy) { play.send("tamStart", [:]) } }
            }
        }
        .task(id: turn) { await callNext() }
        .onChange(of: t?.nums ?? []) { n in if play.host && aloud, let x = n.last { voice.say(GameRules305.spoken(x)) } }
        .onChange(of: t?.wins ?? [:]) { [old = t?.wins ?? [:]] now in
            for pz in GameRules305.prizes { if let w = now[pz.id], old[pz.id] == nil { Toast.show("\(pz.title): \(play.tag(w))"); if play.host || w == play.me { party += 1 } } }
        }
        .onDisappear { voice.stop() }
        .confirm($confirmSpec)
    }

    @MainActor @ViewBuilder private func game(_ t: Tambola305) -> some View {
        Stage305(party: party) { if t.on { called(t) } else { over(t) } }
        if play.host { hostTools(t) } else { Ticket305(play: play, t: t).id(t.g) }
        SectionHead("Prizes")
        RowList { ForEach(GameRules305.prizes) { pz in prizeRow(t, pz) } }
        if play.host && t.on {
            SecondaryButton("End this game") {
                confirmSpec = ConfirmSpec(title: "End this game?", text: "Prizes that nobody has claimed stay open.", confirm: "End") { launch { play.send("tamEnd", ["g": t.g]) } }
            }
        }
    }

    @ViewBuilder private func over(_ t: Tambola305) -> some View {
        let full = t.wins["f"]
        StageTitle305("Game over")
        StageNumber305(full.map { play.tag($0) } ?? "\(t.nums.count)")
        StageText305(full == nil ? "Numbers called" : full == play.me && !play.host ? "You have the full house." : ["Full house winner", play.name(full ?? 0)].compactMap { $0 }.joined(separator: ": "))
    }

    @ViewBuilder private func called(_ t: Tambola305) -> some View {
        StageText305(t.nums.isEmpty ? "Get ready" : "Number \(t.nums.count) of 90")
        Text(t.nums.last.map { "\($0)" } ?? "").font(.head(44)).monospacedDigit().foregroundColor(.indigo)
            .frame(width: fit(104), height: fit(104)).background(Circle().fill(yellow305))
            .accessibilityLabel(t.nums.last.map { "Number \($0)" } ?? "Waiting").accessibilityAddTraits(.updatesFrequently)
        HStack(spacing: fit(4)) {
            ForEach(Array(t.nums.dropLast().suffix(6).reversed()), id: \.self) { n in
                Text("\(n)").font(.head(14)).foregroundColor(.white).frame(minWidth: fit(38), minHeight: fit(28)).background(Capsule().fill(Color.white.opacity(0.16)))
            }
        }.frame(minHeight: fit(32))
    }

    @MainActor @ViewBuilder private func hostTools(_ t: Tambola305) -> some View {
        if !t.on { PrimaryButton("New game", busy: play.busy) { play.send("tamStart", [:]) } }
        else {
            HStack(spacing: fit(8)) {
                PrimaryButton(auto ? "Pause" : "Auto call") { auto.toggle() }
                SecondaryButton("Call next", enabled: !play.busy) { play.send("tamCall", ["g": t.g, "n": t.nums.count]) }
            }
            NtCard {
                Heading("Seconds between numbers")
                Choice305(items: [4, 6, 8, 10], value: $secs)
                SwitchRow(label: "Say the numbers aloud", checked: aloud) { aloud = $0; if !$0 { voice.stop() } }
            }
        }
        NtCard {
            Heading("Called numbers")
            let done = Set(t.nums)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 10), spacing: 4) {
                ForEach(1...90, id: \.self) { x in
                    let now = x == t.nums.last
                    Text("\(x)").font(.nt(size: 12, weight: .semibold)).foregroundColor(now ? .indigo : done.contains(x) ? .white : .muted)
                        .frame(maxWidth: .infinity, minHeight: fit(30))
                        .background(RoundedRectangle(cornerRadius: 8).fill(now ? yellow305 : done.contains(x) ? Color.violet : Color.soft))
                }
            }
        }
    }

    @MainActor private func prizeRow(_ t: Tambola305, _ pz: GameRules305.Prize) -> some View {
        let w = t.wins[pz.id] ?? 0
        return NumberRow305(left: pz.title, no: w, play: play, hint: pz.hint) {
            if w == 0 {
                if !play.host && t.on { Pill(text: "Claim", filled: true, enabled: !play.busy) { claim(t, pz.id) } }
                else { Text(t.on ? "Open" : "No winner").font(.nt(size: 14)).foregroundColor(.muted) }
            }
        }
    }
    @MainActor private func claim(_ t: Tambola305, _ k: String) {
        guard let ticket = MyGames305.tickets[t.g] else { Toast.show("Your ticket is still loading"); return }
        let marks = MyGames305.marks[t.g] ?? []
        let miss = GameRules305.need(ticket, k) { marks.contains($0) }
        if miss > 0 { Toast.show("Not yet. Mark \(miss) more \(miss == 1 ? "number" : "numbers").") } else { play.send("claim", ["g": t.g, "k": k]) }
    }
}

private struct Ticket305: View {
    let play: Play305
    let t: Tambola305
    @State private var ticket: [Int]? = nil
    @State private var marks: Set<Int> = []
    @State private var failed = false

    @MainActor private func load() async {
        ticket = MyGames305.tickets[t.g]; marks = MyGames305.marks[t.g] ?? []
        if ticket != nil || !t.on { return }
        failed = false
        if let r = await GamesApi305.ticket(play.id), r.g == t.g, r.t.count == 27 { MyGames305.tickets[t.g] = r.t; ticket = r.t } else { failed = true }
    }
    @MainActor private func tap(_ x: Int) {
        if !t.nums.contains(x) { Toast.show("\(x) is not called yet"); return }
        if marks.contains(x) { marks.remove(x) } else { marks.insert(x) }
        MyGames305.marks[t.g] = marks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            if let k = ticket {
                VStack(spacing: 4) {
                    HStack { Text("Your ticket"); Spacer(); Text("#\(String(play.me))") }.font(.nt(size: 14, weight: .bold)).foregroundColor(.indigo).padding(.horizontal, 4)
                    ForEach(0..<3, id: \.self) { r in
                        HStack(spacing: 4) { ForEach(0..<9, id: \.self) { c in cell(k[r * 9 + c]) } }
                    }
                }
                .padding(fit(8)).background(RoundedRectangle(cornerRadius: fit(16), style: .continuous).fill(yellow305))
                if t.on { Note("Tap a number on your ticket after it is called.") }
            } else if failed {
                Note("Your ticket could not be loaded.")
                SecondaryButton("Get my ticket") { launch { await load() } }
            } else if t.on { ProgressView().tint(.accentText) }
        }
        .task { await load() }
    }

    @MainActor @ViewBuilder private func cell(_ x: Int) -> some View {
        let on = marks.contains(x)
        if x == 0 { RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.4)).frame(maxWidth: .infinity).frame(height: fit(46)).accessibilityHidden(true) }
        else {
            Button { tap(x) } label: {
                Text("\(x)").font(.head(16)).foregroundColor(on ? .white : .indigo).lineLimit(1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).frame(height: fit(46)).background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.indigo : Color.white))
            }.buttonStyle(.plain).disabled(!t.on).accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

// ------------------------------------------------------------------ Live quiz
private struct QuizGame305: View {
    let play: Play305
    let q: Quiz305?
    let reload: @MainActor () async -> Void
    @State private var opened: String
    @State private var adding = false
    @State private var again = false

    init(play: Play305, q: Quiz305?, reload: @escaping @MainActor () async -> Void) {
        self.play = play; self.q = q; self.reload = reload
        _opened = State(initialValue: q?.key ?? "")   // the question that was already running when the page was opened
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if let q = q, !(play.host && again && q.step == "end") {
                if q.step == "end" { finished(q) }
                else { Asking305(play: play, q: q, justOpened: q.key == opened).id(q.key) }
            } else { waiting }
        }
        .sheet(isPresented: $adding) { QuestionSheet305(play: play, old: play.info?.questions ?? [], reload: reload) }
    }

    @MainActor @ViewBuilder private var waiting: some View {
        let qs = play.info?.questions ?? []
        Stage305 {
            StageTitle305(!play.host ? "The quiz will start soon" : play.info == nil ? "Loading the questions" : "\(qs.count) \(qs.count == 1 ? "question" : "questions") ready")
            StageText305(play.host ? "Members answer on their own phones." : "You are player #\(String(play.me)). Answer fast.")
        }
        if play.host {
            PrimaryButton("Start the quiz", enabled: !qs.isEmpty, busy: play.busy) { again = false; play.send("quizStart", [:]) }
            if !qs.isEmpty {
                SectionHead("Questions")
                RowList { ForEach(qs.indices, id: \.self) { i in questionRow(qs, i) } }
            }
            SecondaryButton("Add my own question", enabled: play.info != nil) { adding = true }
        }
    }
    @MainActor private func questionRow(_ qs: [Question305], _ i: Int) -> some View {
        NumberRow305(left: qs[i].q, no: 0, play: play, hint: "Answer: " + (qs[i].o.indices.contains(qs[i].a) ? qs[i].o[qs[i].a] : "")) {
            if qs.count > 1 {
                Button {
                    var rest = qs
                    rest.remove(at: i)
                    launch { if let e = await GamesApi305.saveQuestions(play.id, rest) { Toast.show(e) } else { await reload() } }
                } label: { Text("Remove").font(.nt(size: 14, weight: .semibold)).foregroundColor(.accentText).frame(minHeight: fit(44)) }.buttonStyle(.plain)
            }
        }
    }
    @MainActor @ViewBuilder private func finished(_ q: Quiz305) -> some View {
        let top = q.points.first
        Stage305(party: top != nil && (play.host || top?.no == play.me) ? 1 : 0) {
            StageTitle305("Quiz finished")
            StageText305(top == nil ? "Nobody answered" : "Winner")
            if let w = top { StageNumber305(play.tag(w.no)); if let n = play.name(w.no) { StageText305(n) } }
        }
        Leaders305(play: play, points: q.points)
        if play.host { PrimaryButton("New quiz") { again = true } }
    }
}

/// One question. A new question is a new view, so the time and the choice start fresh.
private struct Asking305: View {
    let play: Play305
    let q: Quiz305
    let justOpened: Bool
    @State private var mine: Int? = nil
    @State private var left = 1.0
    @State private var start: Int64 = 0
    @State private var count: Int? = nil
    private var asking: Bool { q.step == "ask" }

    @MainActor private func clock() async {
        if start == 0 {
            mine = MyGames305.answers[q.key]
            let now = nowMs()
            start = now - GameRules305.gone(startedAt: q.startedAt, total: q.total, now: now, justOpened: justOpened)
        }
        while asking && left > 0 && !Task.isCancelled {
            left = max(0, 1 - Double(nowMs() - start) / Double(q.total))
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        // the host's phone shows the answer when the time is over; late answers still arrive for a moment
        guard asking, play.host, !Task.isCancelled else { return }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        while !Task.isCancelled {
            if await GamesApi305.send(play.id, "quizShow", ["g": q.g, "i": q.i]) == nil { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
        }
    }
    @MainActor private func counting() async {
        while asking && play.host && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if Task.isCancelled { return }
            if let n = await GamesApi305.answered(play.id, q.g, q.i) { count = n }
        }
    }
    @MainActor private func choose(_ i: Int) {
        let key = q.key
        mine = i; MyGames305.answers[key] = i
        launch { if let e = await GamesApi305.send(play.id, "answer", ["g": q.g, "i": q.i, "c": i]) { MyGames305.answers[key] = nil; mine = nil; Toast.show(e) } }
    }
    private var result: String {
        if play.host { return "\(q.counts.indices.contains(q.right) ? q.counts[q.right] : 0) of \(q.counts.reduce(0, +)) got it right" }
        return mine == nil ? "Time is up" : mine == q.right ? "Right answer" : "Not right this time"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Stage305 {
                StageText305("Question \(q.i + 1) of \(q.of)")
                StageTitle305(q.q)
                if asking {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) { Capsule().fill(Color.white.opacity(0.2)); Capsule().fill(yellow305).frame(width: geo.size.width * left) }
                    }.frame(height: fit(8)).accessibilityHidden(true)
                    if play.host { StageText305(count.map { "\($0) answered" } ?? "Waiting for answers") }
                } else { StageText305(result) }
            }
            ForEach(q.o.indices, id: \.self) { i in answer(i) }
            tools
            if !asking { Leaders305(play: play, points: q.points) }
        }
        .task(id: q.step) { await clock() }
        .task(id: q.step + "n") { await counting() }
    }

    @MainActor @ViewBuilder private var tools: some View {
        if play.host {
            if asking { SecondaryButton("Show the answer now", enabled: !play.busy) { play.send("quizShow", ["g": q.g, "i": q.i]) } }
            else { PrimaryButton(q.i + 1 < q.of ? "Next question" : "Show the winner", busy: play.busy) { play.send("quizNext", ["g": q.g, "i": q.i]) } }
        } else if asking && mine != nil { Note("Answer sent. Wait for the others.") }
    }

    @MainActor private func answer(_ i: Int) -> some View {
        let ok = !asking && i == q.right, bad = !asking && !play.host && i == mine && i != q.right, chosen = asking && i == mine
        let ink: Color = ok ? greenInk305 : bad ? Color(argb: 0xFF8E1919) : .ink
        let fill: Color = ok ? Color(argb: 0xFFE8F7EE) : bad ? Color(argb: 0xFFFBE3E3) : chosen ? .lavenderChip : .cardBg
        let edge: Color = ok ? Color(argb: 0xFF2A9458) : bad ? .urgentRed : chosen ? .accentText : .line
        let sum = max(q.counts.reduce(0, +), 1), n = q.counts.indices.contains(i) ? q.counts[i] : 0
        let shape = RoundedRectangle(cornerRadius: fit(16), style: .continuous)
        return Button { choose(i) } label: {
            HStack(spacing: fit(8)) {
                Text(q.o[i]).font(.nt(size: 16, weight: .semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if ok { Image(systemName: "checkmark").font(.system(size: fit(16), weight: .bold)).accessibilityLabel("Right answer") }
                if !asking { Text("\(n * 100 / sum)%").font(.nt(size: 14, weight: .bold)) }
            }
            .foregroundColor(ink).padding(.horizontal, Compact.card).padding(.vertical, fit(8)).frame(maxWidth: .infinity, minHeight: fit(56))
            .background(shape.fill(fill)).overlay(shape.strokeBorder(edge, lineWidth: ok || bad || chosen ? 2 : 1)).contentShape(shape)
        }
        .buttonStyle(.plain).disabled(!asking || play.host || mine != nil || left <= 0).accessibilityAddTraits(i == mine ? .isSelected : [])
    }
}

private struct Leaders305: View {
    let play: Play305
    let points: [Points305]
    var body: some View {
        let mine = points.firstIndex { $0.no == play.me } ?? -1
        let rows = Array(points.indices.prefix(5)) + (!play.host && mine > 4 ? [mine] : [])
        if !rows.isEmpty {
            SectionHead("Leaderboard")
            RowList {
                ForEach(rows, id: \.self) { i in
                    NumberRow305(left: "\(i + 1).  \(play.tag(points[i].no))", no: 0, play: play, hint: play.name(points[i].no)) { Text(String(points[i].p)).font(.head(16)).foregroundColor(.brandText) }
                }
            }
        }
    }
}

private struct QuestionSheet305: View {
    let play: Play305
    let old: [Question305]
    let reload: @MainActor () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var o = ["", "", "", ""]
    @State private var right = 0
    @State private var busy = false
    @State private var err: String? = nil

    @MainActor private func save() {
        err = GameRules305.questionError(q, o) ?? (old.count >= 30 ? "You can have up to 30 questions" : nil)
        guard err == nil else { return }
        busy = true
        launch {
            err = await GamesApi305.saveQuestions(play.id, old + [Question305(q: q.trimmed, o: o.map { $0.trimmed }, a: right)])
            busy = false
            if err == nil { dismiss(); Toast.show("Question added"); await reload() }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Compact.gap) {
                Text("Add my own question").font(.head(20)).foregroundColor(.brandText)
                Field("Question", Binding(get: { q }, set: { q = String($0.prefix(100)); err = nil }))
                ForEach(0..<4, id: \.self) { i in
                    HStack(alignment: .bottom, spacing: fit(8)) {
                        Field("Answer \(i + 1)", Binding(get: { o[i] }, set: { o[i] = String($0.prefix(40)); err = nil }))
                        Button { right = i } label: {
                            Image(systemName: right == i ? "checkmark.circle.fill" : "circle").font(.system(size: fit(24))).foregroundColor(right == i ? .brandText : .muted).frame(width: fit(48), height: fit(48))
                        }.buttonStyle(.plain).accessibilityLabel("Answer \(i + 1) is right").accessibilityAddTraits(right == i ? .isSelected : [])
                    }
                }
                Note("Tap the circle beside the right answer.")
                if let e = err { Text(e).font(.nt(size: 14)).foregroundColor(.urgentRed) }
                PrimaryButton("Add question", busy: busy) { save() }
                Button { dismiss() } label: { Text("Close").font(.nt(size: 15, weight: .semibold)).foregroundColor(.accentText).frame(maxWidth: .infinity, minHeight: fit(44)) }
            }
            .padding(.horizontal, Compact.card).padding(.vertical, fit(24))
        }
        .background(Color.cardBg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}

// ------------------------------------------------------------------ Team maker and scoreboard
private struct TeamBox305<Content: View>: View {
    let k: Int
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) { content() }
            .foregroundColor(.indigo).padding(Compact.card).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: fit(16), style: .continuous).fill(teamColor305(k)))
    }
}

private struct TeamsGame305: View {
    let play: Play305
    let teams: [Team305]
    let onScore: () -> Void
    @State private var n = 4
    @State private var onlyHere = true

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            if play.host { tools }
            else if let m = teams.first(where: { play.me > 0 && $0.ids.contains(play.me) }) {
                TeamBox305(k: m.k) {
                    Text("You are in the").font(.nt(size: 14))
                    Text(GameRules305.teamName(m.k)).font(.head(32))
                    Text("Stand with your team, \(m.people) people").font(.nt(size: 14))
                }
            } else {
                Stage305 {
                    StageTitle305(teams.isEmpty ? "The host will make the teams" : "You are not in a team yet")
                    StageText305(teams.isEmpty ? "You will see your team here." : "Ask the organiser to check you in and mix the teams again.")
                }
            }
            ForEach(teams) { t in team(t) }
            if play.host && !teams.isEmpty {
                SecondaryButton("Use these teams in the scoreboard") {
                    launch { if let e = await GamesApi305.send(play.id, "scoreNew", ["useTeams": true]) { Toast.show(e) } else { onScore() } }
                }
            }
        }
    }
    @MainActor private var tools: some View {
        NtCard {
            Heading("How many teams?")
            Choice305(items: [2, 3, 4], value: $n)
            SwitchRow(label: "Only checked-in members", checked: onlyHere, sub: play.info.map { "\($0.here) of \($0.total) registrations have checked in" }) { onlyHere = $0 }
            PrimaryButton(teams.isEmpty ? "Make teams" : "Mix again", busy: play.busy) { play.send("teams", ["n": n, "here": onlyHere]) }
            Note("One registration stays in one team, so families are together.")
        }
    }
    private func team(_ t: Team305) -> some View {
        TeamBox305(k: t.k) {
            HStack { Text(GameRules305.teamName(t.k)).font(.head(17)); Spacer(); Text("\(t.people) people").font(.nt(size: 14)) }
            FlowLayout {
                ForEach(t.ids, id: \.self) { no in
                    let me = !play.host && no == play.me
                    Text(play.tag(no)).font(.nt(size: 14, weight: .semibold)).foregroundColor(me ? .white : .indigo).padding(.horizontal, fit(8)).padding(.vertical, fit(4))
                        .background(RoundedRectangle(cornerRadius: 8).fill(me ? Color.indigo : Color.white.opacity(0.7)))
                }
            }
        }
    }
}

private struct ScoreGame305: View {
    let play: Play305
    let s: Score305?
    let teams: [Team305]
    @State private var game = GameRules305.teamGames[0]
    @State private var n = 4
    @State private var fresh = false

    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) { if let s = s, !(play.host && fresh) { board(s) } else { empty } }
    }

    @MainActor @ViewBuilder private var empty: some View {
        Stage305 {
            StageTitle305(play.host ? "New scoreboard" : "No scores yet")
            StageText305(play.host ? "Use the teams from Team maker, or choose how many teams." : "Points show here when the host gives them.")
        }
        if play.host {
            if !teams.isEmpty { PrimaryButton("Use the \(teams.count) teams from Team maker", busy: play.busy) { fresh = false; play.send("scoreNew", ["useTeams": true]) } }
            NtCard {
                Heading("How many teams?")
                Choice305(items: [2, 3, 4], value: $n)
                SecondaryButton("Start the scoreboard", enabled: !play.busy) { fresh = false; play.send("scoreNew", ["n": n]) }
            }
        }
    }

    @MainActor @ViewBuilder private func board(_ s: Score305) -> some View {
        let best = s.teams.map(\.s).max() ?? 0
        let win = s.teams.filter { $0.s == best }.map { GameRules305.teamName($0.k) }
        if s.end {
            Stage305(party: 1) {
                StageText305(win.count > 1 ? "Shared first place" : "Winner")
                Text(win.joined(separator: " and ")).font(.head(30)).foregroundColor(.white).multilineTextAlignment(.center)
                StageText305("\(best) points")
            }
        } else if play.host { Dropdown(label: "Game now", value: game, options: GameRules305.teamGames) { game = $0 } }
        ForEach(play.host ? s.teams : s.teams.sorted { $0.s != $1.s ? $0.s > $1.s : $0.k < $1.k }) { x in row(x, keys: play.host && !s.end) }
        if play.host {
            if s.end { PrimaryButton("New scoreboard") { fresh = true } }
            else { PrimaryButton("Show the winner", enabled: best > 0, busy: play.busy) { play.send("scoreEnd", [:]) } }
        }
        if !s.log.isEmpty { history(s) } else if play.host { Note("Each tap gives or takes 10 points.") }
    }

    @MainActor private func row(_ x: Score305.Row, keys: Bool) -> some View {
        let name = GameRules305.teamName(x.k)
        return HStack(spacing: fit(8)) {
            Text(name).font(.head(16)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            if keys { key("minus", "Take 10 points from \(name)", x.s >= 10) { play.send("scoreAdd", ["k": x.k, "d": -10, "game": game]) } }
            Text(String(x.s)).font(.head(30)).monospacedDigit().frame(minWidth: fit(56), alignment: .trailing).accessibilityLabel("\(name) \(x.s) points")
            if keys { key("plus", "Give 10 points to \(name)", true) { play.send("scoreAdd", ["k": x.k, "d": 10, "game": game]) } }
        }
        .foregroundColor(.indigo).padding(.horizontal, Compact.card).padding(.vertical, fit(8)).frame(minHeight: fit(64))
        .background(RoundedRectangle(cornerRadius: fit(16), style: .continuous).fill(teamColor305(x.k)))
    }
    @MainActor private func key(_ icon: String, _ label: String, _ can: Bool, _ act: @escaping () -> Void) -> some View {
        let on = can && !play.busy
        return Button(action: act) {
            Image(systemName: icon).font(.system(size: fit(18), weight: .bold)).frame(width: fit(48), height: fit(48)).background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.white.opacity(on ? 1 : 0.4)))
        }.buttonStyle(.plain).disabled(!on).accessibilityLabel(label)
    }
    @MainActor @ViewBuilder private func history(_ s: Score305) -> some View {
        let list = Array(s.log.suffix(6).reversed())
        SectionHead("Points given")
        RowList {
            ForEach(list.indices, id: \.self) { i in
                NumberRow305(left: list[i].game, no: 0, play: play) { Text("\(GameRules305.teamName(list[i].k)) \(list[i].d > 0 ? "+" : "−")10").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText) }
            }
        }
    }
}
