import SwiftUI
import FirebaseFirestore

// 2.8.6 (Mohamed 17 Dec 2026): fixed tharavad list for the sign-up house field, and the "New to the UAE" starter guide in Help & Volunteer.
// Port of Android ui/V286.kt. No new visual style: chips are the existing MultiChipRow, the guide uses Screen / GradientCard / NtCard / Heading / Note / Pill.
// UI/AuthScreens.swift is not changed (HouseMatcher is called from there unchanged).

// MARK: - Tharavad list (config/tharavads, bundled fallback)
struct TharavadItem: Hashable { let en: String; let ml: String }

@MainActor
enum Tharavads {
    /// Bundled copy of the 67 names (same as Firestore config/tharavads), used when the read fails.
    static let bundled: [TharavadItem] = [
        TharavadItem(en: "Ali Hassan Marakkarakam", ml: "അലി ഹസ്സൻ മരക്കാരകം"),
        TharavadItem(en: "Alikka Veedu", ml: ""),
        TharavadItem(en: "Arakkalakam", ml: "അറക്കലകം"),
        TharavadItem(en: "Aveeneedu", ml: "അവീണീട്"),
        TharavadItem(en: "Bairam Veedu", ml: "ബൈറാം വീട്"),
        TharavadItem(en: "Bangali Veedu", ml: "ബംഗാളി വീട്"),
        TharavadItem(en: "Barami Veedu", ml: "ബറാമി വീട്"),
        TharavadItem(en: "Bombay House", ml: "ബോംബെ ഹൗസ്"),
        TharavadItem(en: "Cheriya Kamakantakam", ml: "ചെറിയ കാമകണ്ടകം"),
        TharavadItem(en: "Cheriya Nalakam", ml: "ചെറിയ നാലകം"),
        TharavadItem(en: "Cheriya Veedu", ml: "ചെറിയ വീട്"),
        TharavadItem(en: "Cheriyakam", ml: "ചെറിയകം"),
        TharavadItem(en: "Chithrayil", ml: ""),
        TharavadItem(en: "Doosha Veedu", ml: ""),
        TharavadItem(en: "Ediynam Veedu", ml: "എടിയനം വീട്"),
        TharavadItem(en: "Ermakki Veedu", ml: "എർമാക്കി വീട്"),
        TharavadItem(en: "Irumanam Veedu", ml: "ഇരുമാനം വീട്"),
        TharavadItem(en: "Jifri House", ml: "ജിഫ്രി ഹൗസ്"),
        TharavadItem(en: "Kadiriyakam", ml: "ഖാദിരിയകം"),
        TharavadItem(en: "Kadiyarakam", ml: "കാദിയാരകം"),
        TharavadItem(en: "Kalyana Thoppu", ml: ""),
        TharavadItem(en: "Kalynam Veedu", ml: "കല്യാണം വീട്"),
        TharavadItem(en: "Kamakantakam", ml: "കാമകണ്ടകം"),
        TharavadItem(en: "Karani Veedu", ml: "കരാണി വീട്"),
        TharavadItem(en: "Karuthedam", ml: "കറുത്തേടം"),
        TharavadItem(en: "Kattil Veedu", ml: "കട്ടിൽ വീട്"),
        TharavadItem(en: "Kinsatakam", ml: "കിൻസടകം"),
        TharavadItem(en: "Kosani Veedu", ml: "കോസാനി വീട്"),
        TharavadItem(en: "Koyassan Veedu", ml: "കോയസ്സൻ വീട്"),
        TharavadItem(en: "Kunhirambalam", ml: "കുഞ്ഞിരമ്പലം"),
        TharavadItem(en: "Kunhithan Malika", ml: "കുഞ്ഞിത്താൻ മാളിക"),
        TharavadItem(en: "Maliyakkel", ml: "മാളിയക്കൽ"),
        TharavadItem(en: "Mananthala", ml: ""),
        TharavadItem(en: "Methalakandy", ml: "മേത്തലക്കണ്ടി"),
        TharavadItem(en: "Moideen Veedu", ml: "മൊയ്തീൻ വീട്"),
        TharavadItem(en: "Mollanatakam", ml: "മൊല്ലാനടകം"),
        TharavadItem(en: "Muchindiyakam", ml: "മുച്ചുണ്ടിയകം"),
        TharavadItem(en: "Mukrintakam", ml: ""),
        TharavadItem(en: "Muthiraparambu", ml: "മുത്തിരപ്പറമ്പ്"),
        TharavadItem(en: "Nalakam", ml: "നാലകം"),
        TharavadItem(en: "Nalakam Kundungal", ml: ""),
        TharavadItem(en: "Ottayil", ml: "ഒറ്റയിൽ"),
        TharavadItem(en: "Palaat", ml: "പാലാട്ട്"),
        TharavadItem(en: "Palakkil Maliyekkal", ml: ""),
        TharavadItem(en: "Palli Veedu", ml: "പള്ളി വീട്"),
        TharavadItem(en: "Pallithazham", ml: "പള്ളിത്താഴം"),
        TharavadItem(en: "Panthakalakam", ml: "പന്തകലകം"),
        TharavadItem(en: "Ponmanichintakam", ml: "പൊന്മാണിച്ചിന്റകം"),
        TharavadItem(en: "Puthan Veedu", ml: "പുത്തൻ വീട്"),
        TharavadItem(en: "Puthiya Kamakkantakam", ml: "പുതിയ കാമക്കണ്ടകം"),
        TharavadItem(en: "Puthiya Kunhithan Maliyekkal", ml: ""),
        TharavadItem(en: "Puthiya Maliyekkal", ml: ""),
        TharavadItem(en: "Puthiya Pallikandy", ml: ""),
        TharavadItem(en: "Puthiya Panthakalakam", ml: ""),
        TharavadItem(en: "Puthiya Thoppilakam", ml: "പുതിയ തോപ്പിലകം"),
        TharavadItem(en: "Puthiyakam", ml: "പുതിയകം"),
        TharavadItem(en: "Sahida Manzil", ml: ""),
        TharavadItem(en: "Seethi Marakkarakam", ml: "സീതിമരക്കാരകം"),
        TharavadItem(en: "Seethikka Veedu", ml: "സീതിക്ക വീട്"),
        TharavadItem(en: "Senali Veedu", ml: "സേനാലി വീട്"),
        TharavadItem(en: "Soopika Veedu", ml: "സൂപ്പിക്ക വീട്"),
        TharavadItem(en: "Srangiyalakam", ml: "സ്രാങ്കിയാലകം"),
        TharavadItem(en: "Thameem Maliyekkal", ml: "തമീം മാളിയേക്കൽ"),
        TharavadItem(en: "Thoppil", ml: "തോപ്പിൽ"),
        TharavadItem(en: "Thoppilakam", ml: "തോപ്പിലകം"),
        TharavadItem(en: "Valiyakam", ml: "വലിയകം"),
        TharavadItem(en: "Vanisseri", ml: "വാണിശ്ശേരി"),
    ]

    private static var cache: [TharavadItem]? = nil

    /// config/tharavads {items:[{en, ml}]} (readable by any signed-in member, incl. new sign-ups); bundled list if missing or failing.
    static func list() async -> [TharavadItem] {
        if let c = cache { return c }
        #if SCREENSHOTS
        return bundled   // store screenshots: no network
        #else
        var remote: [TharavadItem] = []
        if let d = try? await Graph.db.document("config/tharavads").getDocument(), let arr = d.data()?["items"] as? [[String: Any]] {
            remote = arr.compactMap { m in
                let en = ((m["en"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return en.isEmpty ? nil : TharavadItem(en: en, ml: ((m["ml"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
        let l = remote.isEmpty ? bundled : remote
        cache = l
        return l
        #endif
    }

    private static let junk: Set<String> = ["none", "nil", "n/a", "na", "null", "-", "test", "unknown", "same", "uae", "dubai", "sharjah", "ajman", "abudhabi", "abu dhabi", "crescent"]

    static func cleanNewName(_ raw: String) -> String? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace })
        let t = parts.joined(separator: " ")
        guard t.count >= 3 && t.count <= 60 else { return nil }
        guard t.contains(where: { $0.isLetter }) else { return nil }
        guard !junk.contains(t.lowercased()) else { return nil }
        return parts.map { w in
            let low = w.lowercased()
            return low.prefix(1).uppercased() + low.dropFirst()
        }.joined(separator: " ")
    }

    /// 2.9.6: automatically add any newly entered Tharavad Name to the shared list for other members (zero extra reads).
    static func saveNewIfMissing(_ rawNames: [String]) async {
        let current = cache ?? bundled
        let existing = Set(current.map { $0.en.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        var seen = Set<String>()
        let toAdd = rawNames.compactMap { cleanNewName($0) }.filter { n in
            let k = n.lowercased()
            return !existing.contains(k) && seen.insert(k).inserted
        }
        guard !toAdd.isEmpty else { return }
        cache = (current + toAdd.map { TharavadItem(en: $0, ml: "") }).sorted { $0.en.lowercased() < $1.en.lowercased() }
        _ = await V221Api.post("/v296/tharavads/add", body: ["names": toAdd])
    }
}

/// Pure matching (same rules as Android Tharavads.match / merge).
enum TharavadMatch {
    /// English names matching what was typed (from 1 character): starts-with first, then contains; ignores case; at most MAX.
    static func match(_ typed: String, _ items: [TharavadItem], max: Int = 6) -> [String] {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return [] }
        let tl = t.lowercased()
        var seen = Set<String>()
        let names = items.map { $0.en }.filter { seen.insert($0.lowercased()).inserted }.filter { $0.lowercased() != tl }
        let starts = names.filter { $0.lowercased().hasPrefix(tl) }
        let contains = names.filter { !$0.lowercased().hasPrefix(tl) && $0.lowercased().contains(tl) }
        return Array((starts + contains).prefix(max))
    }

    /// Tharavad chips first, then the member-derived chips, without duplicates (ignoring case).
    static func merge(_ tharavad: [String], _ members: [String]) -> [String] {
        var seen = Set<String>()
        return (tharavad + members).filter { seen.insert($0.trimmingCharacters(in: .whitespaces).lowercased()).inserted }
    }
}

// MARK: - New to the UAE starter guide
struct UaeGuideItem: Identifiable, Hashable {
    let id: String; let en: String; let ml: String; let textEn: String; let textMl: String; let url: String; let source: String
}

enum UaeGuide {
    /// Static, short and factual; every button opens an official UAE government / authority site (checked 17 Dec 2026).
    static let items: [UaeGuideItem] = [
        UaeGuideItem(id: "medical", en: "Visa medical test", ml: "വിസ മെഡിക്കൽ ടെസ്റ്റ്",
                     textEn: "Residents aged 18 and over need a medical fitness test at an approved centre for the residence visa.",
                     textMl: "റെസിഡൻസ് വിസയ്ക്ക് 18 വയസ്സും അതിനു മുകളിലുമുള്ളവർ അംഗീകൃത കേന്ദ്രത്തിൽ മെഡിക്കൽ ഫിറ്റ്നസ് ടെസ്റ്റ് ചെയ്യണം.",
                     url: "https://u.ae/en/information-and-services/health-and-fitness/Health-and-travel/health-conditions-for-uae-residence-visa", source: "u.ae (UAE Government portal)"),
        UaeGuideItem(id: "eid", en: "Emirates ID", ml: "എമിറേറ്റ്സ് ഐഡി",
                     textEn: "Mandatory for every resident. Apply on the ICP website or at a typing centre, give fingerprints at an ICP centre if asked, and carry it with you.",
                     textMl: "എല്ലാ താമസക്കാർക്കും നിർബന്ധം. ICP വെബ്സൈറ്റിലോ ടൈപ്പിംഗ് സെന്ററിലോ അപേക്ഷിക്കുക, ആവശ്യപ്പെട്ടാൽ ICP സെന്ററിൽ വിരലടയാളം നൽകുക, എപ്പോഴും കൂടെ കരുതുക.",
                     url: "https://u.ae/en/information-and-services/visa-and-emirates-id/emirates-id", source: "u.ae (ICP information)"),
        UaeGuideItem(id: "uaepass", en: "UAE PASS", ml: "യുഎഇ പാസ്",
                     textEn: "The national digital ID app. Use it to sign in to most government services.",
                     textMl: "ദേശീയ ഡിജിറ്റൽ ഐഡി ആപ്പ്. മിക്ക സർക്കാർ സേവനങ്ങളിലും ഇതുപയോഗിച്ച് ലോഗിൻ ചെയ്യാം.",
                     url: "https://uaepass.ae/", source: "UAE PASS"),
        UaeGuideItem(id: "sim", en: "SIM card", ml: "സിം കാർഡ്",
                     textEn: "Get a SIM from a licensed operator with your passport and visa (Emirates ID once you have it). Keep the line in your own name.",
                     textMl: "പാസ്പോർട്ടും വിസയും (പിന്നീട് എമിറേറ്റ്സ് ഐഡി) നൽകി ലൈസൻസുള്ള ഓപ്പറേറ്ററിൽ നിന്ന് സിം എടുക്കുക. സിം സ്വന്തം പേരിൽ തന്നെ വെക്കുക.",
                     url: "https://u.ae/en/information-and-services/visiting-and-exploring-the-uae/Arrival-and-accommodation/mobile-and-internet-services", source: "u.ae (UAE Government portal)"),
        UaeGuideItem(id: "bank", en: "Bank account", ml: "ബാങ്ക് അക്കൗണ്ട്",
                     textEn: "Banks usually ask for your Emirates ID and passport; many open accounts in their app. Check the minimum balance rule.",
                     textMl: "ബാങ്കുകൾ സാധാരണ എമിറേറ്റ്സ് ഐഡിയും പാസ്പോർട്ടും ചോദിക്കും; പലതും ആപ്പിലൂടെ അക്കൗണ്ട് തുറക്കും. മിനിമം ബാലൻസ് നിബന്ധന നോക്കുക.",
                     url: "https://u.ae/en/information-and-services/finance-and-investment/banking-in-uae", source: "u.ae (UAE Government portal)"),
        UaeGuideItem(id: "nol", en: "Nol card (Dubai)", ml: "നോൾ കാർഡ് (ദുബായ്)",
                     textEn: "RTA's card for Dubai Metro, buses, tram and water buses. Top it up at stations or online.",
                     textMl: "ദുബായ് മെട്രോ, ബസ്, ട്രാം, വാട്ടർ ബസ് എന്നിവയ്ക്കുള്ള RTA കാർഡ്. സ്റ്റേഷനുകളിലോ ഓൺലൈനായോ റീചാർജ് ചെയ്യാം.",
                     url: "https://www.rta.ae/wps/portal/rta/ae/public-transport/nol", source: "RTA Dubai"),
        UaeGuideItem(id: "hafilat", en: "Hafilat card (Abu Dhabi)", ml: "ഹാഫിലാത്ത് കാർഡ് (അബുദാബി)",
                     textEn: "The card for Abu Dhabi public buses. Top it up on TAMM or at ticket machines.",
                     textMl: "അബുദാബി പബ്ലിക് ബസുകൾക്കുള്ള കാർഡ്. TAMM വഴിയോ ടിക്കറ്റ് മെഷീനിലോ റീചാർജ് ചെയ്യാം.",
                     url: "https://hafilat.darb.ae", source: "Abu Dhabi Mobility / TAMM"),
        UaeGuideItem(id: "licence", en: "Driving licence", ml: "ഡ്രൈവിംഗ് ലൈസൻസ്",
                     textEn: "Licences from some countries can be exchanged directly. Otherwise take classes at a driving institute and pass the tests, starting with an eye test.",
                     textMl: "ചില രാജ്യങ്ങളുടെ ലൈസൻസ് നേരിട്ട് മാറ്റിയെടുക്കാം. അല്ലെങ്കിൽ ഡ്രൈവിംഗ് സ്കൂളിൽ ക്ലാസെടുത്ത് ടെസ്റ്റുകൾ പാസാകണം; ആദ്യം കണ്ണ് പരിശോധന.",
                     url: "https://u.ae/en/information-and-services/transportation/Driving-and-licensing/get-a-driving-licence", source: "u.ae (UAE Government portal)"),
        UaeGuideItem(id: "health", en: "Health insurance", ml: "ആരോഗ്യ ഇൻഷുറൻസ്",
                     textEn: "Mandatory in Dubai and Abu Dhabi. From 1 January 2025, employers must buy it for private-sector staff to issue or renew residency.",
                     textMl: "ദുബായിലും അബുദാബിയിലും നിർബന്ധം. 2025 ജനുവരി 1 മുതൽ റെസിഡൻസി എടുക്കാനോ പുതുക്കാനോ സ്വകാര്യ മേഖല ജീവനക്കാർക്ക് തൊഴിലുടമ ഇൻഷുറൻസ് എടുക്കണം.",
                     url: "https://u.ae/en/information-and-services/health-and-fitness/Healthcare-access-and-insurance/getting-a-health-insurance", source: "u.ae (UAE Government portal)"),
        UaeGuideItem(id: "ejari", en: "Tenancy contract (Ejari, Dubai)", ml: "വാടക കരാർ (ഇജാരി, ദുബായ്)",
                     textEn: "Register your Dubai tenancy contract in Ejari with Dubai Land Department.",
                     textMl: "ദുബായിലെ വാടക കരാർ ദുബായ് ലാൻഡ് ഡിപ്പാർട്ട്മെന്റിന്റെ ഇജാരിയിൽ രജിസ്റ്റർ ചെയ്യുക.",
                     url: "https://dubailand.gov.ae/en/", source: "Dubai Land Department"),
        UaeGuideItem(id: "iloe", en: "Job-loss insurance (ILOE)", ml: "തൊഴിൽ നഷ്ട ഇൻഷുറൻസ് (ILOE)",
                     textEn: "Private-sector and federal government employees must join the Involuntary Loss of Employment scheme. Joining late brings a fine.",
                     textMl: "സ്വകാര്യ മേഖലയിലെയും ഫെഡറൽ സർക്കാരിലെയും ജീവനക്കാർ തൊഴിൽ നഷ്ട ഇൻഷുറൻസ് പദ്ധതിയിൽ ചേരണം. വൈകിയാൽ പിഴയുണ്ട്.",
                     url: "https://www.mohre.gov.ae/en", source: "MOHRE"),
    ]
    private static let key = "v286_uaeguide_done"
    /// Ticks are kept on this iPhone only.
    static func done() -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }
    static func setDone(_ id: String, _ on: Bool) {
        var s = done(); if on { s.insert(id) } else { s.remove(id) }
        UserDefaults.standard.set(Array(s).sorted(), forKey: key)
    }
}

struct UaeGuideScreen: View {
    @EnvironmentObject var nav: Nav
    @State private var done: Set<String> = UaeGuide.done()
    var body: some View {
        Screen("New to the UAE", onBack: { nav.back() }, subtitle: sectionSubtitle("uaeguide")) {
            GradientCard {
                Text("New to the UAE").font(.system(size: 20, weight: .bold)).foregroundColor(.white)
                Text("യുഎഇയിൽ പുതുതായി എത്തിയവർക്കുള്ള ചെക്ക്‌ലിസ്റ്റ്").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
                Text("A starter checklist with official links. \(done.count) of \(UaeGuide.items.count) done.").font(.system(size: 13)).foregroundColor(.white.opacity(0.9))
            }
            ForEach(UaeGuide.items) { g in
                let on = done.contains(g.id)
                NtCard {
                    Heading((on ? "✓ " : "") + g.en)
                    Text(g.ml).font(.system(size: 14, weight: .semibold)).foregroundColor(.indigo)
                    Text(g.textMl).font(.system(size: 13)).foregroundColor(.ink)
                    Note(g.textEn)
                    HStack(spacing: 10) {
                        Pill(text: "Official site", filled: false, expand: true) { Outbound.openUrl(g.url) }
                        Pill(text: on ? "✓ Done" : "Mark done", filled: on, expand: true) { UaeGuide.setDone(g.id, !on); done = UaeGuide.done() }
                    }
                    Note("Source: " + g.source)
                }
            }
            Note("Rules change. Always check the official site before you apply.")
        }
    }
}
