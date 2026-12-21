import SwiftUI
import PhotosUI
import FirebaseFirestore
import UserNotifications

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
    static func janazahNotify(postId: String, name: String, time: String, masjid: String, location: String) { Task { _ = await call("/v230/janazah-notify", ["postId": postId, "name": name, "time": time, "masjid": masjid, "location": location]) } }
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
        // 2.9.6: render at exact pixel size (scale 1). The default format used the 3x screen scale,
        // so photos came out 3x larger than intended and were rejected by the size limit.
        let fmt = UIGraphicsImageRendererFormat.default(); fmt.scale = 1
        var side = maxSide
        var out: Data? = nil
        for _ in 0..<6 {
            let s = min(1, side / max(img.size.width, img.size.height))
            let size = CGSize(width: max(1, (img.size.width * s).rounded()), height: max(1, (img.size.height * s).rounded()))
            let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
            var q: CGFloat = 0.55
            out = small.jpegData(compressionQuality: q)
            while let o = out, o.count > maxBytes, q > 0.15 { q = max(0.15, q - 0.1); out = small.jpegData(compressionQuality: q) }
            if let o = out, o.count <= maxBytes { return o }
            side *= 0.8   // still too big at lowest quality: shrink a little and try again
        }
        return (out?.count ?? Int.max) <= maxBytes ? out : nil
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
    @State private var seenBy: [String: Int] = [:]   // diaries/{photoId}/views/{uid}: one marker doc per member
    @State private var uploadError: String? = nil   // 2.9.6: shown when a photo could not be shared (was silent before)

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
        uploadError = nil
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
            uploadError = "This photo could not be opened. Please choose another photo."; return
        }
        guard let fullData = DiaryImg.compress(img, maxSide: 1024, maxBytes: 180_000),
              let thumbData = DiaryImg.compress(img, maxSide: 240, maxBytes: 30_000) else {
            uploadError = "This photo could not be prepared. Please try another photo."; return
        }
        guard let me = Graph.uid else { uploadError = "Please sign in again, then add your photo."; return }
        let ref = Graph.db.collection("diaries").document()
        let b = Graph.db.batch()
        b.setData(["uid": me, "b64": fullData.base64EncodedString()], forDocument: Graph.db.collection("diaryPhotos").document(ref.documentID))
        b.setData(["uid": me, "name": String(Graph.me.fullName.prefix(60)), "caption": String(caption.trimmed.prefix(200)),
                   "thumb": thumbData.base64EncodedString(), "w": 0, "h": 0, "createdAt": FieldValue.serverTimestamp()], forDocument: ref)
        do {
            try await b.commit()
        } catch {
            uploadError = "Your photo could not be shared. Please check your internet connection and try again."
            return
        }
        caption = ""
        await load()
    }

    var body: some View {
        Screen("Thekkepuram Diaries", onBack: { nav.back() }, subtitle: sectionSubtitle("diaries")) {
            NtCard {
                Heading("Share a photo")
                Field("Caption (optional)", $caption)
                PhotosPicker(selection: $pick, matching: .images) {
                    Text(busy ? "Uploading..." : "Add photo").font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12).background(Color.indigo).clipShape(Capsule())
                }.disabled(busy)
                Note("Photos are compressed to save data. Family and community moments only.")
                if let e = uploadError {
                    Text(e).font(.system(size: 13, weight: .semibold)).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let l = list {
                if l.isEmpty { Note("No photos yet. Be the first to add a Thekkepuram memory.") }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(l) { d in
                        // Diaries grid fix: the scaledToFill image used to size the cell by the photo's own aspect ratio,
                        // so a wide photo drew past its column (over the side margin, up to the screen edge).
                        // The cell is now fixed by the grid column; the photo only fills it (overlay) and is clipped to it.
                        Color.lavenderChip
                            .overlay {
                                if let img = DiaryImg.decode(d.thumb) { Image(uiImage: img).resizable().scaledToFill() }
                            }
                            .frame(maxWidth: .infinity).frame(height: 110).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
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
                HStack(spacing: 6) {   // "Seen by N": unique members who opened this photo (number only)
                    Text("By " + d.name.ifBlank("a member")).foregroundColor(.white.opacity(0.7)).font(.system(size: 12))
                    if let n = seenBy[d.id] { Text("· Seen by \(n)").foregroundColor(.white.opacity(0.7)).font(.system(size: 12)) }
                }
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
            .task {
                // record this member's view once (doc id = uid, so re-opening never double-counts; the poster counts too)
                let views = Graph.db.collection("diaries").document(d.id).collection("views")
                if let uid = Graph.uid, (try? await views.document(uid).getDocument())?.exists != true {
                    try? await views.document(uid).setData(["at": FieldValue.serverTimestamp()])
                }
                if let q = try? await views.getDocuments() { seenBy[d.id] = q.documents.count }   // one marker doc per member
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
    /// "Test Adhan" button: a local notification with the bundled short Adhan, 5 seconds from now
    static func testAdhan() {
        Task {
            _ = await Notifier.requestPermission()
            let c = UNMutableNotificationContent()
            c.title = "Test: Adhan sound"
            c.body = "This is how prayer alerts will sound."
            c.sound = UNNotificationSound(named: UNNotificationSoundName("adhan_short.caf"))
            c.userInfo = ["route": "prayer"]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            let req = UNNotificationRequest(identifier: "adhan_test", content: c, trigger: trigger)
            try? await UNUserNotificationCenter.current().add(req)
        }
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
            if on { Task { _ = await Notifier.requestPermission() } }   // 2.4.0 (4): includes .sound
        }
        SwitchRow(label: "Demise News sound", checked: demise, sub: demise ? "Audio: Inna Lillahi wa Inna Ilayhi Raji'un" : "Silent notification") { on in
            demise = on; V230Prefs.demiseAudio = on
        }
        Pill(text: "▶ Test Adhan (plays in 5 sec)", filled: false, expand: true) { V230Prefs.testAdhan() }
    }
}


// MARK: - 2.3.0 #50 #51 #52 walking group card, leaderboard and create sheet (approved preview, 13 Dec 2026)
private let walkGreen = Color(argb: 0xFF1E8E4E)
private func stepsFmt(_ v: Int) -> String {
    let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US")
    return f.string(from: NSNumber(value: v)) ?? String(v)
}

struct WalkGroupCardV230: View {
    let g: WalkGroup
    let joined: Bool
    let canDelete: Bool
    @State private var rows: [(String, Int, Int)] = []   // name, today, total
    @State private var nudged = false
    @State private var nudgeNote = ""

    private var total: Int { rows.reduce(0) { $0 + $1.2 } }
    private var pct: Int { g.milestone > 0 ? min(100, Int(Double(total) * 100.0 / Double(g.milestone))) : 0 }
    private var frac: CGFloat { g.milestone > 0 ? CGFloat(min(1.0, Double(total) / Double(g.milestone))) : 0 }
    private var title: String { !g.name.isEmpty ? g.name : (!g.park.isEmpty ? g.park : "Walking group") }
    private var placeLine: String {
        let m: String = g.members.count == 1 ? "1 member" : String(g.members.count) + " members"
        return m + " · " + (g.park.isEmpty ? "Anytime, anywhere" : g.park)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NtCard {
                header
                progress
                actions
            }
            if !rows.isEmpty { NtCard { leaderboard } }
        }
        .task(id: g.id + (joined ? "_1" : "_0")) { await load() }
    }

    @ViewBuilder private var header: some View {
        HStack(spacing: 6) {
            Text("🚶 " + title).font(.system(size: 17, weight: .bold)).foregroundColor(.indigo).lineLimit(2)
            Spacer()
            if g.ladiesOnly { TagChip("Ladies only", bg: Color(argb: 0xFFF7C6DA).opacity(0.5)) }
            if joined { TagChip("Joined ✓", bg: Color(argb: 0xFFDDF3E4), fg: walkGreen) }
        }
        Text(placeLine).font(.system(size: 13)).foregroundColor(.muted)
        if !g.note.isBlank { Text(g.note).font(.system(size: 13)).foregroundColor(Color(argb: 0xFF3A3350)) }
    }

    @ViewBuilder private var progress: some View {
        if g.milestone > 0 {
            HStack {
                Text("Group milestone").font(.system(size: 13, weight: .semibold)).foregroundColor(.ink)
                Spacer()
                Text(stepsFmt(total) + " / " + stepsFmt(g.milestone) + " steps (" + String(pct) + "%)")
                    .font(.system(size: 13)).foregroundColor(.ink)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.lavenderChip)
                    Capsule().fill(LinearGradient(colors: [Color.indigo, Color.violet, walkGreen], startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * frac)
                }
            }.frame(height: 10)
        }
        if g.daily > 0 { TagChip("Daily target: " + stepsFmt(g.daily) + " steps") }
        if !nudgeNote.isEmpty {
            Text("🔔 " + nudgeNote + " nudged the group today. Let's walk!").font(.system(size: 12)).foregroundColor(.violet)
        }
    }

    @ViewBuilder private var actions: some View {
        HStack(spacing: 10) {
            if joined {
                Pill(text: nudged ? "👋 Nudged today ✓" : "👋 Nudge group (1/day)", filled: true, enabled: !nudged, expand: true) { nudge() }
            } else {
                Pill(text: "Join", filled: true, expand: true) { joinGroup(true) }
            }
            Pill(text: "+ Invite", filled: false, expand: true) { invite() }
        }
        if joined || canDelete {
            HStack(spacing: 18) {
                if joined {
                    Button(action: { joinGroup(false) }) { Text("Leave group").font(.system(size: 13)).foregroundColor(.muted) }.buttonStyle(.plain)
                }
                if canDelete {
                    Button(action: { deleteGroup() }) { Text("Delete group").font(.system(size: 13)).foregroundColor(.muted) }.buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var leaderboard: some View {
        HStack {
            Text("Group Leaderboard").font(.system(size: 16, weight: .bold)).foregroundColor(.indigo)
            Spacer()
            Text("Total steps").font(.system(size: 12)).foregroundColor(.muted)
        }
        ForEach(Array(rows.prefix(10).enumerated()), id: \.offset) { i, r in
            LeaderRowV230(rank: i + 1, name: r.0, today: r.1, total: r.2, daily: g.daily)
        }
    }

    private func joinGroup(_ on: Bool) {
        let grp = g
        launch { try? await Graph.walkers.join(grp, on) }
    }
    private func deleteGroup() {
        let grp = g
        launch { try? await Graph.walkers.deleteGroup(grp) }
    }
    private func nudge() {
        guard let me = Graph.uid else { return }
        nudged = true
        let day = WalkersRepo.dayKey()
        let gid = g.id
        let docId = gid + "_" + me + "_" + day.replacingOccurrences(of: "-", with: "")
        let data: [String: Any] = ["groupId": gid, "uid": me, "name": String(Graph.me.fullName.prefix(60)), "day": day, "at": FieldValue.serverTimestamp()]
        Task {
            try? await Graph.db.collection("walkNudges").document(docId).setData(data)
            V230Api.nudge(gid)
        }
    }
    private func invite() {
        var t: String = "Join my walking group \"" + title + "\" on NAMMALE THEKKEPURAM (Walkers > Walking groups)."
        if g.daily > 0 { t += " Daily target: " + stepsFmt(g.daily) + " steps." }
        let enc: String = t.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        if let u = URL(string: "https://wa.me/?text=" + enc) { UIApplication.shared.open(u) }
    }

    @MainActor func load() async {
        let me = Graph.uid ?? ""
        let today = WalkersRepo.dayKey()
        let start = WalkersRepo.dayKey(g.createdAt > 0 ? g.createdAt : nowMs())
        let col = Graph.db.collection("walkGroups").document(g.id).collection("steps")
        if joined && !me.isEmpty {
            let days = Graph.local205.stepDays().filter { $0.key >= start }.mapValues { min(max($0, 0), 100_000) }
            try? await col.document(me).setData(["name": String(Graph.me.fullName.prefix(60)), "days": days, "updatedAt": FieldValue.serverTimestamp()])
        }
        let docs = (try? await col.limit(to: 200).getDocuments())?.documents ?? []
        var out: [(String, Int, Int)] = []
        for d in docs {
            let x = d.data()
            let m = (x["days"] as? [String: Any]) ?? [:]
            var t = 0
            var sum = 0
            for (k, v) in m {
                let n = (v as? NSNumber)?.intValue ?? 0
                if k == today { t = n }
                if k >= start { sum += n }
            }
            out.append(((x["name"] as? String) ?? "", t, sum))
        }
        rows = out.sorted { $0.2 > $1.2 }
        let myId = g.id + "_" + me + "_" + today.replacingOccurrences(of: "-", with: "")
        nudged = (try? await Graph.db.collection("walkNudges").document(myId).getDocument())?.exists ?? false
        let ns = (try? await Graph.db.collection("walkNudges").whereField("groupId", isEqualTo: g.id).whereField("day", isEqualTo: today).limit(to: 5).getDocuments())?.documents ?? []
        nudgeNote = ns.filter { ($0.data()["uid"] as? String) != me }.compactMap { $0.data()["name"] as? String }.joined(separator: ", ")
    }
}

private struct LeaderRowV230: View {
    let rank: Int
    let name: String
    let today: Int
    let total: Int
    let daily: Int
    private var hit: Bool { daily > 0 && today >= daily }
    private var medal: String { rank == 1 ? "🥇 " : rank == 2 ? "🥈 " : rank == 3 ? "🥉 " : "" }
    private var top: Bool { rank <= 3 }
    var body: some View {
        VStack(spacing: 8) {
            if rank > 1 { Rectangle().fill(Color.line).frame(height: 1) }
            HStack(spacing: 10) {
                Text(String(rank)).font(.system(size: 13, weight: .bold)).foregroundColor(top ? Color.white : Color.indigo)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(top ? Color.indigo : Color.lavenderChip))
                VStack(alignment: .leading, spacing: 2) {
                    Text(medal + name).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink).lineLimit(1)
                    Text(stepsFmt(today) + " today" + (hit ? " ✓" : ""))
                        .font(.system(size: 12, weight: hit ? .semibold : .regular)).foregroundColor(hit ? walkGreen : Color.muted)
                }
                Spacer()
                Text(stepsFmt(total) + " steps").font(.system(size: 15, weight: .bold)).foregroundColor(.indigo)
            }
        }
    }
}

struct WalkGroupSheetV230: View {
    let canLadies: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var gname = ""
    @State private var daily = "10000"
    @State private var milestone = ""
    @State private var note = ""
    @State private var ladies = false
    @State private var busy = false
    private let picks: [String] = ["5000", "8000", "10000"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Walking group").font(.system(size: 22, weight: .bold)).foregroundColor(.indigo)
                Text("Group effort · Walk anytime, anywhere\n(no fixed place needed)").font(.system(size: 13)).foregroundColor(.muted)
                Field("Group name", Binding(get: { gname }, set: { gname = String($0.prefix(60)) }), placeholder: "e.g. Thekkepuram 10K Club")
                Field("Daily target (steps/day)", Binding(get: { daily }, set: { daily = String($0.filter { $0.isNumber }.prefix(6)) }), keyboard: .numberPad)
                quickPick
                Field("Group milestone (total steps)", Binding(get: { milestone }, set: { milestone = String($0.filter { $0.isNumber }.prefix(9)) }),
                      keyboard: .numberPad, placeholder: "e.g. 500000")
                if canLadies {
                    SwitchRow(label: "Ladies only", checked: ladies, sub: "Only ladies can see and join this group") { ladies = $0 }
                }
                Field("Place or note (optional)", Binding(get: { note }, set: { note = String($0.prefix(300)) }), singleLine: false, minLines: 2,
                      placeholder: "e.g. Walk anywhere, sync daily steps!")
                notice
                Spacer(minLength: 24)
                PrimaryButton("Create Group", enabled: !busy && gname.trimmed.count >= 2) { create() }
                SecondaryButton("Cancel") { dismiss() }
            }.padding(20)
        }.background(Color.lavender.ignoresSafeArea())
    }

    private var quickPick: some View {
        HStack(spacing: 8) {
            Text("Quick pick").font(.system(size: 12)).foregroundColor(.muted)
            ForEach(picks, id: \.self) { v in
                Pill(text: stepsFmt(Int(v) ?? 0), filled: daily == v) { daily = v }
            }
        }
    }

    private var notice: some View {
        (Text("🔔 Notifies only ") + Text("Interested").bold() + Text(" Walkers members on create"))
            .font(.system(size: 12)).foregroundColor(.indigo)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Color.line, lineWidth: 1))
    }

    private func create() {
        busy = true
        var g = WalkGroup(park: "", time: nowMs() + 30 * 86_400_000, ladiesOnly: ladies, note: note.trimmed)
        g.name = gname.trimmed
        g.daily = Int(daily) ?? 0
        g.milestone = Int(milestone) ?? 0
        let grp = g
        launch {
            do { try await Graph.walkers.createGroup(grp); dismiss() }
            catch { busy = false; Toast.show("Could not create: " + error.localizedDescription) }
        }
    }
}
