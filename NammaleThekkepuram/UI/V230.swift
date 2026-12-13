import SwiftUI
import PhotosUI
import FirebaseFirestore

// 2.3.0 (13 Dec 2026): Thekkepuram Diaries (#42 #43), History reader (#55), rules-flagged Clear/Remove (#57),
// Walkers "Interested" (#52), soft moderation + Worker calls (#46 #49 #50 #52 #54 #57).

enum V230Api {
    static let base = "https://nammale-live-rates.mshahid.workers.dev"
    @discardableResult
    static func call(_ path: String, _ body: [String: Any]) async -> [String: Any]? {
        guard let user = Graph.auth.currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: base + path), let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var rq = URLRequest(url: url); rq.httpMethod = "POST"; rq.httpBody = data; rq.timeoutInterval = 12
        rq.setValue("Bearer " + token, forHTTPHeaderField: "authorization"); rq.setValue("application/json", forHTTPHeaderField: "content-type")
        guard let (out, resp) = try? await URLSession.shared.data(for: rq), (resp as? HTTPURLResponse)?.statusCode == 200,
              let o = try? JSONSerialization.jsonObject(with: out) as? [String: Any], (o["ok"] as? Bool) == true else { return nil }
        return o
    }
    static func moderateLater(_ postId: String) { Task { await call("/v230/moderate", ["postId": postId]) } }
    static func walkNotify(_ groupId: String) { Task { await call("/v230/walk-notify", ["groupId": groupId]) } }
    static func nudge(_ groupId: String) { Task { await call("/v230/nudge", ["groupId": groupId]) } }
    static func school(_ name: String, save: Bool) async -> String? { (await call("/v230/school", ["name": name, "save": save]))?["name"] as? String }
    static func phoneCheck(_ phone: String, _ fullName: String) { Task { await call("/v230/phone", ["phone": phone, "fullName": fullName]) } }
    /// #46: (isDuplicate, existingPostId, existingTitle, reason)
    static func duplicate(cat: String, title: String, description: String) async -> (Bool, String, String, String)? {
        guard let o = await call("/v230/duplicate", ["category": cat, "title": title, "description": description, "fields": [String: String]()]) else { return nil }
        return ((o["isDuplicate"] as? Bool) == true, o["existingPostId"] as? String ?? "", o["existingTitle"] as? String ?? "", o["reason"] as? String ?? "")
    }
}

enum Uae {
    /// #49: +971 5x xxx xxxx or 05x xxx xxxx -> +9715xxxxxxxx, else nil
    static func normalize(_ raw: String) -> String? {
        let d = raw.filter { $0.isNumber || $0 == "+" }
        var n = d
        if n.hasPrefix("+971") { n = String(n.dropFirst(4)) } else if n.hasPrefix("00971") { n = String(n.dropFirst(5)) } else if n.hasPrefix("971") { n = String(n.dropFirst(3)) } else if n.hasPrefix("0") { n = String(n.dropFirst(1)) }
        guard n.count == 9, n.hasPrefix("5"), n.allSatisfy({ $0.isNumber }) else { return nil }
        let p = String(n.prefix(2))
        guard ["50", "52", "54", "55", "56", "58"].contains(p) else { return nil }
        return "+971" + n
    }
}

enum Moderation {
    /// #57: a flagged post nobody cleared disappears 2 hours after it was flagged (admins still see it).
    @MainActor static func hidden(_ p: Post) -> Bool {
        guard (p.x["flagStatus"] as? String) == "pending", let t = p.x["autoHideAt"] as? Timestamp else { return false }
        return Date() >= t.dateValue() && !Graph.isAdmin
    }
}

// MARK: - Image compression (#42: maximum compression)
enum DiaryImg {
    static func compress(_ img: UIImage, maxSide: CGFloat, maxBytes: Int) -> Data? {
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: max(1, img.size.width * s), height: max(1, img.size.height * s))
        let r = UIGraphicsImageRenderer(size: size)
        let small = r.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        var q: CGFloat = 0.55
        var out = small.jpegData(compressionQuality: q)
        while let o = out, o.count > maxBytes, q > 0.2 { q -= 0.1; out = small.jpegData(compressionQuality: q) }
        return out
    }
    static func decode(_ b64: String) -> UIImage? { Data(base64Encoded: b64).flatMap { UIImage(data: $0) } }
}

struct DiaryPhoto: Identifiable { let id: String; let uid: String; let name: String; let caption: String; let thumb: String; let createdAt: Date? }

struct DiariesScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var list: [DiaryPhoto]? = nil
    @State private var caption = ""
    @State private var busy = false
    @State private var pick: PhotosPickerItem? = nil
    @State private var open: DiaryPhoto? = nil
    @State private var full: UIImage? = nil

    func load() async {
        let snap = try? await Graph.db.collection("diaries").order(by: "createdAt", descending: true).limit(to: 60).getDocuments()
        list = (snap?.documents ?? []).map { d in
            let x = d.data()
            return DiaryPhoto(id: d.documentID, uid: x["uid"] as? String ?? "", name: x["name"] as? String ?? "", caption: x["caption"] as? String ?? "",
                              thumb: x["thumb"] as? String ?? "", createdAt: (x["createdAt"] as? Timestamp)?.dateValue())
        }
    }
    func upload(_ item: PhotosPickerItem) async {
        busy = true; defer { busy = false }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
              let fullData = DiaryImg.compress(img, maxSide: 1024, maxBytes: 180_000),
              let thumbData = DiaryImg.compress(img, maxSide: 240, maxBytes: 30_000), let me = Graph.uid else { return }
        let ref = Graph.db.collection("diaries").document()
        let b = Graph.db.batch()
        b.setData(["uid": me, "b64": fullData.base64EncodedString()], forDocument: Graph.db.collection("diaryPhotos").document(ref.documentID))
        b.setData(["uid": me, "name": String(Graph.me.fullName.prefix(60)), "caption": String(caption.trimmed.prefix(200)),
                   "thumb": thumbData.base64EncodedString(), "w": 0, "h": 0, "createdAt": FieldValue.serverTimestamp()], forDocument: ref)
        try? await b.commit()
        caption = ""
        await load()
    }

    var body: some View {
        Screen("Thekkepuram Diaries", onBack: { nav.back() }) {
            NtCard {
                Heading("Share a photo")
                Field("Caption (optional)", $caption)
                PhotosPicker(selection: $pick, matching: .images) {
                    Text(busy ? "Uploading..." : "Add photo").font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12).background(Color.indigo).clipShape(Capsule())
                }.disabled(busy)
                Note("Photos are compressed to save data. Family and community moments only.")
            }
            if let l = list {
                if l.isEmpty { Note("No photos yet. Be the first to add a Thekkepuram memory.") }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(l) { d in
                        ZStack {
                            Color.lavenderChip
                            if let img = DiaryImg.decode(d.thumb) { Image(uiImage: img).resizable().scaledToFill() }
                        }
                        .frame(height: 110).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                        .onTapGesture { full = nil; open = d }
                    }
                }
            } else { ProgressView().tint(.violet) }
        }
        .task { await load() }
        .onChange(of: pick) { item in if let item = item { Task { await upload(item); pick = nil } } }
        .fullScreenCover(item: $open) { d in
            VStack(spacing: 10) {
                Spacer()
                if let img = full ?? DiaryImg.decode(d.thumb) { Image(uiImage: img).resizable().scaledToFit() }
                Spacer()
                if !d.caption.isEmpty { Text(d.caption).foregroundColor(.white).font(.system(size: 15)) }
                Text("By " + d.name.ifBlank("a member")).foregroundColor(.white.opacity(0.7)).font(.system(size: 12))
                HStack(spacing: 10) {
                    Pill(text: "Close", filled: true, expand: true) { open = nil }
                    if d.uid == Graph.uid || session.state.isAdmin {
                        Pill(text: "Delete", filled: false, expand: true) {
                            Task {
                                try? await Graph.db.collection("diaryPhotos").document(d.id).delete()
                                try? await Graph.db.collection("diaries").document(d.id).delete()
                                open = nil; await load()
                            }
                        }
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.ignoresSafeArea())
            .task {
                if let s = try? await Graph.db.collection("diaryPhotos").document(d.id).getDocument(), let b = s.data()?["b64"] as? String { full = DiaryImg.decode(b) }
            }
        }
    }
}

// MARK: - #55 History full-screen reader with Edit / Delete
struct HistoryReader: View {
    let m: Memory
    let isAdmin: Bool
    let onClose: (Bool) -> Void
    @State private var editing = false
    @State private var title = ""
    @State private var story = ""
    @State private var year = ""
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if editing {
                    Field("Title", $title)
                    Field("Year or decade (optional)", $year)
                    Field("Your memory or story", $story, singleLine: false, minLines: 6)
                } else {
                    Text(m.title).font(.system(size: 22, weight: .bold)).foregroundColor(.indigo)
                    Text([m.year, m.name].filter { !$0.isEmpty }.joined(separator: " · ")).font(.system(size: 13)).foregroundColor(.violet)
                    NtCard { Text(m.story).font(.system(size: 16)).foregroundColor(.ink).lineSpacing(5) }
                }
                HStack(spacing: 10) {
                    if editing {
                        Pill(text: "Save", filled: true, enabled: title.trimmed.count >= 3 && story.trimmed.count >= 10, expand: true) {
                            Task {
                                try? await Graph.db.collection("history").document(m.id).updateData(["title": title.trimmed, "story": story.trimmed,
                                    "year": year.trimmed, "updatedAt": FieldValue.serverTimestamp()])
                                onClose(true)
                            }
                        }
                    } else {
                        Pill(text: "Close", filled: true, expand: true) { onClose(false) }
                    }
                    if (m.uid == Graph.uid || isAdmin) && !editing {
                        Pill(text: "Edit", filled: false, expand: true) { title = m.title; story = m.story; year = m.year; editing = true }
                        Pill(text: "Delete", filled: false, expand: true) {
                            Task { try? await Graph.db.collection("history").document(m.id).delete(); onClose(true) }
                        }
                    }
                }
            }.padding(20)
        }.background(Color.lavender.ignoresSafeArea())
    }
}

// MARK: - #57 rules-flagged posts: Clear (stays live) / Remove
struct RulesFlaggedSection: View {
    @EnvironmentObject var nav: Nav
    @State private var items: [QueryDocumentSnapshot] = []
    func load() async {
        items = (try? await Graph.db.collection("moderation").whereField("status", in: ["pending", "expired"]).limit(to: 50).getDocuments())?.documents ?? []
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Heading("Flagged by community rules")
            if items.isEmpty { Note("Nothing flagged by the rules.") }
            ForEach(items, id: \.documentID) { d in
                let x = d.data()
                let pid = x["postId"] as? String ?? d.documentID
                let hideAt = (x["autoHideAt"] as? Timestamp)?.dateValue()
                let expired = (x["status"] as? String) == "expired" || (hideAt.map { $0 <= Date() } ?? false)
                NtCard(onClick: { nav.go("post/" + pid) }) {
                    Text((x["title"] as? String ?? "").ifBlank("Post")).font(.system(size: 15, weight: .bold)).foregroundColor(.ink)
                    Text("Reason: " + (x["reason"] as? String ?? "")).font(.system(size: 13)).foregroundColor(.ink)
                    Text(expired ? "Hidden automatically (not cleared within 2 hours)" : "Disappears 2 hours after flagging unless cleared")
                        .font(.system(size: 12)).foregroundColor(expired ? .urgentRed : .violet)
                    HStack(spacing: 10) {
                        Pill(text: "Clear", filled: true, expand: true) {
                            Task {
                                let b = Graph.db.batch()
                                b.updateData(["flagStatus": "cleared", "flagged": false, "autoHideAt": FieldValue.delete(), "status": "approved"], forDocument: Graph.db.collection("posts").document(pid))
                                b.updateData(["status": "cleared", "clearedBy": Graph.uid ?? "", "clearedAt": FieldValue.serverTimestamp()], forDocument: d.reference)
                                try? await b.commit(); await load()
                            }
                        }
                        Pill(text: "Remove", filled: false, expand: true) {
                            Task {
                                let b = Graph.db.batch()
                                b.updateData(["status": "rejected", "flagStatus": "removed", "removedAt": FieldValue.serverTimestamp()], forDocument: Graph.db.collection("posts").document(pid))
                                b.updateData(["status": "removed"], forDocument: d.reference)
                                try? await b.commit(); await load()
                            }
                        }
                    }
                }
            }
        }.task { await load() }
    }
}

// MARK: - #52 Walkers "Interested" (only interested members hear about new walking groups)
struct WalkersInterestedPill: View {
    @EnvironmentObject var session: Session
    @State private var on: Bool? = nil
    var body: some View {
        HStack {
            Text(on == true ? "You'll hear about new walking groups" : "Tap Interested to hear about new walking groups")
                .font(.system(size: 12)).foregroundColor(.muted)
            Spacer()
            Pill(text: on == true ? "✓ Interested" : "Interested", filled: on == true) {
                guard let me = Graph.uid else { return }
                let next = on != true; on = next
                Task {
                    let ref = Graph.db.collection("walkersInterested").document(me)
                    do {
                        if next { try await ref.setData(["name": String(Graph.me.fullName.prefix(60)), "female": Graph.me.isFemale, "at": FieldValue.serverTimestamp()]) }
                        else { try await ref.delete() }
                    } catch { on = !next }
                }
            }
        }
        .task {
            if let me = Graph.uid { on = (try? await Graph.db.collection("walkersInterested").document(me).getDocument())?.exists ?? false }
        }
    }
}


// MARK: - #46 duplicate warning info
struct DupInfo: Identifiable {
    let id: String; let title: String; let reason: String
    var route: String { "post/" + id }
    var message: String {
        var m: String = "A similar post is already live: \"" + title + "\""
        if !reason.isEmpty { m += " (" + reason + ")" }
        return m + ". You can open it instead of posting again."
    }
}

// MARK: - #54 known schools (auto-growing list)
struct SchoolSuggestions: View {
    let typed: String
    let onPick: (String) -> Void
    @State private var all: [String] = []
    var body: some View {
        let t = typed.trimmed.lowercased()
        let hits = Array((t.isEmpty ? all : all.filter { $0.lowercased().contains(t) && $0.lowercased() != t }).prefix(8))
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(hits, id: \.self) { s in
                    Text(s).font(.system(size: 12)).foregroundColor(.indigo).padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.lavenderChip).clipShape(Capsule()).onTapGesture { onPick(s) }
                }
            }
        }
        .task {
            let docs = (try? await Graph.db.collection("schools").limit(to: 300).getDocuments())?.documents ?? []
            all = docs.compactMap { $0.data()["name"] as? String }.sorted()
        }
    }
}

// MARK: - #45 admin Attended (check-in) and Paid / Unpaid, no payment gateway
final class AttendanceStore: ObservableObject {
    @Published var map: [String: (Bool, Bool)] = [:]
    private var reg: ListenerRegistration? = nil
    let postId: String
    init(postId: String) {
        self.postId = postId
        reg = Graph.db.collection("posts").document(postId).collection("attendance").addSnapshotListener { [weak self] s, _ in
            var m: [String: (Bool, Bool)] = [:]
            for d in s?.documents ?? [] { let x = d.data(); m[d.documentID] = ((x["attended"] as? Bool) == true, (x["paid"] as? Bool) == true) }
            DispatchQueue.main.async { self?.map = m }
        }
    }
    deinit { reg?.remove() }
    func set(_ uid: String, attended: Bool, paid: Bool) {
        Graph.db.collection("posts").document(postId).collection("attendance").document(uid)
            .setData(["attended": attended, "paid": paid, "updatedAt": FieldValue.serverTimestamp(), "by": Graph.uid ?? ""])
    }
}

struct AttendancePanel: View {
    @ObservedObject var store: AttendanceStore
    let uids: [String]
    let people: Int
    var body: some View {
        let checked = uids.filter { store.map[$0]?.0 == true }.count
        let paid = uids.filter { store.map[$0]?.1 == true }.count
        NtCard {
            Heading("Attendance & payments")
            KeyValue("Families registered", String(uids.count))
            KeyValue("Attendees", String(people))
            KeyValue("Checked in", String(checked))
            KeyValue("Paid", String(paid))
            KeyValue("Unpaid", String(uids.count - paid))
            Note("Marked by FCB Dubai admins. No online payment.")
        }
    }
}

struct AttendanceToggles: View {
    @ObservedObject var store: AttendanceStore
    let uid: String
    var body: some View {
        let a = store.map[uid] ?? (false, false)
        HStack(spacing: 10) {
            Pill(text: a.0 ? "✓ Attended" : "Check in", filled: a.0, expand: true) { store.set(uid, attended: !a.0, paid: a.1) }
            Pill(text: a.1 ? "✓ Paid" : "Unpaid", filled: a.1, expand: true) { store.set(uid, attended: a.0, paid: !a.1) }
        }
    }
}

// MARK: - #50 / #52 walking-group challenge: collective progress, leaderboard, one nudge a day
struct ChallengeGroupExtras: View {
    let g: WalkGroup
    let joined: Bool
    @State private var rows: [(String, Int, Int)] = []   // name, today, total
    @State private var nudged = false
    @State private var nudgeNote = ""
    var body: some View {
        let total = rows.reduce(0) { $0 + $1.2 }
        VStack(alignment: .leading, spacing: 6) {
            if g.milestone > 0 {
                Text("Group progress \(total) / \(g.milestone) steps").font(.system(size: 13, weight: .medium)).foregroundColor(.violet)
                ProgressView(value: min(1.0, Double(total) / Double(max(1, g.milestone)))).tint(.indigo)
            }
            if g.daily > 0 { Text("Daily target \(g.daily) steps").font(.system(size: 12)).foregroundColor(.muted) }
            if !rows.isEmpty {
                Text("Leaderboard").font(.system(size: 13, weight: .semibold)).foregroundColor(.indigo)
                ForEach(Array(rows.prefix(10).enumerated()), id: \.offset) { i, r in
                    let hit = g.daily > 0 && r.1 >= g.daily
                    HStack {
                        Text("\(i + 1). \(r.0)").font(.system(size: 13)).foregroundColor(.ink)
                        Spacer()
                        Text("\(r.1) today" + (hit ? " ✓" : "")).font(.system(size: 12)).foregroundColor(hit ? .indigo : .muted)
                    }
                }
            }
            if !nudgeNote.isEmpty { Text("🔔 " + nudgeNote + " nudged the group today. Let's walk!").font(.system(size: 12)).foregroundColor(.violet) }
            if joined {
                Pill(text: nudged ? "Nudged today ✓" : "Nudge the group", filled: false, enabled: !nudged, expand: true) {
                    guard let me = Graph.uid else { return }
                    nudged = true
                    let day = WalkersRepo.dayKey()
                    Task {
                        try? await Graph.db.collection("walkNudges").document(g.id + "_" + me + "_" + day.replacingOccurrences(of: "-", with: ""))
                            .setData(["groupId": g.id, "uid": me, "name": String(Graph.me.fullName.prefix(60)), "day": day, "at": FieldValue.serverTimestamp()])
                        V230Api.nudge(g.id)
                    }
                }
            }
        }
        .task(id: g.id) { await load() }
    }
    @MainActor func load() async {
        guard !(g.name.isEmpty && g.daily <= 0 && g.milestone <= 0) else { return }
        let me = Graph.uid ?? ""
        let today = WalkersRepo.dayKey()
        let start = WalkersRepo.dayKey(g.createdAt > 0 ? g.createdAt : nowMs())
        let col = Graph.db.collection("walkGroups").document(g.id).collection("steps")
        if joined && !me.isEmpty {
            let days = Graph.local205.stepDays().filter { $0.key >= start }.mapValues { min(max($0, 0), 100_000) }
            try? await col.document(me).setData(["name": String(Graph.me.fullName.prefix(60)), "days": days, "updatedAt": FieldValue.serverTimestamp()])
        }
        let docs = (try? await col.limit(to: 200).getDocuments())?.documents ?? []
        rows = docs.map { d in
            let x = d.data()
            let m = (x["days"] as? [String: Any]) ?? [:]
            var t = 0, sum = 0
            for (k, v) in m { let n = (v as? NSNumber)?.intValue ?? 0; if k == today { t = n }; if k >= start { sum += n } }
            return ((x["name"] as? String) ?? "", t, sum)
        }.sorted { $0.2 > $1.2 }
        let myId = g.id + "_" + me + "_" + today.replacingOccurrences(of: "-", with: "")
        nudged = (try? await Graph.db.collection("walkNudges").document(myId).getDocument())?.exists ?? false
        let ns = (try? await Graph.db.collection("walkNudges").whereField("groupId", isEqualTo: g.id).whereField("day", isEqualTo: today).limit(to: 5).getDocuments())?.documents ?? []
        nudgeNote = ns.filter { ($0.data()["uid"] as? String) != me }.compactMap { $0.data()["name"] as? String }.joined(separator: ", ")
    }
}


// MARK: - #44 / #48 Audio or Silent for prayer alerts (short Adhan) and Demise News (Inna Lillahi). Default: Audio.
enum V230Prefs {
    static var adhanAudio: Bool {
        get { UserDefaults.standard.object(forKey: "v230_adhanAudio") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "v230_adhanAudio") }
    }
    static var demiseAudio: Bool {
        get { UserDefaults.standard.object(forKey: "v230_demiseAudio") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "v230_demiseAudio") }
    }
}

struct V230SoundToggles: View {
    let alertsOn: Bool
    let onChange: () -> Void
    @State private var adhan = V230Prefs.adhanAudio
    @State private var demise = V230Prefs.demiseAudio
    var body: some View {
        SwitchRow(label: "Adhan sound", checked: adhan, enabled: alertsOn, sub: adhan ? "Audio: short Adhan (Allahu Akbar)" : "Silent notification") { on in
            adhan = on; V230Prefs.adhanAudio = on; onChange()
        }
        SwitchRow(label: "Demise News sound", checked: demise, sub: demise ? "Audio: Inna Lillahi wa Inna Ilayhi Raji'un" : "Silent notification") { on in
            demise = on; V230Prefs.demiseAudio = on
        }
    }
}
