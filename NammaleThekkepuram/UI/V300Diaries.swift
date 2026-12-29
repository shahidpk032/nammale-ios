import SwiftUI
import PhotosUI
import FirebaseFirestore

// =====================================================================================
// 3.0.0 Diaries gallery: photos by month, albums, swipe from photo to photo
// =====================================================================================
let DIARY_ALBUMS = ["Kuttichira", "Old photos", "Family", "Events", "Food", "UAE life", "Sports"]

struct DiaryPhoto: Identifiable {
    let id: String, uid: String, name: String, caption: String, thumb: String
    let createdAt: Date?
    var album = ""
}

/// Small pictures decoded off the main thread and cached while the page is open.
@MainActor
private enum DiaryThumbs {
    private static let cache: NSCache<NSString, UIImage> = DiaryThumbs.makeCache()
    private static func makeCache() -> NSCache<NSString, UIImage> {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 300
        return c
    }
    static func cached(_ id: String) -> UIImage? { cache.object(forKey: id as NSString) }
    static func load(_ d: DiaryPhoto) async -> UIImage? {
        let k = d.id as NSString
        if let i = cache.object(forKey: k) { return i }
        let b64 = d.thumb
        let decoded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let raw = DiaryImg.decode(b64) else { return nil }
            return raw.preparingForDisplay() ?? raw
        }.value
        if let i = decoded { cache.setObject(i, forKey: k) }
        return decoded
    }
}

private struct DiaryThumbView: View {
    let photo: DiaryPhoto?
    @State private var img: UIImage? = nil
    var body: some View {
        Color.lavenderChip
            .overlay {
                if let i = img ?? photo.flatMap({ DiaryThumbs.cached($0.id) }) {
                    Image(uiImage: i).resizable().scaledToFill()
                }
            }
            .clipped()
            .task(id: photo?.id ?? "") {
                guard let p = photo else { img = nil; return }
                if let hit = DiaryThumbs.cached(p.id) { img = hit; return }
                img = await DiaryThumbs.load(p)
            }
    }
}

private struct DiaryMonth: Identifiable { let id: String; let photos: [DiaryPhoto] }
private struct DiaryStart: Identifiable { let id: String }

struct DiariesScreen: View {
    static let all = "All photos", mine = "My photos"
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var list: [DiaryPhoto]? = nil
    @State private var adding = false
    @State private var busy = false
    @State private var caption = ""
    @State private var album = ""
    @State private var show = DiariesScreen.all
    @State private var picks: [PhotosPickerItem] = []
    @State private var open: DiaryStart? = nil

    private func load() async {
        let snap = try? await Graph.db.collection("diaries").order(by: "createdAt", descending: true).limit(to: 150).getDocuments()
        list = (snap?.documents ?? []).map { d in
            let x = d.data()
            return DiaryPhoto(id: d.documentID, uid: x.str("uid"), name: x.str("name"), caption: x.str("caption"), thumb: x.str("thumb"),
                              createdAt: (x["createdAt"] as? Timestamp)?.dateValue(), album: x.str("album"))
        }
    }

    private func upload(_ item: PhotosPickerItem) async -> Bool {
        guard let me = Graph.uid, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
              let full = DiaryImg.compress(img, maxSide: 1024, maxBytes: 180_000), let small = DiaryImg.compress(img, maxSide: 240, maxBytes: 30_000) else { return false }
        let ref = Graph.db.collection("diaries").document()
        var m: Doc = ["uid": me, "name": Graph.me.fullName.take(60), "caption": caption.trimmed.take(200), "thumb": small.base64EncodedString(),
                      "w": 0, "h": 0, "createdAt": FieldValue.serverTimestamp()]
        if !album.isBlank { m["album"] = album }
        let b = Graph.db.batch()
        b.setData(["uid": me, "b64": full.base64EncodedString()], forDocument: Graph.db.collection("diaryPhotos").document(ref.documentID))
        b.setData(m, forDocument: ref)
        return (try? await b.commit()) != nil
    }

    private func uploadAll(_ items: [PhotosPickerItem]) async {
        busy = true
        var ok = 0
        for i in items { if await upload(i) { ok += 1 } }
        busy = false
        Toast.show(ok == items.count ? (ok == 1 ? "Photo added" : "\(ok) photos added") : "\(ok) of \(items.count) photos added. Please try the others again.")
        if ok > 0 { caption = ""; adding = false; await load() }
    }

    private func shownIn(_ all: [DiaryPhoto], _ tab: String) -> [DiaryPhoto] {
        if tab == DiariesScreen.all { return all }
        if tab == DiariesScreen.mine { return all.filter { $0.uid == Graph.uid } }
        return all.filter { $0.album == tab }
    }

    private func months(_ l: [DiaryPhoto]) -> [DiaryMonth] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMMM yyyy"
        var out: [DiaryMonth] = []
        var name = "", run: [DiaryPhoto] = []
        for d in l {
            let m = d.createdAt.map { f.string(from: $0) } ?? "Just now"
            if m != name { if !run.isEmpty { out.append(DiaryMonth(id: name, photos: run)) }; name = m; run = [] }
            run.append(d)
        }
        if !run.isEmpty { out.append(DiaryMonth(id: name, photos: run)) }
        return out
    }

    var body: some View {
        Screen("Diaries", onBack: { nav.back() }) {
            if adding { form } else { PrimaryButton("Add photos") { adding = true } }
            EventAlbumsList304()   // 3.0.4
            if let all = list { gallery(all) } else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
        }
        .fab(Route?.none)
        .task { await load() }
        .onChange(of: picks) { items in
            if items.isEmpty { return }
            picks = []
            Task { await uploadAll(items) }
        }
        .fullScreenCover(item: $open) { s in
            DiaryViewer300(list: shownIn(list ?? [], show), start: s.id, admin: session.state.isAdmin) { changed in
                open = nil
                if changed { Task { await load() } }
            }
        }
    }

    private var form: some View {
        NtCard {
            Heading("Add photos")
            Field("Caption (optional)", Binding(get: { caption }, set: { caption = $0.take(200) }))
            Text("Album (optional)").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: DIARY_ALBUMS, selected: album.isBlank ? nil : album) { a in album = album == a ? "" : a }
            PhotosPicker(selection: $picks, maxSelectionCount: 10, matching: .images) {
                Text(busy ? "Adding photos…" : "Choose photos").font(.nt(size: 16, weight: .semibold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: fit(50)).background(Capsule().fill(Color.indigo))
            }.disabled(busy)
            SecondaryButton("Cancel", enabled: !busy) { adding = false }
            Note("Up to 10 at a time. Photos are made smaller to save data. Family and community moments only.")
        }
    }

    @ViewBuilder private func gallery(_ all: [DiaryPhoto]) -> some View {
        let albums = DIARY_ALBUMS.filter { a in all.contains { $0.album == a } }
        let tabs = [DiariesScreen.all] + albums + (all.contains { $0.uid == Graph.uid } ? [DiariesScreen.mine] : [])
        let shown = shownIn(all, show)
        if tabs.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(10)) { ForEach(tabs, id: \.self) { t in cover(t, shownIn(all, t)) } }
            }
        }
        if shown.isEmpty { Empty(all.isEmpty ? "No photos yet. Be the first to add a Thekkepuram memory." : "No photos in this album yet.") }
        ForEach(months(shown)) { m in
            SectionHead(m.id)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 3), spacing: 4) {
                ForEach(m.photos) { d in cell(d) }
            }
        }
    }

    private func cover(_ name: String, _ photos: [DiaryPhoto]) -> some View {
        let on = name == show
        return Button { show = name } label: {
            VStack(spacing: 2) {
                square(photos.first).frame(width: fit(88), height: fit(88)).clipShape(RoundedRectangle(cornerRadius: fit(14)))
                Text(name).font(.nt(size: 13, weight: on ? .bold : .medium)).foregroundColor(.brandText).lineLimit(1)
                Text("\(photos.count)").font(.nt(size: 12)).foregroundColor(.muted)
            }
            .padding(fit(4)).frame(width: fit(96)).background(RoundedRectangle(cornerRadius: fit(16)).fill(on ? Color.lavenderChip : Color.cardBg))
        }.buttonStyle(.plain)
    }

    private func square(_ d: DiaryPhoto?) -> some View {
        DiaryThumbView(photo: d)
    }

    private func cell(_ d: DiaryPhoto) -> some View {
        Button { open = DiaryStart(id: d.id) } label: {
            square(d).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: fit(10))).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(d.caption.ifBlank("Photo by " + d.name))
    }
}

private struct DiaryViewer300: View {
    let list: [DiaryPhoto]
    let admin: Bool
    /// true = a photo was deleted
    let onClose: (Bool) -> Void
    @State private var at: String
    @State private var full: [String: UIImage] = [:]
    @State private var seen: [String: Int] = [:]
    @State private var ask = false

    init(list: [DiaryPhoto], start: String, admin: Bool, onClose: @escaping (Bool) -> Void) {
        self.list = list; self.admin = admin; self.onClose = onClose
        _at = State(initialValue: start)
    }

    private var now: DiaryPhoto? { list.first { $0.id == at } }

    private func line(_ d: DiaryPhoto) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "d MMM yyyy"
        let n = (list.firstIndex { $0.id == d.id } ?? 0) + 1
        let parts = ["By " + d.name.ifBlank("a member"), d.createdAt.map { f.string(from: $0) } ?? "", d.album, seen[d.id].map { "Seen by \($0)" } ?? ""]
        return parts.filter { !$0.isBlank }.joined(separator: " · ") + "   \(n) of \(list.count)"
    }

    private func loadFull(_ d: DiaryPhoto) async {
        if full[d.id] != nil { return }
        if let s = try? await Graph.db.collection("diaryPhotos").document(d.id).getDocument(), let b = s.data()?["b64"] as? String, let i = DiaryImg.decode(b) {
            if full.count > 12 { full.removeAll() }
            full[d.id] = i
        }
    }

    /// "Seen by N": members who opened this photo (number only). One marker per member, so re-opening never counts twice.
    private func countView(_ id: String) async {
        let views = Graph.db.collection("diaries").document(id).collection("views")
        if let uid = Graph.uid, let s = try? await views.document(uid).getDocument(), !s.exists {
            try? await views.document(uid).setData(["at": FieldValue.serverTimestamp()])
        }
        if let q = try? await views.getDocuments() { seen[id] = q.documents.count }
    }

    private func delete(_ d: DiaryPhoto) {
        launch {
            let a = (try? await Graph.db.collection("diaryPhotos").document(d.id).delete()) != nil
            let b = (try? await Graph.db.collection("diaries").document(d.id).delete()) != nil
            Toast.show(a && b ? "Photo deleted" : "Could not delete the photo")
            onClose(true)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            TabView(selection: $at) {
                ForEach(list) { d in
                    ZStack { if let i = full[d.id] ?? DiaryThumbs.cached(d.id) { Image(uiImage: i).resizable().scaledToFit() } }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(d.id)
                        .task { await loadFull(d) }
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            if let d = now {
                if !d.caption.isBlank { Text(d.caption).font(.nt(size: 15)).foregroundColor(.white) }
                Text(line(d)).font(.nt(size: 13)).foregroundColor(.white.opacity(0.75))
                HStack(spacing: fit(10)) {
                    Pill(text: "Close", filled: false, expand: true) { onClose(false) }
                    if d.uid == Graph.uid || admin { Pill(text: "Delete", filled: false, expand: true) { ask = true } }
                }
            }
        }
        .padding(fit(16))
        .background(Color.black.ignoresSafeArea())
        .task(id: at) { await countView(at) }
        .alert("Delete this photo?", isPresented: $ask) {
            Button("Delete", role: .destructive) { if let d = now { delete(d) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This cannot be undone.") }
    }
}
