import SwiftUI
import PhotosUI
import AVFoundation
import UniformTypeIdentifiers
import FirebaseFirestore

// 2.5.0 (15 Dec 2026): #93 podcast upload (file or record, sent for admin approval) and #96 Ramadan mode (automatic).

final class PodcastRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var recording = false
    @Published var elapsed: TimeInterval = 0
    private var rec: AVAudioRecorder?
    private var timer: Timer?
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("podcast_rec.m4a")

    func start(_ done: @escaping (String?) -> Void) {
        AVAudioSession.sharedInstance().requestRecordPermission { ok in
            DispatchQueue.main.async {
                guard ok else { done("Allow the microphone to record."); return }
                do {
                    try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
                    try AVAudioSession.sharedInstance().setActive(true)
                    try? FileManager.default.removeItem(at: self.url)
                    let settings: [String: Any] = [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 44100,
                                                   AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000]
                    let r = try AVAudioRecorder(url: self.url, settings: settings)
                    r.delegate = self
                    guard r.record() else { done("Could not start recording."); return }
                    self.rec = r; self.recording = true; self.elapsed = 0
                    self.timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                        guard let self = self, let r = self.rec else { return }
                        self.elapsed = r.currentTime
                        let size = ((try? FileManager.default.attributesOfItem(atPath: self.url.path))?[.size] as? NSNumber)?.int64Value ?? 0
                        if size > 49 * 1_048_576 { self.stop() }   // stays under the 50 MB limit
                    }
                    done(nil)
                } catch { done("Could not start recording.") }
            }
        }
    }
    func stop() {
        if let r = rec { elapsed = r.currentTime; r.stop() }
        rec = nil; timer?.invalidate(); timer = nil; recording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct PodcastUploadScreen: View {
    @EnvironmentObject var nav: Nav
    @StateObject private var recorder = PodcastRecorder()
    @State private var source = "Upload audio file"
    @State private var file: URL? = nil
    @State private var fileBytes: Int64 = 0
    @State private var mime = "audio/mp4"
    @State private var minutes = 0
    @State private var title = ""
    @State private var desc = ""
    @State private var cover = ""
    @State private var notify = true
    @State private var busy = false
    @State private var progress = 0.0
    @State private var msg: String? = nil
    @State private var storageMsg = ""
    @State private var picking = false
    @State private var pickCover = false
    @State private var coverItem: PhotosPickerItem? = nil

    private var statusLine: String {
        if recorder.recording { return "Recording… " + v250Mmss(Int64(recorder.elapsed * 1000)) }
        if file != nil { return source == "Record on phone" ? "Your recording" : "Audio file ready" }
        return "No audio yet"
    }
    private func size(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? 0 }

    private func takeFile(_ u: URL) {
        let ok = u.startAccessingSecurityScopedResource()
        defer { if ok { u.stopAccessingSecurityScopedResource() } }
        let ext = u.pathExtension.isEmpty ? "m4a" : u.pathExtension.lowercased()
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("podcast_pick." + ext)
        try? FileManager.default.removeItem(at: dest)
        do { try FileManager.default.copyItem(at: u, to: dest) } catch { msg = "Could not read this file."; return }
        let s = size(dest)
        if s > 50 * 1_048_576 { msg = "Episodes can be up to 50 MB. Please choose a shorter or more compressed file."; file = nil; return }
        var m = UTType(filenameExtension: ext)?.preferredMIMEType ?? "audio/mp4"
        if !m.hasPrefix("audio/") { m = "audio/mp4" }
        mime = m
        let secs = CMTimeGetSeconds(AVURLAsset(url: dest).duration)
        minutes = secs.isFinite ? Int((secs + 59) / 60) : 0
        file = dest; fileBytes = s; msg = nil
    }
    private func takeRecording() {
        let s = size(recorder.url)
        if s > 0 { file = recorder.url; fileBytes = s; mime = "audio/mp4"; minutes = Int((recorder.elapsed + 59) / 60) }
    }
    private func submit() {
        guard let f = file else { return }
        busy = true; msg = nil; progress = 0
        Task { @MainActor in
            let c = await V250Api.post("/v250/podcast/create", [
                "title": title.trimmingCharacters(in: .whitespacesAndNewlines), "desc": desc.trimmingCharacters(in: .whitespacesAndNewlines),
                "sizeBytes": fileBytes, "minutes": max(1, minutes), "notify": notify, "coverB64": cover])
            guard (c["ok"] as? Bool) == true, let path = c["uploadPath"] as? String else {
                let e = (c["error"] as? String) ?? "Upload failed. Please try again."
                msg = e; if (c["full"] as? Bool) == true { storageMsg = e }
                busy = false; return
            }
            let r = await V250Api.put(path, file: f, mime: mime) { progress = $0 }
            busy = false
            if (r["ok"] as? Bool) == true {
                try? FileManager.default.removeItem(at: f)
                msg = "Sent. An admin will check it before it goes live."; file = nil; title = ""; desc = ""; cover = ""
            } else {
                let e = (r["error"] as? String) ?? "Upload failed. Please try again."
                msg = e; if (r["full"] as? Bool) == true { storageMsg = e }
            }
        }
    }

    var body: some View {
        Screen("Upload episode", onBack: { nav.back() }) {
            Note("Every episode is checked by an admin before it goes live, like posts.")
            if !storageMsg.isEmpty { NtCard { Text(storageMsg).font(.system(size: 14)).foregroundColor(.urgentRed) } }
            ChipRow(options: ["Upload audio file", "Record on phone"], selected: source) { if !recorder.recording { source = $0 } }
            NtCard {
                HStack(spacing: 12) {
                    V250Cover(tint: .pink, b64: cover)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusLine).font(.system(size: 15, weight: .semibold)).foregroundColor(.ink)
                        Text(file != nil ? "\(max(1, minutes)) min · \(String(format: "%.1f", Double(fileBytes) / 1048576.0)) MB (up to 50 MB)" : "Up to 50 MB per episode")
                            .font(.system(size: 12)).foregroundColor(.muted)
                    }
                    Spacer(minLength: 0)
                    if file != nil && !recorder.recording { TagChip("Ready") }
                }
                if busy { ProgressView(value: progress).tint(.indigo) }
                if source == "Record on phone" {
                    Pill(text: recorder.recording ? "Stop recording" : "Start recording", icon: recorder.recording ? "stop.fill" : "mic.fill",
                         filled: recorder.recording, expand: true) {
                        if recorder.recording { recorder.stop(); takeRecording() } else { file = nil; recorder.start { e in msg = e } }
                    }
                } else {
                    Pill(text: "Choose audio file", icon: "doc", filled: false, expand: true) { picking = true }
                }
            }
            Field("Episode title", Binding(get: { title }, set: { title = String($0.prefix(140)) }))
            Field("Short description", Binding(get: { desc }, set: { desc = String($0.prefix(600)) }), singleLine: false, minLines: 3)
            Pill(text: cover.isEmpty ? "Add cover photo" : "Change cover photo", icon: "photo", filled: false, expand: true) { pickCover = true }
            NtCard {
                SwitchRow(label: "Notify all members", checked: notify, sub: "When an admin approves it: New episode: " + String(title.prefix(40))) { notify = $0 }
                KeyValue("Available until", "30 days after approval (deleted automatically)")
            }
            PrimaryButton("Send for approval",
                          enabled: file != nil && title.trimmingCharacters(in: .whitespaces).count >= 3 && !recorder.recording && storageMsg.isEmpty,
                          busy: busy) { submit() }
            if let m = msg { Note(m) }
            Note("Audio is stored in Cloudflare R2 on FCB's Cloudflare account and streamed to members; episode details stay in Firestore.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { res in
            if case .success(let u) = res { takeFile(u) }
        }
        .photosPicker(isPresented: $pickCover, selection: $coverItem, matching: .images)
        .onChange(of: coverItem) { item in
            guard let item = item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                   let d = DiaryImg.compress(img, maxSide: 400, maxBytes: 60_000) { cover = d.base64EncodedString() }
            }
        }
        .task {
            let s = await V250Api.get("/v250/podcast/status")
            storageMsg = s["message"] as? String ?? ""
        }
        .onDisappear { if recorder.recording { recorder.stop() } }
    }
}

// MARK: - #96 Ramadan mode (automatic: Umm al-Qura calendar, config/ramadan.shiftDays for a different UAE moon sighting)
enum RamadanMode {
    private static var refreshed = false
    static var shift: Int { UserDefaults.standard.integer(forKey: "v250_ramadan_shift") }
    static func refreshOnce() { if refreshed { return }; refreshed = true; Task { await refreshShift() } }
    static func refreshShift() async {
        guard let d = try? await Graph.db.document("config/ramadan").getDocument().data() else { return }
        let s = (d["shiftDays"] as? NSNumber)?.intValue ?? 0
        UserDefaults.standard.set(max(-2, min(2, s)), forKey: "v250_ramadan_shift")
    }
    private static func hijri() -> DateComponents {
        var c = Calendar(identifier: .islamicUmmAlQura); c.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
        return c.dateComponents([.year, .month, .day], from: Date().addingTimeInterval(Double(-shift) * 86_400))
    }
    /// Day of Ramadan (1...30) while Ramadan is on, else 0 (switches off after Eid by itself).
    static func day() -> Int { let h = hijri(); return h.month == 9 ? (h.day ?? 0) : 0 }
    static func year() -> Int { hijri().year ?? 0 }
    static func duaFor(_ day: Int) -> Dua {
        if day >= 21 { return Duas.afuww }
        let rot = Duas.important.filter { !$0.ref.isEmpty }
        guard !rot.isEmpty else { return Duas.afuww }
        return rot[((day - 1) % rot.count + rot.count) % rot.count]
    }
}

private func ramadanBox(_ t: String, _ v: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
        Text(t).font(.system(size: 12)).foregroundColor(.muted)
        Text(v).font(.system(size: 18, weight: .bold)).foregroundColor(.indigo)
    }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 14).fill(Color.lavenderChip))
}

/// Home card while Ramadan is on (hidden the rest of the year). Same NtCard + lavender boxes as the 2.3.1 Prayer-tab Ramadan card.
struct RamadanHomeCard: View {
    let onOpen: () -> Void
    @ObservedObject private var loc = Loc.shared
    @State private var now = Date()
    @Environment(\.scenePhase) private var scenePhase
    init(onOpen: @escaping () -> Void) { self.onOpen = onOpen; RamadanMode.refreshOnce() }
    var body: some View {
        let day = RamadanMode.day()
        if day > 0 {
            let t = Prayer.times(now, lat: loc.place.lat, lng: loc.place.lng)
            let c = Calendar.current.dateComponents([.hour, .minute], from: now)
            let nm = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            let fajrM = Int(t.fajr * 60), magM = Int(t.maghrib * 60)
            let iftarNext = nm >= fajrM && nm < magM
            let left = nm < fajrM ? fajrM - nm : (nm < magM ? magM - nm : 1440 - nm + fajrM)
            NtCard(onClick: onOpen) {
                HStack { Heading("🌙 Ramadan Mubarak"); Spacer(); TagChip("Day \(day)") }
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    Text(iftarNext ? "Iftar in " : "Sehri ends in ").font(.system(size: 13)).foregroundColor(.muted)
                    Text(left >= 60 ? "\(left / 60)h \(left % 60)m" : "\(left)m").font(.system(size: 24, weight: .bold)).foregroundColor(.indigo)
                }
                HStack(spacing: 10) { ramadanBox("Sehri ends", Prayer.hm(t.fajr)); ramadanBox("Iftar", Prayer.hm(t.maghrib)) }
                Text("Juz \(DuaStore.localJuz(RamadanMode.year()).count) of 30 read · today's dua ›").font(.system(size: 12)).foregroundColor(.muted)
            }
            .padding(.horizontal, 16)
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    now = Date()
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                }
            }
        }
    }
}

struct RamadanScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var year = RamadanMode.year()
    @State private var done: [Int] = DuaStore.localJuz(RamadanMode.year())
    @State private var reminders = Graph.local.prayerAlertsOn && Graph.local.prayerAlert("Fajr") && Graph.local.prayerAlert("Maghrib")

    var body: some View {
        let day = max(1, RamadanMode.day())
        Screen("Ramadan", onBack: { nav.back() }) {
            GradientCard {
                Text("Ramadan · Day \(day)").font(.system(size: 13)).foregroundColor(.white.opacity(0.85))
                Text("Juz \(done.count) of 30 read").font(.system(size: 26, weight: .bold)).foregroundColor(.white)
                Text("Read one juz a day to finish the Qur'an this Ramadan.").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            NtCard {
                Heading("Juz tracker")
                VStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(1...6, id: \.self) { col in
                                let j = row * 6 + col
                                let on = done.contains(j)
                                Text("\(j)").font(.system(size: 14, weight: .semibold)).foregroundColor(on ? .white : .indigo)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(on ? Color.indigo : Color.lavenderChip))
                                    .overlay(Circle().stroke(Color.violet, lineWidth: j == day ? 2 : 0))
                                    .onTapGesture {
                                        if on { done.removeAll { $0 == j } } else { done.append(j) }
                                        DuaStore.saveJuz(year, done)
                                    }
                                if col < 6 { Spacer(minLength: 0) }
                            }
                        }
                    }
                }
                Note("Tap a juz when you finish it. Today's juz has a ring.")
            }
            Heading("Today's Ramadan dua")
            DuaCard(d: RamadanMode.duaFor(day))
            NtCard {
                SwitchRow(label: "Sehri and Iftar reminders", checked: reminders, sub: "Uses the Fajr and Maghrib prayer alerts") { on in
                    reminders = on
                    if on { Graph.local.prayerAlertsOn = true }
                    Graph.local.setPrayerAlert("Fajr", on); Graph.local.setPrayerAlert("Maghrib", on)
                    Task { await PrayerAlerts.reschedule() }
                }
                Pill(text: "Iftar meet-ups in Events", icon: "calendar", filled: false, expand: true) { nav.go(.cat("events")) }
            }
            Note("Ramadan mode turns on by itself on 1 Ramadan and off after Eid. FCB Dubai can move it by a day if the UAE moon sighting differs.")
        }
        .task {
            await RamadanMode.refreshShift()
            if let r = await DuaStore.remoteJuz(year), Set(r) != Set(done) { done = r }
        }
    }
}
