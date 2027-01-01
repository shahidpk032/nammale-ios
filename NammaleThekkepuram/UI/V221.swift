import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// =====================================================================================
// 2.2.1 (2.2.2: 1st badge), emoji reactions, History of Thekkepuram, smart alerts inbox, still-available,
// occasion + fuel popups, spam guard (admins), house matcher, Indigo vector tile icons. Locked UI: existing components only.
// =====================================================================================
enum FirstMember {
    static let uid = "X4GCL7wU3pWBYIBwkL0M5qCimNf1"   // Mohamed Shahid's member account (ironaxis2026@gmail.com)
    static func isFirst(_ u: String?) -> Bool { u == uid }
}

struct FirstPill: View {
    var size: CGFloat = 11
    var body: some View {
        Text("🥇 1st").font(.nt(size: size, weight: .bold)).foregroundColor(.white)
            .padding(.horizontal, fit(8)).padding(.vertical, 1).background(Capsule().fill(Color.indigo)).padding(.leading, fit(6))
    }
}

struct FirstAchievementRow: View {
    var body: some View {
        HStack(spacing: Compact.gap) {
            Text("🥇").font(.nt(size: 16)).frame(width: fit(36), height: fit(36)).background(Circle().fill(Color(argb: 0xFFFDD95E)))
            VStack(alignment: .leading, spacing: 2) {
                Text("1st").font(.nt(size: 15, weight: .bold)).foregroundColor(.brandText)
                Text("First member of NAMMALE THEKKEPURAM").font(.nt(size: 12)).foregroundColor(.muted)
            }
        }
    }
}

/// #10 Indigo vector icons (SF Symbols) inside the same pastel tile circles.
func tileSymbol(_ route: String) -> String {
    switch route {
    case "more_tiles": return "square.grid.2x2.fill"   // 2.9.6
    case "supermarket": return "cart.fill"   // 2.7.0 #109
    // 2.8.0 group tiles and Sports
    case "group/funfit": return "figure.walk"
    case "group/ourthekkepuram": return "book.closed"
    case "group/market": return "bag.fill"
    case "group/helpvol": return "hand.raised.fill"
    case "group/roomsrides": return "bed.double.fill"
    case "sports": return "tennisball.fill"
    case "cat/help": return "hand.raised.fill"
    case "cat/blood": return "drop.fill"
    case "cat/rooms": return "bed.double.fill"
    case "cat/jobs": return "briefcase.fill"
    case "cat/businesses": return "tag.fill"
    case "biz": return "storefront.fill"
    case "cat/events": return "calendar"
    case "cat/demise": return "moon.stars.fill"
    case "funtime": return "gamecontroller.fill"
    case "cat/classifieds": return "megaphone"   // 16 Dec: Classifieds icon changed from cart (owner request)
    case "cat/news": return "newspaper.fill"
    case "tab:emergency": return "cross.case.fill"
    case "cat/innovation": return "lightbulb.fill"
    case "know/quran": return "book.closed"   // 2.8.7 Knowledge tiles
    case "know/hadith": return "book"
    case "know/tips": return "lightbulb.fill"
    case "know/dyk": return "questionmark"
    case "cat/hajj": return "moon.fill"   // 2.8.5 Hajj & Umrah companions
    case "cat/carry": return "suitcase.rolling.fill"   // 2.8.5 Carry for me
    case "cat/gems": return "diamond.fill"   // 2.8.7 Hidden Gems
    case "ladies": return "person.fill"
    case "school": return "graduationcap.fill"
    case "flights": return "airplane"
    case "carpool": return "car.fill"
    case "volunteer": return "hands.clap.fill"
    case "govt": return "building.columns.fill"
    case "walkers": return "figure.walk"
    case "history": return "book.closed"
    case "relatives": return "person.3"   // 2.9.5
    case "zakat": return "function"   // 2.9.5
    case "dua": return "book"   // 2.5.0 #92
    case "podcast": return "mic"   // 2.5.0 #93
    case "uaeguide": return "safari.fill"   // 2.8.6 New to the UAE
    case "cat/member_picks": return "hand.thumbsup.fill"   // 2.9.4 Member Picks
    case "cat/senior_travel": return "airplane"   // 2.9.4 Senior Travel
    case "where2live": return "mappin.and.ellipse"   // 2.9.4 Where to Live UAE
    case "tools": return "wrench.and.screwdriver.fill"   // 2.8.3 Fun & Fitness tiles moved from More
    case "match": return "person.2"
    default: return "star.fill"
    }
}

// ---------------- #7 / 2.2.2 #36 emoji reactions ----------------
@MainActor
enum Reactions {
    static func mine(_ postId: String) -> String { UserDefaults.standard.string(forKey: "rx_" + postId) ?? "" }
    static func set(_ p: Post, _ key: String?) async throws {
        guard let uid = Graph.uid else { return }
        let old: String? = mine(p.id).isEmpty ? nil : mine(p.id)
        if old == key { return }
        let post = Graph.db.collection("posts").document(p.id)
        let b = Graph.db.batch()
        var inc: [AnyHashable: Any] = [:]
        if let o = old { inc[FieldPath(["reactions", o])] = FieldValue.increment(Int64(-1)) }
        if let k = key { inc[FieldPath(["reactions", k])] = FieldValue.increment(Int64(1)) }
        if let k = key { b.setData(["e": k, "at": FieldValue.serverTimestamp()], forDocument: post.collection("reactions").document(uid)) }
        else { b.deleteDocument(post.collection("reactions").document(uid)) }
        b.updateData(inc, forDocument: post)
        try await b.commit()
        UserDefaults.standard.set(key ?? "", forKey: "rx_" + p.id)
    }
}

/// WhatsApp-style counts. Tap = 👍 (or remove yours); long-press or ☺︎+ = horizontal quick bar; + = full emoji picker.
struct ReactionBar: View {
    let p: Post
    @State private var mine = ""
    @State private var local: [String: Int] = [:]
    @State private var loaded = false
    @State private var bar = false
    @State private var picker = false
    private func apply(_ k: String?) {
        var m = local
        if !mine.isEmpty { m[mine] = max(0, (m[mine] ?? 1) - 1) }
        if let k = k { m[k] = (m[k] ?? 0) + 1 }
        local = m; mine = k ?? ""
        let post = p
        launch { try? await Reactions.set(post, k) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            if bar {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(QUICK_RX, id: \.self) { e in
                            let k = rxKey(e)
                            Text(e).font(.nt(size: 24)).frame(width: fit(38), height: fit(38))
                                .background(Circle().fill(mine == k ? Color.lavenderChip : Color.clear))
                                .onTapGesture { bar = false; apply(mine == k ? nil : k) }
                        }
                        Image(systemName: "plus").font(.system(size: fit(15), weight: .bold)).foregroundColor(.brandText)
                            .frame(width: fit(36), height: fit(36)).background(Circle().fill(Color.lavenderChip))
                            .onTapGesture { bar = false; picker = true }
                    }
                    .padding(.horizontal, fit(6)).padding(.vertical, fit(3))
                }
                .background(Capsule().fill(Color.white).shadow(color: Color.black.opacity(0.12), radius: 6, y: 2))
            }
            HStack(spacing: fit(6)) {
                let myEmoji: String? = mine.isEmpty ? nil : rxEmoji(mine)
                // Build 78: the emoji and "React" / "Reacted" always stay on one line (never stacked or broken mid-word)
                Text(myEmoji != nil ? "\(myEmoji!) Reacted" : "👍 React").font(.nt(size: 12, weight: .semibold))
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .foregroundColor(myEmoji != nil ? .brandText : .muted)
                    .padding(.horizontal, fit(8)).padding(.vertical, 2)
                    .background(Capsule().fill(myEmoji != nil ? Color.lavenderChip : Color.clear))
                    .onTapGesture { apply(mine.isEmpty ? "like" : nil) }
                    .onLongPressGesture { bar.toggle() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: fit(6)) {
                        ForEach(local.filter { $0.value > 0 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map { $0.key }, id: \.self) { k in
                            Text("\(rxEmoji(k)) \(local[k] ?? 0)").font(.nt(size: 12)).foregroundColor(.brandText)
                                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, fit(7)).padding(.vertical, 2).background(Capsule().fill(Color.lavenderChip))
                                .onTapGesture { apply(mine == k ? nil : k) }
                        }
                    }
                }
                Text("☺︎+").font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, fit(8)).padding(.vertical, 2).background(Capsule().fill(Color.lavenderChip))
                    .onTapGesture { bar.toggle() }
            }
        }
        .sheet(isPresented: $picker) { EmojiPickerSheet { e in picker = false; apply(rxKey(e)) } }
        .onAppear { if !loaded { loaded = true; mine = Reactions.mine(p.id); local = p.reactions } }
    }
}

// ---------------- free Cloudflare Worker client (Firebase ID token) ----------------
enum V221Api {
    static let base = "https://nammale-live-rates.mshahid.workers.dev"
    static func get(_ path: String) async -> [String: Any]? {
        guard let user = Auth.auth().currentUser, let token = try? await user.getIDToken(), let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url); req.timeoutInterval = 20
        req.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
    static func post(_ path: String, body: [String: Any]) async -> [String: Any]? {
        guard let user = Auth.auth().currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: base + path),
              let payload = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = payload
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let code = (resp as? HTTPURLResponse)?.statusCode, (200...299).contains(code) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+?"))) ?? "" }
}

// ---------------- #18 House / Tharavad matcher ----------------
enum HouseMatch {
    struct House: Hashable { let key: String; let name: String; let count: Int }
    static func key(_ s: String) -> String {
        var k = s.lowercased().replacingOccurrences(of: "\\b(veedu|veettil|veetil|vittil|veed|house|tharavad|tharavadu|illam|bhavan|manzil|family)\\b", with: " ", options: .regularExpression)
        k = k.replacingOccurrences(of: "[^a-z]", with: "", options: .regularExpression)
        for (a, b) in [("zh", "l"), ("th", "t"), ("dh", "d"), ("nd", "nt"), ("d", "t"), ("w", "v"), ("ee", "i"), ("oo", "u"), ("y", "i")] {
            k = k.replacingOccurrences(of: a, with: b)
        }
        k = k.replacingOccurrences(of: "(.)\\1+", with: "$1", options: .regularExpression)
        return k.replacingOccurrences(of: "kh", with: "k").replacingOccurrences(of: "ph", with: "f")
    }
    static func lev(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }; if y.isEmpty { return x.count }
        var d = Array(0...y.count)
        for i in 1...x.count {
            var prev = d[0]; d[0] = i
            for j in 1...y.count { let t = d[j]; d[j] = min(d[j] + 1, d[j - 1] + 1, prev + (x[i - 1] == y[j - 1] ? 0 : 1)); prev = t }
        }
        return d[y.count]
    }
    static func list() async -> [House] {
        guard let a = await V221Api.get("/v221/houses")?["houses"] as? [[String: Any]] else { return [] }
        return a.map { House(key: $0["key"] as? String ?? "", name: $0["name"] as? String ?? "", count: $0["count"] as? Int ?? 0) }
    }
    static func suggest(_ typed: String, _ houses: [House]) -> House? {
        let k = key(typed); if k.count < 4 { return nil }
        let t = typed.trimmingCharacters(in: .whitespaces).lowercased()
        return houses.filter { $0.name.trimmingCharacters(in: .whitespaces).lowercased() != t }
            .map { ($0, $0.key == k ? 0 : lev(k, $0.key)) }.filter { $0.1 <= 2 }.min { $0.1 < $1.1 }?.0
    }
    static func members(_ name: String) async -> [(String, String)] {
        guard let a = await V221Api.get("/v221/houses?match=" + V221Api.enc(name))?["members"] as? [[String: Any]] else { return [] }
        return a.map { ($0["name"] as? String ?? "", emirateName($0["emirate"] as? String)) }
    }
}

struct HouseMatcher: View {
    let typed: String
    let onPick: (String) -> Void
    @State private var houses: [HouseMatch.House] = []
    @State private var tharavads: [TharavadItem] = Tharavads.bundled   // 2.8.6 fixed tharavad list
    @State private var family: [(String, String)] = []
    @State private var showFamily = false
    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            if let s = HouseMatch.suggest(typed, houses) {
                HStack(spacing: 0) {
                    Text("Did you mean ").font(.nt(size: 13)).foregroundColor(.muted)
                    Text(s.name).font(.nt(size: 13, weight: .bold)).foregroundColor(.brandText).onTapGesture { onPick(s.name) }
                    Text("?").font(.nt(size: 13)).foregroundColor(.muted)
                }
            }
            let t = typed.trimmingCharacters(in: .whitespaces)
            let pickable = Array(houses.filter { t.isEmpty || ($0.name.localizedCaseInsensitiveContains(t) && $0.name.lowercased() != t.lowercased()) }.prefix(6))
            // 2.8.6: from 1 typed character, up to 6 matching tharavad names (English) come first, then the member houses (no duplicates)
            let chips = TharavadMatch.merge(TharavadMatch.match(typed, tharavads), pickable.map { $0.name })
            if !chips.isEmpty { MultiChipRow(options: chips, selected: []) { onPick($0) } }
            if !t.isEmpty {
                Text("Find my house family").font(.nt(size: 13, weight: .semibold)).foregroundColor(.accentText)
                    .onTapGesture { launch { family = await HouseMatch.members(t); showFamily = true } }
            }
        }
        .task { houses = await HouseMatch.list() }
        .task { tharavads = await Tharavads.list() }   // 2.8.6
        .alert("Members from \(typed)", isPresented: $showFamily) { Button("Close", role: .cancel) {} } message: {
            Text(family.isEmpty ? "No other members from this house yet." : family.map { "\($0.0) · \($0.1)" }.joined(separator: "\n") + "\n\nTurn on Same-House Family Alerts to hear when they post.")
        }
    }
}

// ---------------- smart alerts inbox + still available? ----------------
struct SmartItem: Identifiable { let id: String; let kind: String; let title: String; let body: String; let postId: String; let route: String; let read: Bool }

@MainActor
enum SmartInbox {
    static func col() -> CollectionReference { Graph.db.collection("notifications").document(Graph.uid ?? "-").collection("items") }
    static func list() async -> [SmartItem] {
        guard let s = try? await col().order(by: "createdAt", descending: true).limit(to: 40).getDocuments() else { return [] }
        return s.documents.map { d in
            let x = d.data()
            return SmartItem(id: d.documentID, kind: x.str("kind"), title: x.str("title"), body: x.str("body"), postId: x.str("postId"), route: x.str("route"), read: x.bool("read"))
        }
    }
    static func markRead(_ id: String) async { try? await col().document(id).updateData(["read": true]) }
    static func keep(_ postId: String) async throws {
        try await Graph.db.collection("posts").document(postId).updateData(["stillOpenAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()])
    }
}

struct ForYouCard: View {
    @EnvironmentObject var nav: Nav
    @State private var items: [SmartItem]? = nil
    var body: some View {
        NtCard {
            Heading("Alerts for you")
            if let l = items {
                if l.isEmpty { Note("Matched alerts (jobs, blood, rooms, car lift, your house, your skills) will show here.") }
                ForEach(Array(l.prefix(15))) { si in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(si.title).font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                        Text(si.body).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(fit(8))
                    .background(RoundedRectangle(cornerRadius: fit(12)).fill(si.read ? Color.clear : Color.lavender))
                    .onTapGesture {
                        launch { await SmartInbox.markRead(si.id) }
                        if !si.postId.isEmpty { nav.go(.post(si.postId)) } else if let r = Route.parse(si.route) { nav.go(r) }
                    }
                }
            } else { ProgressView().tint(.accentText) }
        }
        .task { items = await SmartInbox.list() }
    }
}

struct StillAvailableActions: View {
    let p: Post
    let onGone: () -> Void
    @State private var done = false
    var body: some View {
        if p.stillPingAt > 0 && p.stillOpenAt < p.stillPingAt && !p.closed && !done {
            Note("Still open, or has it been filled? Posts with no answer are archived 3 days after this reminder.")
            HStack(spacing: Compact.gap) {
                Pill(text: "Keep it open", filled: true, expand: true) { launch { try? await SmartInbox.keep(p.id); done = true } }
                Pill(text: "Mark filled", filled: false, expand: true) { launch { try? await Graph.posts.close(p); onGone() } }
            }
        }
    }
}

// ---------------- #28 occasions (no birthdays) + #11 fuel happy/sad popup ----------------
struct Occasion { let id: String; let from: String; let to: String; let emoji: String; let title: String; let body: String }
// Islamic dates are expected dates (moon sighting may move them by a day).
let OCCASIONS: [Occasion] = [
    Occasion(id: "newyear2027", from: "2027-01-01", to: "2027-01-02", emoji: "🎉", title: "Happy New Year 2027", body: "Wishing the whole NAMMALE family a blessed year ahead."),
    Occasion(id: "ramadan2027", from: "2027-02-07", to: "2027-02-10", emoji: "🌙", title: "Ramadan Mubarak", body: "May this Ramadan bring peace, barakah and togetherness to every Thekkepuram home."),
    Occasion(id: "eidfitr2027", from: "2027-03-09", to: "2027-03-13", emoji: "🕌", title: "Eid Mubarak!", body: "Eid al-Fitr greetings from the NAMMALE THEKKEPURAM family. Taqabbalallahu minna wa minkum."),
    Occasion(id: "eidadha2027", from: "2027-05-16", to: "2027-05-20", emoji: "🐑", title: "Eid al-Adha Mubarak!", body: "Warm Eid al-Adha wishes to every member and family."),
    Occasion(id: "hijri1449", from: "2027-06-06", to: "2027-06-07", emoji: "🌙", title: "Happy Islamic New Year 1449", body: "Wishing everyone a year of goodness and barakah."),
    Occasion(id: "commemoration2027", from: "2027-11-30", to: "2027-11-30", emoji: "🇦🇪", title: "UAE Commemoration Day", body: "Honouring the heroes of the UAE."),
    Occasion(id: "nationalday2027", from: "2027-12-01", to: "2027-12-03", emoji: "🇦🇪", title: "Happy UAE National Day!", body: "Thank you UAE, our second home. Eid Al Etihad wishes from the NAMMALE family."),
]

struct HomePopupsHost: View {
    @State private var title = ""
    @State private var message = ""
    @State private var show = false
    @State private var onClose: () -> Void = {}
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .task { await check() }
            .alert(title, isPresented: $show) { Button("OK") { onClose() } } message: { Text(message) }
    }
    private func check() async {
        let ud = UserDefaults.standard
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.timeZone = TimeZone(identifier: "Asia/Dubai")
        let today = f.string(from: Date())
        if Graph.me.alert("occasions"), let o = OCCASIONS.first(where: { today >= $0.from && today <= $0.to && !ud.bool(forKey: "occ_" + $0.id) }) {
            title = o.emoji + "  " + o.title; message = o.body; onClose = { ud.set(true, forKey: "occ_" + o.id) }; show = true
            return
        }
        guard let s = try? await Graph.db.collection("rates").document("petrol").getDocument(), let r = Rate.from(id: "petrol", data: s.data()), r.history.count >= 2 else { return }
        let now = r.history[r.history.count - 1].v, prev = r.history[r.history.count - 2].v
        let key = "fuel_" + fmt2(now) + "_" + fmt2(prev)
        guard let seen = ud.string(forKey: "fuel_seen") else { ud.set(key, forKey: "fuel_seen"); return }
        if seen == key || !Graph.me.alert("fuel") { return }
        let up = now > prev
        title = up ? "😟 Petrol went up this month" : "😊 Good news! Petrol dropped"
        var lines = ["Special 95: AED \(fmt2(r.values["special95"] ?? now)) (was \(fmt2(prev)))"]
        if let v = r.values["super98"] { lines.append("Super 98: AED \(fmt2(v))") }
        if let v = r.values["eplus91"] { lines.append("E-Plus 91: AED \(fmt2(v))") }
        message = lines.joined(separator: "\n"); onClose = { ud.set(key, forKey: "fuel_seen") }; show = true
    }
}

// ---------------- #6 History of Thekkepuram ----------------
struct Memory: Identifiable { let id: String; let uid: String; let name: String; let title: String; let story: String; let year: String }

let HISTORY_TIMELINE: [(String, String)] = [
    ("1100s–1300s", "Kozhikode grows into a great Malabar port under the Zamorins (Samoothiri); Arab and Persian merchants settle in the south of the town."),
    ("c. 1300s", "Muchundi Mosque, with its old inscription, already stands in Kuttichira."),
    ("c. 1340s", "Ibn Battuta visits Calicut and describes its Muslim merchants, mosques and qadi."),
    ("1498", "Vasco da Gama lands at Kappad, north of Kozhikode, and the Portuguese era begins."),
    ("1510", "A Portuguese raid on Calicut damages Mishkal Mosque; the community rebuilds it."),
    ("1700s–1800s", "Big tharavads (joint family houses) shape Thekkepuram life around Kuttichira pond."),
    ("1900s", "Thekkepuram families move into trade, education and service; Gulf migration begins in the 1960s–70s."),
    ("Today", "Thekkepuram people across the UAE stay connected — NAMMALE THEKKEPURAM brings us together."),
]
let HISTORY_LANDMARKS: [(String, String)] = [
    ("Mishkal Mosque (Mishkal Palli)", "Built by the merchant and shipowner Nakhuda Mishkal about 700 years ago; a multi-storey wooden mosque beside Kuttichira pond."),
    ("Kuttichira Pond (Chira)", "The large tank at the heart of Kuttichira, ringed by old mosques and tharavads."),
    ("Muchundi Mosque", "One of the oldest mosques of Kozhikode, known for its 13th-century inscription."),
    ("Kuttichira Jumu'ah Masjid", "The historic Friday mosque of the quarter, built in traditional Kerala style."),
    ("Kozhikode Beach & Valiyangadi", "The old sea front and big market where Thekkepuram traders worked for generations."),
]
let HISTORY_CULTURE: [String] = [
    "Tharavads: large joint family houses where several generations lived together.",
    "Puthiyappila tradition: after marriage the groom traditionally joins the bride's family house.",
    "Nombuthura (iftar) gatherings in tharavads during Ramadan, with pathiri, alisa and unnakkaya.",
    "Mappila songs, oppana and kolkali at weddings and celebrations.",
    "Kozhikode halwa, biryani and sulaimani — tastes every Thekkepuram home knows.",
]

struct HistoryScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var memories: [Memory]? = nil
    @State private var write = false
    @State private var reading: Memory? = nil
    @State private var title = ""
    @State private var story = ""
    @State private var year = ""
    @State private var busy = false
    private func load() async {
        guard let s = try? await Graph.db.collection("history").order(by: "createdAt", descending: true).limit(to: 50).getDocuments() else { memories = []; return }
        memories = s.documents.map { d in let x = d.data()
            return Memory(id: d.documentID, uid: x.str("uid"), name: x.str("name"), title: x.str("title"), story: x.str("story"), year: x.str("year")) }
    }
    var body: some View {
        Screen("History of Thekkepuram", onBack: { nav.back() }, subtitle: sectionSubtitle("history")) {
            GradientCard {
                Text("Our Thekkepuram").font(.nt(size: 20, weight: .bold)).foregroundColor(.white)
                Text("The old Muslim quarter in the south of Kozhikode, around Kuttichira: centuries of trade with Arabia, grand tharavads, mosques and a culture we carry with us across the Emirates.")
                    .font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            // 2.3.0 (5) #62: headings only by default; tap a heading to expand its details
            CollapsibleCard("Timeline") {
                ForEach(HISTORY_TIMELINE, id: \.0) { e in CollapsibleItem(title: e.0, detail: e.1) }
            }
            CollapsibleCard("Landmarks") {
                ForEach(HISTORY_LANDMARKS, id: \.0) { e in CollapsibleItem(title: e.0, detail: e.1) }
            }
            CollapsibleCard("Culture & traditions") {
                ForEach(HISTORY_CULTURE, id: \.self) { Text("• " + $0).font(.nt(size: 13)).foregroundColor(.ink) }
                Note("Dates are approximate, from local tradition and published history. Elders, please add your memories below.")
            }
            NtCard {
                HStack { Heading("Memories & stories"); Spacer(); Pill(text: "Share yours", filled: true) { write = true } }
                    .fullScreenCover(item: $reading) { m in HistoryReader(m: m, isAdmin: session.state.isAdmin) { ch in reading = nil; if ch { launch { await load() } } } }
                if let l = memories {
                    if l.isEmpty { Note("No memories yet. Be the first to share a story from Thekkepuram.") }
                    ForEach(l) { m in
                        VStack(alignment: .leading, spacing: fit(4)) {
                            Text(m.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                                .onTapGesture { reading = m }   // 2.3.0 #55 full-screen reader
                            HStack {
                                NameWithBadge(prefix: "— ", name: m.name + (m.year.isEmpty ? "" : " · " + m.year), uid: m.uid)
                                Spacer()
                                if m.uid == Graph.uid || session.state.isAdmin {
                                    Text("Delete").font(.nt(size: 12)).foregroundColor(.urgentRed)
                                        .onTapGesture { launch { try? await Graph.db.collection("history").document(m.id).delete(); await load() } }
                                }
                            }
                        }
                    }
                } else { ProgressView().tint(.accentText) }
            }
        }
        .task { await load() }
        .sheet(isPresented: $write) {
            VStack(alignment: .leading, spacing: Compact.gap) {
                Heading("Share a memory")
                Field("Title", Binding(get: { title }, set: { title = String($0.prefix(100)) }))
                Field("Year or decade (optional)", Binding(get: { year }, set: { year = String($0.prefix(20)) }))
                Field("Your memory or story", Binding(get: { story }, set: { story = String($0.prefix(3000)) }), singleLine: false, minLines: 4)
                PrimaryButton("Share", enabled: !busy && title.trimmingCharacters(in: .whitespaces).count >= 3 && story.trimmingCharacters(in: .whitespaces).count >= 10, busy: busy) {
                    busy = true
                    launch {
                        try? await Graph.db.collection("history").document().setData(["uid": Graph.uid ?? "", "name": String((session.state.user?.fullName ?? "").prefix(60)),
                            "title": title.trimmingCharacters(in: .whitespaces), "story": story.trimmingCharacters(in: .whitespaces), "year": year.trimmingCharacters(in: .whitespaces),
                            "createdAt": FieldValue.serverTimestamp()])
                        busy = false; write = false; title = ""; story = ""; year = ""
                        await load()
                    }
                }
                SecondaryButton("Cancel") { write = false }
                Spacer()
            }.padding(fit(16)).background(Color.lavender.ignoresSafeArea())
        }
    }
}

// ---------------- #27 spam guard list (admins) ----------------
struct AdminSpamScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var posts: [Post]? = nil
    var body: some View {
        Screen("Spam guard", onBack: { nav.back() }) {
            Note("Posts flagged for scam wording, upfront fees, OTP requests, odd links, duplicates or missing details. Nothing is removed by itself. Open a post to review it.")
            if let l = posts {
                if l.isEmpty { Empty("No flagged posts.") }
                ForEach(l.sorted { $0.createdAt > $1.createdAt }) { p in
                    NtCard(onClick: { nav.go(.post(p.id)) }) {
                        Text(p.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink)
                        Text(p.spamReasons.joined(separator: " · ")).font(.nt(size: 12)).foregroundColor(.urgentRed)
                        Text(p.posterName + " · " + p.status).font(.nt(size: 12)).foregroundColor(.muted)
                    }
                }
            } else { ProgressView().tint(.accentText) }
        }
        .task {
            let s = try? await Graph.db.collection("posts").whereField("spamFlag", isEqualTo: true).limit(to: 50).getDocuments()
            posts = (s?.documents ?? []).compactMap { Post.from(id: $0.documentID, data: $0.data()) }
        }
    }
}

let ALERT_DEFAULTS: [String: Bool] = ["job": false, "blood": false, "room": false, "carGive": false, "carLook": false, "house": false,
    "skillMatch": true, "rates": true, "fuel": true, "flights": true, "news": true, "occasions": true]
extension UserProfile { func alert(_ k: String) -> Bool { alerts[k] ?? ALERT_DEFAULTS[k] ?? false } }
let COMPANY_LOCATIONS = ["Dubai", "Sharjah", "Abu Dhabi", "Ajman", "Ras Al Khaimah", "Fujairah", "Umm Al Quwain", "Other"]

/// #24 Ask AI concierge: live posts, Our Businesses and member Skills from the free Worker (Ladies Only stays with women members).
func communityCandidates(_ q: String) async -> [Candidate] {
    guard let o = await V221Api.get("/v221/community?q=" + V221Api.enc(q)) else { return [] }
    var out: [Candidate] = []
    for p in (o["posts"] as? [[String: Any]] ?? []) {
        out.append(Candidate(id: p["id"] as? String ?? "", isBusiness: false, title: p["title"] as? String ?? "",
                             snippet: [p["snippet"] as? String ?? "", p["area"] as? String ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")))
    }
    for b in (o["businesses"] as? [[String: Any]] ?? []) {
        out.append(Candidate(id: b["uid"] as? String ?? "", isBusiness: true, title: b["name"] as? String ?? "",
                             snippet: [b["type"] as? String ?? "", b["area"] as? String ?? "", b["owner"] as? String ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")))
    }
    for (i, h) in (o["helpers"] as? [[String: Any]] ?? []).enumerated() {
        let sk = (h["skills"] as? [String] ?? []).joined(separator: ", ")
        out.append(Candidate(id: "member_\(i)", isBusiness: false, title: "Member who can help: " + (h["name"] as? String ?? ""),
                             snippet: "Skills: " + sk + " · " + emirateName(h["emirate"] as? String) + ". Post in Help and skill-match alerts reach them."))
    }
    return out
}
