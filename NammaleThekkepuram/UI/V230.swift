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
