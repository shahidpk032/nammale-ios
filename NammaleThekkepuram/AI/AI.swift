import Foundation
import FirebaseAI
import FirebaseFirestore

// Port of ai/Ai.kt. Google Gemini (model from config/app aiModel) through Firebase AI Logic, Gemini Developer API
// backend (free tier). No API key in the app; App Check protects the calls. Usage control, in this order:
// cache -> client-side daily cap -> Firestore daily + monthly counters (transaction) -> one call.

enum AiOutcome<T> {
    case ok(T, cached: Bool)
    /// Daily / monthly cap reached, or AI switched off. The member can still post manually.
    case limit(String)
    case error(String)

    func map<U>(_ f: (T) -> U) -> AiOutcome<U> {
        switch self {
        case let .ok(v, c): return .ok(f(v), cached: c)
        case let .limit(m): return .limit(m)
        case let .error(m): return .error(m)
        }
    }
}

/// Everything AI produces is a draft: the member edits it and admins still approve it.
struct AiDraft {
    var category = "", title = "", description = "", descriptionMl = "", transcriptMl = ""
    var area = "", emirate = "", phone = "", priority = "normal", expiresAt = ""
    var spamScore: Double = 0
    var fields: Doc = [:]

    private static let FIELD_KEYS = ["bloodGroup", "hospital", "unitsNeeded", "rent", "roomType", "role", "company",
                                     "eventDate", "venue", "deceasedName", "masjid", "prayerTime"]

    static func from(_ o: Doc) -> AiDraft {
        func s(_ k: String) -> String { let v = anyText(o[k]); return v == "null" ? "" : v }
        var f: Doc = [:]
        for k in FIELD_KEYS { let v = s(k); if !v.isBlank { f[k] = v } }
        if let a = o["skills"] as? [Any] { f["skills"] = a.map { anyText($0) }.filter { !$0.isBlank } }
        return AiDraft(category: s("category"), title: s("title").ifBlank(s("titleEn")),
                       description: s("description").ifBlank(s("descriptionEn")),
                       descriptionMl: s("descriptionMl"), transcriptMl: s("transcriptMl"),
                       area: s("area"), emirate: s("emirate"), phone: s("phone"),
                       priority: s("priority") == "urgent" ? "urgent" : "normal",
                       expiresAt: s("expiresAt"), spamScore: o.num("spamScore") ?? 0, fields: f)
    }
}

struct AskAnswer { let answer: String; let citedIds: [String] }
struct Candidate { let id: String; let isBusiness: Bool; let title: String; let snippet: String }

@MainActor
enum AI {
    static let LIMIT_MSG = "Smart Helper limit reached for today, you can still post manually."
    private static var mem: [String: String] = [:]
    private static let CACHE_DAYS: Int64 = 30

    // ---------- schemas (structured JSON output keeps responses short and parseable) ----------
    private static func draftSchema(voice: Bool) -> Schema {
        var props: [String: Schema] = [
            "category": .enumeration(values: Cat.postable.map { $0.rawValue }),
            "title": .string(), "description": .string(),
            "bloodGroup": .enumeration(values: BLOOD_GROUPS), "hospital": .string(),
            "unitsNeeded": .string(), "area": .string(),
            "emirate": .enumeration(values: EMIRATES.map { $0.code }), "phone": .string(),
            "expiresAt": .string(description: "yyyy-MM-dd"), "priority": .enumeration(values: ["normal", "urgent"]),
            "rent": .string(), "roomType": .string(), "role": .string(),
            "company": .string(), "skills": .array(items: .string()),
            "eventDate": .string(description: "yyyy-MM-dd"), "venue": .string(),
            "deceasedName": .string(), "masjid": .string(), "prayerTime": .string(),
            "spamScore": .double(description: "0 = genuine community post, 1 = spam or advertisement"),
        ]
        if voice { props["transcriptMl"] = .string(); props["descriptionMl"] = .string() }
        let required = ["category", "title", "description", "spamScore"]
        return .object(properties: props, optionalProperties: props.keys.filter { !required.contains($0) })
    }
    private static let askSchema = Schema.object(properties: ["answer": .string(), "citedIds": .array(items: .string())])
    private static let dupSchema = Schema.object(properties: ["duplicate": .boolean()])
    private static let skillsSchema = Schema.object(properties: ["skills": .array(items: .string())])

    private static let SYS_DRAFT =
        "You turn WhatsApp content from a Kerala (Thekkepuram, Calicut) community in the UAE into one app post. " +
        "Reply in JSON only. Title under 80 characters, description under 400 characters, in English. " +
        "Fill only fields that are clearly stated. Emirate codes: AUH, DXB, SHJ, AJM, UAQ, RAK, FUJ. " +
        "Phone in +971 or +91 format. Category 'demise' is a death / janaza notice; 'blood' is a blood request. " +
        "Read Malayalam and English WhatsApp forwards carefully and copy names, numbers, dates and places exactly as written. " +
        "DEMISE: deceasedName is ONLY the person who died, the one whose death is told by നിര്യാതയായി / നിര്യാതനായി / വഫാത്തായി / അന്തരിച്ചു / മരണപ്പെട്ടു / passed away, " +
        "together with their age in brackets when written, e.g. 'എൻ.കെ.വി. ആയിശബി (84)'. Malayalam notices often first name a late husband or father after പരേതനായ / പരേതയായ / മർഹൂം " +
        "and then say ഭാര്യ (wife), മകൻ (son), മകൾ (daughter), സഹോദരൻ, സഹോദരി; that late relative and their house name are NOT the deceased. " +
        "Keep initials such as എൻ.കെ.വി. with the name. title = 'Demise of ' + deceasedName. " +
        "masjid = only the masjid / palli name, never a time word before it (drop മണിക്ക്, രാവിലെ, രാത്രി, വൈകിട്ട്, ഉച്ചയ്ക്ക്, ശേഷം, at, after). " +
        "prayerTime = the janaza time exactly as written (day, part of day and hour), never changed to a 24-hour clock."
    private static let SYS_VOICE =
        "The audio is a member speaking Malayalam. Write transcriptMl (Malayalam script, short), then the post: " +
        "title and description in English, descriptionMl in Malayalam. Reply in JSON only, keep it brief."
    private static let SYS_ASK =
        "Answer the member's question using ONLY the numbered community items given. Be brief (under 80 words). " +
        "Put the ids of the items you used in citedIds. If none of the items answer the question, say so and return no ids. " +
        "Items may include older or expired posts with a 'Posted N days ago by Name' note: when you use one, say clearly how long ago it was posted " +
        "and by whom, e.g. 'That message was posted 4 days ago by Name', and mention when it has expired."

    // ---------- public features ----------
    /// Share-in content (text, a poster image, or a voice note) -> structured draft.
    /// 2.8.2 build 24: used by the iPhone share extension flow (CreatePostModel.draftFromShare).
    static func draftFromShare(text: String, jpeg: Data?, audio: Data?, audioMime: String) async -> AiOutcome<AiDraft> {
        var keyData = Data("share|\(text.trimmed.lowercased())|".utf8)
        if let j = jpeg { keyData += j }
        if let a = audio { keyData += a }
        let voice = audio != nil
        let lang = memberLang()
        if voice && lang != "English" { keyData += Data("|\(lang)".utf8) }
        var parts: [any Part] = []
        if let j = jpeg { parts.append(InlineDataPart(data: j, mimeType: "image/jpeg")) }
        if let a = audio { parts.append(InlineDataPart(data: a, mimeType: audioMime.ifBlank("audio/ogg"))) }
        parts.append(TextPart(text.isBlank ? "Make the post from this content." : "Content:\n\(text.take(3000))"))
        return await call(sha256(keyData), draftSchema(voice: voice), voice ? "\(SYS_DRAFT) \(sysVoice(lang))" : SYS_DRAFT, parts)
            .map { AiDraft.from($0) }
    }

    /// Malayalam voice-to-post (recording of at most 60 s).
    static func voiceToPost(_ audio: Data, mime: String) async -> AiOutcome<AiDraft> {
        let lang = memberLang()
        let key = sha256(Data("voice|".utf8) + audio + Data((lang == "English" ? "" : "|\(lang)").utf8))
        return await call(key, draftSchema(voice: true), "\(SYS_DRAFT) \(sysVoice(lang))",
                          [InlineDataPart(data: audio, mimeType: mime), TextPart("Make the post from this voice note.")])
            .map { AiDraft.from($0) }
    }

    /// Ask the community. Never called with zero candidates.
    static func ask(_ question: String, candidates: [Candidate]) async -> AiOutcome<AskAnswer> {
        if candidates.isEmpty { return .ok(AskAnswer(answer: "I could not find anything in the app about that yet.", citedIds: []), cached: false) }
        let items = candidates.map { "[\($0.id)] \($0.title) - \($0.snippet.take(260))" }.joined(separator: "\n")
        let key = sha256(Data("ask|\(question.trimmed.lowercased())|\(items)".utf8))
        let valid = Set(candidates.map { $0.id })
        return await call(key, askSchema, SYS_ASK, [TextPart("Question: \(question.take(300))\n\nItems:\n\(items.take(9000))")]).map { o in
            AskAnswer(answer: o.str("answer"), citedIds: o.strList("citedIds").filter { valid.contains($0) })
        }
    }

    /// Borderline duplicate check only (the trigram check runs locally first).
    static func isDuplicate(_ a: String, _ b: String) async -> Bool {
        let key = sha256(Data("dup|\(a.lowercased())|\(b.lowercased())".utf8))
        if case let .ok(o, _) = await call(key, dupSchema, "Decide whether the two community posts are about the same thing. JSON only.",
                                            [TextPart("A: \(a.take(300))\nB: \(b.take(300))")]) {
            return o.bool("duplicate")
        }
        return false
    }

    /// Smart alerts: only used when a job post has no skills filled in.
    static func extractSkills(_ jobText: String) async -> [String] {
        let key = sha256(Data("skills|\(jobText.trimmed.lowercased())".utf8))
        if case let .ok(o, _) = await call(key, skillsSchema, "List up to 5 short job skill keywords for this vacancy. JSON only.",
                                            [TextPart(jobText.take(600))]) {
            return Array(o.strList("skills").filter { !$0.isBlank }.prefix(5))
        }
        return []
    }

    // ---------- 2.6.0 (#100 / #101): quiet Gemini helpers. Callers show content as-is on anything but .ok ----------
    private static let BG_RESERVE_DAY = 4
    private static let BG_RESERVE_MONTH = 150

    /// The member's language for AI output: profile "language" (ml / en / ar), default Malayalam.
    static func memberLang() -> String {
        switch Graph.me.language.ifBlank(Graph.me.lang).trimmed.lowercased() {
        case "en", "english": return "English"
        case "ar", "arabic": return "Arabic"
        default: return "Malayalam"
        }
    }

    /// Voice posts come out in the member's language (profile language, default Malayalam).
    private static func sysVoice(_ lang: String) -> String {
        if lang == "English" { return SYS_VOICE }
        return "The audio is a member speaking (usually Malayalam). Write transcriptMl (Malayalam script, short). " +
            "Clean up filler words, punctuation and sentence flow. Then write the post title and description in \(lang) " +
            "(use \(lang) script)" + (lang == "Malayalam" ? ", and leave descriptionMl empty" : ", and descriptionMl in Malayalam") +
            ". Reply in JSON only, keep it brief."
    }

    private static let lineSchema = Schema.object(properties: ["line": .string()])
    private static let textSchema = Schema.object(properties: ["text": .string()])
    private static let searchSchema = Schema.object(
        properties: [
            "category": .enumeration(values: Cat.postable.map { $0.rawValue } + ["none"]),
            "emirate": .enumeration(values: EMIRATES.map { $0.code } + ["none"]),
            "keywords": .array(items: .string()),
        ],
        optionalProperties: ["category", "emirate"])

    /// Translate a post on an explicit tap. nil when capped / failed (the post stays as it is).
    static func translate(_ text: String, to target: String) async -> String? {
        let t = text.trimmed.take(1500)
        if t.isBlank { return nil }
        let key = sha256(Data("tr|\(target)|\(t)".utf8))
        if case let .ok(o, _) = await call(key, textSchema, "Translate the community post into \(target) (use \(target) script). " +
            "Keep names, phone numbers and amounts as they are. Natural, simple wording. JSON only.", [TextPart(t)]) {
            let s = o.str("text").trimmed
            return s.isBlank || s == "null" ? nil : s
        }
        return nil
    }

    /// One short warm line (empty states, welcome back). cacheKey decides how often it can be made.
    static func oneLine(_ cacheKey: String, prompt: String) async -> String? {
        let lang = memberLang()
        let key = sha256(Data("line|\(lang)|\(cacheKey)".utf8))
        if case let .ok(o, _) = await call(key, lineSchema, "You write one short, warm, friendly line (under 18 words) for members of the " +
            "Thekkepuram (Calicut) community app in the UAE. Write it in \(lang) (\(lang) script). No emojis, no quotes. JSON only.",
            [TextPart(prompt.take(600))], background: true) {
            let s = o.str("line").trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            return s.isBlank || s == "null" ? nil : s.take(160)
        }
        return nil
    }

    struct SmartQuery: Equatable { let category: String; let emirate: String; let keywords: [String] }

    /// Natural-language search ("I need a plumber near Al Nahda") -> category, emirate and keywords.
    static func smartSearch(_ query: String) async -> SmartQuery? {
        let q = query.trimmed.lowercased().take(200)
        if q.isBlank { return nil }
        let key = sha256(Data("search|\(q)".utf8))
        let cats = Cat.postable.map { "\($0.rawValue) (\($0.label))" }.joined(separator: ", ")
        guard case let .ok(o, _) = await call(key, searchSchema, "Map a community app search phrase to a post category, an emirate and up to 5 short " +
            "English search keywords (single words found in such posts, e.g. plumber, room, driver). Categories: \(cats). " +
            "Emirate codes: AUH, DXB, SHJ, AJM, UAQ, RAK, FUJ. Use none when unsure. JSON only.", [TextPart(q)], background: true) else { return nil }
        let kw = Array(o.strList("keywords").map { $0.trimmed.lowercased() }.filter { $0.count >= 2 }.prefix(5))
        let c = Cat.postable.map { $0.rawValue }.contains(o.str("category")) ? o.str("category") : ""
        let e = EMIRATES.map { $0.code }.contains(o.str("emirate")) ? o.str("emirate") : ""
        return kw.isEmpty && c.isEmpty && e.isEmpty ? nil : SmartQuery(category: c, emirate: e, keywords: kw)
    }

    // ---------- 2.8.5 Knowledge: AI only turns a hadith question into search words (the hadith text always comes from the source) ----------
    private static let kwSchema = Schema.object(properties: ["keywords": .array(items: .string())])

    static func hadithKeywords(_ question: String) async -> [String]? {
        let q = question.trimmed.lowercased().take(200)
        if q.isBlank { return nil }
        let key = sha256(Data("hadithkw|\(q)".utf8))
        guard case let .ok(o, _) = await call(key, kwSchema, "Turn the user's question about the hadith of the Prophet (peace be upon him) into 1 to 4 short " +
            "English search words that would appear in an English hadith translation (for example: neighbour, honour, guest). " +
            "Never quote, write or summarise any hadith yourself. JSON only.", [TextPart(q)], background: true) else { return nil }
        var out: [String] = []
        for w in o.strList("keywords").map({ $0.trimmed.lowercased() }) where w.count >= 3 && w.allSatisfy({ $0.isLetter || $0 == "'" }) && !out.contains(w) { out.append(w) }
        return Array(out.prefix(4))
    }

    // ---------- 2.8.5 Jobs: AI CV maker (nothing about the CV is cached or kept on our server) ----------
    struct CvPolish { let summary: String; let bullets: [String]; let skills: [String] }
    private static let cvSchema = Schema.object(properties: ["summary": .string(), "bullets": .array(items: .string()), "skills": .array(items: .string())])

    static func cvPolish(role: String, experience: String, skills: String, education: String) async -> AiOutcome<CvPolish> {
        let input = ("Target job: " + role.take(80) + "\nExperience (member's notes): " + experience.take(1500) +
            "\nSkills: " + skills.take(400) + "\nEducation: " + education.take(300)).trimmed
        let key = sha256(Data("cv|\(UUID().uuidString)".utf8))
        let r = await call(key, cvSchema, "You help a job seeker in the UAE write a one-page CV in clear, professional English. From their notes write: " +
            "summary = 2 to 3 sentences; bullets = up to 6 short achievement bullets (start with a verb, no first person); " +
            "skills = up to 10 short skills. Only use facts from the notes, never invent employers, dates, numbers or qualifications. " +
            "Do not mention any community, village or app. JSON only.", [TextPart(input)], privateCall: true, maxTokens: 900)
        return r.map { o in
            func arr(_ k: String, _ n: Int) -> [String] { Array(o.strList(k).map { $0.trimmed }.filter { !$0.isBlank && $0 != "null" }.prefix(n)) }
            let bullets = arr("bullets", 6).map { b -> String in
                var t = b; for p in ["- ", "• "] where t.hasPrefix(p) { t = String(t.dropFirst(p.count)) }; return t.take(200) }
            return CvPolish(summary: o.str("summary").trimmed.take(600), bullets: bullets, skills: arr("skills", 10).map { $0.take(40) })
        }
    }

    // ---------- the single guarded call path ----------
    private static func call(_ key: String, _ schema: Schema, _ system: String, _ parts: [any Part], background: Bool = false,
                             privateCall: Bool = false, maxTokens: Int = 512) async -> AiOutcome<Doc> {
        let cfg = Graph.config
        if !cfg.aiEnabled { return .limit("Smart Helper is switched off right now, you can still post manually.") }
        // 2.8.5: private calls (the CV maker) are never cached anywhere, not even in aiCache: nothing about the CV is kept on our server
        if !privateCall, let c = await cached(key) { return .ok(c, cached: true) }

        // 2.6.0: quiet features (empty-state line, welcome line, smart search) stop early so the member's own
        // taps (voice post, translate) always keep some of the daily allowance; "near a cap" = skip
        let fullCap = Graph.isAdmin ? cfg.aiCapAdmin : cfg.aiCapMember
        let cap = background ? fullCap - BG_RESERVE_DAY : fullCap
        let monthCap = background ? cfg.aiMonthlyCap - BG_RESERVE_MONTH : cfg.aiMonthlyCap
        if cap <= 0 || monthCap <= 0 { return .limit(LIMIT_MSG) }
        if Graph.local.aiCountToday() >= cap { return .limit(LIMIT_MSG) }
        switch await reserve(dayCap: cap, monthCap: monthCap) {
        case "day", "month": return .limit(LIMIT_MSG)
        case "error": return .error("Smart Helper needs an internet connection. You can still post manually.")
        default: break
        }
        Graph.local.aiIncrement()

        do {
            let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(
                modelName: cfg.aiModel,
                generationConfig: GenerationConfig(temperature: 0.2, maxOutputTokens: maxTokens,
                                                   responseMIMEType: "application/json", responseSchema: schema),
                systemInstruction: ModelContent(role: "system", parts: system)
            )
            let r = try await model.generateContent([ModelContent(role: "user", parts: parts)])
            var t = (r.text ?? "").trimmed
            if t.hasPrefix("```json") { t = String(t.dropFirst(7)) } else if t.hasPrefix("```") { t = String(t.dropFirst(3)) }
            if t.hasSuffix("```") { t = String(t.dropLast(3)) }
            t = t.trimmed
            guard let o = (try? JSONSerialization.jsonObject(with: Data(t.utf8))) as? Doc else { throw AppError("bad json") }
            if !privateCall { await store(key, t) }
            return .ok(o, cached: false)
        } catch {
            print("NT AI call failed: \(type(of: error))")
            return .error("The draft could not be made. You can still post manually.")
        }
    }

    /// Increments aiUsage/{uid}_{yyyymmdd} and aiUsage/global_{yyyymm} in one transaction, before the call.
    private static func reserve(dayCap: Int, monthCap: Int) async -> String {
        guard let uid = Graph.uid else { return "error" }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"; let day = f.string(from: Date())
        f.dateFormat = "yyyyMM"; let month = f.string(from: Date())
        let db = Graph.db
        let dayRef = db.collection("aiUsage").document("\(uid)_\(day)")
        let globalRef = db.collection("aiUsage").document("global_\(month)")
        do {
            let r = try await db.runTransaction { tx, errPtr -> Any? in
                do {
                    let dc = (try tx.getDocument(dayRef).data()?["count"] as? NSNumber)?.int64Value ?? 0
                    let gc = (try tx.getDocument(globalRef).data()?["count"] as? NSNumber)?.int64Value ?? 0
                    if dc >= Int64(dayCap) { return "day" }
                    if gc >= Int64(monthCap) { return "month" }
                    tx.setData(["uid": uid, "day": day, "count": dc + 1, "updatedAt": FieldValue.serverTimestamp()], forDocument: dayRef, merge: true)
                    tx.setData(["month": month, "count": gc + 1, "updatedAt": FieldValue.serverTimestamp()], forDocument: globalRef, merge: true)
                    return "ok"
                } catch let e as NSError { errPtr?.pointee = e; return nil }
            }
            return (r as? String) ?? "error"
        } catch {
            // a rules rejection means a cap was hit on another device; anything else is treated as offline
            let ns = error as NSError
            return ns.domain == FirestoreErrorDomain && ns.code == FirestoreErrorCode.permissionDenied.rawValue ? "day" : "error"
        }
    }

    // ---------- cache: memory -> disk -> Firestore aiCache/{hash} (30 days) ----------
    private static func diskFile(_ key: String) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ai")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(key).json")
    }

    private static func parse(_ s: String) -> Doc? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? Doc }

    private static func cached(_ key: String) async -> Doc? {
        if let m = mem[key] { return parse(m) }
        let f = diskFile(key)
        if let attrs = try? FileManager.default.attributesOfItem(atPath: f.path), let mod = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(mod) < Double(CACHE_DAYS) * 86_400, let s = try? String(contentsOf: f, encoding: .utf8) {
            mem[key] = s; return parse(s)
        }
        guard let s = try? await Graph.db.collection("aiCache").document(key).getDocument(), s.exists,
              let d = s.data(), d.ms("expiresAt") > nowMs(), let json = d["json"] as? String else { return nil }
        mem[key] = json
        return parse(json)
    }

    private static func store(_ key: String, _ json: String) async {
        if mem.count > 60 { mem.removeAll() }
        mem[key] = json
        try? json.write(to: diskFile(key), atomically: true, encoding: .utf8)
        try? await Graph.db.collection("aiCache").document(key).setData([
            "json": json.take(6000), "createdAt": FieldValue.serverTimestamp(),
            "expiresAt": tsOf(nowMs() + CACHE_DAYS * 86_400_000),
        ])
    }
}

/// Ask AI retrieval: candidates come from Firestore first (keyword / category / area), max 20 items.
@MainActor
enum Retrieval {
    private static let STOP: Set<String> = [
        "the", "and", "for", "any", "are", "there", "who", "what", "where", "when", "how", "can", "you", "have", "has",
        "need", "want", "looking", "with", "from", "near", "this", "that", "please", "someone", "anyone", "does", "know",
    ]

    static func tokens(_ s: String) -> [String] {
        s.lowercased().components(separatedBy: CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: "+")).inverted)
            .filter { $0.count >= 2 && !STOP.contains($0) }
    }

    static func candidates(_ question: String) async -> [Candidate] {
        let q = tokens(question)
        if q.isEmpty { return [] }
        var posts = (try? await Graph.posts.feedOnce([], ladies: false, limit: 300)) ?? []
        if Access.canSeeLadies() { posts += (try? await Graph.posts.feedOnce([], ladies: true, limit: 100)) ?? [] }
        let biz = ((try? await Graph.db.collection("businessDirectory").limit(to: 300).getDocuments())?.documents ?? [])
            .compactMap { BusinessEntry.from(id: $0.documentID, data: $0.data()) }

        func score(_ hay: String, _ titleHay: String) -> Int {
            let h = hay.lowercased(), t = titleHay.lowercased()
            return q.reduce(0) { $0 + (t.contains($1) ? 3 : 0) + (h.contains($1) ? 1 : 0) }
        }
        var scored: [(Int, Candidate)] = []
        for p in posts {
            let hay = [p.description, p.area, p.cat.label, p.x.values.map { anyText($0) }.joined(separator: " ")].joined(separator: " ")
            let s = score(hay, p.title + " " + p.cat.label)
            if s > 0 { scored.append((s, Candidate(id: p.id, isBusiness: false, title: "\(p.cat.label): \(p.title)", snippet: postAgeSnippet(p)))) }
        }
        for b in biz {
            let s = score("\(b.area) \(b.emirate)", "\(b.businessName) \(b.businessType)")
            if s > 0 { scored.append((s, Candidate(id: "b:\(b.uid)", isBusiness: true, title: "Business: \(b.businessName)", snippet: "\(b.businessType), \(b.area) \(b.emirate)"))) }
        }
        return Array(scored.sorted { $0.0 > $1.0 }.prefix(20).map { $0.1 })
    }
}
