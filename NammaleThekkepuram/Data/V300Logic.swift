import Foundation

/*
 3.0.0 logic that needs no screen and no internet (port of Android data/V300Logic.kt, same rules):
  - WaReader: reads a pasted WhatsApp message (demise, blood, room, job, car, item)
  - CarLogic: car adverts, stored as Classifieds posts with itemType "car"
  - GroceryFind: Supermarket search in English, Manglish and Malayalam
  - Xlsx / GuestBook: the event guest list as an Excel file
  - EventCardSpec: the design an organiser picked for an event card
*/

// ------------------------------------------------------------------ small regex helper
struct Rx {
    private let re: NSRegularExpression?
    init(_ p: String, i: Bool = true, m: Bool = false, dot: Bool = false) {
        var o: NSRegularExpression.Options = []
        if i { o.insert(.caseInsensitive) }
        if m { o.insert(.anchorsMatchLines) }
        if dot { o.insert(.dotMatchesLineSeparators) }
        re = try? NSRegularExpression(pattern: p, options: o)
    }
    func has(_ s: String) -> Bool { find(s) != nil }
    /// groups of the first match ("" for a group that did not take part); index 0 = the whole match
    func find(_ s: String) -> [String]? {
        let n = s as NSString
        guard let r = re?.firstMatch(in: s, options: [], range: NSRange(location: 0, length: n.length)) else { return nil }
        return (0..<r.numberOfRanges).map { r.range(at: $0).location == NSNotFound ? "" : n.substring(with: r.range(at: $0)) }
    }
    func drop(_ s: String) -> String { with(s, "") }
    func with(_ s: String, _ t: String) -> String {
        guard let re = re else { return s }
        return re.stringByReplacingMatches(in: s, options: [], range: NSRange(location: 0, length: (s as NSString).length), withTemplate: NSRegularExpression.escapedTemplate(for: t))
    }
    /// 3.0.0 build 47: range of the first match
    func range(_ s: String) -> Range<String.Index>? {
        let n = s as NSString
        guard let r = re?.firstMatch(in: s, options: [], range: NSRange(location: 0, length: n.length)), let rr = Range(r.range, in: s) else { return nil }
        return rr
    }
    /// first match with its first capture group
    func rangeWithGroups(_ s: String) -> (Range<String.Index>, String)? {
        let n = s as NSString
        guard let r = re?.firstMatch(in: s, options: [], range: NSRange(location: 0, length: n.length)), let rr = Range(r.range, in: s) else { return nil }
        let g = r.numberOfRanges > 1 && r.range(at: 1).location != NSNotFound ? n.substring(with: r.range(at: 1)) : ""
        return (rr, g)
    }
    /// ranges of every match
    func ranges(_ s: String) -> [Range<String.Index>] {
        let n = s as NSString
        guard let re = re else { return [] }
        return re.matches(in: s, options: [], range: NSRange(location: 0, length: n.length)).compactMap { Range($0.range, in: s) }
    }
    /// the text before the first match (the whole text when there is none)
    func head(_ s: String) -> String {
        let n = s as NSString
        guard let r = re?.firstMatch(in: s, options: [], range: NSRange(location: 0, length: n.length)) else { return s }
        return n.substring(to: r.range.location)
    }
}

// ------------------------------------------------------------------ cars
enum CarLogic {
    static let type = "car"
    /// firestore.rules allow a car advert to live this long; other member posts stay on the usual 5 days
    static let days: Int64 = 30
    static let maxPhotos = 6
    static let makes = ["Toyota", "Nissan", "Honda", "Mitsubishi", "Hyundai", "Kia", "Ford", "Chevrolet", "Mazda", "Suzuki", "Lexus", "Infiniti", "BMW",
                        "Mercedes-Benz", "Audi", "Volkswagen", "Jeep", "GMC", "Land Rover", "Renault", "Peugeot", "MG", "Geely", "Jetour", "BYD", "Tesla", "Volvo", "Porsche"]
    static let gearbox = ["Automatic", "Manual"]
    static let fuel = ["Petrol", "Hybrid", "Electric", "Diesel"]
    static let specs = ["GCC", "American", "Japanese", "European", "Not sure"]
    static let owners = ["1", "2", "3 or more"]
    static let accident = ["No accident", "Minor, repaired", "Major, repaired", "Not sure"]
    /// label, from, to (AED)
    static let prices: [(label: String, from: Int64, to: Int64)] = [("Any price", 0, Int64.max), ("Under 20,000", 0, 19_999), ("20,000 to 50,000", 20_000, 50_000), ("Above 50,000", 50_001, Int64.max)]
    /// post fields a car advert carries (all plain text)
    static let keys = ["itemType", "carMake", "carModel", "carYear", "carKm", "price", "carGear", "carFuel", "carSpecs", "carOwners", "carAccident", "carRegUntil"]

    static func digits(_ s: String) -> Int64 { Int64(String(s.filter { $0.isASCII && $0.isNumber }.prefix(9))) ?? 0 }
    static func group(_ n: Int64) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US_POSIX"); f.groupingSeparator = ","; f.usesGroupingSeparator = true; f.groupingSize = 3
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
    static func title(year: String, make: String, model: String) -> String {
        [year, make, model].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }
    /// nil = fine, else what to fix. thisYear + 1 is allowed (next year's model).
    static func error(make: String, model: String, year: String, km: String, price: String, thisYear: Int) -> String? {
        func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespaces).isEmpty }
        if blank(make) { return "Enter the make, for example Nissan" }
        if blank(model) { return "Enter the model, for example Sunny" }
        let y = Int(year.trimmingCharacters(in: .whitespaces)) ?? 0
        if y < 1960 || y > thisYear + 1 { return "Check the year" }
        if !km.contains(where: { $0.isNumber }) { return "Enter the kilometres" }
        if digits(price) <= 0 { return "Enter the price in AED" }
        return nil
    }
}

// ------------------------------------------------------------------ WhatsApp message reader
struct WaMessage: Equatable {
    var kind: String
    var fields: [String: String]
    var text: String
    func f(_ k: String) -> String { fields[k] ?? "" }
}

enum WaReader {
    private static let W = #"[\p{L}\p{M}\u200c\u200d.'’&()\-]"#
    private static let demiseRx = Rx(#"inn?a ?lill?ah|passed away|expired|demise|jana(za|zah|sa)|mayy?ath?|marhoom|marhum|returned to (allah|his mercy)|death (news|of)|"# +
        "ഇന്നാലില്ലാഹി|ഇന്നാ ലില്ലാഹി|മരണപ്പെട്ടു|മരിച്ചു|നിര്യാത|മയ്യിത്ത്|ജനാസ|മർഹൂം|വഫാത്ത്|അന്തരിച്ചു|ഇഹലോകവാസം")
    private static let bloodRx = Rx(#"\b(blood|donor)\b.*\b(need|urgent|require|wanted)|\b(need|urgent|require)\w*\b.*\bblood\b|രക്തം"#, dot: true)
    private static let roomRx = Rx(#"\b(bed ?space|partition|room (for rent|available)|flat for rent|studio)\b|റൂം"#)
    private static let jobRx = Rx(#"\b(vacancy|hiring|job opening|wanted|walk.?in interview|urgently required)\b|ജോലി ഒഴിവ്|ഒഴിവുകൾ|ഒഴിവ്|ജോലി അവസരം"#)
    // 3.0.0 build 47: Malayalam / English event invitations and help requests are recognised too
    private static let eventRx = Rx(#"\b(invitation|invite to|cordially invite|get.?together|annual (meet|day)|iftar (meet|party))\b|ക്ഷണം|സംഗമം|സ്നേഹസംഗമം|ഒത്തുചേരൽ"#)
    private static let helpRx = Rx(#"\b(help needed|need help|your help|support needed)\b|സഹായം ആവശ്യ|സഹായം വേണം|സഹായിക്കണ|സഹായം അഭ്യർത്ഥി"#)
    private static let rideRx = Rx(#"\b(carpool|car lift|seats? available)\b"#)
    private static let saleRx = Rx(#"\b(for sale|selling|sell)\b|വിൽപ്പന"#)
    private static let itemRx = Rx(#"\b(for sale|selling)\b|വിൽപ്പന"#)
    private static let emirates: [(String, Rx)] = [("AUH", Rx("abu ?dhabi|al ?ain|അബുദാബി")), ("SHJ", Rx("sharjah|ഷാർജ")), ("AJM", Rx("ajman|അജ്മാൻ")),
        ("RAK", Rx(#"ras al ?khaimah|\brak\b"#)), ("UAQ", Rx(#"umm al ?quwain|\buaq\b"#)), ("FUJ", Rx("fujairah")), ("DXB", Rx("dubai|ദുബായ്|ദുബൈ"))]

    private static let edge = Rx(#"^[\s:;,.\-–•]+|[\s:;,\-–•]+$"#)
    private static let gaps = Rx(#"\s+"#)
    private static func tidy(_ s: String) -> String { gaps.with(edge.drop(s), " ") }
    private static func cap(_ s: String) -> String { s.isEmpty ? s : s.prefix(1).uppercased() + s.dropFirst() }
    private static func firstOf(_ g: [String], _ a: Int, _ b: Int) -> String { (g[a].isEmpty ? g[b] : g[a]).replacingOccurrences(of: ",", with: "") }

    static func read(_ raw: String) -> WaMessage {
        var text = raw.replacingOccurrences(of: "\r", with: "")
        text = Rx(#"^\s*(forwarded( many times)?|ഫോർവേഡ്.*)\s*$"#, m: true).drop(text)
        text = Rx(#"^\[?\d{1,2}[/.]\d{1,2}[/.]\d{2,4},? \d{1,2}:\d{2}(:\d{2})?( ?[ap]m)?\]?( -)? [^:\n]{1,40}: "#, m: true).drop(text)
        text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(4000))
        // drop WhatsApp bold / italic marks and emoji
        var t = Rx("[*_~`]").drop(text)
        t = Rx(#"[\x{1F000}-\x{1FAFF}\x{2600}-\x{27BF}\x{FE0F}]"#).drop(t)
        t = Rx("[ \\t]+").with(t, " ")
        let lines = t.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var f: [String: String] = [:]
        var kind = "news"
        if demiseRx.has(t) { kind = "demise" } else if bloodRx.has(t) { kind = "blood" } else if roomRx.has(t) { kind = "rooms" }
        else if jobRx.has(t) { kind = "jobs" } else if rideRx.has(t) { kind = "carpool_offer" } else if itemRx.has(t) { kind = "classifieds" }
        else if eventRx.has(t) { kind = "events" } else if helpRx.has(t) { kind = "help" }

        if let m = Rx(#"(?:\+|00)?(?:971|91)[\s-]?\d[\d\s-]{6,12}\d|\b0?5\d[\s-]?\d{3}[\s-]?\d{4}\b"#).find(t) ?? Rx(#"(?<![\d+])[6-9]\d{4}[\s-]?\d{5}(?!\d)"#).find(t) {
            var d = m[0].filter { ($0.isASCII && $0.isNumber) || $0 == "+" }
            if Rx(#"^[6-9]\d{9}$"#).has(d) { d = "+91" + d }   // 3.0.0 build 47: Indian mobile written without +91
            if d.hasPrefix("00") { d = "+" + d.dropFirst(2) }
            if Rx(#"^0?5\d{8}$"#).has(d) { d = "+971" + (d.hasPrefix("0") ? String(d.dropFirst()) : d) } else if !d.hasPrefix("+") { d = "+" + d }
            f["phone"] = d
        }
        if let e = emirates.first(where: { $0.1.has(t) }) { f["emirate"] = e.0 }
        if kind == "demise" { demise(t, lines, &f) }
        if kind == "blood" {
            if let m = Rx(#"\b(AB|A|B|O)\s*(\+|-|−|positive|negative)"#).find(t) {
                f["bloodGroup"] = m[1].uppercased() + (m[2].hasPrefix("+") || m[2].lowercased().hasPrefix("p") ? "+" : "-")
            }
            if let m = Rx("((?:\(W)+ ){0,4}(?:hospital|medical cent(?:er|re)|clinic))").find(t) { f["hospital"] = tidy(Rx(#"^.*\b(?:at|in|for|the)\s+"#).drop(m[1])) }
            if (f["hospital"] ?? "").isEmpty, let m = Rx(#"(\S+(?:[^\S\n]+\S+){0,3}[^\S\n]+(?:ആശുപത്രി|ഹോസ്പിറ്റൽ|ഹോസ്പിറ്റലിൽ|ആശുപത്രിയിൽ|മെഡിക്കൽ കോളേജ്))"#).find(t) {
                f["hospital"] = tidy(m[1].replacingOccurrences(of: "ഹോസ്പിറ്റലിൽ", with: "ഹോസ്പിറ്റൽ").replacingOccurrences(of: "ആശുപത്രിയിൽ", with: "ആശുപത്രി"))
            }
            if let m = Rx(#"(\d+)\s*(?:units?|യൂണിറ്റ്)"#).find(t) { f["unitsNeeded"] = m[1] }
        }
        if ["rooms", "jobs", "classifieds"].contains(kind), let m = Rx(#"(?:aed|dhs?\.?)\s*([\d,]{2,7})|\b([\d,]{2,7})\s*(?:aed|dhs?|/-|dirhams?|ദിർഹം|ദിർഹംസ്)"#).find(t) { f["price"] = firstOf(m, 1, 2) }
        if kind == "events" { event(t, &f) }
        if kind == "demise" { f["title"] = f["name"].map { "Demise of " + $0 } ?? "" }
        else { f["title"] = String((lines.first { $0.count > 8 && !$0.lowercased().hasPrefix("assalam") } ?? lines.first ?? "").prefix(80)) }
        if (kind == "news" || kind == "classifieds") && car(t, &f) { kind = "car" }
        return WaMessage(kind: kind, fields: f.filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }, text: text)
    }

    private static let stop = Rx(#"^(inna|innaa|assalam|allah|al|the|today|janaza|mayyath|sad|dear|our|with|it|death|demise|news|urgent|namaz|please|kindly|may)\b"#)
    private static func clean(_ s0: String) -> String {
        var s = Rx(#"\((?:age ?)?\d{1,3}[^)]*\)|\(.*$"#).drop(s0)
        s = Rx(#",?\s*(aged?|വയസ്സ്)\b.*$"#).drop(s)
        s = Rx(#"^(our |my |dear |beloved |brother |sister |janab |mr\.? |mrs\.? |marhoom |marhum |marhooma |late |പരേതനായ |മർഹൂം )+"#).drop(s)
        return tidy(Rx(",| s/o | d/o | w/o | son of | father of | mother of | wife of | from ").head(tidy(s)))
    }
    private static func ok(_ s: String?) -> Bool {
        guard let s = s else { return false }
        return (3...59).contains(s.count) && Rx(#"\p{L}"#).has(s) && !stop.has(s)
    }

    // ---------- 3.0.0 build 47: Malayalam demise notices (Mohamed, 24 Dec 2026) ----------
    // The person who died is the one before നിര്യാതയായി / നിര്യാതനായി / വഫാത്തായി / അന്തരിച്ചു / മരണപ്പെട്ടു ...,
    // with the age in brackets. A late husband / father named after പരേതനായ / മർഹൂം (before ഭാര്യ / മകൻ / മകൾ ...) is never the deceased.
    private static let mlDeath = Rx("നിര്യാത(?:യായി|നായി|രായി)|വഫാത്തായി|വഫാത്ത് ആയി|അന്തരിച്ചു|മരണപ്പെട്ടു|മരണമടഞ്ഞു|ഇഹലോകവാസം\\s*വെടിഞ്ഞു")
    private static let mlRel = Rx(#"(?:^|\s)(?:ഭാര്യ|ഭർത്താവ്|മകൻ|മകൾ|സഹോദരൻ|സഹോദരി|മാതാവ്|പിതാവ്|അമ്മ|അച്ഛൻ|പുത്രൻ|പുത്രി)(?=\s|$)"#)
    private static let mlHouse = Rx(#"(?:^|\s)\S*(?:വീട്ടിൽ|വീട്|വീട്ടിലെ|മനയിൽ|ഹൗസിൽ|ഇല്ലത്ത്|വീട്ടുകാരി|വീട്ടുകാരൻ)(?=\s|$)"#)
    private static let mlAge = Rx(#"\(\s*(?:age\s*)?([0-9\u0D66-\u0D6F]{1,3})\s*(?:വയസ്സ്|വയസ്|years?)?\s*\)"#)
    private static let mlLate = Rx(#"^\s*(?:പരേതനായ|പരേതയായ|പരേതരായ|മർഹൂം|മർഹൂമ|മർഹൂമയായ)\s+"#)
    private static func mlDigits(_ s: String) -> String {
        String(s.map { c -> Character in
            if let v = c.unicodeScalars.first?.value, c.unicodeScalars.count == 1, (0x0D66...0x0D6F).contains(v) { return Character(String(v - 0x0D66)) }
            return c
        })
    }
    private static func mlTrim(_ s: String) -> String {
        var c = CharacterSet.whitespacesAndNewlines; c.formUnion(.punctuationCharacters); c.insert(charactersIn: "\"“”")
        return s.trimmingCharacters(in: c).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    /// Name (with age when written) of the person who passed away in a Malayalam notice, or nil.
    static func mlDeceased(_ t: String) -> String? {
        for line in t.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n") {
            guard let m = mlDeath.range(line) else { continue }
            var before = String(line[..<m.lowerBound])
            if let last = mlRel.ranges(before).last { before = String(before[last.upperBound...]) } else { before = mlLate.drop(before) }
            let a = mlAge.rangeWithGroups(before)
            var name = a != nil ? String(before[..<a!.0.lowerBound]) : String(before.prefix { $0 != "," })
            if let h = mlHouse.ranges(name).last { name = String(name[h.upperBound...]) }
            name = mlTrim(name.replacingOccurrences(of: "[\"“”]", with: "", options: .regularExpression))
            if name.isEmpty || name.range(of: #"\p{L}"#, options: .regularExpression) == nil { continue }
            let age = a != nil ? mlDigits(a!.1) : ""
            return age.isEmpty ? name : name + " (" + age + ")"
        }
        return nil
    }

    private static let mjLead = Rx(#"^(?:\S*മണിക്ക്|രാവിലെ|രാത്രി|വൈകിട്ട്|വൈകുന്നേരം|ഉച്ചയ്ക്ക്|ഉച്ചക്ക്|മഗ്‌രിബ്|മഗ്രിബ്|ഇശാ|അസർ|സുബഹി|സുബ്ഹി|ളുഹർ|ജുമുഅ|നമസ്കാരത്തിന്|നിസ്കാരത്തിന്|ശേഷം|മുമ്പ്|കൃത്യം|ഇന്ന്|നാളെ|[0-9\u0D66-\u0D6F:.]+|am|pm|at|after|today|tomorrow)\s+"#)
    /// Drops time words in front of a masjid name ("മണിക്ക് കണ്ണും പറമ്പ് പള്ളി" -> "കണ്ണും പറമ്പ് പള്ളി").
    static func cleanMasjid(_ s: String) -> String {
        var v = s
        while true { let n = mjLead.drop(v); if n == v { break }; v = n }
        return v.trimmingCharacters(in: .whitespaces).isEmpty ? s : mlTrim(v)
    }

    private static let mlPart = "രാവിലെ|രാത്രി|വൈകിട്ട്|വൈകുന്നേരം|ഉച്ചയ്ക്ക്|ഉച്ചക്ക്|പുലർച്ചെ"
    /// Janaza time written in Malayalam, e.g. "ഇന്ന് രാത്രി 10 മണിക്ക്" -> "ഇന്ന് രാത്രി 10 മണി"; "" when not written that way.
    static func mlJanazaTime(_ t: String) -> String {
        let lines = t.components(separatedBy: "\n")
        let about = Rx("നമസ്കാര|നിസ്കാര|ജനാസ|മയ്യിത്ത്|ഖബ|മറവ്")
        for l in lines.filter({ about.has($0) }) + lines {
            let day = Rx("ഇന്ന്|നാളെ|മറ്റന്നാൾ").find(l)?[0] ?? ""
            if let m = Rx(#"([0-9\u0D66-\u0D6F]{1,2})(?:[:.]([0-9\u0D66-\u0D6F]{2}))?\s*മണി"#).find(l) {
                let part = Rx(mlPart).find(l)?[0] ?? ""
                let h = mlDigits(m[1]), mi = mlDigits(m[2])
                return [day, part, h + (!mi.isEmpty && mi != "00" ? ":" + mi : "") + " മണി"].filter { !$0.isEmpty }.joined(separator: " ")
            }
            if let m = Rx("(" + mlPart + #")\s*([0-9\u0D66-\u0D6F]{1,2})(?:[:.]([0-9\u0D66-\u0D6F]{2}))?\s*(am|pm)?"#).find(l) {
                let mi = mlDigits(m[3])
                return [day, m[1], mlDigits(m[2]) + (!mi.isEmpty ? ":" + mi : "") + (!m[4].isEmpty ? " " + m[4].uppercased() : "")].filter { !$0.isEmpty }.joined(separator: " ")
            }
        }
        return ""
    }

    /// Fixes a Demise draft (from the WhatsApp reader or the smart draft) using the original notice text. Returns [name, title, masjid, time].
    static func fixDemise(_ text: String, name: String, title: String, masjid: String, time: String) -> [String] {
        let ml = mlDeceased(text)
        let n = ml ?? name
        let ti = ml != nil ? "Demise of " + ml! : title
        let mj = cleanMasjid(masjid)
        let mt = mlJanazaTime(text)
        return [n, ti, mj, mt.isEmpty ? time : mt]
    }

    private static let months: [(String, Int)] = [("jan", 1), ("feb", 2), ("mar", 3), ("apr", 4), ("may", 5), ("jun", 6), ("jul", 7), ("aug", 8), ("sep", 9), ("oct", 10), ("nov", 11), ("dec", 12),
        ("ജനുവരി", 1), ("ഫെബ്രുവരി", 2), ("മാർച്ച്", 3), ("ഏപ്രിൽ", 4), ("മെയ്", 5), ("ജൂൺ", 6), ("ജൂലൈ", 7), ("ഓഗസ്റ്റ്", 8), ("സെപ്റ്റംബർ", 9), ("ഒക്ടോബർ", 10), ("നവംബർ", 11), ("ഡിസംബർ", 12)]
    /// 3.0.0 build 47: event date (yyyy-MM-dd) from "15 January 2027", "January 15, 2027", "15/01/2027" or "2027 ജനുവരി 15".
    private static func event(_ t: String, _ f: inout [String: String]) {
        func put(_ y: String, _ mo: Int, _ d: String) { guard let dd = Int(d), let yy = Int(y), (1...12).contains(mo), (1...31).contains(dd) else { return }; f["eventDate"] = String(format: "%04d-%02d-%02d", yy, mo, dd) }
        let mon = months.map { $0.0 }.joined(separator: "|")
        func num(_ w: String) -> Int { months.first { w.hasPrefix($0.0) }?.1 ?? 0 }
        let low = t.lowercased()
        if let m = Rx(#"\b(\d{1,2})(?:st|nd|rd|th)?\s+("# + mon + #")[a-z]*\.?,?\s+(\d{4})"#).find(low) { put(m[3], num(m[2]), m[1]) }
        if f["eventDate"] == nil, let m = Rx(#"\b("# + mon + #")[a-z]*\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})"#).find(low) { put(m[3], num(m[1]), m[2]) }
        if f["eventDate"] == nil, let m = Rx(#"(\d{4})\s+("# + mon + #")\s+(\d{1,2})"#).find(low) { put(m[1], num(m[2]), m[3]) }
        if f["eventDate"] == nil, let m = Rx(#"\b(\d{1,2})\s+("# + mon + #")\s+(\d{4})"#).find(low) { put(m[3], num(m[2]), m[1]) }
        if f["eventDate"] == nil, let m = Rx(#"\b(\d{1,2})[/.](\d{1,2})[/.](\d{4})\b"#).find(low) { put(m[3], Int(m[2]) ?? 0, m[1]) }
    }

    private static func demise(_ t: String, _ lines: [String], _ f: inout [String: String]) {
        func labelled() -> String? { Rx(#"^(?:name(?: of (?:the )?(?:deceased|marhoom))?|deceased|marhoom name|പേര്|പരേതൻ)\s*[\-–:]\s*(.+)$"#, m: true).find(t).map { clean($0[1]) } }
        // "Name (72), house, father of X, passed away": the first name in that sentence is the deceased
        func byAge() -> String? {
            for l in lines { if let m = Rx(#"^(.{3,50}?)\s*\((?:age ?)?\d{1,3}"#).find(l) { let s = clean(Rx(#"^.*?:\s*"#).drop(m[1])); if ok(s) { return s } } }
            return nil
        }
        func bySentence() -> String? {
            guard let m = Rx(#"([^\n.]*?)\s*,?\s*(?:has |have )?(?:passed away|expired|returned to (?:allah|his mercy)|left us)"#).find(t) else { return nil }
            return clean(Rx(#"^[^:]*:\s*"#).drop(Rx(#"^.*\b(?:that|news)\b[\s:,]*"#).drop(m[1])))
        }
        func others() -> String? {
            for r in [Rx(#"(?:demise|death|passing) of\s+(.+?)(?:\.|,|\n|\(|$)"#, m: true), Rx("(?:marhoom|marhum|marhooma|മർഹൂം)\\s+(\(W)+(?: \(W)+){0,4})"),
                      Rx(#"^(.+?)\s*(?:\(\d{1,3}[^)]*\))?\s*(?:മരണപ്പെട്ടു|മരിച്ചു|നിര്യാതനായി|നിര്യാതയായി|വഫാത്തായി)"#, m: true)] {
                if let m = r.find(t) { let s = clean(m[1]); if ok(s) { return s } }
            }
            return nil
        }
        for g in [labelled, byAge, bySentence, others] { let n = g(); if ok(n) { f["name"] = n; break } }

        // masjid: a labelled line, else a line about the janaza, else any line
        let about = Rx("jana|namaz|namask|prayer|നമസ്കാര|ജനാസ|മയ്യിത്ത്")
        let order = lines.filter { about.has($0) } + lines
        if let m = Rx(#"^(?:masjid|mosque|janaza (?:at|place)|venue|place|പള്ളി|സ്ഥലം)\s*[\-–:]\s*(.{4,60})$"#, m: true).find(t) { f["masjid"] = tidy(m[1]) }
        if (f["masjid"] ?? "").isEmpty {
            let mj = Rx("((?:\(W)+ ){0,5}\(W)*(?:masjid|mosque|jumua?h? ?palli|palli|മസ്ജിദ്|മസ്ജിദിൽ|പള്ളി|പള്ളിയിൽ)(?: (?:al|bin|abu|of) \(W)+| [A-Z]\(W)+){0,3}(?:,? near \(W)+(?: \(W)+)?)?)")
            let lead = Rx(#"^(?:the|janaza|janazah|mayyath|prayer|namaz|namaskaram|after|before|today|tomorrow|fajr|dhuhr|zuhr|luhr|asr|maghrib|isha|will|be|held|is|at|in|am|pm)\s+"#)
            for l in order {
                guard let m = mj.find(l) else { continue }
                var s = Rx(#"^.*?\b(?:at|in|from|@)\s+(?=\S)"#).drop(m[1])
                s = Rx(#"^.*(?:ശേഷം|നമസ്കാരം|നിസ്കാരം)\s*[\-–:]?\s*"#).drop(s)
                s = Rx(#"^(?:masjid|venue|place|mosque|പള്ളി|സ്ഥലം)\s*[\-–:]\s*"#).drop(s)
                for _ in 0..<8 { s = lead.drop(s) }
                s = tidy(Rx("പള്ളിയിൽ$").with(Rx("മസ്ജിദിൽ$").with(s, "മസ്ജിദ്"), "പള്ളി"))
                if s.count > 5 && !Rx("^(masjid|mosque|palli|മസ്ജിദ്|പള്ളി)$").has(s) { f["masjid"] = s; break }
            }
        }
        // time
        let day = Rx(#"\b(today|tomorrow|tonight|(?:mon|tues|wednes|thurs|fri|satur|sun)day)\b|ഇന്ന്|നാളെ"#).find(t)?[0] ?? ""
        var prayer = ""
        if let m = Rx(#"\b(after|before)\s+(fajr|subhi|dhuhr|zuhr|luhr|asr|maghrib|magrib|isha|jumu?.?ah?)\b"#).find(t) { prayer = m[1].lowercased() + " " + cap(m[2].lowercased()) }
        else if let m = Rx(#"(ളുഹർ|ളുഹ്ർ|അസർ|മഗ്‌രിബ്|മഗ്രിബ്|ഇശാ|സുബ്ഹി|ജുമുഅ)\s*(?:നമസ്കാരത്തിന്|നിസ്കാരത്തിന്)?\s*(?:ശേഷം)?"#).find(t) { prayer = tidy(m[0]) }
        let clockLine = order.first { Rx(#"\d{1,2}[:.]\d{2}"#).has($0) } ?? ""
        var clock = ""
        if let m = Rx(#"\b(\d{1,2})[:.](\d{2})\s*(am|pm)?"#).find(clockLine) ?? Rx(#"\b(\d{1,2})()\s*(am|pm)\b"#).find(t) {
            clock = m[1] + (m[2].isEmpty ? "" : ":" + m[2]) + (m[3].isEmpty ? "" : " " + m[3].uppercased())
        }
        let time = [cap([cap(day), prayer].filter { !$0.isEmpty }.joined(separator: " ")), clock].filter { !$0.isEmpty }.joined(separator: ", ")
        if !time.isEmpty { f["time"] = time }
        if let m = Rx(#"https?://(?:maps\.app\.goo\.gl|goo\.gl/maps|(?:www\.)?google\.[a-z.]+/maps|maps\.google\.[a-z.]+)\S*"#).find(t) { f["map"] = m[0] }
        // 3.0.0 build 47: Malayalam notices - the deceased (with age), a clean masjid name, the janaza time as written
        if let n = mlDeceased(t) { f["name"] = n }
        if let mj = f["masjid"] { f["masjid"] = cleanMasjid(mj) }
        let mt = mlJanazaTime(t); if !mt.isEmpty { f["time"] = mt }
    }

    /// A car for sale: a known make beside a year, kilometres or "for sale". Fills make, model, year, km and price.
    private static func car(_ t: String, _ f: inout [String: String]) -> Bool {
        func short(_ m: String) -> String { m.components(separatedBy: "-")[0] }
        let make = CarLogic.makes.first { Rx("\\b" + short($0) + "\\b").has(t) }
        let year = Rx(#"\b(19[6-9]\d|20[0-2]\d)\b(?!\s*(?:aed|dhs?|km))"#).find(t)?[0]
        let km = Rx(#"([\d][\d,.]*)\s*(k|lakhs?|lac)?\s*(?:kms?|kilomet\w+)\b"#).find(t)
        let sale = saleRx.has(t)
        let yes = (make != nil && (sale || (year != nil && km != nil))) || (sale && Rx(#"\b(car|suv|sedan|4x4)\b"#).has(t) && (year != nil || km != nil))
        if !yes { return false }
        if let mk = make {
            f["carMake"] = mk
            if let m = Rx("\\b" + short(mk) + "(?:[- ]?benz)?\\s+([a-z0-9-]+)").find(t), !Rx(#"^((19|20)\d\d|for|car|model|in|with|single|full|automatic|manual|sale)$"#).has(m[1]) { f["carModel"] = cap(m[1]) }
        }
        if let y = year { f["carYear"] = y }
        if let m = km {
            var num = m[1].replacingOccurrences(of: ",", with: ""); while num.hasSuffix(".") { num.removeLast() }
            let u = m[2].lowercased()
            let times: Double = u.isEmpty ? 1 : u == "k" ? 1_000 : 100_000
            let total: Double = (Double(num) ?? 0) * times
            f["carKm"] = String(Int64(total.rounded()))
        }
        if (f["price"] ?? "").isEmpty, let m = Rx(#"(?:aed|dhs?\.?|price)\s*[\-:]?\s*([\d,]{3,9})(?!\s*km)|\b([\d,]{3,9})\s*(?:aed|dhs?|dirhams?|/-)"#).find(t) { f["price"] = firstOf(m, 1, 2) }
        return true
    }
}

// ------------------------------------------------------------------ Supermarket search
enum GroceryFind {
    /// other names of an item: Manglish and Malayalam
    private static let also: [String: String] = [
        "tomato": "thakkali തക്കാളി",
        "onion": "ulli savala ഉള്ളി സവാള",
        "potato": "urulakizhangu ഉരുളക്കിഴങ്ങ്",
        "carrot": "കാരറ്റ്",
        "cucumber": "vellarikka വെള്ളരിക്ക",
        "green_chilli": "pachamulaku mulaku പച്ചമുളക്",
        "ginger": "inji ഇഞ്ചി",
        "garlic": "veluthulli വെളുത്തുള്ളി",
        "cabbage": "കാബേജ്",
        "okra": "vendakka bhindi വെണ്ടക്ക",
        "banana": "pazham പഴം",
        "apple": "ആപ്പിൾ",
        "orange": "ഓറഞ്ച്",
        "grapes": "munthiri മുന്തിരി",
        "lemon": "naranga cherunaranga ചെറുനാരങ്ങ",
        "milk": "paal പാൽ",
        "eggs": "mutta motta മുട്ട",
        "yogurt": "thairu തൈര്",
        "butter": "venna വെണ്ണ",
        "cheese": "ചീസ്",
        "ghee": "neyyu നെയ്യ്",
        "laban": "moru buttermilk മോര്",
        "chicken": "kozhi broiler കോഴി ചിക്കൻ",
        "mutton": "aattirachi ആട്ടിറച്ചി",
        "beef": "ബീഫ്",
        "fish": "meen മീൻ",
        "prawns": "chemmeen shrimp ചെമ്മീൻ",
        "dal": "parippu dhal lentil തുവര പരിപ്പ്",
        "moong_dal": "cherupayar green gram lentil ചെറുപയർ",
        "masoor_dal": "red lentil parippu പരിപ്പ്",
        "chana_dal": "kadala parippu lentil കടലപ്പരിപ്പ്",
        "chickpeas": "chana കടല",
        "rice": "ari matta basmati kaima jeerakasala അരി",
        "atta": "gothambu chakki ആട്ട ഗോതമ്പ്",
        "oil": "enna എണ്ണ",
        "coconut_oil": "velichenna വെളിച്ചെണ്ണ",
        "sugar": "panjasara panchasara പഞ്ചസാര",
        "bread": "rotti ബ്രെഡ്",
        "tea": "chaya chai ചായ",
        "coffee": "kaappi കാപ്പി",
    ]
    private static func words(_ s: String) -> [String] { s.lowercased().components(separatedBy: CharacterSet(charactersIn: " \n\t/(),&")).filter { !$0.isEmpty } }
    /// same word with at most one letter added, dropped or changed
    static func near(_ x: String, _ y: String) -> Bool {
        let a = Array(x), b = Array(y)
        if abs(a.count - b.count) > 1 { return false }
        var i = 0, j = 0, e = 0
        while i < a.count && j < b.count {
            if a[i] == b[j] { i += 1; j += 1; continue }
            e += 1
            if e > 1 { return false }
            if a.count > b.count { i += 1 } else if b.count > a.count { j += 1 } else { i += 1; j += 1 }
        }
        return e + (a.count - i) + (b.count - j) <= 1
    }
    private static func starts(_ a: String, _ b: String) -> Bool {
        b.hasPrefix(a) || (a.count > 3 && a.hasSuffix("s") && (b == String(a.dropLast()) || (a.hasSuffix("oes") && b == String(a.dropLast(2)))))
    }
    /// Names first, then the group name ("vegetables"), then a small spelling slip.
    static func find(_ q: String, _ items: [SmEssential]) -> [SmEssential] {
        let w = words(q)
        guard let first = w.first else { return [] }
        func go(_ group: Bool, _ fits: (String, String) -> Bool) -> [SmEssential] {
            items.filter { x in
                let t = words(x.name + " " + x.unit + " " + (also[x.key] ?? "") + (group ? " " + x.category : ""))
                return w.allSatisfy { a in t.contains { b in fits(a, b) } }
            }
        }
        var r = go(false, starts)
        if r.isEmpty { r = go(true, starts) }
        if r.isEmpty { r = go(false) { a, b in b.hasPrefix(a) || (a.count > 3 && near(a, b)) } }
        return r.filter { $0.name.lowercased().hasPrefix(first) } + r.filter { !$0.name.lowercased().hasPrefix(first) }
    }
}

// ------------------------------------------------------------------ Excel file (.xlsx), written on the phone
/// One cell: a text, a whole number, or a formula with its value.
struct XCell {
    enum V { case text(String), number(Int) }
    let v: V
    var style = 0
    var formula = ""
    static func t(_ s: String, _ style: Int = 0) -> XCell { XCell(v: .text(s), style: style) }
    static func n(_ i: Int, _ style: Int = 0, _ formula: String = "") -> XCell { XCell(v: .number(i), style: style, formula: formula) }
}
struct XSheet { let name: String; let widths: [Int]; let rows: [[XCell]]; var freezeRows = 0; var filter = "" }

enum Xlsx {
    static let head = 1, title = 2, box = 3, total = 4
    private static let xml = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?>"#
    private static let ns = "http://schemas.openxmlformats.org/"

    static func esc(_ s: String) -> String {
        let ok = String(String.UnicodeScalarView(s.unicodeScalars.filter { $0.value >= 32 || $0 == "\n" || $0 == "\t" }))
        return ok.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func col(_ n: Int) -> String {
        func ch(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + i))) }
        return (n > 25 ? ch(n / 26 - 1) : "") + ch(n % 26)
    }

    private static func sheet(_ s: XSheet) -> String {
        var o = xml + #"<worksheet xmlns=""# + ns + #"spreadsheetml/2006/main"><sheetPr><pageSetUpPr fitToPage="1"/></sheetPr><sheetViews><sheetView workbookViewId="0">"#
        if s.freezeRows > 0 { o += "<pane ySplit=\"\(s.freezeRows)\" topLeftCell=\"A\(s.freezeRows + 1)\" activePane=\"bottomLeft\" state=\"frozen\"/>" }
        o += "</sheetView></sheetViews><cols>"
        for (i, w) in s.widths.enumerated() { o += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\(w)\" customWidth=\"1\"/>" }
        o += "</cols><sheetData>"
        for (y, r) in s.rows.enumerated() {
            o += "<row r=\"\(y + 1)\">"
            for (x, c) in r.enumerated() {
                let at = "r=\"\(col(x))\(y + 1)\" s=\"\(c.style)\""
                switch c.v {
                case .number(let n): o += c.formula.isEmpty ? "<c \(at)><v>\(n)</v></c>" : "<c \(at)><f>\(esc(c.formula))</f><v>\(n)</v></c>"
                case .text(let t): o += "<c \(at) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(esc(t))</t></is></c>"
                }
            }
            o += "</row>"
        }
        o += "</sheetData>"
        if !s.filter.isEmpty { o += "<autoFilter ref=\"\(s.filter)\"/>" }
        o += #"<pageMargins left=".4" right=".4" top=".5" bottom=".5" header=".3" footer=".3"/><pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/></worksheet>"#
        return o
    }

    private static let styles: String = {
        let f = #"<name val="Arial"/></font>"#
        let side = { (n: String) -> String in "<\(n) style=\"thin\"><color rgb=\"FFD6CCE8\"/></\(n)>" }
        var o = xml + "<styleSheet xmlns=\"" + ns + "spreadsheetml/2006/main\"><fonts count=\"4\"><font><sz val=\"11\"/>" + f
        o += #"<font><b/><sz val="11"/><color rgb="FFFFFFFF"/>"# + f + #"<font><b/><sz val="15"/><color rgb="FF20025A"/>"# + f + #"<font><b/><sz val="11"/>"# + f + "</fonts>"
        o += #"<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF20025A"/></patternFill></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEDE6FA"/></patternFill></fill></fills>"#
        o += "<borders count=\"2\"><border/><border>" + side("left") + side("right") + side("top") + side("bottom") + "</border></borders>"
        o += #"<cellStyleXfs count="1"><xf/></cellStyleXfs><cellXfs count="5"><xf xfId="0"/><xf xfId="0" fontId="1" fillId="2" borderId="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>"#
        o += #"<xf xfId="0" fontId="2" applyFont="1"/><xf xfId="0" borderId="1" applyBorder="1"/><xf xfId="0" fontId="3" fillId="3" borderId="1" applyFont="1" applyFill="1" applyBorder="1"/></cellXfs>"#
        o += #"<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>"#
        return o
    }()

    static func write(_ sheets: [XSheet]) -> Data {
        let ct = "application/vnd.openxmlformats-officedocument.spreadsheetml."
        let rel = ns + "officeDocument/2006/relationships"
        let nums = Array(1...sheets.count)
        var files: [(String, String)] = []
        var types = xml + "<Types xmlns=\"\(ns)package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/>"
        types += "<Override PartName=\"/xl/workbook.xml\" ContentType=\"\(ct)sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"\(ct)styles+xml\"/>"
        for n in nums { types += "<Override PartName=\"/xl/worksheets/sheet\(n).xml\" ContentType=\"\(ct)worksheet+xml\"/>" }
        files.append(("[Content_Types].xml", types + "</Types>"))
        files.append(("_rels/.rels", xml + "<Relationships xmlns=\"\(ns)package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>"))
        var book = xml + "<workbook xmlns=\"\(ns)spreadsheetml/2006/main\" xmlns:r=\"\(rel)\"><sheets>"
        for (i, s) in sheets.enumerated() { book += "<sheet name=\"\(esc(s.name))\" sheetId=\"\(i + 1)\" r:id=\"rId\(i + 1)\"/>" }
        book += "</sheets>"
        var names = ""
        for (i, s) in sheets.enumerated() where !s.filter.isEmpty {
            let fixed = s.filter.components(separatedBy: ":").map { c in "$" + c.filter { $0.isLetter } + "$" + c.filter { $0.isNumber } }.joined(separator: ":")
            names += "<definedName name=\"_xlnm._FilterDatabase\" localSheetId=\"\(i)\" hidden=\"1\">'\(esc(s.name))'!\(fixed)</definedName>"
        }
        if !names.isEmpty { book += "<definedNames>" + names + "</definedNames>" }
        files.append(("xl/workbook.xml", book + "</workbook>"))
        var rels = xml + "<Relationships xmlns=\"\(ns)package/2006/relationships\">"
        for n in nums { rels += "<Relationship Id=\"rId\(n)\" Type=\"\(rel)/worksheet\" Target=\"worksheets/sheet\(n).xml\"/>" }
        files.append(("xl/_rels/workbook.xml.rels", rels + "<Relationship Id=\"rId99\" Type=\"\(rel)/styles\" Target=\"styles.xml\"/></Relationships>"))
        files.append(("xl/styles.xml", styles))
        for (i, s) in sheets.enumerated() { files.append(("xl/worksheets/sheet\(i + 1).xml", sheet(s))) }
        return zip(files.map { ($0.0, Data($0.1.utf8)) })
    }

    // ---------- a plain ZIP container (files stored, not compressed) ----------
    private static let crcTable: [UInt32] = (0..<256).map { i in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) == 1 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }
    static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in d { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
    private static func le16(_ v: Int) -> Data { Data([UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF)]) }
    private static func le32(_ v: UInt32) -> Data { Data([UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8((v >> 24) & 0xFF)]) }
    static func zip(_ files: [(String, Data)]) -> Data {
        var out = Data(), central = Data()
        for (name, body) in files {
            let n = Data(name.utf8), crc = crc32(body), size = UInt32(body.count), at = UInt32(out.count)
            // version 20, UTF-8 names, stored, a fixed valid date
            var h = Data()
            h.append(le16(20)); h.append(le16(0x0800)); h.append(le16(0)); h.append(le16(0)); h.append(le16(0x5D97))
            h.append(le32(crc)); h.append(le32(size)); h.append(le32(size)); h.append(le16(n.count)); h.append(le16(0))
            out.append(le32(0x04034B50)); out.append(h); out.append(n); out.append(body)
            central.append(le32(0x02014B50)); central.append(le16(20)); central.append(h)
            central.append(le16(0)); central.append(le16(0)); central.append(le16(0)); central.append(le32(0)); central.append(le32(at)); central.append(n)
        }
        let start = UInt32(out.count)
        out.append(central)
        out.append(le32(0x06054B50)); out.append(le16(0)); out.append(le16(0)); out.append(le16(files.count)); out.append(le16(files.count))
        out.append(le32(UInt32(central.count))); out.append(le32(start)); out.append(le16(0))
        return out
    }
}

/// One reply on the guest list.
struct GuestRow {
    var name: String, house: String, phone: String
    var attending: Bool
    var adults: Int, kids: Int, people: Int
    var food: String, foodNotes: String
    var checkedIn: Bool
    var updated: String
    var number: Int = 0, email: String = ""   // 3.0.4: registration number and email
    var emirate: String = "", whatsapp: String = "", rate: Double = 0   // 3.0.5
}

enum GuestBook {
    private static func t(_ s: String, _ style: Int = Xlsx.box) -> XCell { .t(s.isEmpty ? " " : s, style) }

    static func build(title: String, line: String, askFood: Bool, rows: [GuestRow]) -> Data {
        let byName: (GuestRow, GuestRow) -> Bool = { $0.name.lowercased() < $1.name.lowercased() }
        let yes = rows.filter { $0.attending }.sorted {
            let a = $0.number > 0 ? $0.number : Int.max, b = $1.number > 0 ? $1.number : Int.max
            return a != b ? a < b : byName($0, $1)
        }
        let no = rows.filter { !$0.attending }.sorted(by: byName)
        let head = ["Reg No.", "Member Name", "Tharavad", "Mobile", "WhatsApp", "Email", "Emirate", "Adults", "Kids", "Total Guests", "Food", "Rate (Dhs)", "Amount (Dhs)", "Checked in", "Note", "Updated"]
        let first = 5, last = first + max(yes.count, 1) - 1
        var out: [[XCell]] = [[.t(title + ": guest list", Xlsx.title)], [.t(line)], [], head.map { XCell.t($0, Xlsx.head) }]
        for (i, g) in yes.enumerated() {
            let rowIdx = first + i
            let rateInt = Int(g.rate.rounded())
            let amtInt = Int((Double(g.adults) * g.rate).rounded())
            let wa = g.whatsapp.isEmpty ? g.phone : g.whatsapp
            let em = g.emirate.isEmpty ? "Not specified" : g.emirate
            var r: [XCell] = [g.number > 0 ? t("#\(g.number)") : .n(i + 1, Xlsx.box), t(g.name), t(g.house), t(g.phone), t(wa), t(g.email), t(em)]
            r += [.n(g.adults, Xlsx.box), .n(g.kids, Xlsx.box), .n(g.people, Xlsx.box), t(g.food), .n(rateInt, Xlsx.box), .n(amtInt, Xlsx.box, "H\(rowIdx)*L\(rowIdx)")]
            r += [t(g.checkedIn ? "Yes" : "No"), t(g.foodNotes), t(g.updated)]
            out.append(r)
        }
        if yes.isEmpty { out.append(head.map { _ in t("") }) }
        let adults = yes.reduce(0) { $0 + $1.adults }, kids = yes.reduce(0) { $0 + $1.kids }, people = yes.reduce(0) { $0 + $1.people }
        let totalAmt = yes.reduce(0) { $0 + Int((Double($1.adults) * $1.rate).rounded()) }
        func sum(_ c: String, _ v: Int) -> XCell { .n(v, Xlsx.total, "SUM(\(c)\(first):\(c)\(last))") }
        let e = t("", Xlsx.total)
        out.append([e, t("GRAND TOTAL", Xlsx.total), e, e, e, e, e, sum("H", adults), sum("I", kids), sum("J", people), e, e, sum("M", totalAmt), e, e, e])

        // 3.0.5: Emirate-wise Breakdown right below the Grand Total
        let emirateOrder = ["Dubai", "Sharjah", "Ajman", "Abu Dhabi", "Ras Al Khaimah", "Fujairah", "Umm Al Quwain", "Not specified"]
        let grouped = Dictionary(grouping: yes) { $0.emirate.isEmpty ? "Not specified" : $0.emirate }
        let extraKeys = grouped.keys.filter { !emirateOrder.contains($0) }.sorted()
        let breakdownKeys = (emirateOrder + extraKeys).filter { (grouped[$0]?.isEmpty == false) }
        if !breakdownKeys.isEmpty {
            out.append([])
            out.append([.t("Emirate-wise Breakdown", Xlsx.title)])
            out.append([.t("Emirate", Xlsx.head), .t("Families", Xlsx.head), .t("Adults", Xlsx.head), .t("Kids", Xlsx.head), .t("Total Guests", Xlsx.head), .t("Amount (Dhs)", Xlsx.head)])
            for ek in breakdownKeys {
                let grp = grouped[ek] ?? []
                let ga = grp.reduce(0) { $0 + $1.adults }
                let gk = grp.reduce(0) { $0 + $1.kids }
                let gp = grp.reduce(0) { $0 + $1.people }
                let gamt = grp.reduce(0) { $0 + Int((Double($1.adults) * $1.rate).rounded()) }
                out.append([t(ek), .n(grp.count, Xlsx.box), .n(ga, Xlsx.box), .n(gk, Xlsx.box), .n(gp, Xlsx.box), .n(gamt, Xlsx.box)])
            }
            out.append([t("Total", Xlsx.total), .n(yes.count, Xlsx.total), .n(adults, Xlsx.total), .n(kids, Xlsx.total), .n(people, Xlsx.total), .n(totalAmt, Xlsx.total)])
        }

        if !no.isEmpty {
            out.append([]); out.append([.t("Not attending", Xlsx.title)])
            for (i, g) in no.enumerated() { out.append([.n(i + 1, Xlsx.box), t(g.name), t(g.house), t(g.phone), t("Not attending")]) }
        }
        let list = XSheet(name: "Guest list", widths: [10, 24, 20, 16, 16, 26, 16, 9, 8, 12, 10, 11, 13, 11, 24, 16], rows: out, freezeRows: 4, filter: "A4:P\(last)")
        func r(_ c: String) -> String { "'Guest list'!\(c)\(first):\(c)\(last)" }
        var sm: [[XCell]] = [[.t(title + ": summary", Xlsx.title)], [], [.t("Item", Xlsx.head), .t("Value", Xlsx.head)]]
        sm.append([t("Families attending"), .n(yes.count, Xlsx.box)])
        sm.append([t("Not attending"), .n(no.count, Xlsx.box)])
        sm.append([t("Adults"), .n(adults, Xlsx.box, "SUM(\(r("H")))")])
        sm.append([t("Kids"), .n(kids, Xlsx.box, "SUM(\(r("I")))")])
        sm.append([t("Total guests"), .n(people, Xlsx.total, "SUM(\(r("J")))")])
        sm.append([t("Total amount (Dhs)"), .n(totalAmt, Xlsx.total, "SUM(\(r("M")))")])
        sm.append([t("Checked in (families)"), .n(yes.filter { $0.checkedIn }.count, Xlsx.box, "COUNTIF(\(r("N")),\"Yes\")")])
        return Xlsx.write([list, XSheet(name: "Summary", widths: [30, 16], rows: sm)])
    }

    static func fileName(_ title: String) -> String {
        let s = Rx(#"\s+"#).with(Rx(#"[^\p{L}\p{M}\p{N} _-]"#).drop(title).trimmingCharacters(in: .whitespaces), " ")
        return (s.isEmpty ? "Event" : String(s.prefix(60))) + " guest list.xlsx"
    }
}

// ------------------------------------------------------------------ event card design
/// Saved in the post as one short text ("Pattern|5||L|mosque|1"), the same on Android, so old versions simply ignore it.
struct EventCardSpec: Equatable {
    var style = "Ring"
    var color = 0
    var own = ""
    var centre = false
    var icon = "events"
    var plate = true

    func encode() -> String { [style, String(color), own, centre ? "C" : "L", icon, plate ? "1" : "0"].joined(separator: "|") }

    static let styles = ["Ring", "Photo", "Split", "Confetti", "Pattern", "Stripes"]
    /// name, background, accent
    static let colors: [(name: String, back: UInt32, accent: UInt32)] = [("Indigo", 0xFF20025A, 0xFFFDD95E), ("Violet", 0xFF50139E, 0xFFFAB8DC), ("Pink", 0xFFFAB8DC, 0xFF50139E),
        ("Sky", 0xFF7FDCFD, 0xFF20025A), ("Yellow", 0xFFFDD95E, 0xFF50139E), ("Green", 0xFF0F5C3A, 0xFFFDD95E), ("Maroon", 0xFF7D1533, 0xFFFAB8DC), ("White", 0xFFFFFFFF, 0xFF7FDCFD)]
    static let icons: [(id: String, name: String)] = [("events", "Calendar"), ("football", "Football"), ("sports", "Cricket"), ("badminton", "Badminton"), ("mosque", "Masjid"), ("quran", "Quran"),
        ("ramadan", "Iftar"), ("dana", "Charity"), ("party", "Party"), ("fitness", "Walk"), ("podcast", "Talk"), ("school", "School")]

    static func decode(_ s: String) -> EventCardSpec {
        let p = s.components(separatedBy: "|")
        func at(_ i: Int) -> String { i < p.count ? p[i] : "" }
        var r = EventCardSpec()
        if styles.contains(at(0)) { r.style = at(0) }
        if let c = Int(at(1)), colors.indices.contains(c) { r.color = c }
        if Rx("^#[0-9A-Fa-f]{6}$").has(at(2)) { r.own = at(2) }
        r.centre = at(3) == "C"
        if icons.contains(where: { $0.id == at(4) }) { r.icon = at(4) }
        r.plate = at(5) != "0"
        return r
    }
    static func luminance(_ argb: UInt32) -> Double {
        func lin(_ v: UInt32) -> Double { let c = Double(v & 0xFF) / 255; return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(argb >> 16) + 0.7152 * lin(argb >> 8) + 0.0722 * lin(argb)
    }
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double { let x = luminance(a), y = luminance(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    /// white or indigo, whichever reads better on `bg`
    static func ink(_ bg: UInt32) -> UInt32 { contrast(bg, 0xFFFFFFFF) >= contrast(bg, 0xFF20025A) ? 0xFFFFFFFF : 0xFF20025A }

    var background: UInt32 { own.isEmpty ? EventCardSpec.colors[color].back : 0xFF000000 | (UInt32(own.dropFirst(), radix: 16) ?? 0) }
    var accent: UInt32 { own.isEmpty ? EventCardSpec.colors[color].accent : EventCardSpec.luminance(background) > 0.35 ? 0xFF50139E : 0xFFFDD95E }
}
