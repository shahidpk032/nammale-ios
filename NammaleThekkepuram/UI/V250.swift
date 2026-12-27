import SwiftUI
import PhotosUI
import AVFoundation
import MediaPlayer
import UniformTypeIdentifiers
import FirebaseFirestore

// 2.5.0 (15 Dec 2026): #92 Dua, #93 Thekkepuram Podcast (admin approval, R2 via Worker), #94 Big rate moves (topic alert_bigmove),
// #96 Ramadan mode. Same locked components only (Screen, NtCard, GradientCard, ChipRow, Pill, TagChip, SwitchRow, Heading,
// Note, Field, PrimaryButton, KeyValue, Empty). No secrets in the app: every call carries the member's Firebase ID token.

enum V250Api {
    static let base = "https://nammale-live-rates.mshahid.workers.dev"
    static func offline() -> [String: Any] { ["ok": false, "error": "No connection. Please try again."] }
    private static func decode(_ data: Data, _ resp: URLResponse) -> [String: Any] {
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        var o: [String: Any] = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        if o["ok"] == nil { o["ok"] = (200..<300).contains(code) }
        return o
    }
    private static func request(_ path: String, _ method: String) async -> URLRequest? {
        guard let user = Graph.auth.currentUser, let token = try? await user.getIDToken(), let url = URL(string: base + path) else { return nil }
        var rq = URLRequest(url: url); rq.httpMethod = method; rq.timeoutInterval = 20
        rq.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        return rq
    }
    static func get(_ path: String) async -> [String: Any] {
        guard let rq = await request(path, "GET"), let (d, r) = try? await URLSession.shared.data(for: rq) else { return offline() }
        return decode(d, r)
    }
    @discardableResult
    static func post(_ path: String, _ body: [String: Any]) async -> [String: Any] {
        guard var rq = await request(path, "POST"), let data = try? JSONSerialization.data(withJSONObject: body) else { return offline() }
        rq.httpBody = data; rq.setValue("application/json", forHTTPHeaderField: "content-type")
        guard let (d, r) = try? await URLSession.shared.data(for: rq) else { return offline() }
        return decode(d, r)
    }
    static func put(_ path: String, file: URL, mime: String, progress: @escaping (Double) -> Void) async -> [String: Any] {
        guard var rq = await request(path, "PUT") else { return offline() }
        rq.timeoutInterval = 300; rq.setValue(mime, forHTTPHeaderField: "content-type")
        let delegate = V250UploadProgress(progress)
        guard let (d, r) = try? await URLSession.shared.upload(for: rq, fromFile: file, delegate: delegate) else { return offline() }
        return decode(d, r)
    }
}

final class V250UploadProgress: NSObject, URLSessionTaskDelegate {
    let cb: (Double) -> Void
    init(_ cb: @escaping (Double) -> Void) { self.cb = cb }
    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let p = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        DispatchQueue.main.async { self.cb(p) }
    }
}

// MARK: - #92 Dua (bundled, offline; data in DuaData.swift)
struct Dua {
    let title: String, arabic: String, translit: String, meaning: String
    let repeatN: Int
    let hadith: String, ref: String
    init(_ title: String, _ arabic: String, _ translit: String, _ meaning: String, _ repeatN: Int = 1, _ hadith: String = "", _ ref: String = "") {
        self.title = title; self.arabic = arabic; self.translit = translit; self.meaning = meaning
        self.repeatN = repeatN; self.hadith = hadith; self.ref = ref
    }
}

/// duaReads/{uid} (owner only): daily read counts + the Ramadan juz tracker.
enum DuaStore {
    private static var sp: UserDefaults { UserDefaults.standard }
    static func today() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
    static func markRead() {
        let d = today()
        sp.set(sp.integer(forKey: "v250_r_" + d) + 1, forKey: "v250_r_" + d)
        guard let uid = Graph.uid else { return }
        Graph.db.collection("duaReads").document(uid).setData(["reads": [d: FieldValue.increment(Int64(1))], "updatedAt": FieldValue.serverTimestamp()], merge: true)
    }
    static func localJuz(_ year: Int) -> [Int] {
        guard sp.integer(forKey: "v250_juzYear") == year else { return [] }
        return (sp.string(forKey: "v250_juz") ?? "").split(separator: ",").compactMap { Int($0) }
    }
    static func saveJuz(_ year: Int, _ juz: [Int]) {
        let list = Array(Set(juz.filter { (1...30).contains($0) })).sorted()
        sp.set(year, forKey: "v250_juzYear"); sp.set(list.map(String.init).joined(separator: ","), forKey: "v250_juz")
        guard let uid = Graph.uid else { return }
        Graph.db.collection("duaReads").document(uid).setData(["juz": list, "juzYear": String(year), "updatedAt": FieldValue.serverTimestamp()], merge: true)
    }
    static func remoteJuz(_ year: Int) async -> [Int]? {
        guard let uid = Graph.uid, let d = try? await Graph.db.collection("duaReads").document(uid).getDocument().data() else { return nil }
        guard (d["juzYear"] as? String) == String(year) else { return nil }
        return (d["juz"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue }
    }
}

struct DuaCard: View {
    let d: Dua
    var showHadith = true
    @State private var count = 0
    var body: some View {
        NtCard {
            Text(d.title).font(.nt(size: 16, weight: .bold)).foregroundColor(.brandText)
            Text(d.arabic).font(.nt(size: 22)).foregroundColor(.ink).lineSpacing(10)
                .multilineTextAlignment(.trailing).frame(maxWidth: .infinity, alignment: .trailing)
            Text(d.translit).font(.nt(size: 13)).foregroundColor(.muted)
            Text(d.meaning).font(.nt(size: 14)).foregroundColor(.ink)
            if showHadith && !d.hadith.isEmpty {
                VStack(alignment: .leading, spacing: fit(4)) {
                    Text("Hadith").font(.nt(size: 12)).foregroundColor(.muted)
                    Text(d.hadith).font(.nt(size: 13)).foregroundColor(.ink)
                    if !d.ref.isEmpty { Text(d.ref).font(.nt(size: 12, weight: .semibold)).foregroundColor(.brandText) }
                }.padding(fit(12)).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: fit(14)).fill(Color.lavenderChip))
            } else if !d.ref.isEmpty {
                Text(d.ref).font(.nt(size: 12, weight: .semibold)).foregroundColor(.brandText)
            }
            HStack {
                Spacer()
                if d.repeatN > 1 {
                    Pill(text: "\(count) / \(d.repeatN)", filled: count >= d.repeatN) {
                        if count < d.repeatN { count += 1; if count == d.repeatN { DuaStore.markRead() } } else { count = 0 }
                    }
                } else {
                    Pill(text: count > 0 ? "✓ Read" : "Mark read", filled: count > 0) {
                        if count == 0 { count = 1; DuaStore.markRead() } else { count = 0 }
                    }
                }
            }
        }
    }
}

struct DuaScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var tab = "Daily"
    private var list: [Dua] {
        switch tab { case "Morning": return Duas.morning; case "Evening": return Duas.evening; case "Important": return Duas.important; default: return Duas.daily }
    }
    private var note: String {
        switch tab {
        case "Morning": return "Morning adhkar: after Fajr until sunrise."
        case "Evening": return "Evening adhkar: after Asr until Maghrib."
        case "Important": return "Each dua shows its sahih hadith and reference."
        default: return "Duas for everyday moments."
        }
    }
    var body: some View {
        Screen("Dua", onBack: { nav.back() }) {
            ChipRow(options: ["Daily", "Morning", "Evening", "Important"], selected: tab) { tab = $0 }
            Note(note)
            ForEach(Array(list.enumerated()), id: \.offset) { _, d in DuaCard(d: d).id(tab + d.title) }
            Note("Arabic, meaning and references are bundled in the app and work offline. Sources: Sahih al-Bukhari, Sahih Muslim and narrations graded sahih.")
        }
    }
}

// MARK: - #93 Thekkepuram Podcast
struct Episode: Identifiable {
    let id: String, title: String, desc: String, host: String, uploaderUid: String
    let minutes: Int, status: String
    let createdAt: Int64, publishedAt: Int64, expiresAt: Int64
    let listens: Int, likes: Int, sizeBytes: Int64, coverB64: String
    // 2.8.1: admin / routine-added episodes (e.g. weekly Tharavad series) are marked adminAdded, uploaderUid "admin", series
    var adminAdded = false
    var series = ""
    var postedAt: Int64 { publishedAt > 0 ? publishedAt : createdAt }
    /// Episodes are removed 30 days after an admin approves them (R2 lifecycle + Worker cleanup).
    var availableUntil: Int64 { expiresAt > 0 ? expiresAt : postedAt + 30 * 86_400_000 }
    var tint: Tint {
        let h = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return [Tint.pink, Tint.sky, Tint.yellow][h % 3]
    }
    static func from(_ d: DocumentSnapshot) -> Episode {
        let x = d.data() ?? [:]
        func s(_ k: String) -> String { x[k] as? String ?? "" }
        func n(_ k: String) -> Int64 { (x[k] as? NSNumber)?.int64Value ?? 0 }
        func t(_ k: String) -> Int64 { (x[k] as? Timestamp).map { Int64($0.dateValue().timeIntervalSince1970 * 1000) } ?? 0 }
        return Episode(id: d.documentID, title: s("title"), desc: s("desc"), host: s("uploaderName"), uploaderUid: s("uploaderUid"),
                       minutes: max(1, Int(n("minutes"))), status: s("status"), createdAt: t("createdAt"), publishedAt: t("publishedAt"),
                       expiresAt: t("expiresAt"), listens: Int(n("listens")), likes: Int(n("likes")), sizeBytes: n("sizeBytes"), coverB64: s("coverB64"),
                       adminAdded: (x["adminAdded"] as? Bool) == true, series: s("series"))
    }
}

func v250Dmy(_ t: Int64) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US"); f.dateFormat = "d MMM yyyy"
    return f.string(from: Date(timeIntervalSince1970: Double(t) / 1000))
}
func v250Mmss(_ ms: Int64) -> String { let s = max(0, ms / 1000); return String(format: "%d:%02d", s / 60, s % 60) }

enum PodcastStore {
    private static var sp: UserDefaults { UserDefaults.standard }
    static func liked(_ id: String) -> Bool { sp.bool(forKey: "v250_like_" + id) }
    static func setLiked(_ id: String, _ on: Bool) { sp.set(on, forKey: "v250_like_" + id) }
    static func resumeMs(_ id: String) -> Int64 { Int64(sp.integer(forKey: "v250_pos_" + id)) }
    static func saveResume(_ id: String, _ ms: Int64) { if !id.isEmpty { sp.set(Int(ms), forKey: "v250_pos_" + id) } }
    static var dir: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static func localFile(_ id: String) -> URL { dir.appendingPathComponent("podcast_\(id).m4a") }
    /// Downloads of episodes that are gone (30 days) are removed too.
    static func cleanupDownloads(_ live: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where f.hasPrefix("podcast_") && f.hasSuffix(".m4a") {
            let id = String(f.dropFirst(8).dropLast(4))
            if !live.contains(id) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(f)) }
        }
    }
}

/// Live lists: approved episodes (members), pending (admins only), the member's own uploads.
final class PodcastFeed: ObservableObject {
    @Published var approved: [Episode]? = nil
    @Published var pending: [Episode] = []
    @Published var mine: [Episode] = []
    private var regs: [ListenerRegistration] = []
    private var started = false
    func start(admin: Bool) {
        if started { return }
        started = true
        let c = Graph.db.collection("podcasts")
        regs.append(c.whereField("status", isEqualTo: "approved").limit(to: 40).addSnapshotListener { [weak self] s, _ in
            let list = (s?.documents ?? []).map { Episode.from($0) }
            DispatchQueue.main.async {
                self?.approved = list
                if s != nil { PodcastStore.cleanupDownloads(Set(list.map { $0.id })) }
            }
        })
        if admin {
            regs.append(c.whereField("status", isEqualTo: "pending").limit(to: 40).addSnapshotListener { [weak self] s, _ in
                let list = (s?.documents ?? []).map { Episode.from($0) }
                DispatchQueue.main.async { self?.pending = list }
            })
        }
        if let uid = Graph.uid {
            regs.append(c.whereField("uploaderUid", isEqualTo: uid).limit(to: 40).addSnapshotListener { [weak self] s, _ in
                let list = (s?.documents ?? []).map { Episode.from($0) }
                DispatchQueue.main.async { self?.mine = list }
            })
        }
    }
    deinit { regs.forEach { $0.remove() } }
}

/// Plays one episode at a time; keeps playing with the screen locked (UIBackgroundModes audio) with lock-screen controls.
final class PodcastPlayer: ObservableObject {
    static let shared = PodcastPlayer()
    @Published var id = ""
    @Published var title = ""
    @Published var playing = false
    @Published var prepared = false
    @Published var loading = false
    @Published var positionMs: Int64 = 0
    @Published var durationMs: Int64 = 0
    @Published var speed: Float = 1
    private var player: AVPlayer?
    private var timeObs: Any?
    private var endObs: NSObjectProtocol?
    private var statusObs: NSKeyValueObservation?
    private var counted = false
    private var ticks = 0
    private var remoteReady = false

    var speedLabel: String { speed == 1.25 ? "1.25x" : speed == 1.5 ? "1.5x" : speed == 2 ? "2x" : "1x" }

    @MainActor func play(_ ep: Episode) async -> String? {
        stop()
        id = ep.id; title = ep.title; loading = true
        DrivePrefs.markPlayed(ep.id)   // 2.5.1 #98: a played episode is not suggested on a long drive
        let url: URL
        let f = PodcastStore.localFile(ep.id)
        if FileManager.default.fileExists(atPath: f.path) { url = f } else {
            let r = await V250Api.get("/v250/podcast/url/" + ep.id)
            guard (r["ok"] as? Bool) == true, let s = r["url"] as? String, let u = URL(string: s) else {
                reset(); return (r["error"] as? String) ?? "Could not play this episode."
            }
            url = u
        }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        let item = AVPlayerItem(url: url)
        let p = AVPlayer(playerItem: item)
        player = p; counted = false; ticks = 0
        let epId = ep.id
        statusObs = item.observe(\.status, options: [.new]) { [weak self] it, _ in
            DispatchQueue.main.async {
                guard let self = self, self.player === p else { return }
                if it.status == .readyToPlay && !self.prepared {
                    let d = it.duration.seconds
                    self.durationMs = d.isFinite ? Int64(d * 1000) : 0
                    let resume = PodcastStore.resumeMs(epId)
                    if resume > 5000 && (self.durationMs == 0 || resume < self.durationMs - 10_000) {
                        p.seek(to: CMTime(seconds: Double(resume) / 1000, preferredTimescale: 600))
                        self.positionMs = resume
                    }
                    self.prepared = true; self.loading = false; self.playing = true
                    p.playImmediately(atRate: self.speed)
                    self.nowPlaying()
                } else if it.status == .failed {
                    self.reset()
                }
            }
        }
        timeObs = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] t in self?.tick(t) }
        endObs = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            guard let self = self else { return }
            PodcastStore.saveResume(self.id, 0); self.playing = false; self.positionMs = 0; self.nowPlaying()
        }
        setupRemote()
        return nil
    }
    private func tick(_ t: CMTime) {
        guard player != nil, t.seconds.isFinite else { return }
        positionMs = Int64(t.seconds * 1000)
        ticks += 1
        if ticks % 5 == 0 && playing { PodcastStore.saveResume(id, positionMs) }
        if !counted && positionMs > 30_000 {
            // 2.7.0 listen count fix: counted only after the Worker answers ok == true; a failed send is kept and retried
            let i = id
            if PodcastPlayer.listenOK(i) { counted = true }
            else {
                PodcastPlayer.markPending(i)
                let now = Date().timeIntervalSince1970
                if now - lastListenTry >= 15 {
                    lastListenTry = now
                    Task { @MainActor [weak self] in
                        if await PodcastPlayer.sendListen(i), self?.id == i { self?.counted = true }
                    }
                }
            }
        }
        if ticks % 15 == 0 && playing { PodcastPlayer.retryPendingListens() }
    }

    // ---- 2.7.0 listen count: one confirmed send per member and episode ----
    private var lastListenTry: TimeInterval = 0
    private static var inFlight = Set<String>()
    private static var lastRetry: TimeInterval = 0
    private static func key(_ kind: String, _ epId: String) -> String { kind + "_" + (Graph.uid ?? "") + "_" + epId }
    static func listenOK(_ epId: String) -> Bool { UserDefaults.standard.bool(forKey: key("podListenOK", epId)) }
    static func markPending(_ epId: String) {
        if Graph.uid == nil || listenOK(epId) { return }
        UserDefaults.standard.set(true, forKey: key("podListenPending", epId))
    }
    /// Sends one listen; true when the Worker answered ok == true (then it is never sent again).
    @MainActor static func sendListen(_ epId: String) async -> Bool {
        if listenOK(epId) { return true }
        if Graph.uid == nil || inFlight.contains(epId) { return false }
        inFlight.insert(epId); defer { inFlight.remove(epId) }
        let r = await V250Api.post("/v250/podcast/listen", ["id": epId])
        if (r["ok"] as? Bool) == true {
            UserDefaults.standard.set(true, forKey: key("podListenOK", epId))
            UserDefaults.standard.removeObject(forKey: key("podListenPending", epId))
            return true
        }
        return false
    }
    /// Retries pending listens of this member (at most every 15 s): from the player tick and when the Podcast page opens.
    static func retryPendingListens() {
        guard let uid = Graph.uid else { return }
        let now = Date().timeIntervalSince1970
        if now - lastRetry < 15 { return }
        lastRetry = now
        let prefix = "podListenPending_" + uid + "_"
        let ids = UserDefaults.standard.dictionaryRepresentation().keys.filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
        if ids.isEmpty { return }
        Task { @MainActor in for i in ids { _ = await sendListen(i) } }
    }
    func pause() {
        player?.pause(); playing = false
        PodcastStore.saveResume(id, positionMs); nowPlaying()
    }
    func resume() {
        guard let p = player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        p.playImmediately(atRate: speed); playing = true; nowPlaying()
    }
    func seekTo(_ ms: Int64) {
        player?.seek(to: CMTime(seconds: Double(max(0, ms)) / 1000, preferredTimescale: 600)); positionMs = max(0, ms); nowPlaying()
    }
    func skip(_ delta: Int64) { let d = durationMs > 0 ? durationMs : Int64.max; seekTo(min(d, max(0, positionMs + delta))) }
    func setSpeed(_ label: String) {
        speed = Float(label.replacingOccurrences(of: "x", with: "")) ?? 1
        if playing { player?.rate = speed }
        nowPlaying()
    }
    func stop() {
        if player != nil && !id.isEmpty { PodcastStore.saveResume(id, positionMs) }
        player?.pause()
        if let o = timeObs { player?.removeTimeObserver(o) }
        reset()
    }
    private func reset() {
        if let o = endObs { NotificationCenter.default.removeObserver(o) }
        timeObs = nil; endObs = nil; statusObs = nil; player = nil
        id = ""; title = ""; playing = false; prepared = false; loading = false; positionMs = 0; durationMs = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
    private func nowPlaying() {
        guard !id.isEmpty else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: "Thekkepuram Podcast",
            MPMediaItemPropertyPlaybackDuration: Double(durationMs) / 1000,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(positionMs) / 1000,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? Double(speed) : 0.0,
        ]
    }
    private func setupRemote() {
        if remoteReady { return }
        remoteReady = true
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in self?.resume(); return .success }
        c.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.addTarget { [weak self] _ in self?.skip(-15_000); return .success }
        c.skipForwardCommand.addTarget { [weak self] _ in self?.skip(15_000); return .success }
    }
    /// Saves the episode for offline listening (removed with the episode after 30 days).
    func download(_ ep: Episode) async -> String {
        let r = await V250Api.get("/v250/podcast/url/" + ep.id)
        guard (r["ok"] as? Bool) == true, let s = r["url"] as? String, let u = URL(string: s) else { return (r["error"] as? String) ?? "Could not download this episode." }
        guard let (tmp, resp) = try? await URLSession.shared.download(from: u), (resp as? HTTPURLResponse)?.statusCode == 200 else { return "Could not download this episode." }
        let dest = PodcastStore.localFile(ep.id)
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.moveItem(at: tmp, to: dest) } catch { return "Could not download this episode." }
        return "Downloaded. It plays offline until the episode is removed."
    }
}

@MainActor
private enum V250CoverCache {
    static let cache: NSCache<NSString, UIImage> = V250CoverCache.makeCache()
    static func makeCache() -> NSCache<NSString, UIImage> {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 80
        return c
    }
    static func key(_ b64: String) -> NSString {
        let countPart = String(b64.count)
        let head = String(b64.prefix(32))
        let tail = String(b64.suffix(16))
        let joined = countPart + ":" + head + ":" + tail
        return joined as NSString
    }
    static func cached(_ b64: String) -> UIImage? {
        b64.isEmpty ? nil : cache.object(forKey: key(b64))
    }
    static func load(_ b64: String) async -> UIImage? {
        guard !b64.isEmpty else { return nil }
        let k = key(b64)
        if let hit = cache.object(forKey: k) { return hit }
        let decoded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let d = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
                  let raw = UIImage(data: d) else { return nil }
            return raw.preparingForDisplay() ?? raw
        }.value
        if let img = decoded { cache.setObject(img, forKey: k) }
        return decoded
    }
}

struct V250Cover: View {
    let tint: Tint
    var size: CGFloat = 54
    var b64: String = ""
    @State private var img: UIImage? = nil
    var body: some View {
        ZStack {
            Circle().fill(tint.color)
            if let shown = img ?? V250CoverCache.cached(b64) {
                Image(uiImage: shown).resizable().scaledToFill()
            } else {
                Image(systemName: "mic").font(.system(size: size * 0.42)).foregroundColor(.brandText)
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .task(id: b64) {
            guard !b64.isEmpty else { img = nil; return }
            if let hit = V250CoverCache.cached(b64) { img = hit; return }
            img = await V250CoverCache.load(b64)
        }
    }
}

func v250Share(_ text: String) {
    let vc = UIActivityViewController(activityItems: [text], applicationActivities: nil)
    guard let root = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
    var top = root
    while let p = top.presentedViewController { top = p }
    vc.popoverPresentationController?.sourceView = top.view
    top.present(vc, animated: true)
}

struct PodcastScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var feed = PodcastFeed()
    @State private var busy: String? = nil
    @State private var msg: String? = nil

    private func decide(_ e: Episode, _ action: String) {
        busy = e.id
        Task { @MainActor in
            let r = await V250Api.post("/v250/podcast/decide", ["id": e.id, "action": action])
            msg = (r["ok"] as? Bool) == true ? (action == "approve" ? "Approved. It is live now." : "Rejected and deleted.") : (r["error"] as? String ?? "Please try again.")
            busy = nil
        }
    }

    var body: some View {
        let admin = session.state.isAdmin
        let list = (feed.approved ?? []).sorted { $0.postedAt > $1.postedAt }
        Screen("Thekkepuram Podcast", onBack: { nav.back() }, subtitle: sectionSubtitle("podcast"), actions: {
            Pill(text: "Upload", icon: "plus", filled: true) { nav.go(.podcastUpload) }.padding(.trailing, fit(8))
        }) {
            // Admins only: every upload waits here (same card + Reject / Approve pills as Join approvals)
            if admin && !feed.pending.isEmpty {
                Heading("Pending approval")
                ForEach(feed.pending.sorted { $0.createdAt < $1.createdAt }) { e in
                    NtCard {
                        Text(e.title).font(.nt(size: 17, weight: .bold)).foregroundColor(.ink)
                        if !e.desc.isEmpty { Text(String(e.desc.prefix(240))).font(.nt(size: 14)).foregroundColor(Color.bodyInk) }
                        Text("By \(e.host) · \(e.minutes) min · \(String(format: "%.1f", Double(e.sizeBytes) / 1048576.0)) MB · \(timeAgo(e.createdAt))")
                            .font(.nt(size: 12)).foregroundColor(.muted)
                        Pill(text: "▶ Listen", filled: false, expand: true) { nav.go(.podcastEp(e.id)) }
                        HStack(spacing: fit(10)) {
                            Pill(text: "Reject", filled: false, enabled: busy == nil, expand: true) { decide(e, "reject") }
                            Pill(text: "Approve", filled: true, enabled: busy == nil, expand: true) { decide(e, "approve") }
                        }
                    }
                }
            }
            // The uploader sees their own upload while it waits
            if !admin {
                ForEach(feed.mine.filter { $0.status == "pending" }) { e in
                    NtCard {
                        HStack(spacing: fit(12)) {
                            V250Cover(tint: e.tint, b64: e.coverB64)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                                Text("Waiting for admin approval").font(.nt(size: 12)).foregroundColor(.muted)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            if let m = msg { Note(m) }
            if let first = list.first {
                GradientCard {
                    Text("New episode").font(.nt(size: 13)).foregroundColor(.white.opacity(0.85))
                    Text(first.title).font(.nt(size: 20, weight: .bold)).foregroundColor(.white)
                    HStack(spacing: 0) {
                        Button { nav.go(.podcastEp(first.id)) } label: {
                            HStack(spacing: fit(4)) {
                                Image(systemName: "play.fill").font(.system(size: fit(14))).foregroundColor(.brandText)
                                Text("Play").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                            }.padding(.horizontal, fit(14)).padding(.vertical, fit(8)).background(Capsule().fill(Color.white)).overlay(Capsule().stroke(Color.line, lineWidth: 1))
                        }.buttonStyle(.plain)
                        Text("   \(first.minutes) min").font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                    }.padding(.top, fit(8))
                }
            }
            Heading("All episodes")
            if feed.approved == nil {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24))
            } else if list.isEmpty {
                Empty("No episodes yet. Tap Upload to share the first one.")
            }
            ForEach(list) { e in
                let resume = PodcastStore.resumeMs(e.id)
                NtCard(onClick: { nav.go(.podcastEp(e.id)) }) {
                    HStack(spacing: fit(12)) {
                        V250Cover(tint: e.tint, b64: e.coverB64)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.title).font(.nt(size: 15, weight: .bold)).foregroundColor(.ink).lineLimit(2)
                            Text("\(e.host) · \(e.minutes) min · \(timeAgo(e.postedAt))").font(.nt(size: 12)).foregroundColor(.muted)
                            Text("Available until " + v250Dmy(e.availableUntil)).font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "play.circle.fill").font(.system(size: fit(34))).foregroundColor(.brandText)
                    }
                    HStack(spacing: fit(8)) {
                        TagChip("🎧 \(e.listens) listened"); TagChip("❤️ \(e.likes)")
                        if resume > 5000 { TagChip("▶ Resume " + v250Mmss(resume)) }
                    }
                }
            }
            Note("Episodes stream in the app and keep playing with the screen locked. Each episode is removed automatically 30 days after it is posted.")
        }
        .task { feed.start(admin: session.state.isAdmin) }
        .onAppear { PodcastPlayer.retryPendingListens() }   // 2.7.0: listens that failed to reach the server are sent again
        .onAppear { Graph.local205.markOpened("podcast") }   // 3.0.0 (build 46): opening Podcast clears its "new" badge
    }
}

struct PodcastPlayerScreen: View {
    @EnvironmentObject var nav: Nav
    let id: String
    @ObservedObject private var pl = PodcastPlayer.shared
    @State private var ep: Episode? = nil
    @State private var gone = false
    @State private var err: String? = nil
    @State private var liked = false
    @State private var likes = 0
    @State private var scrub: Double? = nil

    var body: some View {
        Screen("Thekkepuram Podcast", onBack: { nav.back() }) {
            if let e = ep { content(e) }
            else if gone { Empty("This episode is no longer available.") }
            else { ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24)) }
        }
        .onAppear { Graph.local205.markOpened("podcast") }   // 3.0.0 (build 46): opening an episode also clears the Podcast "new" badge
        .task {
            if let d = try? await Graph.db.collection("podcasts").document(id).getDocument(), d.exists {
                let e = Episode.from(d); ep = e; liked = PodcastStore.liked(e.id); likes = e.likes
            } else { gone = true }
        }
    }

    @ViewBuilder private func content(_ ep: Episode) -> some View {
        let mineNow = pl.id == ep.id
        let dur: Int64 = mineNow && pl.durationMs > 0 ? pl.durationMs : Int64(ep.minutes) * 60_000
        let pos: Int64 = mineNow ? pl.positionMs : PodcastStore.resumeMs(ep.id)
        NtCard {
            VStack(spacing: fit(6)) {
                V250Cover(tint: ep.tint, size: 140, b64: ep.coverB64)
                Text(ep.title).font(.nt(size: 18, weight: .bold)).foregroundColor(.brandText).multilineTextAlignment(.center).padding(.top, fit(8))
                Text(ep.host + " · " + v250Dmy(ep.postedAt)).font(.nt(size: 13)).foregroundColor(.muted)
                Text(ep.status == "approved" ? "Available until " + v250Dmy(ep.availableUntil) : "Waiting for admin approval").font(.nt(size: 12)).foregroundColor(.muted)
            }.frame(maxWidth: .infinity)
            Slider(value: Binding(get: { scrub ?? (dur > 0 ? min(1, max(0, Double(pos) / Double(dur))) : 0) }, set: { scrub = $0 }),
                   in: 0...1, onEditingChanged: { editing in
                       if !editing, let s = scrub { if mineNow { pl.seekTo(Int64(s * Double(dur))) }; scrub = nil }
                   }).tint(.brandText)
            HStack {
                Text(v250Mmss(pos)).font(.nt(size: 12)).foregroundColor(.muted)
                Spacer()
                Text(v250Mmss(dur)).font(.nt(size: 12)).foregroundColor(.muted)
            }
            HStack {
                Spacer()
                Pill(text: "15s", icon: "gobackward.15", filled: false) { if mineNow { pl.skip(-15_000) } }
                Spacer()
                Button {
                    if mineNow && pl.playing { pl.pause() }
                    else if mineNow && pl.prepared { pl.resume() }
                    else { Task { @MainActor in err = await pl.play(ep) } }
                } label: {
                    ZStack {
                        Circle().fill(Color.indigo).frame(width: fit(68), height: fit(68))
                        if mineNow && pl.loading { ProgressView().tint(.white) }
                        else { Image(systemName: mineNow && pl.playing ? "pause.fill" : "play.fill").font(.system(size: fit(30))).foregroundColor(.white) }
                    }
                }.buttonStyle(.plain).accessibilityLabel(mineNow && pl.playing ? "Pause" : "Play")
                Spacer()
                Pill(text: "15s", icon: "goforward.15", filled: false) { if mineNow { pl.skip(15_000) } }
                Spacer()
            }
            Text("Speed").font(.nt(size: 12)).foregroundColor(.muted)
            ChipRow(options: ["1x", "1.25x", "1.5x", "2x"], selected: pl.speedLabel) { pl.setSpeed($0) }
            if let e = err { Note(e) }
        }
        NtCard {
            Heading("About this episode")
            Text(ep.desc).font(.nt(size: 14)).foregroundColor(.ink)
            if ep.status == "approved" {
                HStack(spacing: fit(8)) {
                    Pill(text: (liked ? "❤️ " : "🤍 ") + "\(likes)", filled: liked) {
                        let on = !liked; liked = on; likes += on ? 1 : -1; PodcastStore.setLiked(ep.id, on)
                        Task { await V250Api.post("/v250/podcast/like", ["id": ep.id, "on": on]) }
                    }
                    Pill(text: "Download", icon: "arrow.down.circle", filled: false) { Task { @MainActor in err = await pl.download(ep) } }
                    Pill(text: "Share", icon: "square.and.arrow.up", filled: false) {
                        v250Share("Listen to \"" + ep.title + "\" on the Thekkepuram Podcast in NAMMALE THEKKEPURAM: " + Links.appStore)
                    }
                }
                Text("🎧 \(ep.listens) members listened").font(.nt(size: 12)).foregroundColor(.muted)
            }
        }
    }
}
