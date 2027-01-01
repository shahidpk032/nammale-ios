import Foundation

// 3.0.0: tests for the shared rules, the same cases as Android V300LogicTest.kt. Run on a Mac:
// cd ios/NammaleThekkepuram && cp ../ci/V300LogicTests.swift /tmp/main.swift && swiftc Core/V300Catalog.swift Data/V300Logic.swift /tmp/main.swift -o /tmp/v300 && /tmp/v300
struct SmEssential { let key: String, name: String, unit: String, qty: Double, kind: String, category: String }   // same as Data/V270Logic.swift

var failed = 0
func ok(_ c: Bool, _ m: String = "", line: Int = #line) { if !c { failed += 1; print("FAIL line \(line) \(m)") } }
func no(_ c: Bool, _ m: String = "", line: Int = #line) { ok(!c, m, line: line) }
func eq<T: Equatable>(_ want: T, _ got: T, _ m: String = "", line: Int = #line) { ok(want == got, "want \(want), got \(got) \(m)", line: line) }

// ---------- pages ----------
eq(9, V3.home.count)
eq(V3.pages.count, Set(V3.pages.map { $0.key }).count, "every key once")
let kids = V3.groups.flatMap { $0.kids }
eq(kids.count, Set(kids).count, "a page sits in one category only")
eq(["knowledge"], V3.pages.map { $0.key }.filter { !kids.contains($0) && !V3.home.contains($0) })
ok(V3.children("g_uae").allSatisfy { !$0.route.hasPrefix("rate/") }, "no gold rates in UAE & Travel")
ok(!V3.children("g_fun").contains { $0.key == "quiz" || $0.key == "boards" }, "no duplicate Daily Quiz or Leaderboards in Fun & Fitness")
ok(!V3.pages.contains { $0.key == "quiz" || $0.key == "boards" }, "Daily Quiz and Leaderboards live inside Funtime only")
let validRouteRoots: Set<String> = ["home","prayer","emergency","more","categories","find","cars","paste","committee","cat","post","create","myposts","rate","school","ladies","biz","support","invite","feedback","askai","history","relatives","zakat","tools","diaries","dua","podcast","ramadan","supermarket","match","group","flyer","sports","card","knowledge","jobs","payments","receipt","settings","notifications","profile","flights","carpool","volunteer","uaeguide","where2live","govt","walkers","funtime","fun","saved","blocked","weather","rules","welcome","event","admin"]
ok(V3.pages.allSatisfy { p in let root = p.route.components(separatedBy: "?")[0].components(separatedBy: "/")[0]; return validRouteRoots.contains(root) }, "every catalog route resolves in Route.parse")
eq("rooms", V3.byRoute("cat/rooms?focus=x1")?.key ?? ""); eq("quran", V3.byRoute("cat/innovation?focus=quran")?.key ?? "")
eq("map", V3.byRoute("biz?map=1")?.key ?? ""); eq("biz", V3.byRoute("biz")?.key ?? "")
eq("group/uae", V3.parentRoute("supermarket") ?? ""); eq("cat/classifieds", V3.parentRoute("cat/rooms") ?? ""); eq("cat/jobs", V3.parentRoute("jobs/cv") ?? "")
ok(V3.parentRoute("cat/classifieds") == nil); ok(V3.parentRoute("post/abc") == nil)
eq("home", V3.tabOf("rate/gold")); eq("more", V3.tabOf("committee")); eq("categories", V3.tabOf("cat/news")); eq("", V3.tabOf("create"))
eq("g_help", V3.groupKey("helpvol")); eq("g_uae", V3.groupKey("market"))
eq("cars", V3.find("used car").first?.key ?? ""); ok(V3.find("gold").allSatisfy { $0.key != "g_uae" }); ok(V3.find("").isEmpty)
eq(V3.home, HomeTiles300.resolve(nil)); eq(V3.home, HomeTiles300.resolve(["news"]))
let mine: [String] = ["blood"] + V3.home.dropFirst()
eq(mine, HomeTiles300.resolve(mine))

// ---------- WhatsApp ----------
func wa(_ s: String) -> WaMessage { WaReader.read(s) }
do {   // demiseEnglish
    let m = wa("*Inna lillahi wa inna ilayhi raji'un*\nSample Koya (72), Cheriyakam, father of Sample Faisal, passed away this morning at Rashid Hospital.\nJanaza prayer today after Asr at Al Qusais Masjid, 3:45 PM.\nContact: 050 555 0143")
    eq("demise", m.kind); eq("Sample Koya", m.f("name")); eq("Al Qusais Masjid", m.f("masjid"))
    eq("Today after Asr, 3:45 PM", m.f("time")); eq("+971505550143", m.f("phone"))
}
do {   // demiseForwardedHeader
    let m = wa("[23/12/26, 10:14 am] Shameer: Assalamu alaikum\nSad news: Our beloved brother Moidu Haji has expired yesterday night in Sharjah.\nMayyath namaskaram tomorrow after Dhuhr in King Faisal Mosque\nBurial at Al Quoz")
    eq("Moidu Haji", m.f("name")); eq("King Faisal Mosque", m.f("masjid")); eq("SHJ", m.f("emirate")); eq("Tomorrow after Dhuhr", m.f("time"))
    no(m.text.contains("Shameer:"))
}
do {   // demiseMalayalam
    let m = wa("ഇന്നാലില്ലാഹി വഇന്നാ ഇലൈഹി റാജിഊൻ\nപരേതനായ കുഞ്ഞഹമ്മദ് ഹാജി (68) മരണപ്പെട്ടു.\nമയ്യിത്ത് നമസ്കാരം ഇന്ന് അസർ നമസ്കാരത്തിന് ശേഷം കുറ്റിച്ചിറ ജുമുഅത്ത് പള്ളിയിൽ\n+91 98470 12345")
    eq("demise", m.kind); eq("കുഞ്ഞഹമ്മദ് ഹാജി (68)", m.f("name")); eq("കുറ്റിച്ചിറ ജുമുഅത്ത് പള്ളി", m.f("masjid")); eq("+919847012345", m.f("phone"))
}
do {   // demiseOtherWordings
    eq("Kunhalavi", wa("It is with deep sorrow we inform that Kunhalavi, Cheriya Veedu, father of Sample Shameer, passed away. Janazah prayer after Maghrib at Muhaisnah Grand Masjid near Lulu").f("name"))
    eq("Usthad Hamza", wa("Usthad Hamza returned to Allah. Janaza tomorrow 10.30 am at Juma Masjid Kuttichira").f("name"))
    let l = wa("Name: Aysha Bi\nAge: 80\nMasjid: Mishkal Palli\nTime: Tomorrow 9:30 am\nJanaza")
    eq("Aysha Bi", l.f("name")); eq("Mishkal Palli", l.f("masjid")); eq("Tomorrow, 9:30 AM", l.f("time"))
    let h = wa("We regret to inform the demise of Haji Abdulla Koya, Arakkalakam. Janaza after Isha at Sonapur Mosque, Muhaisnah. https://maps.app.goo.gl/abc123")
    eq("Haji Abdulla Koya", h.f("name")); eq("https://maps.app.goo.gl/abc123", h.f("map"))
    eq("Imbichi Koya", wa("Marhoom Imbichi Koya left us. May Allah grant him Jannah. Janaza namaz 8:30pm Masjid Al Rahim, Dubai Marina").f("name"))
}
do {   // otherKinds
    let b = wa("Urgent! O+ blood needed, 3 units at Zulekha Hospital Sharjah. Call 0555550188")
    eq("blood", b.kind); eq("O+", b.f("bloodGroup")); eq("Zulekha Hospital", b.f("hospital")); eq("3", b.f("unitsNeeded"))
    let r = wa("Family room for rent near Al Nahda, 2300 AED, bills included"); eq("rooms", r.kind); eq("2300", r.f("price"))
    eq("jobs", wa("Hiring accountant for trading company, salary 4500 AED").kind)
    eq("news", wa("Family meet on Friday").kind)
    ok(wa("").fields.isEmpty)
}
do {   // cars
    let c = wa("Nissan Sunny 2019 for sale, 85,000 km, GCC, single owner, AED 24,500. Call 0505550143")
    eq("car", c.kind); eq("Nissan", c.f("carMake")); eq("Sunny", c.f("carModel")); eq("2019", c.f("carYear")); eq("85000", c.f("carKm")); eq("24500", c.f("price"))
    eq("120000", wa("Selling my Toyota Corolla 2017 model 1.2 lakh km 27000 dhs").f("carKm"))
    eq("news", wa("Toyota showroom opening on Friday").kind, "a Toyota event is not a car advert")
}

// ---------- cars ----------
eq("Check the year", CarLogic.error(make: "Kia", model: "Rio", year: "1940", km: "1", price: "5", thisYear: 2026) ?? "")
ok(CarLogic.error(make: "Kia", model: "Rio", year: "2027", km: "10", price: "5,000", thisYear: 2026) == nil)
eq("24,500", CarLogic.group(24500))

// ---------- groceries ----------
let items = [("tomato", "Tomato"), ("onion", "Onion"), ("eggs", "Eggs"), ("potato", "Potato")].map { SmEssential(key: $0.0, name: $0.1, unit: "1 kg", qty: 1, kind: "kg", category: "Vegetables") }
func k(_ q: String) -> String { GroceryFind.find(q, items).first?.key ?? "" }
eq("tomato", k("thakkali")); eq("tomato", k("തക്കാളി")); eq("tomato", k("tomatoes")); eq("tomato", k("tomto")); eq("eggs", k("eggs")); eq("onion", k("savala")); eq("", k("zzzz"))

// ---------- Excel: written to /tmp/guests.xlsx, open it in Numbers or Excel to look at it ----------
let guests = [GuestRow(name: "Zubair & <Co>", house: "Cheriyakam", phone: "+971505550143", attending: true, adults: 2, kids: 1, people: 3, food: "Veg", foodNotes: "No nuts", checkedIn: true, updated: "23 Dec, 4:10 PM"),
              GuestRow(name: "Aysha", house: "", phone: "", attending: true, adults: 1, kids: 0, people: 1, food: "Non-veg", foodNotes: "", checkedIn: false, updated: ""),
              GuestRow(name: "Basheer", house: "", phone: "", attending: false, adults: 0, kids: 0, people: 0, food: "", foodNotes: "", checkedIn: false, updated: "")]
let book = GuestBook.build(title: "Family meet", line: "Fri 1 Jan", askFood: true, rows: guests)
try? book.write(to: URL(fileURLWithPath: "/tmp/guests.xlsx"))
let raw = String(decoding: book, as: UTF8.self)
ok(raw.contains("Zubair &amp; &lt;Co&gt;")); ok(raw.contains("<f>SUM(H5:H6)</f><v>4</v>"))
eq(UInt32(0xCBF43926), Xlsx.crc32(Data("123456789".utf8)), "zip checksum")
eq("New Year family meet guest list.xlsx", GuestBook.fileName("New Year: family meet"))

// ---------- event card ----------
let spec = EventCardSpec(style: "Pattern", color: 5, own: "", centre: true, icon: "mosque", plate: false)
eq(spec, EventCardSpec.decode(spec.encode())); eq(EventCardSpec(), EventCardSpec.decode("")); eq(EventCardSpec(), EventCardSpec.decode("X|99|red||zzz|"))
for c in EventCardSpec.colors { ok(EventCardSpec.contrast(c.back, EventCardSpec.ink(c.back)) >= 4.5, c.name) }
eq(UInt32(0xFF123456), EventCardSpec(own: "#123456").background)


// ---------- 3.0.0 build 47: WhatsApp share reading, Malayalam + English (Mohamed, 24 Dec 2026) ----------
do {
    let notice = """
ഇന്നാലില്ലാഹി വ ഇന്നാ ഇലൈഹി റാജിഊൻ.....

പരേതനായ തൂപ്പട്ടി വീട് മാളിയക്കൽ ( അവാനി വീട് ) എഞ്ചിനീയർ കോയട്ടിയുടെ ഭാര്യ കൊശാനി വീട്ടിൽ എൻ.കെ.വി. ആയിശബി ( 84 ) കല്ലായ് ഫിഷ് മാർക്കറ്റിന് സമീപം " ഹസീനാസിൽ " നിര്യാതയായി.

മക്കൾ : എൻ.കെ.വി. സാജിദ് ( യു.എസ്. മെഡി സിസ്റ്റം - കല്ലായ് റോഡ് ), ജമീല.
"""
    let m = wa(notice + "\n\nമയ്യിത്ത് നിസ്കാരം ഇന്ന് രാത്രി 10 മണിക്ക് കണ്ണും പറമ്പ് പള്ളിയിൽ")
    eq("demise", m.kind); eq("എൻ.കെ.വി. ആയിശബി (84)", m.f("name")); eq("Demise of എൻ.കെ.വി. ആയിശബി (84)", m.f("title"))
    eq("കണ്ണും പറമ്പ് പള്ളി", m.f("masjid")); eq("ഇന്ന് രാത്രി 10 മണി", m.f("time"))
    let d = wa(notice); eq("എൻ.കെ.വി. ആയിശബി (84)", d.f("name")); eq("Demise of എൻ.കെ.വി. ആയിശബി (84)", d.f("title"))
    eq("അബ്ദുള്ള (45)", wa("പരേതനായ കെ. കോയക്കുട്ടിയുടെ മകൻ അബ്ദുള്ള (45) നിര്യാതനായി.").f("name"))
    let f = wa("മർഹൂം കുഞ്ഞഹമ്മദ് ഹാജിയുടെ ഭാര്യ ഫാത്തിമ (70) ഇന്ന് വഫാത്തായി.\nമയ്യിത്ത് നമസ്കാരം നാളെ രാവിലെ 9 മണിക്ക്")
    eq("ഫാത്തിമ (70)", f.f("name")); eq("നാളെ രാവിലെ 9 മണി", f.f("time"))
    eq("അബ്ദുറഹ്മാൻ (65)", wa("അബ്ദുറഹ്മാൻ (65) നിര്യാതനായി").f("name"))
    eq("മറിയുമ്മ", wa("പരേതയായ ആയിശയുടെ മകൾ മറിയുമ്മ അന്തരിച്ചു.").f("name"))
    eq("കണ്ണും പറമ്പ് പള്ളി", WaReader.cleanMasjid("മണിക്ക് കണ്ണും പറമ്പ് പള്ളി"))
    eq("കണ്ണും പറമ്പ് പള്ളി", WaReader.cleanMasjid("രാത്രി കണ്ണും പറമ്പ് പള്ളി"))
    let fx = WaReader.fixDemise(notice, name: "തൂപ്പട്ടി വീട് മാളിയക്കൽ", title: "Demise of തൂപ്പട്ടി വീട് മാളിയക്കൽ", masjid: "മണിക്ക് കണ്ണും പറമ്പ് പള്ളി", time: "ഇന്ന്, 22:12")
    eq(["എൻ.കെ.വി. ആയിശബി (84)", "Demise of എൻ.കെ.വി. ആയിശബി (84)", "കണ്ണും പറമ്പ് പള്ളി"], Array(fx.prefix(3)))
    let e = wa("*Inna lillahi wa inna ilayhi raji'un*\nSample Koya (72), Cheriyakam, father of Sample Faisal, passed away this morning.\nJanaza prayer today after Asr at Al Qusais Masjid, 3:45 PM.")
    eq("Sample Koya", e.f("name")); eq("Al Qusais Masjid", e.f("masjid")); eq("Today after Asr, 3:45 PM", e.f("time"))
    print("NOTICE:", m.kind, "|", m.f("name"), "|", m.f("title"), "|", m.f("masjid"), "|", m.f("time"))
}
do {   // other categories, Malayalam + English
    let b = wa("അടിയന്തര രക്തം ആവശ്യമുണ്ട്\nB+ രക്തം വേണം\nകല്ലായി, കോഴിക്കോട്\nആസ്റ്റർ മിംസ് ആശുപത്രി\n2 യൂണിറ്റ്\nബന്ധപ്പെടുക 9847012345")
    eq("blood", b.kind); eq("B+", b.f("bloodGroup")); eq("ആസ്റ്റർ മിംസ് ആശുപത്രി", b.f("hospital")); eq("2", b.f("unitsNeeded")); eq("+919847012345", b.f("phone"))
    let r = wa("അൽ നഹ്ദ ദുബായിൽ ഫാമിലി റൂം വാടകയ്ക്ക്. മാസ വാടക 2500 ദിർഹം. ഫോൺ 0501234567")
    eq("rooms", r.kind); eq("2500", r.f("price"))
    eq("jobs", wa("ദുബായിൽ ഡ്രൈവർ ഒഴിവ്. ശമ്പളം 2500 AED. ബന്ധപ്പെടുക 0559876543").kind)
    let e1 = wa("തെക്കേപ്പുറം കുടുംബസംഗമം 2027 ജനുവരി 15 ന് വെള്ളിയാഴ്ച വൈകിട്ട് 6 മണിക്ക് ശാർജ കൾച്ചറൽ കോംപ്ലക്സിൽ നടക്കും.")
    eq("events", e1.kind); eq("2027-01-15", e1.f("eventDate"))
    let e2 = wa("Invitation: Thekkepuram Family Meet on Friday 15 January 2027 at 6 PM, Al Majaz, Sharjah. All are welcome.")
    eq("events", e2.kind); eq("2027-01-15", e2.f("eventDate"))
    let c = wa("ഫ്രിഡ്ജ് വിൽപ്പനയ്ക്ക്. നല്ല കണ്ടീഷൻ. 400 ദിർഹം. ദുബായ്. 0561234567")
    eq("classifieds", c.kind); eq("400", c.f("price"))
    eq("help", wa("ഒരു സഹോദരന് അടിയന്തര സഹായം ആവശ്യമാണ്. ചികിത്സയ്ക്ക് പണം വേണം. സഹായിക്കുക.").kind)
}

print(failed == 0 ? "all 3.0.0 checks passed" : "\(failed) checks failed")
exit(failed == 0 ? 0 : 1)
