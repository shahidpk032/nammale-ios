import Foundation
import FirebaseFirestore

// Port of data/Models.kt. Same Firestore collections and field names as Android, so both apps share the data.

typealias Doc = [String: Any]

// ---------- small typed readers (manual mapping) ----------
extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String { (self[k] as? String) ?? "" }
    func strOrNil(_ k: String) -> String? {
        guard let s = self[k] as? String, !s.isBlank else { return nil }
        return s
    }
    func bool(_ k: String, _ def: Bool = false) -> Bool { (self[k] as? Bool) ?? def }
    func num(_ k: String) -> Double? {
        if let d = self[k] as? Double { return d }
        if let n = self[k] as? NSNumber { return n.doubleValue }
        if let i = self[k] as? Int { return Double(i) }
        if let i = self[k] as? Int64 { return Double(i) }
        return nil
    }
    func ms(_ k: String) -> Int64 {
        switch self[k] {
        case let t as Timestamp: return Int64(t.dateValue().timeIntervalSince1970 * 1000)
        case let d as Date: return Int64(d.timeIntervalSince1970 * 1000)
        case let n as NSNumber: return n.int64Value
        default: return 0
        }
    }
    func strList(_ k: String) -> [String] { (self[k] as? [Any])?.compactMap { $0 as? String } ?? [] }
    func sub(_ k: String) -> Doc { (self[k] as? Doc) ?? [:] }
}

func tsOf(_ ms: Int64) -> Timestamp { Timestamp(date: dateOf(ms)) }

/// Value of a category field as text (String, number or list), as Android's `x.toString()` would show it.
func anyText(_ v: Any?) -> String {
    switch v {
    case nil: return ""
    case let s as String: return s
    case let n as NSNumber:
        let d = n.doubleValue
        return d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
    case let l as [Any]: return l.map { anyText($0) }.joined(separator: ", ")
    default: return "\(v!)"
    }
}

// ---------- config/app ----------
struct AppConfig: Equatable {
    var admins: [String] = []
    var aiModel: String = "gemini-3.5-flash-lite"
    var aiCapMember: Int = 10
    var aiCapAdmin: Int = 30
    var aiMonthlyCap: Int = 1500
    var aiEnabled: Bool = true
    /// false = Spark fallback: compressed photos are stored inline in Firestore (postPhotos/{id}).
    var useStorage: Bool = false
    var rideRequiresVerifiedParent: Bool = false
    var committeeWhatsApp: String = ""
    /// 2.0.5: iPhone download link for the Demise "share to a WhatsApp group" text; empty = not shown.
    var appStoreUrl: String = ""
    /// 2.0.5: true once the workers send FCM; devices then stop their own polling alerts.
    var serverPush: Bool = false
    /// 3.0.0: true = blood requests go live at once; false (default) = an admin approves first
    var bloodInstant: Bool = false

    static func from(_ d: Doc?) -> AppConfig {
        guard let d = d else { return AppConfig() }
        let caps = d.sub("aiCaps")
        return AppConfig(
            admins: d.strList("admins").map { $0.lowercased() },
            aiModel: d.strOrNil("aiModel") ?? "gemini-3.5-flash-lite",
            aiCapMember: Int(caps.num("member") ?? 10),
            aiCapAdmin: Int(caps.num("admin") ?? 30),
            aiMonthlyCap: Int(d.num("aiMonthlyCap") ?? 1500),
            aiEnabled: d.bool("aiEnabled", true),
            useStorage: d.bool("useStorage", false),
            rideRequiresVerifiedParent: d.bool("rideRequiresVerifiedParent", false),
            committeeWhatsApp: d.str("adminWA"),
            appStoreUrl: d.str("appStoreUrl"), serverPush: d.bool("serverPush"), bloodInstant: d.bool("bloodInstant")
        )
    }
}

// ---------- users/{uid} (private: owner + admins only) ----------
struct UserProfile: Equatable, Identifiable {
    var uid: String = ""
    var fullName: String = ""
    var houseName: String = ""
    var profession: String = ""
    var phone: String = ""
    var email: String = ""
    /// 3.0.1: optional personal email when Apple hides the sign-in email
    var contactEmail: String = ""
    var emirate: String = "DXB"
    var area: String = ""
    var workplace: String = ""
    var hasBusiness: Bool = false
    var businessName: String = ""
    var businessType: String = ""
    var gender: String = ""
    var bloodGroup: String = ""
    var skills: [String] = []
    var donor: Bool = false
    var status: String = ""
    var profileComplete: Bool = false
    var blocked: Bool = false
    /// 2.0.5: repeat offender; the next post waits for an admin (cleared when that post is approved)
    var needsApproval: Bool = false
    var verifiedParent: Bool = false
    /// 2.8.5 Reject request: how many times the join request was rejected (3 chances), and the admin's optional reason
    var rejectCount: Int = 0
    var rejectReason: String = ""
    var invitedBy: String = ""
    var invitedByName: String = ""
    var approvedBy: String = ""
    var approvedAt: Int64 = 0
    var createdAt: Int64 = 0
    /// 2.0.5 welcome & house rules: when the member tapped "I agree", and which version of the rules.
    var rulesAgreedAt: Int64 = 0
    var rulesVersion: Int = 0
    /// 2.1.1 optional family details and spouse link (nil family = not filled in yet)
    var family: FamilyInfo? = nil
    var spouseEmail: String = ""
    var linkedSpouseUid: String = ""
    // 2.2.1: Company Location, smart alert switches, room preference, normalised house key
    var companyLocation: String = ""
    var alerts: [String: Bool] = [:]
    var roomEmirate: String = ""
    var houseKey: String = ""
    /// 2.6.0: optional preferred language for AI output ("ml", "en", "ar"); read only, empty = Malayalam
    var language: String = ""
    /// 2.6.0: app / phone language code written on launch ("ml", "en", "ar"); the server reads it too
    var lang: String = ""
    // 2.9.5: Family Roots (private; visible only to matched relatives)
    var fatherName: String = ""
    var fatherHouseName: String = ""
    var motherName: String = ""
    var motherHouseName: String = ""
    var hideFamilyRoots: Bool = false
    // 3.0.3: Spouse's Name + Spouse's Tharavad Name (kept in the member's private settings, see SpouseAutoLink303)
    var spouseName: String = ""
    var spouseHouseName: String = ""
    // 3.0.0: marital status, exact business location, emergency contact, optional profile tags
    var maritalStatus: String = ""
    var businessEmirate: String = ""
    var businessMapUrl: String = ""
    var businessLat: Double? = nil
    var businessLng: Double? = nil
    var emergencyContactName: String = ""
    var emergencyContactRelation: String = ""
    var emergencyContactPhone: String = ""
    var emergencyHelp: Bool = false
    var nativeArea: String = ""
    var interests: [String] = []
    var carpool: Bool = false

    var id: String { uid }
    var isFemale: Bool { gender == "female" }
    var firstName: String { fullName.trimmed.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? "" }

    /// 2.0.5 profile progress, 2.1.1: optional family details and spouse link count too (0..100).
    var profilePercent: Int { ProfileScore.percent(self) }
    /// 3.0.6: Missing details for the "Complete Profile" badge (required + optional fields: Area, Workplace, Skills, Family Roots).
    var completeProfileMissing: [String] {
        var missing: [String] = []
        if fullName.isBlank { missing.append("Full name") }
        if phone.isBlank { missing.append("Phone") }
        if emirate.isBlank { missing.append("Emirate") }
        if houseName.isBlank { missing.append("Tharavadu") }
        if area.isBlank { missing.append("Area / Neighbourhood") }
        if workplace.isBlank { missing.append("Workplace / Company") }
        if skills.isEmpty { missing.append("Skills") }
        let hasRoots = !fatherName.isBlank || !fatherHouseName.isBlank || !motherName.isBlank || !motherHouseName.isBlank
        if !hasRoots { missing.append("Family roots") }
        return missing
    }
    var hasCompleteProfileBadge: Bool { completeProfileMissing.isEmpty }
    var isApproved: Bool { status == "approved" && !blocked }

    /// Fields the owner is allowed to write (rules reject the admin-only ones).
    func ownerFields() -> Doc {
        let base: Doc = [
            "fullName": fullName.trimmed, "houseName": houseName.trimmed, "profession": profession.trimmed,
            "phone": phone, "email": email.lowercased(), "emirate": emirate, "area": area.trimmed,
            "workplace": workplace.trimmed, "hasBusiness": hasBusiness,
            "businessName": hasBusiness ? businessName.trimmed : "",
            "businessType": hasBusiness ? businessType.trimmed : "",
            "gender": gender, "bloodGroup": bloodGroup, "skills": skills, "donor": donor,
            "companyLocation": companyLocation, "alerts": alerts, "roomEmirate": roomEmirate, "houseKey": HouseMatch.key(houseName),
            "fatherName": fatherName.trimmed, "fatherHouseName": fatherHouseName.trimmed,
            "motherName": motherName.trimmed, "motherHouseName": motherHouseName.trimmed,
            "hideFamilyRoots": hideFamilyRoots,
            "maritalStatus": maritalStatus.trimmed,
            "businessEmirate": hasBusiness ? businessEmirate.ifBlank(emirate) : "",
            "businessMapUrl": hasBusiness ? businessMapUrl.trimmed : "",
            "businessLat": hasBusiness ? (businessLat as Any) : NSNull(),
            "businessLng": hasBusiness ? (businessLng as Any) : NSNull(),
            "emergencyContactName": emergencyContactName.trimmed,
            "emergencyContactRelation": emergencyContactRelation.trimmed,
            "emergencyContactPhone": emergencyContactPhone.trimmed,
            "emergencyHelp": emergencyHelp,
            "nativeArea": nativeArea.trimmed,
            "interests": interests,
            "carpool": carpool,
            "contactEmail": contactEmail.trimmed.lowercased(),
            "profileComplete": true, "updatedAt": FieldValue.serverTimestamp(),
        ]
        return base.merging(familyFields()) { a, _ in a }
    }

    /// 2.1.1: written only once the member has filled in the family card (fields stay optional).
    func familyFields() -> Doc {
        guard let f = family else { return [:] }
        let spouse = f.hasSpouse ? spouseEmail.trimmed.lowercased() : ""
        return ["family": f.toMap(), "spouseEmail": spouse, "linkedSpouseUid": spouse.isEmpty ? "" : linkedSpouseUid]
    }

    static func from(id: String, data d: Doc?) -> UserProfile? {
        guard let d = d else { return nil }
        var profile = UserProfile(
            uid: id, fullName: d.str("fullName"), houseName: d.str("houseName"),
            profession: d.str("profession"), phone: d.str("phone"), email: d.str("email"),
            emirate: d.strOrNil("emirate") ?? "DXB", area: d.str("area"), workplace: d.str("workplace"),
            hasBusiness: d.bool("hasBusiness"), businessName: d.str("businessName"),
            businessType: d.str("businessType"), gender: d.str("gender"), bloodGroup: d.str("bloodGroup"),
            skills: d.strList("skills"), donor: d.bool("donor"), status: d.str("status"),
            profileComplete: d.bool("profileComplete"), blocked: d.bool("blocked"),
            needsApproval: d.bool("needsApproval"),
            verifiedParent: d.bool("verifiedParent"),
            rejectCount: Int(d.num("rejectCount") ?? 0), rejectReason: d.str("rejectReason"),   // 2.8.5
            invitedBy: d.str("invitedBy"),
            invitedByName: d.str("invitedByName"), approvedBy: d.str("approvedBy"),
            approvedAt: d.ms("approvedAt"), createdAt: d.ms("createdAt"),
            rulesAgreedAt: d.ms("rulesAgreedAt"), rulesVersion: Int(d.num("rulesVersion") ?? 0),
            family: FamilyInfo.from(d["family"]), spouseEmail: d.str("spouseEmail"), linkedSpouseUid: d.str("linkedSpouseUid"),
            companyLocation: d.str("companyLocation"), alerts: d.sub("alerts").compactMapValues { $0 as? Bool },
            roomEmirate: d.str("roomEmirate"), houseKey: d.str("houseKey"),
            language: d.str("language"), lang: d.str("lang"),
            fatherName: d.str("fatherName"), fatherHouseName: d.str("fatherHouseName"),
            motherName: d.str("motherName"), motherHouseName: d.str("motherHouseName"),
            hideFamilyRoots: d.bool("hideFamilyRoots"),
            maritalStatus: d.str("maritalStatus"),
            businessEmirate: d.str("businessEmirate"),
            businessMapUrl: d.str("businessMapUrl"),
            businessLat: (d["businessLat"] as? NSNumber)?.doubleValue,
            businessLng: (d["businessLng"] as? NSNumber)?.doubleValue,
            emergencyContactName: d.str("emergencyContactName"),
            emergencyContactRelation: d.str("emergencyContactRelation"),
            emergencyContactPhone: d.str("emergencyContactPhone"),
            emergencyHelp: d.bool("emergencyHelp"),
            nativeArea: d.str("nativeArea"),
            interests: d.strList("interests"),
            carpool: d.bool("carpool")
        )
        profile.contactEmail = d.str("contactEmail")
        return profile
    }
}

// ---------- posts/{id} ----------
struct Post: Identifiable {
    var id: String = ""
    var category: String = Cat.help.rawValue
    var title: String = ""
    var description: String = ""
    var area: String = ""
    var emirate: String = ""
    var priority: String = "normal"
    var photoUrl: String = ""
    /// true when the photo is stored inline in postPhotos/{id} (Spark fallback).
    var inlinePhoto: Bool = false
    var lat: Double? = nil
    var lng: Double? = nil
    var contactPhone: String = ""
    var posterUid: String = ""
    var posterName: String = ""
    var status: String = "pending"
    var important: Bool = false
    var ladiesOnly: Bool = false
    var closed: Bool = false
    var aiFlagged: Bool = false
    var aiDuplicateOf: String = ""
    var aiSpamScore: Double = 0
    var createdAt: Int64 = 0
    var approvedAt: Int64 = 0
    var expiresAt: Int64 = 0
    /// Category fields (bloodGroup, hospital, rent, role, masjid, school, timing ...).
    var x: Doc = [:]
    /// Smart-alert audience computed on the poster's device.
    var audience: Doc = [:]
    // ---- 2.0.5 ----
    /// "Seen by N": members who opened the post (each counted once)
    var views: Int = 0
    /// Ameen taps on Demise News (one per member)
    var ameen: Int = 0
    var pinned: Bool = false
    var resolved: Bool = false
    /// how many times the poster extended the post by 10 days (max 2)
    var extendCount: Int = 0
    /// an admin chose the "Show until" date (or No expiry)
    var adminExpiry: Bool = false
    /// reports from different members; 3 hide the post (status "flagged")
    var flagCount: Int = 0
    var flaggedAt: Int64 = 0
    var removedAt: Int64 = 0
    // 2.2.1 emoji reactions, still-available reminder, spam guard
    var reactions: [String: Int] = [:]
    var stillPingAt: Int64 = 0
    var stillOpenAt: Int64 = 0
    var editedAt: Int64 = 0     // 2.2.2
    var spamReasons: [String] = []
    // ---- 2.6.0: optional fields written by the server (Cloudflare Worker + Gemini). Missing = show nothing. ----
    /// category id the server thinks fits best (may equal category)
    var suggestedCategory: String = ""
    /// job skills the server extracted from the job text
    var extractedSkills: [String] = []
    /// voice posts: cleaned-up text in the member's language; the raw text stays in description
    var cleanedText: String = ""
    // ---- 2.7.0: optional server fields (Cloudflare Worker + Gemini). Missing = show nothing / behave as before. ----
    /// #104 moderation: "", "ok", "flagged" (admin review), "blocked" (hidden from members)
    var modStatus: String = ""
    var modWarn: Bool = false
    var modReason: String = ""
    var modConfidence: Double = 0
    var modKind: String = ""
    var modVerdict: String = ""
    /// #111 per-category AI fields: summary, summaryMl, flags, fields, actions, expired, fairPrice, urgency
    var ai: Doc = [:]
    /// #103 admin toggle: auto attendance by location for this event
    var autoAttendance: Bool = false
    // ---- 2.8.4 Job Seekers: the Worker's 30-day reminder and the poster's "Still looking" answer ----
    var seekerPingAt: Int64 = 0
    var seekerOpenAt: Int64 = 0
    // ---- Home Important (25 Dec 2026) ----
    /// when the post became Important (epoch ms); 0 = not recorded, fall back to approvedAt / createdAt
    var importantAt: Int64 = 0
    /// a regular member asked for this post to be Important; an admin's approval makes it Important
    var importantRequested: Bool = false
    /// 3.0.2: protected post (e.g. Thekkepuram EID Meet - 2027); nobody, not even an Admin or the poster, can delete it
    var lockedDelete: Bool = false

    var aiExpired: Bool { (ai["expired"] as? Bool) == true }
    var cat: Cat { Cat.of(category) }
    var isUrgent: Bool { priority == "urgent" || cat == .demise }
    var isImportant: Bool { important || isUrgent }
    var isLive: Bool { status == "approved" && !closed && expiresAt > nowMs() }
    func xs(_ k: String) -> String { x.str(k) }
    /// 2.0.7: news posted automatically by the server (no member contact)
    var isAuto: Bool { (x["auto"] as? Bool) == true }
    /// 3.0.2: same lock as the Firestore rules (lockedDelete == true, or the protected EID Meet event id)
    var deleteLocked302: Bool { lockedDelete || id == "I7Pdz0eDPzees4Mr4Gyd" || eventLocked304 }   // 3.0.4: every live event until its date has passed

    /// 2.9.6: admin-pinned Upcoming Event shown in the 2-card Home strip (zero extra reads)
    var pinnedHomeEvent: Bool { (x["pinnedHomeEvent"] as? Bool) == true }
    var pinnedHomeEventAt: Int64 {
        if let ts = x["pinnedHomeEventAt"] as? Timestamp { return Int64(ts.dateValue().timeIntervalSince1970 * 1000) }
        if let n = x["pinnedHomeEventAt"] as? NSNumber { return n.int64Value }
        return 0
    }
    /// 2.3.2 #77: events ask about food unless the poster turned it off (old events: on)
    /// 3.0.4: no food question and no food coupons at any event (registration asks only how many people are coming)
    var asksFood: Bool { false }
    /// 2.4.0 #83: the organiser collects a fee per person at this event (cash, recorded with the attendee's Member Card QR)
    var feeAmount: Double { (x["feeAmount"] as? NSNumber)?.doubleValue ?? 0 }
    var collectsFee: Bool { (x["collectFee"] as? Bool) == true && feeAmount > 0 }
    /// 3.0.5: custom kids-free age cutoff in years (default 12).
    var kidsFreeUnder305: Int { let n = (x["kidsFreeUnder"] as? NSNumber)?.intValue ?? 0; return n > 0 ? n : 12 }
    // 3.0.7: Per-event Organizer Logo & FCB Dubai toggle + Eid Day display rule
    var organizedByFcb: Bool {
        if let b = x["organizedByFcb"] as? Bool { return b }
        if let n = x["organizedByFcb"] as? NSNumber { return n.boolValue }
        if let s = x["organizedByFcb"] as? String {
            let l = s.lowercased()
            return l == "true" || l == "yes"
        }
        return id == "I7Pdz0eDPzees4Mr4Gyd" || title.lowercased().contains("eid meet")
    }
    var organizerName: String { xs("organizerName").trimmed }
    var organizerLogoUrl: String { xs("organizerLogoUrl").trimmed }
    var isEidEvent: Bool {
        if let b = x["isEidEvent"] as? Bool, b { return true }
        return title.lowercased().contains("eid")
    }
    func eventDisplayDate(_ fallbackFormatted: String) -> String { isEidEvent ? "Eid Day" : fallbackFormatted }
    func eventDateNote() -> String { isEidEvent ? "Date may change with moon sighting" : "" }
    var noExpiry: Bool { Expiry.isNever(expiresAt) }
    /// whole days left before the post disappears (0 = less than a day), nil when it never expires
    func daysLeft(_ now: Int64 = nowMs()) -> Int? {
        if noExpiry || expiresAt <= 0 { return nil }
        return Int((max(expiresAt - now, 0) + Expiry.DAY - 1) / Expiry.DAY)
    }

    /// Keys stored at the top level of the document. Everything else in [x] is a category field.
    /// 2.0.4: add new category keys here (and in Android's Post.CATEGORY_KEYS) so they load and save.
    static let categoryKeys: [String] = [
        "mapsUrl", "price",   // 2.8.7 Hidden Gems places
        "pickCategory", "flightNumber", "airline", "travelRoute", "adminExpiry", "janazahTime", "janazahMasjid", "janazahLocation", "janazahUpdatedAt",   // 2.9.4
        "pinnedHomeEvent", "pinnedHomeEventAt",   // 2.9.6
        "bloodGroup", "hospital", "unitsNeeded", "rent", "roomType", "filled", "role", "company", "skills",
        "eventDate", "registrationLastDate", "couponUnlockTime", "venue", "deceasedName", "masjid", "prayerTime", "mapPin", "familyContact",
        "shop", "offer", "validity", "ladiesCategory",
        "grade", "school", "curriculum", "subject", "condition", "mode", "size",
        "madrasaName", "ages", "timings",   // 2.8.0 Home Tuition / Madrasa
        "tripType", "travelDate", "groupName", "direction", "airports", "canCarry",   // 2.8.5 Hajj & Umrah companions, Carry for me
        "schoolLocation", "homeArea", "homeLocation", "timing", "children", "routeArea", "seatsFree",
        "titleMl", "descriptionMl", "moneyHelp",
        // 2.0.4 carpool + demise relative's country
        "carpoolFrom", "carpoolTo", "carpoolTime", "carpoolDays", "carpoolFor", "seatsNeeded", "familyCountry",
        // 2.0.7 auto news posts (category "news", auto == true): source link + source name
        "auto", "link", "sourceName",
        // 2.3.0
        "hideFromHome", "jobPortal", "externalJob", "altPhone", "contactEmail", "flagStatus", "autoHideAt",
        // 2.3.2 #77: event poster can turn off the food question (false = no food at this event)
        "askFood",
        "needReg",   // 3.0.4: false = the event is only posted, nobody registers
        // 2.4.0 #83: event fee collection by QR (cash, recorded in the app)
        "collectFee", "feeAmount",
        "kidsFreeUnder",   // 2.4.1 #84
        "organizedByFcb", "organizerName", "organizerLogoUrl", "isEidEvent",   // 3.0.7
        // 2.6.0: voice posts ("voice") and the AI draft body before the member's edits, for the server's cleaned_text
        "source", "rawText",
        // 2.8.4 Jobs / Job Seekers: post type, profession / industry chip, seeker experience, "Got the job" answer
        "jobType", "profession", "experience", "gotJob",
        // 3.0.0 cars, event card design, blood needed by
        "itemType", "carMake", "carModel", "carYear", "carKm", "carGear", "carFuel", "carSpecs", "carOwners", "carAccident", "carRegUntil", "photoCount",
        "cardKind", "cardDesign", "cardOrg", "neededBy",
    ]

    static func from(id: String, data d: Doc?) -> Post? {
        guard let d = d else { return nil }
        let loc = d.sub("location")
        let flags = d.sub("aiFlags")
        return Post(
            id: id, category: d.str("category"), title: d.str("title"), description: d.str("description"),
            area: d.str("area"), emirate: d.str("emirate"), priority: d.strOrNil("priority") ?? "normal",
            photoUrl: d.str("photoUrl"), inlinePhoto: d.bool("inlinePhoto"),
            lat: loc.num("lat"), lng: loc.num("lng"), contactPhone: d.str("contactPhone"),
            posterUid: d.str("posterUid"), posterName: d.str("posterName"),
            status: d.strOrNil("status") ?? "pending", important: d.bool("important"),
            ladiesOnly: d.bool("ladiesOnly"), closed: d.bool("closed"), aiFlagged: d.bool("aiFlagged"),
            aiDuplicateOf: flags.str("duplicateOf"), aiSpamScore: flags.num("spamScore") ?? 0,
            createdAt: d.ms("createdAt"), approvedAt: d.ms("approvedAt"), expiresAt: d.ms("expiresAt"),
            x: d.filter { categoryKeys.contains($0.key) }, audience: d.sub("audience"),
            views: Int(d.num("views") ?? 0), ameen: Int(d.num("ameen") ?? 0), pinned: d.bool("pinned"),
            resolved: d.bool("resolved"), extendCount: Int(d.num("extendCount") ?? 0), adminExpiry: d.bool("adminExpiry"),
            flagCount: Int(d.num("flagCount") ?? 0), flaggedAt: d.ms("flaggedAt"), removedAt: d.ms("removedAt"),
            reactions: d.sub("reactions").compactMapValues { ($0 as? NSNumber)?.intValue },
            stillPingAt: d.ms("stillPingAt"), stillOpenAt: d.ms("stillOpenAt"), editedAt: d.ms("editedAt"),
            spamReasons: (d.sub("spamGuard")["reasons"] as? [String]) ?? [],
            // 2.6.0: optional server fields; wrong types or missing values simply decode as empty
            suggestedCategory: ((d["suggested_category"] as? String) ?? "").trimmed,
            extractedSkills: Post.skillList(d["extracted_skills"]),
            cleanedText: ((d["cleaned_text"] as? String) ?? "").trimmed,
            // 2.7.0 #104 #111 #103
            modStatus: d.sub("moderation").str("status"),
            modWarn: (d.sub("moderation")["warn"] as? Bool) == true,
            modReason: d.sub("moderation").str("reason"),
            modConfidence: d.sub("moderation").num("confidence") ?? 0,
            modKind: d.sub("moderation").str("kind"),
            modVerdict: d.sub("moderation").str("adminVerdict"),
            ai: d.sub("ai"),
            autoAttendance: (d["autoAttendance"] as? Bool) == true,
            seekerPingAt: d.ms("seekerPingAt"), seekerOpenAt: d.ms("seekerOpenAt"),   // 2.8.4
            importantAt: d.ms("importantAt"), importantRequested: d.bool("importantRequested"),
            lockedDelete: d.bool("lockedDelete")
        )
    }

    static func skillList(_ v: Any?) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for s in ((v as? [Any]) ?? []).compactMap({ ($0 as? String)?.trimmed }) where !s.isEmpty && !seen.contains(s.lowercased()) {
            seen.insert(s.lowercased()); out.append(s)
        }
        return Array(out.prefix(8))
    }
}

// ---------- invites/{emailLowercase} ----------
struct Invite: Identifiable {
    var email: String = ""
    var invitedBy: String = ""
    var invitedByName: String = ""
    var status: String = "sent"
    var createdAt: Int64 = 0
    var id: String { email }

    static func from(id: String, data d: Doc?) -> Invite? {
        guard let d = d else { return nil }
        return Invite(email: d.str("email").ifBlank(id), invitedBy: d.str("invitedBy"), invitedByName: d.str("invitedByName"),
                      status: d.strOrNil("status") ?? "sent", createdAt: d.ms("createdAt"))
    }
}

// ---------- businessDirectory/{uid} (public projection, no phone) ----------
struct BusinessEntry: Identifiable {
    var uid = "", displayName = "", businessName = "", businessType = "", emirate = "", area = ""
    var mapUrl: String = ""
    var lat: Double? = nil
    var lng: Double? = nil
    var id: String { uid }
    static func from(id: String, data d: Doc?) -> BusinessEntry? {
        guard let d = d else { return nil }
        let url = d.str("mapUrl")
        let parsed = GoogleMapsLinkParser.parseCoords(url)
        let lat = (d["lat"] as? NSNumber)?.doubleValue ?? parsed?.0
        let lng = (d["lng"] as? NSNumber)?.doubleValue ?? parsed?.1
        return BusinessEntry(uid: id, displayName: d.str("displayName"), businessName: d.str("businessName"),
                             businessType: d.str("businessType"), emirate: d.str("emirate"), area: d.str("area"),
                             mapUrl: url, lat: lat, lng: lng)
    }
}

/// 3.0.0: Extracts latitude & longitude from Google Maps links or plain "lat, lng" text.
enum GoogleMapsLinkParser {
    static func parseCoords(_ raw: String) -> (Double, Double)? {
        let s = raw.trimmed
        guard !s.isEmpty else { return nil }
        let patterns = [
            #"@(-?d{1,2}.d+),s*(-?d{1,3}.d+)"#,
            #"[?&](?:q|ll|query|center)=(-?d{1,2}.d+),s*(-?d{1,3}.d+)"#,
            #"!3d(-?d{1,2}.d+)!4d(-?d{1,3}.d+)"#,
            #"^s*(-?d{1,2}.d+),s*(-?d{1,3}.d+)s*$"#,
        ]
        for pat in patterns {
            if let rx = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let m = rx.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
               let r1 = Range(m.range(at: 1), in: s),
               let r2 = Range(m.range(at: 2), in: s),
               let lat = Double(s[r1]), let lng = Double(s[r2]),
               lat >= -90, lat <= 90, lng >= -180, lng <= 180 {
                return (lat, lng)
            }
        }
        return nil
    }
}

// ---------- rates/{gold|petrol|inr} ----------
struct RatePoint: Equatable { let t: Int64; let v: Double }

struct Rate: Equatable {
    var type: String = ""
    var value: Double = 0
    var values: [String: Double] = [:]
    var updatedAt: Int64 = 0
    var source: String = ""
    var history: [RatePoint] = []

    /// change against the previous history point; 0 when unknown
    var change: Double { history.count >= 2 ? history[history.count - 1].v - history[history.count - 2].v : 0 }

    /// The values map in a stable order (Android keeps Firestore's map order; iOS dictionaries have none).
    var orderedValues: [(String, Double)] {
        let order = ["k22", "k24", "super98", "special95", "eplus91", "INR"]
        return values.sorted { (order.firstIndex(of: $0.key) ?? 99, $0.key) < (order.firstIndex(of: $1.key) ?? 99, $1.key) }
            .map { ($0.key, $0.value) }
    }

    static func from(id: String, data d: Doc?) -> Rate? {
        guard let d = d else { return nil }
        var vals: [String: Double] = [:]
        for (k, v) in d.sub("values") { if let n = v as? NSNumber { vals[k] = n.doubleValue } }
        let hist: [RatePoint] = (d["history"] as? [Any])?.compactMap { h in
            guard let m = h as? Doc, let v = m.num("v") else { return nil }
            return RatePoint(t: m.ms("t"), v: v)
        } ?? []
        return Rate(type: id, value: d.num("value") ?? 0, values: vals, updatedAt: d.ms("updatedAt"), source: d.str("source"), history: hist)
    }
}

struct RateAlert: Identifiable, Equatable {
    var id: String = ""
    var type: String = "gold"
    var condition: String = "below"
    var target: Double = 0
    var on: Bool = true

    func toMap() -> Doc { ["type": type, "condition": condition, "target": target, "on": on] }

    static func from(id: String, data d: Doc?) -> RateAlert? {
        guard let d = d else { return nil }
        return RateAlert(id: id, type: d.strOrNil("type") ?? "gold", condition: d.strOrNil("condition") ?? "below",
                         target: d.num("target") ?? 0, on: d.bool("on", true))
    }
}

struct Feedback: Identifiable {
    var id = "", text = ""
    var anonymous = true
    var senderName = ""
    var createdAt: Int64 = 0
}

struct Report: Identifiable {
    var id = "", postId = "", postTitle = "", reason = "", reporterUid = ""
    var createdAt: Int64 = 0
    var resolved = false
}

struct BulkMessage {
    var id = "", text = ""
    /// each recipient: uid, name, phone
    var recipients: [Doc] = []
    var sentTo: [String] = []
    var createdAt: Int64 = 0
}
