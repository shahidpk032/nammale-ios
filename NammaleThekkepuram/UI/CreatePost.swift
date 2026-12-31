import SwiftUI
import PhotosUI
import AVFoundation
import CoreLocation

// Port of ui/CreatePost.kt: create / edit / AI-draft review, category fields, location picker, photo, priority.

struct Pin: Equatable { let lat: Double; let lng: Double }

private func pinMap(_ p: Pin) -> Doc { ["lat": p.lat, "lng": p.lng] }

@MainActor
final class CreatePostModel: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published var cat: Cat = .help
    @Published var catLocked = false
    @Published var editId: String? = nil
    @Published var loading = false
    @Published var title = ""
    @Published var details = ""
    @Published var area = ""
    @Published var emirate = "DXB"
    @Published var urgent = false
    @Published var phone = ""
    @Published var pin: Pin? = nil
    @Published var schoolPin: Pin? = nil
    @Published var homePin: Pin? = nil
    @Published var photo: Data? = nil
    @Published var morePhotos: [Data] = []       // 3.1.0 Classifieds: photos 2 to 4
    @Published var photosTouched = false         // 3.1.0: the member added or removed a photo
    @Published var photosLocked = false          // 3.1.0: saved photos could not be loaded, keep as is
    var pics: [Data] { (photo.map { [$0] } ?? []) + morePhotos }
    @Published var existing: Post? = nil
    @Published var removePhoto = false            // 2.2.2: edit can drop the current photo
    @Published var improving = false              // 2.2.2: Improve with AI
    @Published var improved: ImproveResult? = nil
    /// category fields as plain text (bloodGroup, hospital, rent, role, masjid, school, time ...)
    @Published var x: [String: String] = [:]
    @Published var aiBusy = false
    @Published var aiMessage: String? = nil
    @Published var aiDraft = false
    @Published var spamScore: Double = 0
    @Published var dupAck = false                 // 2.3.0 #46
    @Published var dupAlert: DupInfo? = nil
    var quiet: Set<String> = []                  // 2.8.0 quiet auto-fill: fields already filled once
    var dupOf = ""                                 // 2.4.0 #82: "Post anyway" on a likely duplicate -> admin review
    @Published var recording = false
    @Published var busy = false
    @Published var error: String? = nil
    @Published var done = false
    /// 2.0.5: true when the post went live at once (general post)
    @Published var published = false
    @Published var limitReached = false
    @Published var logo: Data? = nil               // 3.0.0: the organiser's logo on a designed event card
    @Published var cardPhoto: Data? = nil          // 3.0.0: picture behind the Photo and Split card styles
    @Published var adminExpiryChoice = "Default"   // 2.9.4 admin custom expiry on create
    /// Home Important: "Mark as Important" switch, OFF by default (Help, Blood, Demise only)
    @Published var markImportant = HomeImportant.toggleDefault
    @Published var adminExpiryMs: Int64? = nil

    private var started = false
    private var recorder: AVAudioRecorder?
    private var recFile: URL?

    func f(_ k: String) -> String { x[k] ?? "" }
    func setX(_ k: String, _ v: String) { x[k] = v }
    func bindX(_ k: String, _ max: Int = 200) -> Binding<String> {
        Binding(get: { self.x[k] ?? "" }, set: { self.x[k] = String($0.prefix(max)) })
    }

    func start(catId: String?, share: Bool, editId: String?, urgent: Bool = false, jobType: String? = nil) {
        if started { return }
        started = true
        let me = Graph.me
        cat = Cat.of(catId); catLocked = catId != nil; emirate = me.emirate; area = ""; phone = me.phone
        // 2.0.4: emergency (urgent) alerts are admin-only
        self.urgent = urgent && Graph.isAdmin
        x = ["familyCountry": "971"]
        if Cat.of(catId) == .jobs && JobsLogic.typeOf(jobType) == JobsLogic.seeker { x["jobType"] = JobsLogic.seeker }   // 2.8.4
        self.editId = editId; loading = editId != nil
        if let id = editId { launch { await self.loadForEdit(id) } }
        else if catId == nil && !share { launch { await self.smartDefaults() } }   // 2.6.0 #101
        if editId == nil { V280Quiet.catChanged(self) }   // 2.8.0: rooms / rides start on the member's emirate
        if editId == nil && !share, let w = Draft300.take() { applyMessage(w) }   // 3.0.0: a WhatsApp message read on the Paste page fills this new post
        // 2.8.2 build 24: share == true opens with what the share extension kept (text, photo, voice note), like Android
        if editId == nil && share { launch { await self.draftFromShare() } }
    }

    /// 3.0.0: name, masjid, time, blood group, rent, phone ... found in a WhatsApp message, without internet. The member checks and can change all of it.
    func applyMessage(_ w: WaMessage) {
        let id = w.kind == "car" ? "classifieds" : w.kind
        let c = Cat.postable.first { $0.rawValue == id } ?? cat
        func put(_ k: String, _ v: String) { if !v.isBlank { x[k] = v } }
        switch c {
        case .demise:
            put("deceasedName", w.f("name")); put("masjid", w.f("masjid")); put("prayerTime", w.f("time")); put("janazahLocation", w.f("map"))
            if !w.f("phone").isBlank { for (k, v) in Family.split(w.f("phone"), "") { x[k] = v } }
        case .blood: put("bloodGroup", w.f("bloodGroup")); put("hospital", w.f("hospital")); put("unitsNeeded", w.f("unitsNeeded"))
        case .rooms: put("rent", w.f("price"))
        case .events: put("eventDate", w.f("eventDate"))
        case .classifieds: put("price", w.f("price"))
        default: break
        }
        if !catLocked { cat = c }
        title = w.f("title").take(140).ifBlank(title)
        details = w.text.ifBlank(details)
        if !w.f("emirate").isBlank { emirate = w.f("emirate") }
        // the number in the message is the contact, except on Demise News (it is the family's) and when it is not a UAE mobile
        if c != .demise && PhoneRules295.isUaeMobile(w.f("phone")) { phone = w.f("phone") }
    }

    /// 3.0.0: new events start with a designed card; a picture chosen or shared by the organiser, and older events, use their own picture.
    var cardKind300: String { f("cardKind").ifBlank(editId == nil && photo == nil ? "design" : "upload") }

    /// 2.6.0 #101 smart defaults (no AI call, no new UI): a new post opened without a category starts on the category this
    /// member posts most often, and the area of their latest post. Only fills what the member has not touched yet.
    private func smartDefaults() async {
        let mine = Array(((try? await Graph.posts.mineOnce()) ?? []).prefix(20))
        if mine.isEmpty { return }
        var counts: [Cat: Int] = [:]
        for p in mine where Cat.postable.contains(p.cat) { counts[p.cat, default: 0] += 1 }
        let top = counts.max { $0.value < $1.value }?.key
        let lastArea = mine.first { !$0.area.isBlank }?.area ?? ""
        if aiDraft || !title.isBlank || !details.isBlank { return }   // also when a pasted message filled the form
        if cat == .help, let t = top { cat = t }
        if area.isBlank { area = lastArea }
    }

    private func loadForEdit(_ id: String) async {
        guard let p = await Graph.posts.get(id), p.posterUid == Graph.uid || Graph.isAdmin else {
            loading = false; error = "This post cannot be edited."; return
        }
        var strings: [String: String] = [:]
        for (k, v) in p.x {
            if v is String || v is NSNumber || v is [Any] { strings[k] = anyText(v) }
        }
        if let m = p.x["moneyHelp"] as? Bool { strings["moneyHelp"] = m ? "yes" : "no" }
        if p.cat == .events {
            strings["needReg"] = p.needsReg304 ? "yes" : "no"   // 3.0.4
            strings["feeAmount"] = p.feeAmount > 0 ? (p.feeAmount.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(p.feeAmount)) : String(p.feeAmount)) : "0"
            strings["kidsFreeUnder"] = String(p.kidsFreeUnder305)
        strings["organizerMode"] = p.organizedByFcb ? "fcb" : ((!p.organizerName.isEmpty || !p.organizerLogoUrl.isEmpty) ? "other" : "none")
        strings["organizerName"] = p.organizerName
        strings["organizerLogoUrl"] = p.organizerLogoUrl
        }
        if p.cat == .events {
            // 3.0.0: the parts of a designed card, so it can be changed later
            if p.xs("cardKind") == "design" { logo = await Graph.posts.photoBytes(p.id + "_logo"); cardPhoto = await Graph.posts.photoBytes(p.id + "_bg") }
        }
        // 3.1.0: all saved photos of a Classifieds post, so each one can be kept or removed
        if ClassifiedPhotos.on(p.cat, itemType: p.xs("itemType")) {
            let n = ClassifiedPhotos.countOf(p)
            var got: [Data] = []
            if n >= 1 {
                for idx in 1...n {
                    if let b = await ClassifiedPhotos.load(p, index: idx) { got.append(b) }
                }
            }
            if got.count == n {
                photo = got.first
                morePhotos = Array(got.dropFirst())
            } else {
                photosLocked = true
            }
        }
        let timing = p.x.sub("timing")
        strings["kind"] = timing.str("kind"); strings["time"] = timing.str("time"); strings["days"] = timing.str("days")
        // 2.0.4: split the relative's E.164 number back into country code + local number for the country picker
        for (k, v) in Family.split(strings["familyContact"] ?? "", strings["familyCountry"] ?? "") { strings[k] = v }
        func pinOf(_ k: String) -> Pin? {
            let m = p.x.sub(k); if let a = m.num("lat"), let b = m.num("lng") { return Pin(lat: a, lng: b) }; return nil
        }
        loading = false; cat = p.cat; catLocked = true; existing = p; title = p.title; details = p.description
        area = p.area; emirate = p.emirate.ifBlank(emirate); urgent = p.priority == "urgent" && p.cat != .demise && Graph.isAdmin
        phone = p.contactPhone.ifBlank(phone)
        if let a = p.lat, let b = p.lng { pin = Pin(lat: a, lng: b) } else { pin = pinOf("mapPin") }
        schoolPin = pinOf("schoolLocation"); homePin = pinOf("homeLocation"); x = strings
    }

    // ---------- AI: share-in from WhatsApp (2.8.2 build 24, iPhone share extension) ----------
    /// Port of Android draftFromShare: the shared text fills the details at once, a shared photo / poster becomes the
    /// post photo (compressed like any post photo), then the quiet AI draft runs on text + photo + voice note.
    private func draftFromShare() async {
        guard let s = ShareStore.take() else { return }
        aiBusy = true; aiMessage = nil
        details = s.text.take(4000)
        if !s.text.isBlank { applyMessage(WaReader.read(s.text)) }   // 3.0.0: filled at once on the phone; the AI draft below then improves it
        if let img = s.image { setPhoto(img) }
        applyOutcome(await AI.draftFromShare(text: s.text, jpeg: photo ?? s.image, audio: s.audio, audioMime: s.audioMime),
                     keepText: s.text, voice: s.audio != nil)
    }

    // ---------- AI: Malayalam voice ----------
    private func applyOutcome(_ r: AiOutcome<AiDraft>, keepText: String = "", voice: Bool = false) {
        switch r {
        case let .ok(d, _): applyDraft(d, voice: voice, keepText: keepText)
        case let .limit(m), let .error(m):
            aiBusy = false; aiMessage = m; details = details.ifBlank(keepText)
            if !keepText.isBlank { applyMessage(WaReader.read(keepText)) }   // 3.0.0 build 47: keep what the phone read
        }
    }

    private func applyDraft(_ d: AiDraft, voice: Bool = false, keepText: String = "") {
        if !catLocked, let c = Cat.postable.first(where: { $0.rawValue == d.category }) { cat = c }
        for (k, v) in d.fields { x[k] = anyText(v) }
        if !d.descriptionMl.isBlank { x["descriptionMl"] = d.descriptionMl }
        // 2.6.0: a draft made from audio is a voice post; keep the AI draft body before the member's edits for the server
        if voice {
            x["source"] = "voice"
            let raw = d.description.ifBlank(d.transcriptMl)
            if !raw.isBlank { x["rawText"] = raw.take(4000) }
        }
        aiBusy = false; aiDraft = true; spamScore = d.spamScore
        // 3.0.0 build 47: a WhatsApp message shared in is read on the phone; what the phone read wins over the smart draft,
        // so the deceased (with age), masjid, janaza time and the other fields stay exactly as written in the message.
        var draftTitle = d.title
        if !keepText.isBlank {
            let w = WaReader.read(keepText)
            if !catLocked && w.kind != "news", let wc = Cat.postable.first(where: { $0.rawValue == (w.kind == "car" ? "classifieds" : w.kind) }) { cat = wc }
            func keep(_ k: String, _ v: String) { if !v.isBlank { x[k] = v } }
            switch cat {
            case .demise:
                keep("deceasedName", w.f("name")); keep("masjid", w.f("masjid")); keep("prayerTime", w.f("time")); keep("janazahLocation", w.f("map"))
                if !w.f("name").isBlank { draftTitle = w.f("title") }
                else {   // no name read on the phone: still clean the smart draft
                    let fx = WaReader.fixDemise(keepText, name: x["deceasedName"] ?? "", title: d.title, masjid: x["masjid"] ?? "", time: x["prayerTime"] ?? "")
                    x["deceasedName"] = fx[0]; draftTitle = fx[1]; x["masjid"] = fx[2]; x["prayerTime"] = fx[3]
                }
            case .blood: keep("bloodGroup", w.f("bloodGroup")); keep("hospital", w.f("hospital")); keep("unitsNeeded", w.f("unitsNeeded"))
            case .rooms: keep("rent", w.f("price"))
            case .events: keep("eventDate", w.f("eventDate"))
            case .classifieds: keep("price", w.f("price"))
            default: break
            }
        }
        title = draftTitle.ifBlank(title); details = !keepText.isBlank ? keepText.take(4000) : d.description.ifBlank(details)
        area = d.area.ifBlank(area)
        if EMIRATES.contains(where: { $0.code == d.emirate }) { emirate = d.emirate }
        urgent = (d.priority == "urgent" || urgent) && Graph.isAdmin
        aiMessage = "Draft ready. Check every field before you post."
    }

    func toggleRecording() {
        if recording { stopRecording(); return }
        AVAudioSession.sharedInstance().requestRecordPermission { ok in
            Task { @MainActor in
                if ok { self.startRecording() } else { Toast.show("Microphone permission is needed for voice posts") }
            }
        }
    }

    private func startRecording() {
        if recording { return }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try s.setActive(true)
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("voice")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let f = dir.appendingPathComponent("note_\(nowMs()).wav")
            // 16 kHz mono PCM WAV: a format Gemini reads directly (Android sends AAC ADTS)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            ]
            let r = try AVAudioRecorder(url: f, settings: settings)
            r.delegate = self
            guard r.record(forDuration: TimeInterval(MAX_VOICE_SECONDS)) else { throw AppError("record") }
            recorder = r; recFile = f
            recording = true
            aiMessage = "Recording… speak in Malayalam (up to \(MAX_VOICE_SECONDS) seconds), then tap Stop."
        } catch {
            recording = false; aiMessage = "Could not start recording."
        }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in self.finishRecording() }
    }

    func stopRecording() { recorder?.stop() }      // the delegate finishes the work

    private func finishRecording() {
        guard recorder != nil else { return }
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let f = recFile
        recording = false; aiBusy = true; aiMessage = nil
        launch {
            let bytes = f.flatMap { try? Data(contentsOf: $0) }
            if let f = f { try? FileManager.default.removeItem(at: f) }     // voice notes are sent to AI once, then discarded
            guard let b = bytes, b.count >= 800 else { self.aiBusy = false; self.aiMessage = "Nothing was recorded."; return }
            self.applyOutcome(await AI.voiceToPost(b, mime: "audio/wav"), voice: true)
        }
    }

    /// 2.2.2: Improve with AI (free Worker): cleaner title + details, plus hints for missing details.
    func improve() {
        if improving { return }
        improving = true
        var f = x
        f["area"] = area; f["emirate"] = emirateName(emirate); f["contactPhone"] = phone
        let c = cat.rawValue, t = title, d = details
        launch {
            let r = await V222Api.improve(cat: c, title: t, description: d, fields: f)
            self.improving = false
            if let r = r { self.improved = r } else { Toast.show("Could not improve right now. Please try again.") }
        }
    }
    func applyImproved() {
        if let r = improved {
            if !r.title.isBlank { title = String(r.title.prefix(140)) }
            if !r.description.isBlank { details = String(r.description.prefix(4000)) }
        }
        improved = nil
    }

    func setPhoto(_ data: Data?) {
        removePhoto = false
        let bytes = data.flatMap { Images.compress($0) }
        photo = bytes
        error = bytes == nil ? "That photo could not be read." : nil
    }

    /// 3.1.0 Classifieds: up to 4 photos, picked together or one by one
    func addPhotos(_ items: [Data]) {
        let room = max(ClassifiedPhotos.max - pics.count, 0)
        if items.count > room { error = "Up to \(ClassifiedPhotos.max) photos." }
        for raw in items.prefix(room) {
            if let b = Images.compress(raw) {
                let list = ClassifiedPhotos.add(pics, picked: [b])
                photo = list.first
                morePhotos = Array(list.dropFirst())
                photosTouched = true
            } else {
                error = "One photo could not be read."
            }
        }
    }

    func removePhotoAt(_ index: Int) {
        var list = pics
        guard list.indices.contains(index) else { return }
        list.remove(at: index)
        photo = list.first
        morePhotos = Array(list.dropFirst())
        photosTouched = true
    }

    // ---------- submit ----------
    private func validate() -> String? {
        let ph = Phone.normalise(phone)
        // Demise News has no poster contact number (condolences use only the relative's number)
        if cat != .demise {
            if !Phone.isValid(ph) { return "Enter a valid contact number" }
            // 2.9.5: post contact number must be a UAE mobile; alternative number may be Indian only on Demise News / Jobs
            if !Graph.isAdmin && !PhoneRules295.isUaeMobile(phone) { return PhoneRules295.uaeOnlyMessage }
        }
        let alt295 = f("altPhone")
        if !alt295.isBlank && !PhoneRules295.alternativeOk(cat.rawValue, alt295) {
            return PhoneRules295.allowsAlternative(cat.rawValue) ? "Enter a valid alternative contact number, or leave it empty" : PhoneRules295.uaeOnlyMessage
        }
        if cat == .blood && (f("bloodGroup").isBlank || f("hospital").isBlank) { return "Choose the blood group and enter the hospital" }
        // 2.0.6: only the name is required on Demise News; masjid, janaza prayer time and the relative's number are optional
        if cat == .demise && f("deceasedName").isBlank {
            return "Enter the name of the deceased"
        }
        if cat == .events && parseDate(f("eventDate")) == nil { return "Choose the event date" }
        if cat == .events, f("needReg") != "no", let err = EventReminderLogic.validateRegistrationLastDate(f("registrationLastDate"), eventDate: f("eventDate")) { return err }
        if cat == .ladiesDiscount && (f("shop").isBlank || f("offer").isBlank) { return "Enter the shop and the offer" }
        if cat == .ladiesDiscount && parseDate(f("validity")) == nil { return "Choose the date it is valid till" }
        if cat == .schoolUniform && (f("school").isBlank || f("size").isBlank) { return "Enter the school and the size" }
        if cat == .schoolBook && f("grade").isBlank { return "Enter the grade" }
        if cat == .demise && !familyNumber().isBlank && !Phone.isValid(familyNumber()) {
            return "Enter the relative's WhatsApp number with the right country code, or leave it empty"
        }
        if cat.isCarpool && (f("carpoolFrom").isBlank || f("carpoolTo").isBlank) { return "Enter where from and where to" }
        if cat.isCarpool && f("carpoolTime").trimmed.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) == nil {
            return "Choose the time"
        }
        if cat.isRide && f("school").isBlank { return "Enter the school" }
        if cat.isRide && f("time").trimmed.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) == nil {
            return "Choose the time"
        }
        if cat == .jobs && !f("contactEmail").isBlank && !Outbound.isEmail(f("contactEmail")) { return "Enter a valid contact email, or leave it empty" }
        if cat == .jobs && f("jobType") == JobsLogic.seeker && f("role").isBlank { return "Enter the job you are looking for" }   // 2.8.4
        // 2.8.5: Hajj & Umrah companions / Carry for me: travel date is mandatory (the post disappears on that date)
        if cat.isTravel, let e = TravelLogic.error(parseDate(f("travelDate")), todayStart: TravelLogic.todayStartMs()) { return e }
        if cat == .carry && f("canCarry").isBlank { return "Enter what you can carry" }
        if cat == .gems && f("price").isBlank { return "Enter the entry price, or Free" }   // 2.8.7
        if autoTitle().trimmed.count < 3 { return "Enter a title" }
        return nil
    }

    private func autoTitle() -> String {
        if !title.isBlank { return title }
        switch cat {
        case .demise: return f("deceasedName")
        case .blood: return f("bloodGroup").isBlank ? "" : "\(f("bloodGroup")) blood needed at \(f("hospital"))"
        case .ladiesDiscount: return "\(f("shop")): \(f("offer"))"
        case .schoolUniform: return "Uniform, \(f("school")), size \(f("size"))"
        case .schoolRideRequest: return "Pick-up & drop needed: \(f("school"))"
        case .schoolRideOffer: return "Seats available: \(f("school"))"
        case .carpoolOffer: return "Ride offered: \(f("carpoolFrom").trimmed) to \(f("carpoolTo").trimmed) at \(f("carpoolTime").trimmed)"
        case .hajj: return "\(f("tripType").ifBlank("Umrah")) on \(f("travelDate").trimmed)"   // 2.8.5
        case .carry: return "\(f("direction").ifBlank(TravelLogic.CARRY_DIRECTIONS[0])) on \(f("travelDate").trimmed)"
        case .seniorTravel: return "\(f("direction").ifBlank(TravelLogic.CARRY_DIRECTIONS[0])) \(f("flightNumber").trimmed) on \(f("travelDate").trimmed)"
        case .carpoolRequest: return "Anyone going from \(f("carpoolFrom").trimmed) to \(f("carpoolTo").trimmed) at \(f("carpoolTime").trimmed)?"
        default: return ""
        }
    }

    /// Category fields saved on the post. 2.0.4: new categories add their keys here (and to Post.categoryKeys).
    private func categoryFields() -> Doc {
        let keys: [String]
        switch cat {
        case .blood: keys = ["bloodGroup", "hospital", "unitsNeeded", "neededBy"]
        case .rooms: keys = ["rent", "roomType"]
        case .jobs: keys = f("jobType") == JobsLogic.seeker ? ["role", "experience", "profession"] : ["role", "company", "profession"]   // 2.8.4
        case .events: keys = ["eventDate", "venue"]
        case .demise: keys = ["deceasedName", "masjid", "prayerTime", "janazahLocation", "familyContact"]
        case .ladies: keys = ["ladiesCategory"]
        case .ladiesDiscount: keys = ["shop", "offer", "validity"]
        case .schoolBook: keys = ["grade", "school", "curriculum", "subject", "condition", "mode"]
        case .schoolUniform: keys = ["school", "size", "condition", "mode"]
        case .schoolRideRequest: keys = ["school", "homeArea", "children"]
        case .schoolRideOffer: keys = ["school", "routeArea", "seatsFree"]
        case .schoolTuition: keys = ["mode", "subject", "grade", "timings"]
        case .schoolMadrasa: keys = ["mode", "madrasaName", "ages", "timings"]
        case .carpoolOffer: keys = ["carpoolFrom", "carpoolTo", "carpoolTime", "carpoolDays", "carpoolFor", "seatsFree"]
        case .carpoolRequest: keys = ["carpoolFrom", "carpoolTo", "carpoolTime", "carpoolDays", "carpoolFor", "seatsNeeded"]
        case .hajj: keys = ["tripType", "travelDate", "groupName"]   // 2.8.5
        case .carry: keys = ["direction", "travelDate", "airports", "canCarry"]
        case .seniorTravel: keys = ["direction", "flightNumber", "airports", "travelDate"]
        case .memberPicks: keys = ["pickCategory"]
        case .freebies: keys = ["eventDate"]
        case .gems: keys = ["mapsUrl", "price"]   // 2.8.7
        default: keys = []
        }
        var m: Doc = [:]
        for k in keys { let v = f(k).trimmed; if !v.isBlank { m[k] = v.take(200) } }
        if cat.isCarpool && m["carpoolFor"] == nil { m["carpoolFor"] = "work" }
        if cat == .hajj && m["tripType"] == nil { m["tripType"] = "Umrah" }   // 2.8.5 chip defaults
        if cat == .memberPicks && m["pickCategory"] == nil { m["pickCategory"] = "Doctors" }   // 3.0.0: the chip shown as chosen on the form
        if cat == .seniorTravel && m["direction"] == nil { m["direction"] = TravelLogic.CARRY_DIRECTIONS[0] }
        if cat == .carry && m["direction"] == nil { m["direction"] = TravelLogic.CARRY_DIRECTIONS[0] }
        if (cat == .schoolTuition || cat == .schoolMadrasa) && m["mode"] == nil { m["mode"] = "offer" }
        if cat == .demise {
            // 2.0.6: saved even when empty, so clearing an optional field on edit also clears it on the saved post
            m["masjid"] = f("masjid").trimmed.take(200)
            m["prayerTime"] = f("prayerTime").trimmed.take(200)
            m["familyContact"] = familyNumber()
            m["familyCountry"] = familyDial()
        }
        if cat == .jobs { m["jobType"] = JobsLogic.typeOf(f("jobType")) }   // 2.8.4 vacancy | seeker
        if cat == .jobs { m["contactEmail"] = String(f("contactEmail").trimmed.prefix(120)) }   // 2.5.0 (saved even when empty, so clearing it on edit clears it)
        if cat == .jobs { m["skills"] = Array(f("skills").split(separator: ",").map { String($0).trimmed }.filter { !$0.isBlank }.prefix(8)) }
        if cat == .demise, let p = pin { m["mapPin"] = pinMap(p) }
        if cat.isRide {
            m["timing"] = ["kind": f("kind").ifBlank("both"), "time": f("time").trimmed, "days": f("days").trimmed.take(60)]
            if let p = schoolPin { m["schoolLocation"] = pinMap(p) }
            if let p = homePin { m["homeLocation"] = pinMap(p) }
        }
        if !f("descriptionMl").isBlank { m["descriptionMl"] = f("descriptionMl").take(2000) }
        // 2.6.0: voice posts are marked for the server (cleaned_text), with the AI draft body before the member's edits
        if f("source") == "voice" {
            m["source"] = "voice"
            if !f("rawText").isBlank { m["rawText"] = f("rawText").take(4000) }
        }
        // 2.0.5: Help that involves money or charity waits for an admin (chip or keyword scan)
        if cat == .help { m["moneyHelp"] = f("moneyHelp") == "yes" || Approval.mentionsMoney("\(title) \(details) \(f("descriptionMl"))") }
        if cat == .events {
            m["askFood"] = false   // 3.0.4: older app versions stop asking about food too
            m["needReg"] = f("needReg") != "no"
            m["registrationLastDate"] = f("needReg") == "no" ? "" : f("registrationLastDate").trimmed.take(10)   // saved even when empty, so Clear on edit clears it
        }
        if cat == .events {
            // 3.0.5: custom Adult fee per head (Dhs, or 0 for free) and Kids-free age cutoff
            let feeVal = min(max(Double(f("feeAmount").trimmed) ?? 0, 0), 5000)
            let kidsAge = min(max(Int(f("kidsFreeUnder").trimmed) ?? 12, 1), 18)
            m["collectFee"] = feeVal > 0
            m["feeAmount"] = feeVal
            m["kidsFreeUnder"] = kidsAge
            m["cardKind"] = cardKind300
            m["cardDesign"] = f("cardDesign").take(80)
            m["cardOrg"] = f("cardOrg").trimmed.take(60)
            let orgMode = f("organizerMode").trimmed
            m["organizedByFcb"] = (orgMode == "fcb")
            m["organizerName"] = orgMode == "other" ? f("organizerName").trimmed.take(80) : (orgMode == "fcb" ? "FCB Dubai" : "")
            m["organizerLogoUrl"] = orgMode == "other" ? f("organizerLogoUrl").trimmed.take(400) : ""
        }
        return m
    }

    // ---------- 2.0.4 Demise News: relative's number = country code + local number (Data/Family.swift) ----------
    func familyDial() -> String { Family.dial(country: f("familyCountry"), other: f("familyDialOther")) }
    func familyNumber() -> String { Family.number(country: f("familyCountry"), other: f("familyDialOther"), local: f("familyLocal")) }

    /// 3.0.2 Demise: all three duplicate checks (V240, V230, recentMine + trigram / AI) run simultaneously,
    /// capped at 2 seconds total. Returns the first duplicate any check caught, or nil (proceed to save) when
    /// none caught one or the 2-second cap expired. Never blocks posting longer than 2 seconds.
    private func demiseDuplicateChecksParallel302() async -> DupInfo? {
        var fields: [String: String] = [:]
        for (k, v) in self.categoryFields() { if let s = v as? String { fields[k] = s } }
        let cat = self.cat.rawValue
        let title = self.autoTitle()
        let details = self.details
        let area = self.area
        let box = DemiseDupBox302()
        return await withCheckedContinuation { (cont: CheckedContinuation<DupInfo?, Never>) in
            Task.detached {
                if let d = await V240Api.duplicate(cat: cat, title: title, description: details, area: area, fields: fields), d.0 {
                    await box.hit(DupInfo(id: d.1, title: d.2, reason: d.3))
                }
                await box.done(cont)
            }
            Task.detached {
                if let d = await V230Api.duplicate(cat: cat, title: title, description: details), d.0 {
                    await box.hit(DupInfo(id: d.1, title: d.2, reason: d.3))
                }
                await box.done(cont)
            }
            Task.detached {
                let recent = await Graph.posts.recentMine().filter { $0.category == cat && !$0.closed }
                if let best = recent.map({ ($0, trigramSimilarity($0.title, title)) }).max(by: { $0.1 < $1.1 }) {
                    if best.1 >= 0.80 {
                        await box.hit(DupInfo(id: best.0.id, title: best.0.title, reason: ""))
                    } else if best.1 >= 0.55, await AI.isDuplicate(best.0.title, title) {
                        await box.hit(DupInfo(id: best.0.id, title: best.0.title, reason: ""))
                    }
                }
                await box.done(cont)
            }
            Task.detached {
                try? await Task.sleep(nanoseconds: 2_000_000_000)   // 2-second total cap
                await box.finish(cont)
            }
        }
    }

    func submit() {
        if let msg = validate() { error = msg; return }
        // 2.4.0 #82 (was 2.3.0 #46 for Demise/News/Blood only): AI duplicate check on every new post, last 30 days, same category
        if editId == nil && !dupAck {
            busy = true; error = nil
            launch {
                // 3.0.2: Demise posts run all three duplicate checks in parallel with a 2-second total cap
                if self.cat == .demise {
                    let hit = await self.demiseDuplicateChecksParallel302()
                    self.busy = false; self.dupAck = true
                    if let hit = hit { self.dupAlert = hit } else { self.submit() }
                    return
                }
                var fields: [String: String] = [:]
                for (k, v) in self.categoryFields() { if let s = v as? String { fields[k] = s } }
                var d = await V240Api.duplicate(cat: self.cat.rawValue, title: self.autoTitle(), description: self.details, area: self.area, fields: fields)
                if d == nil && [Cat.demise, Cat.news, Cat.blood].contains(self.cat) { d = await V230Api.duplicate(cat: self.cat.rawValue, title: self.autoTitle(), description: self.details) }
                self.busy = false; self.dupAck = true
                if let d = d, d.0 { self.dupAlert = DupInfo(id: d.1, title: d.2, reason: d.3) } else { self.submit() }
            }
            return
        }
        busy = true; error = nil
        launch {
            do {
                // 3.0.0: Regular members get 4 direct posts/day; from the 5th post onwards any category requires admin approval.
                var todayCount = 0
                if self.editId == nil && !Graph.isAdmin {
                    let uid = Graph.uid ?? ""
                    let mine = (try? await Graph.posts.mineOnce()) ?? []
                    todayCount = max(
                        PostLimit290.countToday(posts: mine, uid: uid),
                        PostLimit290.localTodayCount(uid: uid)
                    )
                }
                let title = self.autoTitle().trimmed
                var x = self.categoryFields()
                // 2.3.0 #47 optional alternate WhatsApp mobile; #54 school name normalised and remembered
                if !self.f("altPhone").isBlank { x["altPhone"] = Phone.normalise(self.f("altPhone")) }   // 2.8.2: was saved as typed
                if let sc = x["school"] as? String, !sc.isBlank, let n = await V230Api.school(sc, save: true), !n.isBlank { x["school"] = n }

                // Smart alerts: AI only fills a missing field (job skills). The matching rules themselves are local.
                if self.cat == .jobs && ((x["skills"] as? [String]) ?? []).isEmpty {
                    let skills = await AI.extractSkills("\(title). \(self.details)")
                    if !skills.isEmpty { x["skills"] = skills }
                }

                // Duplicate check. Local trigram similarity first, Gemini only for borderline cases.
                var duplicateOf = self.dupOf
                // 3.0.2: for Demise this check already ran in parallel (within the 2-second cap) before saving
                if self.editId == nil && duplicateOf.isBlank && self.cat != .demise {
                    let recent = await Graph.posts.recentMine().filter { $0.category == self.cat.rawValue && !$0.closed }
                    if let best = recent.map({ ($0, trigramSimilarity($0.title, title)) }).max(by: { $0.1 < $1.1 }) {
                        if best.1 >= 0.80 { duplicateOf = best.0.id }
                        else if best.1 >= 0.55, await AI.isDuplicate(best.0.title, title) { duplicateOf = best.0.id }
                    }
                }

                let dateMs: Int64? = (self.cat == .events || self.cat == .freebies) ? parseDate(self.f("eventDate"))
                    : self.cat == .ladiesDiscount ? parseDate(self.f("validity"))
                    : self.cat.isTravel ? parseDate(self.f("travelDate")) : nil   // 2.8.5, 2.9.4
                let customExp: Int64? = (Graph.isAdmin && self.adminExpiryChoice != "Default") ? self.adminExpiryMs : nil
                if customExp != nil { x["adminExpiry"] = true }
                var post = Post(
                    id: self.editId ?? "", category: self.cat.rawValue, title: title, description: self.details,
                    area: self.area, emirate: self.emirate, priority: ((self.urgent && Graph.isAdmin) || self.cat == .demise) ? "urgent" : "normal",
                    lat: self.pin?.lat, lng: self.pin?.lng, contactPhone: self.cat == .demise ? "" : Phone.normalise(self.phone),
                    aiFlagged: !duplicateOf.isBlank || self.spamScore >= 0.6,
                    aiDuplicateOf: duplicateOf, aiSpamScore: self.spamScore,
                    // 2.9.4: admin custom expiry overrides default; otherwise 5 days (Committee 2d, Member Picks 30d, Travel/Events/Freebies date)
                    expiresAt: customExp ?? Graph.posts.expiryFor(self.cat, dateMs: dateMs),
                    x: x, audience: NotifyRules.audienceFor(self.cat, emirate: self.emirate, area: self.area, x: x)
                )
                // 2.0.5: general posts go live at once; important ones wait for FCB Dubai
                let live = self.editId == nil ? Graph.posts.publishesInstantly(post, dailyDirectCount: todayCount)
                    : self.existing?.status == "approved" && Graph.posts.publishesInstantly(post, dailyDirectCount: todayCount)
                // 3.0.0: a designed event card is drawn on the phone and saved as the post's photo, so every app version shows it
                let designed = self.cat == .events && (x["cardKind"] as? String) == "design"
                var picture = self.photo
                if designed {
                    let card = EventCardPainter.draw(EventCardPainter.data(title: title, x: self.x), logo: self.logo.flatMap { UIImage(data: $0) }, photo: self.cardPhoto.flatMap { UIImage(data: $0) })
                    picture = EventCardPainter.jpeg(card) ?? self.photo
                }
                let multi = ClassifiedPhotos.on(self.cat, itemType: self.f("itemType"))
                let multiSave = multi && (self.editId == nil || (self.photosTouched && !self.photosLocked))
                if multiSave {
                    post.x["photoCount"] = NSNumber(value: Int64(self.pics.count))
                    picture = self.pics.first
                }
                let savedId: String
                if let id = self.editId {
                    let dropMain = multiSave ? self.pics.isEmpty : (self.removePhoto && !designed)
                    try await Graph.posts.update(post, photo: multiSave ? picture : picture, before: self.existing, removePhoto: dropMain)
                    savedId = id
                } else {
                    savedId = try await Graph.posts.create(post, photo: picture, dailyDirectCount: todayCount, markImportant: self.markImportant)
                    PostLimit290.recordLocalPost(uid: Graph.uid ?? "")
                }
                if multiSave {
                    let beforeCount = self.existing.map { ClassifiedPhotos.countOf($0) } ?? 0
                    _ = await ClassifiedPhotos.saveRest(id: savedId, pics: self.pics, before: beforeCount, owner: self.existing?.posterUid)
                }
                // the logo and background are kept so the card can be changed later; the card itself is already saved
                if designed {
                    let owner = self.existing?.posterUid
                    if let l = self.logo { try? await Graph.posts.saveExtra(savedId, "logo", l, owner: owner) }
                    if let b = self.cardPhoto { try? await Graph.posts.saveExtra(savedId, "bg", b, owner: owner) }
                }
                // 3.0.4: members who registered hear about a new date or venue (the server checks what is different)
                if let was = self.existing, self.cat == .events, live, was.needsReg304,
                   was.xs("eventDate") != self.f("eventDate").trimmed || was.xs("venue") != self.f("venue").trimmed {
                    await Api304.changed(savedId, wasDate: was.xs("eventDate"), wasVenue: was.xs("venue"))
                }
                self.busy = false; self.published = live; self.done = true
            } catch {
                self.busy = false; self.error = "Could not send the post: \(error.localizedDescription)"
            }
        }
    }
}

/// Photo compression like Android's Images.compress: longest side 1280, JPEG, at most 300 KB.
enum Images {
    static func compress(_ data: Data) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 1280
        let s = img.size
        let scale = min(1, maxSide / max(s.width, s.height))
        let size = CGSize(width: (s.width * scale).rounded(), height: (s.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat.default(); fmt.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        var q: CGFloat = 0.85
        while q > 0.2 {
            if let d = small.jpegData(compressionQuality: q), d.count <= MAX_PHOTO_BYTES { return d }
            q -= 0.1
        }
        return small.jpegData(compressionQuality: 0.2).flatMap { $0.count <= MAX_PHOTO_BYTES ? $0 : nil }
    }
}

// =====================================================================================
// Create post (also the edit screen)
// =====================================================================================
struct CreatePostScreen: View {
    let catId: String?
    let share: Bool
    let editId: String?
    var urgent: Bool = false
    var jobType: String? = nil   // 2.8.4 jt=seeker
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @StateObject private var vm = CreatePostModel()
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var multiPhotoItems: [PhotosPickerItem] = []   // 3.1.0 Classifieds: up to 4 photos
    @State private var showAdminExpiryPicker = false   // 2.9.4 admin custom expiry on create

    /// 2.3.0 #46 duplicate warning
    private func dupAlertView(_ d: DupInfo) -> Alert {
        let path: String = d.route
        let did = d.id
        return Alert(title: Text("Looks like this is already posted"),
                     message: Text(d.message + " Add your details or poster to that post instead? If you post anyway, FCB Dubai admins check it first."),
                     primaryButton: .default(Text("Open existing post"), action: { vm.dupAck = false; nav.go(path) }),
                     secondaryButton: .default(Text("Post anyway"), action: { vm.dupOf = did; vm.submit() }))
    }

    private var photoCard: some View {
        Group {
            if ClassifiedPhotos.on(vm.cat, itemType: vm.f("itemType")) && !vm.photosLocked {
                PhotoSlots310(pics: vm.pics, pickerItems: $multiPhotoItems) { idx in vm.removePhotoAt(idx) }
                    .onChange(of: multiPhotoItems) { items in
                        guard !items.isEmpty else { return }
                        let picked = items
                        multiPhotoItems = []
                        Task {
                            var datas: [Data] = []
                            for it in picked {
                                if let d = try? await it.loadTransferable(type: Data.self) { datas.append(d) }
                            }
                            vm.addPhotos(datas)
                        }
                    }
            } else {
                singlePhotoCard
            }
        }
    }

    private var singlePhotoCard: some View {
        NtCard {
            Text("Photo (optional)").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            if let photo = vm.photo {
                if let img = UIImage(data: photo) {
                    Image(uiImage: img).resizable().scaledToFill().frame(maxWidth: .infinity).frame(maxHeight: fit(200)).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
                }
                Note("\(photo.count / 1024) KB after compression")
            } else if let e = vm.existing, e.inlinePhoto || !e.photoUrl.isBlank, !vm.removePhoto {
                PostPhoto(p: e, height: 200)
                Note("Current photo. Keep it, choose a new one to replace it, or remove it.")
                Pill(text: "Remove photo", filled: false, expand: true) { vm.removePhoto = true }
            } else if vm.removePhoto {
                Note("The current photo will be removed when you save.")
            }
            HStack(spacing: fit(10)) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Text(vm.photo == nil ? "Choose photo" : "Change photo").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                        .padding(.horizontal, fit(14)).padding(.vertical, fit(9)).frame(maxWidth: .infinity, minHeight: fit(40))
                        .background(Capsule().fill(Color.lavenderChip))
                }
                if vm.photo != nil { Pill(text: "Remove", filled: false, expand: true) { vm.photo = nil } }
            }
        }
    }

    var body: some View {
        let cat = vm.cat
        Screen(vm.editId != nil ? "Edit post" : share ? "Review draft" : "Create post", onBack: { nav.back() }) {
            if vm.loading {
                ProgressView().tint(.accentText).frame(maxWidth: .infinity).padding(fit(24))
            } else {
                // 3.0.0: read a WhatsApp message
                if vm.editId == nil && !vm.catLocked { Pill(text: "Paste a WhatsApp message", filled: false, expand: true) { nav.swap("paste") } }
                // ---- AI helper: Malayalam voice ----
                if vm.editId == nil && session.state.config.aiEnabled {
                    NtCard {
                        HStack(spacing: fit(10)) {
                            if vm.recording { Pill(text: "Stop recording", filled: true, expand: true) { vm.stopRecording() } }
                            else { Pill(text: "Speak in Malayalam", filled: false, enabled: !vm.aiBusy, expand: true) { vm.toggleRecording() } }
                            if vm.aiBusy { ProgressView().tint(.accentText) }
                        }
                        if let m = vm.aiMessage { Text(m).font(.nt(size: 13)).foregroundColor(vm.aiDraft ? .brandText : .muted) }
                    }
                }

                // 2.8.4: Jobs = "Post a job" | "I'm looking for work" (existing pill tabs), new posts only
                if cat == .jobs && vm.editId == nil {
                    PillTabs(labels: ["Post a job", "I'm looking for work"], index: vm.f("jobType") == JobsLogic.seeker ? 1 : 0) { i in
                        vm.setX("jobType", i == 1 ? JobsLogic.seeker : JobsLogic.vacancy)
                    }
                }
                NtCard {
                    if !vm.catLocked {
                        let options = Cat.postable + (session.state.isAdmin ? [Cat.support] : [])   // 3.0.0: committee notes are written on the Committee page
                        Dropdown(label: "Category", value: cat.label, options: options.map { $0.label }) { l in
                            if let c = options.first(where: { $0.label == l }) { vm.cat = c; vm.quiet.insert("cat"); V280Quiet.catChanged(vm) }
                        }
                    } else { TagChip(cat.label, bg: cat.tint.color.opacity(0.45)) }

                    CategoryFields(cat: cat, vm: vm)

                    if cat != .ladiesDiscount && cat != .schoolUniform && !cat.isRide && !cat.isCarpool {
                        Field(cat == .demise || cat == .blood ? "Title (optional)" : cat == .schoolBook ? "Book title" : "Title",
                              Binding(get: { vm.title }, set: { vm.title = String($0.prefix(140)) }))
                    }
                    Field("Details (English or Malayalam)", Binding(get: { vm.details }, set: { vm.details = String($0.prefix(4000)); V280Quiet.fill(vm) }),
                          singleLine: false, minLines: 3)
                    // 2.2.2 #35: Improve with AI (New Post + Edit Post)
                    Pill(text: vm.improving ? "Improving…" : "Improve text", filled: false, enabled: !vm.improving, expand: true) { vm.improve() }
                    if cat == .help {
                        Text("Does this involve money or charity?").font(.nt(size: 13)).foregroundColor(.muted)
                        ChipRow(options: ["No", "Yes"], selected: vm.f("moneyHelp") == "yes" ? "Yes" : "No") { v in
                            vm.setX("moneyHelp", v == "Yes" ? "yes" : "no")
                        }
                    }
                    if !vm.f("descriptionMl").isBlank {
                        Field("Malayalam version", vm.bindX("descriptionMl", 2000), singleLine: false, minLines: 2)
                    }
                }

                CreatePostContactCard(vm: vm)   // 2.3.0: split out (type-check time)

                // 2.0.4: emergency (urgent) alerts can be sent by FCB Dubai admins only (also enforced by firestore.rules)
                if cat != .demise && session.state.isAdmin {
                    NtCard {
                        Text("Priority").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
                        ChipRow(options: ["Normal", "High priority (urgent)"], selected: vm.urgent ? "High priority (urgent)" : "Normal") { v in
                            vm.urgent = v != "Normal"
                        }
                        if vm.urgent { Note("Emergency alert: shows a red URGENT badge and notifies every member. Only admins can send these.") }
                    }
                }

                if !cat.isRide && !cat.isCarpool {
                    NtCard {
                        LocationPicker(label: cat == .demise ? "Masjid map pin (optional)" : "Map location (optional)", value: vm.pin) { vm.pin = $0 }
                    }
                }

                if cat == .events { EventCardMaker300(vm: vm) } else { photoCard }   // 3.0.0

                // Home Important: switch only on new Help, Blood and Demise posts; OFF by default for admins and members
                let importantEligible = vm.editId == nil && HomeImportant.eligible(cat)
                if importantEligible {
                    NtCard {
                        SwitchRow(label: "Mark as Important", checked: vm.markImportant, sub: "Shows at the top of Home for 24 hours") { vm.markImportant = $0 }
                        if vm.markImportant {
                            Note(session.state.isAdmin ? "Publishes directly to Important for 24 hours." : "Submitted for admin approval.")
                        }
                    }
                }
                if let e = vm.error { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }
                let goesLive = Graph.posts.publishesInstantly(Post(category: cat.rawValue,
                    priority: ((vm.urgent && session.state.isAdmin) || cat == .demise) ? "urgent" : "normal",
                    x: cat == .help ? ["moneyHelp": vm.f("moneyHelp") == "yes" || Approval.mentionsMoney("\(vm.title) \(vm.details)")] : [:]))
                    && (vm.editId == nil || vm.existing?.status == "approved")
                    && !(importantEligible && vm.markImportant && !session.state.isAdmin)
                if !goesLive && !session.state.isAdmin {
                    Note(session.state.user?.needsApproval == true ? "Your next post will be checked by FCB Dubai before it goes live."
                         : "This kind of post is checked by FCB Dubai before it goes live.")
                }
                if session.state.isAdmin && vm.editId == nil { CreatePostAdminExpiryCard(vm: vm) }
                PrimaryButton(goesLive ? (vm.editId != nil ? "Save" : "Post now")
                              : vm.editId != nil ? "Save and send for approval" : "Send for approval",
                              enabled: !vm.aiBusy && !vm.recording, busy: vm.busy) { vm.submit() }
                Note("Every post is checked by FCB Dubai admins before it becomes public.")
                Spacer().frame(height: fit(32))   // 3.0.0 build 47: the last button stays fully visible above the bottom bar
            }
        }
        .onAppear { vm.start(catId: catId, share: share, editId: editId, urgent: urgent, jobType: jobType) }
        // next build: no ads on a Demise News post form (editing a demise post opens create with edit id and no category)
        .onAppear { V270AdState.shared.editCat = (editId != nil && vm.loading) ? "demise" : vm.cat.rawValue }
        .onChange(of: vm.cat) { c in V270AdState.shared.editCat = c.rawValue }
        .onChange(of: vm.loading) { l in if !l { V270AdState.shared.editCat = vm.cat.rawValue } }
        .onDisappear { V270AdState.shared.editCat = nil }
        .onChange(of: photoItem) { item in
            guard let item = item else { return }
            launch { vm.setPhoto(try? await item.loadTransferable(type: Data.self)) }
        }
        .alert(item: $vm.dupAlert) { (d: DupInfo) -> Alert in dupAlertView(d) }
        .alert(PostLimitLogic290.limitMessage, isPresented: $vm.limitReached) {
            Button("Got it", role: .cancel) {}
        } message: {
            Text("Members can share up to 5 posts per day across all categories. Your next posting slot opens tomorrow.")
        }
        .sheet(item: $vm.improved) { r in
            ImproveSheet(r: r, onApply: { vm.applyImproved() }, onClose: { vm.improved = nil })
        }
        .onChange(of: vm.done) { d in
            if d { Toast.show(vm.published ? "Posted. It is live now." : "Sent to FCB Dubai for approval"); nav.back() }
        }
    }
}

private struct CategoryFields: View {
    let cat: Cat
    @ObservedObject var vm: CreatePostModel

    private func F(_ key: String, _ label: String, _ kb: UIKeyboardType = .default) -> some View {
        Field(label, vm.bindX(key), keyboard: kb)
    }
    // 3.2.0: dates and times are picked, not typed; what is saved is the same yyyy-MM-dd and HH:mm
    private func D(_ key: String, _ label: String, optional: Bool = false) -> some View { DateField(label: label, value: vm.bindX(key), optional: optional) }
    private func T(_ key: String, _ label: String) -> some View { TimeField(label: label, value: vm.bindX(key)) }

    var body: some View {
        switch cat {
        case .blood:
            Text("Blood group needed").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: BLOOD_GROUPS, selected: vm.f("bloodGroup").isBlank ? nil : vm.f("bloodGroup")) { vm.setX("bloodGroup", $0) }
            Note(BLOOD_DONORS_FOR[vm.f("bloodGroup")].map { "Donors who can help: " + $0.joined(separator: ", ") } ?? "Choose the patient's blood group.")
            F("hospital", "Hospital")
            F("unitsNeeded", "Units needed", .numberPad)
            F("neededBy", "Needed by (e.g. Tomorrow 8:00 AM)")
            Note("The hospital blood bank always confirms the match before any donation. In immediate danger, call 998 first.")
        case .rooms:
            Dropdown(label: "Room type", value: vm.f("roomType"), options: ROOM_TYPES) { vm.setX("roomType", $0) }
            F("rent", "Rent (AED per month)", .numberPad)
        case .jobs:
            // 2.8.4: profession / industry chips (the profile Skills list, existing ChipRow); matching members with "Looking for Job" on get an alert
            let seeker = vm.f("jobType") == JobsLogic.seeker
            Text(seeker ? "Your profession / industry" : "Profession / industry").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: SKILL_SUGGESTIONS, selected: vm.f("profession").isBlank ? nil : vm.f("profession")) { v in
                vm.setX("profession", vm.f("profession") == v ? "" : v)
            }
            if seeker {
                Note("Your post stays up until you get a job. Every 30 days we ask if you are still looking.")
                F("role", "Job you are looking for"); F("experience", "Experience (e.g. 4 years UAE)")
                F("skills", "Skills, separated by commas")
            } else {
                Note("Members in this profession or industry who turned on \"Looking for Job\" get an alert.")
                F("role", "Role"); F("company", "Company"); F("skills", "Skills, separated by commas")
                F("contactEmail", "Contact email (optional)", .emailAddress)   // 2.5.0: members can apply by email
            }
        case .events:
            D("eventDate", "Event date")
            F("venue", "Venue")
            // 3.0.4: an event can be posted without registration; no food question any more
            Group {
                Text("Is registration needed?").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                ChipRow(options: ["Yes", "No, just post it"], selected: vm.f("needReg") == "no" ? "No, just post it" : "Yes") { v in vm.setX("needReg", v == "Yes" ? "yes" : "no") }
                if vm.f("needReg") != "no" {
                    Note("Members enter how many people are coming and get a number, starting from #1000.")
                    D("registrationLastDate", "Registration closes (optional)", optional: true)
                    Note("Leave it empty to keep registration open until the event day.")
                    // 3.0.5: Custom Adult fee per head & Kids-free age cutoff
                    Text("Adult fee per head (Dhs)").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: ["Free", "15", "20", "25", "30", "50"], selected: {
                        let cur = vm.f("feeAmount").trimmed
                        return (cur.isEmpty || cur == "0") ? "Free" : cur
                    }()) { v in vm.setX("feeAmount", v == "Free" ? "0" : v) }
                    Field("Or enter custom amount (Dhs, 0 for free)", Binding(get: { vm.f("feeAmount") }, set: { vm.setX("feeAmount", String($0.filter { $0.isNumber || $0 == "." }.prefix(6))) }), keyboard: .decimalPad)
                    Text("Kids free below age (years)").font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                    ChipRow(options: ["5", "8", "10", "12", "15"], selected: vm.f("kidsFreeUnder").trimmed.ifBlank("12")) { v in vm.setX("kidsFreeUnder", v) }
                    Field("Or enter custom age limit (years)", Binding(get: { vm.f("kidsFreeUnder") }, set: { vm.setX("kidsFreeUnder", String($0.filter { $0.isNumber }.prefix(2))) }), keyboard: .numberPad)
                    let prevAge = min(max(Int(vm.f("kidsFreeUnder").trimmed) ?? 12, 1), 18)
                    let prevFee = Double(vm.f("feeAmount").trimmed) ?? 0
                    let prevFeeStr = prevFee > 0 ? "\(prevFee.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(prevFee)) : String(prevFee)) Dhs per Head" : "Free"
                    Note("Members will see: Adult — \(prevAge) Years and Above (\(prevFeeStr)) · Kids — Below \(prevAge) Years (Free)")
                } else { Note("The event is shown to everyone. There is no register button.") }
                // 3.0.7: Optional per-event Organizer & Logo setting
            Text("Event organizer (optional)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.ink)
            let orgMode = vm.f("organizerMode").trimmed.ifBlank("none")
            let curOrgLabel = orgMode == "fcb" ? "FCB Dubai" : (orgMode == "other" ? "Another organizer" : "None")
            ChipRow(options: ["None", "FCB Dubai", "Another organizer"], selected: curOrgLabel) { chosen in
                vm.setX("organizerMode", chosen == "FCB Dubai" ? "fcb" : (chosen == "Another organizer" ? "other" : "none"))
            }
            if orgMode == "fcb" {
                Note("The FCB Dubai logo will appear on the event card and official event pass.")
            } else if orgMode == "other" {
                Field("Organizer name (optional)", Binding(get: { vm.f("organizerName") }, set: { vm.setX("organizerName", String($0.prefix(80))) }))
                Field("Organizer logo link (optional, https://...)", Binding(get: { vm.f("organizerLogoUrl") }, set: { vm.setX("organizerLogoUrl", String($0.prefix(400))) }), keyboard: .URL)
                Note("Leave the logo link blank to show only the organizer name.")
            } else {
                Note("No organizer logo will be shown on this event.")
            }
            Note(vm.editId == nil ? "After you post, the event cannot be deleted until its date has passed. You can still edit every detail."
                     : "Registered members keep their number. If you change the date or venue, they get a notification.")
            }
        case .demise:
            Text("إِنَّا لِلّٰهِ وَإِنَّا إِلَيْهِ رَاجِعُونَ").font(.nt(size: 17)).foregroundColor(.brandText)
            F("deceasedName", "Name of the deceased")
            F("masjid", "Masjid (optional)")
            F("prayerTime", "Janaza prayer time (optional, e.g. Today after Asr, 3:45 PM)")
            F("janazahLocation", "Masjid location or Maps link (optional)")
            // 2.0.4: the relative's WhatsApp number with a country picker (UAE, India, Saudi or any country)
            Text("Relative's WhatsApp number (for condolences, optional)").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            let country = COUNTRIES.first { $0.dial == vm.f("familyCountry") && !$0.dial.isEmpty } ?? COUNTRIES[COUNTRIES.count - 1]
            Dropdown(label: "Country", value: countryLabel(country), options: COUNTRIES.map(countryLabel)) { label in
                if let c = COUNTRIES.first(where: { countryLabel($0) == label }) { vm.setX("familyCountry", c.dial) }
            }
            if country.dial.isEmpty {
                Field("Country code (digits only, e.g. 20 for Egypt)", Binding(get: { vm.f("familyDialOther") },
                      set: { vm.setX("familyDialOther", String($0.filter { $0.isNumber }.prefix(4))) }), keyboard: .numberPad)
            }
            Field("WhatsApp number", Binding(get: { vm.f("familyLocal") },
                  set: { vm.setX("familyLocal", String($0.filter { $0.isNumber || " +-()".contains($0) }.prefix(22))) }), keyboard: .phonePad,
                  placeholder: Phone.placeholder(country.dial))   // 2.8.2: local form with the leading 0; accepts 0, +971, 00971
            Note("Members can send a condolence message to this number on WhatsApp. Janaza notices are high priority: once approved, every member is notified.")
        case .ladies:
            F("ladiesCategory", "Topic (e.g. tailoring, cooking, childcare)")
        case .ladiesDiscount:
            F("shop", "Shop"); F("offer", "Offer"); D("validity", "Valid till")
        case .schoolBook:
            F("school", "School")
            Dropdown(label: "Curriculum", value: vm.f("curriculum"), options: CURRICULA) { vm.setX("curriculum", $0) }
            F("grade", "Grade"); F("subject", "Subject")
            Dropdown(label: "Condition", value: vm.f("condition"), options: CONDITIONS) { vm.setX("condition", $0) }
            ChipRow(options: ["swap", "giveaway"], selected: vm.f("mode").isBlank ? nil : vm.f("mode")) { vm.setX("mode", $0) }
        case .schoolUniform:
            F("school", "School"); F("size", "Size")
            Dropdown(label: "Condition", value: vm.f("condition"), options: CONDITIONS) { vm.setX("condition", $0) }
            ChipRow(options: ["swap", "giveaway"], selected: vm.f("mode").isBlank ? nil : vm.f("mode")) { vm.setX("mode", $0) }
        case .schoolRideRequest, .schoolRideOffer:
            let offer = cat == .schoolRideOffer
            F("school", "School")
            LocationPicker(label: "School location", value: vm.schoolPin) { vm.schoolPin = $0 }
            if offer { F("routeArea", "Route / area you drive through") } else { F("homeArea", "Home area") }
            LocationPicker(label: "Home location (used only for matching)", value: vm.homePin) { vm.homePin = $0 }
            Text("Timing").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: ["pickup", "drop", "both"], selected: vm.f("kind").ifBlank("both")) { vm.setX("kind", $0) }
            T("time", "Time")
            F("days", "Days (e.g. Mon to Fri)")
            if offer { F("seatsFree", "Seats free", .numberPad) } else { F("children", "Number of children", .numberPad) }
            Note(S.rideSafetyNote)
        case .schoolTuition:   // 2.8.0
            ChipRow(options: ["Offering tuition", "Looking for a tutor"], selected: vm.f("mode") == "need" ? "Looking for a tutor" : "Offering tuition") { vm.setX("mode", $0.hasPrefix("Looking") ? "need" : "offer") }
            F("subject", "Subjects"); F("grade", "Grade or class"); F("timings", "Days and timings")
        case .schoolMadrasa:   // 2.8.0
            ChipRow(options: ["Madrasa classes", "Looking for a madrasa"], selected: vm.f("mode") == "need" ? "Looking for a madrasa" : "Madrasa classes") { vm.setX("mode", $0.hasPrefix("Looking") ? "need" : "offer") }
            F("madrasaName", "Madrasa or masjid"); F("ages", "Ages or classes"); F("timings", "Days and timings")
        case .hajj:   // 2.8.5 Hajj & Umrah companions (info and contact only, no bookings or payments)
            ChipRow(options: TravelLogic.HAJJ_TYPES, selected: vm.f("tripType").ifBlank("Umrah")) { vm.setX("tripType", $0) }
            D("travelDate", "Travel date")
            F("groupName", "Group or agency (optional)")
            Note("Your post shows on Home and disappears on your travel date.")
        case .carry:   // 2.8.5 Carry for me (free help only, no payments)
            ChipRow(options: TravelLogic.CARRY_DIRECTIONS, selected: vm.f("direction").ifBlank(TravelLogic.CARRY_DIRECTIONS[0])) { vm.setX("direction", $0) }
            D("travelDate", "Travel date")
            F("airports", "Flight route (e.g. DXB to CCJ)")
            F("canCarry", "What you can carry (small parcels, documents…)")
            Note("Free help only, no payments. Members contact you on WhatsApp. This post stays inside Carry for me (not on Home) and disappears on your travel date.")
        case .memberPicks:   // 2.9.4 Member Picks (30d expiry, hidden from Home)
            Text("Category").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(8)) {
                    ForEach(MEMBER_PICK_TAGS, id: \.self) { tag in
                        ChoiceChip(text: tag, on: vm.f("pickCategory").ifBlank("Doctors") == tag) { vm.setX("pickCategory", tag) }
                    }
                }
            }
            if vm.f("pickCategory") == "Other" { F("pickCategory", "Custom category (e.g. Baker, Plumber, Lawyer)") }
            Note("Recommend any trusted service, shop, doctor or place in the UAE. Stays live for 30 days inside Help & Blood > Member Picks.")
        case .seniorTravel:   // 2.9.4 Senior Travel (expires on travel date, hidden from Home)
            ChipRow(options: TravelLogic.CARRY_DIRECTIONS, selected: vm.f("direction").ifBlank(TravelLogic.CARRY_DIRECTIONS[0])) { vm.setX("direction", $0) }
            F("flightNumber", "Airline & flight number (e.g. Air India Express IX 344)")
            F("airports", "Airports (e.g. DXB → CCJ)")
            D("travelDate", "Travel date")
            Note("Find a fellow member on the same flight to assist elderly parents or first-time travellers. Disappears automatically on the travel date.")
        case .freebies:   // 2.9.4 Freebies optional end date
            D("eventDate", "End date (optional)", optional: true)
            Note("Free items, giveaways or free events. Stays inside Classifieds > Freebies (not on Home).")
        case .gems:   // 2.8.7 Hidden Gems: title = place name, description = what is there; photo optional
            F("price", "Entry price or ticket (e.g. AED 25, or Free)")
            F("mapsUrl", "Google Maps link (optional)")
            Note("Share a real place you visited. An admin checks it first. It stays inside Fun & Fitness > Hidden Gems (not on Home) for a year.")
        case .carpoolOffer, .carpoolRequest:
            let offer = cat == .carpoolOffer
            Text(offer ? "Offer a ride" : "Anyone going my way?").font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            ChipRow(options: ["Work", "School"], selected: vm.f("carpoolFor") == "school" ? "School" : "Work") { vm.setX("carpoolFor", $0.lowercased()) }
            F("carpoolFrom", "From (area or landmark)")
            F("carpoolTo", "To (area, office or school)")
            T("carpoolTime", "Time")
            F("carpoolDays", "Days (e.g. Sun to Thu)")
            if offer { F("seatsFree", "Seats free", .numberPad) } else { F("seatsNeeded", "Seats needed", .numberPad) }
        default:
            EmptyView()
        }
    }
}

// ---------- one-shot location ----------
@MainActor
final class OneShotLocation: NSObject, CLLocationManagerDelegate {
    private let m = CLLocationManager()
    private var cont: CheckedContinuation<CLLocation?, Never>?

    func get() async -> CLLocation? {
        await withCheckedContinuation { c in
            cont = c
            m.delegate = self
            m.desiredAccuracy = kCLLocationAccuracyHundredMeters
            switch m.authorizationStatus {
            case .notDetermined: m.requestWhenInUseAuthorization()
            case .denied, .restricted: finish(nil)
            default: m.requestLocation()
            }
        }
    }

    private func finish(_ l: CLLocation?) { cont?.resume(returning: l); cont = nil }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            switch manager.authorizationStatus {
            case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
            case .denied, .restricted: self.finish(nil)
            default: break
            }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in self.finish(locations.last) }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }
}

/// Map pin without a paid Maps SDK: the device's current position, or a pasted Google Maps link.
struct LocationPicker: View {
    let label: String
    let value: Pin?
    let onChange: (Pin?) -> Void
    @State private var link = ""
    @State private var busy = false
    @State private var hint: String? = nil
    @State private var locator: OneShotLocation? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: fit(8)) {
            Text(label).font(.nt(size: 16, weight: .semibold)).foregroundColor(.ink)
            if let v = value {
                HStack {
                    Text(String(format: "%.5f, %.5f", v.lat, v.lng)).font(.nt(size: 14)).foregroundColor(.ink)
                    Spacer()
                    Pill(text: "Clear", filled: false) { onChange(nil) }
                }
            }
            Pill(text: busy ? "Finding…" : "Use my current location", icon: "mappin.and.ellipse", filled: false, enabled: !busy, expand: true) {
                busy = true; hint = nil
                let l = OneShotLocation(); locator = l
                launch {
                    let loc = await l.get()
                    busy = false; locator = nil
                    if let c = loc?.coordinate { onChange(Pin(lat: c.latitude, lng: c.longitude)) }
                    else { hint = "Location not available. Turn on location, or paste a Google Maps link." }
                }
            }
            Field("Or paste a Google Maps link", Binding(get: { link }, set: { v in
                link = v
                if let ll = Geo.parseLatLng(v) { onChange(Pin(lat: ll.lat, lng: ll.lng)); hint = nil }
            }))
            if !link.isBlank && Geo.parseLatLng(link) == nil {
                Note("No coordinates found in that link. Open the place in Google Maps and copy the full link from the address bar, or use the button above.")
            }
            if let h = hint { Note(h) }
        }
    }
}

private func countryLabel(_ c: Country) -> String { c.dial.isEmpty ? c.name : "\(c.name) (+\(c.dial))" }



/// 2.3.0: contact card (with #55 alternate WhatsApp mobile), split out of CreatePostScreen.body
struct CreatePostContactCard: View {
    @ObservedObject var vm: CreatePostModel
    var body: some View {
        NtCard {
            Dropdown(label: "Emirate", value: EMIRATES.first { $0.code == vm.emirate }?.name ?? "", options: EMIRATES.map { $0.name }) { n in
                vm.emirate = EMIRATES.first { $0.name == n }?.code ?? vm.emirate
            }
            Field("Area (e.g. Deira, Al Nahda)", Binding(get: { vm.area }, set: { vm.area = String($0.prefix(80)) }))
            // Demise News: condolences go only to the relative's WhatsApp number (above), so the poster's own
            // pre-filled contact number is not shown or saved on a Demise post
            if vm.cat != .demise {
                Field("Contact number (WhatsApp)", Binding(get: { vm.phone }, set: { vm.phone = String($0.prefix(22)) }), keyboard: .phonePad,
                      placeholder: "050 123 4567")   // 2.8.2
            }
            Field((vm.cat == .demise || vm.cat == .jobs) ? "Alternative Contact Number (optional, UAE or Indian)" : "Alternate WhatsApp mobile (optional, UAE)", vm.bindX("altPhone", 22), keyboard: .phonePad,
                  placeholder: "050 123 4567")
            Note("Members contact you only through the Call and WhatsApp buttons. WhatsApp goes to your number, or to the alternate mobile if you enter one.")
        }
    }
}


/// 2.9.4: Split out from CreatePostScreen.body to keep Swift type-checking fast.
private struct CreatePostAdminExpiryCard: View {
    @ObservedObject var vm: CreatePostModel
    var body: some View {
        NtCard {
            Text("Post duration (Admin)").font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: fit(8)) {
                    ForEach(["Default", "2 days", "5 days", "10 days", "30 days", "Pick date", "No expiry"], id: \.self) { ch in
                        ChoiceChip(text: ch, on: vm.adminExpiryChoice == ch) {
                            let now = nowMs()
                            let day = Expiry.DAY
                            vm.adminExpiryChoice = ch
                            switch ch {
                            case "Default": vm.adminExpiryMs = nil
                            case "2 days": vm.adminExpiryMs = now + 2 * day
                            case "5 days": vm.adminExpiryMs = now + 5 * day
                            case "10 days": vm.adminExpiryMs = now + 10 * day
                            case "30 days": vm.adminExpiryMs = now + 30 * day
                            case "No expiry": vm.adminExpiryMs = Expiry.NEVER_MS
                            case "Pick date":
                                if vm.adminExpiryMs == nil || vm.adminExpiryMs == Expiry.NEVER_MS {
                                    vm.adminExpiryMs = now + 7 * day
                                }
                            default: break
                            }
                        }
                    }
                }
            }
            if vm.adminExpiryChoice == "Pick date" {
                DatePicker(
                    "Expires on",
                    selection: Binding(
                        get: { Date(timeIntervalSince1970: Double((vm.adminExpiryMs ?? (nowMs() + 7 * Expiry.DAY))) / 1000.0) },
                        set: { vm.adminExpiryMs = Int64($0.timeIntervalSince1970 * 1000.0) }
                    ),
                    in: Date().addingTimeInterval(3600)...,
                    displayedComponents: .date
                ).font(.nt(size: 13))
            }
        }
    }
}


/// 3.0.2: collects the three parallel Demise duplicate checks and resumes the submit flow once,
/// either when all three finished or when the 2-second cap expires, whichever comes first.
private actor DemiseDupBox302 {
    private var found: DupInfo? = nil
    private var finished = 0
    private var resumed = false

    func hit(_ d: DupInfo) { if found == nil { found = d } }

    func done(_ cont: CheckedContinuation<DupInfo?, Never>) {
        finished += 1
        if finished >= 3 { finish(cont) }
    }

    func finish(_ cont: CheckedContinuation<DupInfo?, Never>) {
        guard !resumed else { return }
        resumed = true
        cont.resume(returning: found)
    }
}
