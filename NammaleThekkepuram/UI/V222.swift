import SwiftUI
import FirebaseAuth
import FirebaseFirestore

// =====================================================================================
// 2.2.2: post photos (fixed loader + tap-to-zoom), edit/delete for poster or admin, "Improve with AI",
// quick reaction bar + full emoji picker, 1st badge. Locked UI: existing components, colours and fonts only.
// =====================================================================================

// ---------------- #32 post photos ----------------
@MainActor
enum PhotoStore {
    private static let cache: NSCache<NSString, UIImage> = PhotoStore.makeCache()
    private static func makeCache() -> NSCache<NSString, UIImage> {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 80
        return c
    }
    static func key(_ p: Post) -> String { p.id + "|" + p.photoUrl + "|" + String(p.editedAt) }
    static func cached(_ p: Post) -> UIImage? { cache.object(forKey: key(p) as NSString) }
    static func decodeOffMain(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let raw = UIImage(data: data) else { return nil }
            return raw.preparingForDisplay() ?? raw
        }.value
    }
    static func load(_ p: Post) async -> UIImage? {
        let k = key(p) as NSString
        if let i = cache.object(forKey: k) { return i }
        var img: UIImage? = nil
        if !p.photoUrl.isBlank, let u = URL(string: p.photoUrl), let d = await V301.photoData(from: u) {
            img = await decodeOffMain(d)
        }
        if img == nil && p.inlinePhoto {
            for _ in 0..<2 {
                if let d = await Graph.posts.photoBytes(p.id), let i = await decodeOffMain(d) { img = i; break }
            }
        }
        if let i = img { cache.setObject(i, forKey: k) }
        return img
    }
}

/// Photo of a post: a Storage URL, or the inline (Spark) copy from postPhotos/{id}.
/// 2.2.2 fix: the old view hung .task on an empty Group, so SwiftUI never ran it and the photo never loaded.
/// This view always has a real placeholder while loading, so the loader runs.
struct PostPhoto: View {
    let p: Post
    var height: CGFloat = 230
    @State private var img: UIImage? = nil
    @State private var failed = false
    @State private var zoom = false
    var body: some View {
        if p.photoUrl.isBlank && !p.inlinePhoto {
            EmptyView()
        } else {
            ZStack {
                if let img = img {
                    if p.cat == .events {   // 3.0.0: event cards are shown whole, never cut
                        Image(uiImage: img).resizable().scaledToFit().frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: fit(16)))
                            .contentShape(RoundedRectangle(cornerRadius: fit(16)))
                            .onTapGesture { zoom = true }
                            .accessibilityLabel("Event card, tap to see it full screen")
                    } else {
                        Color.clear.frame(maxWidth: .infinity).aspectRatio(Fit320.phi, contentMode: .fit)   // 3.2.0: same golden-ratio crop for every photo
                            .overlay(Image(uiImage: img).resizable().scaledToFill())
                            .clipShape(RoundedRectangle(cornerRadius: fit(16)))
                            .contentShape(RoundedRectangle(cornerRadius: fit(16)))
                            .onTapGesture { zoom = true }
                            .accessibilityLabel("Post photo, tap to see it full screen")
                    }
                } else if !failed {
                    RoundedRectangle(cornerRadius: fit(16)).fill(Color.lavenderChip).frame(maxWidth: .infinity).aspectRatio(Fit320.phi, contentMode: .fit)
                        .overlay(ProgressView().tint(.accentText))
                }
            }
            .frame(maxWidth: .infinity)
            .task(id: PhotoStore.key(p)) {
                failed = false
                if let i = await PhotoStore.load(p) { img = i } else { failed = true }
            }
            .fullScreenCover(isPresented: $zoom) {
                if let img = img { PhotoViewer(img: img) { zoom = false } }
            }
        }
    }
}

/// Full-screen photo with pinch to zoom, drag to pan and double-tap.
struct PhotoViewer: View {
    let img: UIImage
    let onClose: () -> Void
    @State private var scale: CGFloat = 1
    @State private var last: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            Image(uiImage: img).resizable().scaledToFit()
                .scaleEffect(scale).offset(offset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gesture(MagnificationGesture()
                    .onChanged { v in scale = max(1, min(5, last * v)) }
                    .onEnded { _ in last = scale; if scale <= 1 { offset = .zero; lastOffset = .zero } })
                .simultaneousGesture(DragGesture()
                    .onChanged { v in if scale > 1 { offset = CGSize(width: lastOffset.width + v.translation.width, height: lastOffset.height + v.translation.height) } }
                    .onEnded { _ in lastOffset = offset })
                .onTapGesture(count: 2) {
                    withAnimation {
                        if scale > 1 { scale = 1; last = 1; offset = .zero; lastOffset = .zero } else { scale = 2.5; last = 2.5 }
                    }
                }
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: fit(17), weight: .bold)).foregroundColor(.white)
                    .frame(width: fit(40), height: fit(40)).background(Circle().fill(Color.white.opacity(0.22)))
            }
            .padding(Compact.card)
        }
    }
}

// ---------------- #31 edit / delete (poster or any admin) ----------------
struct PostManageMenu: View {
    let p: Post
    @EnvironmentObject var nav: Nav
    @State private var spec: ConfirmSpec? = nil
    var body: some View {
        if !p.isAuto && (p.posterUid == Graph.uid || Graph.isAdmin) {
            Menu {
                Button { nav.go(editRoute300(p)) } label: { Label("Edit post", systemImage: "pencil") }
                if !p.deleteLocked302 { Button(role: .destructive) {
                    spec = ConfirmSpec(title: "Delete this post?", text: "This cannot be undone.", confirm: "Delete") {
                        let post = p
                        launch {
                            do { try await Graph.posts.delete(post); Toast.show("Post deleted") }
                            catch { Toast.show("Could not delete the post") }
                        }
                    }
                } label: { Label("Delete post", systemImage: "trash") } }   // 3.0.4: not while an event is live
            } label: {
                Image(systemName: "ellipsis").font(.system(size: fit(15), weight: .bold)).foregroundColor(.muted)
                    .frame(width: fit(30), height: fit(24)).contentShape(Rectangle())
            }
            .confirm($spec)
        }
    }
}

// ---------------- #35 Improve with AI (free Cloudflare Worker) ----------------
struct ImproveResult: Identifiable {
    let id = UUID()
    let title: String
    let description: String
    let missing: [String]
}

enum V222Api {
    static func improve(cat: String, title: String, description: String, fields: [String: String]) async -> ImproveResult? {
        guard let user = Auth.auth().currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: V221Api.base + "/v222/improve-post") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"; req.timeoutInterval = 15
        req.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        let body: [String: Any] = ["category": cat, "title": title, "description": description, "fields": fields]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], (o["ok"] as? Bool) == true else { return nil }
        return ImproveResult(title: (o["title"] as? String) ?? title, description: (o["description"] as? String) ?? description,
                             missing: (o["missing"] as? [String]) ?? [])
    }
}

struct ImproveSheet: View {
    let r: ImproveResult
    let onApply: () -> Void
    let onClose: () -> Void
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Compact.gap) {
                Text("Improved text").font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText)
                NtCard {
                    if !r.title.isBlank {
                        Text("Title").font(.nt(size: 12)).foregroundColor(.muted)
                        Text(r.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
                    }
                    Text("Details").font(.nt(size: 12)).foregroundColor(.muted)
                    Text(r.description.isBlank ? "—" : r.description).font(.nt(size: 15)).foregroundColor(.ink)
                }
                if !r.missing.isEmpty {
                    NtCard {
                        Text("Add these for faster replies").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                        ForEach(r.missing, id: \.self) { m in Text("• " + m).font(.nt(size: 14)).foregroundColor(.ink) }
                    }
                }
                PrimaryButton("Apply") { onApply() }
                SecondaryButton("Dismiss") { onClose() }
            }
            .padding(Compact.card)
        }
        .background(Color.pageBg.ignoresSafeArea())
    }
}

// ---------------- #36 reactions: quick bar + full emoji picker ----------------
let LEGACY_RX: [String: String] = ["like": "👍", "heart": "❤️", "dua": "🤲", "fire": "🔥"]
let QUICK_RX: [String] = ["👍", "❤️", "😂", "😮", "😢", "🤲", "🔥", "👏", "🎉"]
func rxKey(_ emoji: String) -> String { LEGACY_RX.first { $0.value == emoji }?.key ?? emoji }
func rxEmoji(_ key: String) -> String { LEGACY_RX[key] ?? key }

let EMOJI_CATS: [(String, [String])] = [
    ("Smileys", ["😀","😃","😄","😁","😆","😅","🤣","😂","🙂","😉","😊","😇","🥰","😍","🤩","😘","😋","😜","🤪","🤗","🤭","🤔","🤨","😐","😏","😌","😔","😴","😷","🤒","🥳","😎","🤓","😕","😟","😮","😲","😳","🥺","😢","😭","😤","😡","🤯","😱","🙄","😬","🤐"]),
    ("Gestures & People", ["👍","👎","👌","✌️","🤞","🤟","🤙","👋","🙌","👏","🤝","🙏","🤲","💪","👀","🫶","✍️","👆","👇","👉","👈","☝️","✊","👊","🧕","👳‍♂️","🧔","👨‍👩‍👧‍👦","👶","👷"]),
    ("Hearts & Symbols", ["❤️","🧡","💛","💚","💙","💜","🤍","🖤","🤎","💔","❣️","💕","💞","💖","💯","✅","☑️","✔️","❌","⭐","🌟","✨","⚡","🔥","💥","☪️","📿","🆗","🆕"]),
    ("Celebration & Objects", ["🎉","🎊","🎈","🎁","🎂","🏆","🥇","🎖️","🏅","🎯","📣","📢","💡","📌","📍","📞","📱","💻","📷","🕯️","💰","💵","🛒","🔑","🎓","📚"]),
    ("Nature & Food", ["🌙","🌞","🌧️","🌈","🌴","🌵","🌹","🌸","🌺","🍀","🐪","🦁","🐟","☕","🍵","🍽️","🍛","🍚","🍗","🥘","🍰","🍫","🍉","🥭","🍌","🍯","🥛"]),
    ("Travel & Places", ["✈️","🚗","🚕","🚌","🚇","🚢","🏠","🏢","🏥","🏫","🕌","🕋","🏝️","🏜️","🌆","🗺️","🧳","⛽","🚦","🇦🇪","🇮🇳"]),
]

struct EmojiPickerSheet: View {
    let onPick: (String) -> Void
    @State private var tab = 0
    @State private var typed = ""
    private var typedEmoji: String? {
        guard let c = typed.trimmingCharacters(in: .whitespaces).first else { return nil }
        let s = String(c)
        return s.unicodeScalars.contains { $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value > 0x2000) } ? s : nil
    }
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            Text("React with any emoji").font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText).padding(.top, fit(16))
            HStack(spacing: fit(8)) {
                TextField("Type or paste any emoji", text: $typed)
                    .font(.nt(size: 16)).padding(.horizontal, Compact.card).padding(.vertical, fit(10))
                    .background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.cardBg))
                    .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color.line, lineWidth: 1))
                if let e = typedEmoji { Pill(text: "React " + e, filled: true) { onPick(e) } }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(6)) {
                    ForEach(EMOJI_CATS.indices, id: \.self) { i in
                        Text(EMOJI_CATS[i].0).font(.nt(size: 13, weight: .semibold))
                            .foregroundColor(tab == i ? .white : .brandText)
                            .padding(.horizontal, fit(12)).padding(.vertical, fit(7))
                            .background(Capsule().fill(tab == i ? Color.indigo : Color.lavenderChip))
                            .onTapGesture { tab = i }
                    }
                }
            }
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                    ForEach(EMOJI_CATS[tab].1, id: \.self) { e in
                        Text(e).font(.nt(size: 30)).frame(width: fit(44), height: fit(44)).contentShape(Rectangle())
                            .onTapGesture { onPick(e) }
                    }
                }
            }
        }
        .padding(.horizontal, Compact.card)
        .background(Color.pageBg.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }
}
