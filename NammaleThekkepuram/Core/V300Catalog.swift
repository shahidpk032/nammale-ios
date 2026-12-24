import Foundation

/// 3.0.0 one list of every page a member can open (the same list as Android core/V300Catalog.kt): name, icon, colour, route, unread tab.
/// Home, Categories, the tab strip, the page headers and search all read it.
enum V3 {
    static let pink: UInt32 = 0xFFFAB8DC
    static let sky: UInt32 = 0xFF7FDCFD
    static let yellow: UInt32 = 0xFFFDD95E
    static let lilac: UInt32 = 0xFFCDB9F7
    static let blood: UInt32 = 0xFFFF9A9A

    struct Page: Identifiable, Equatable {
        let key: String, label: String, icon: String, route: String
        let argb: UInt32
        let sub: String
        /// Tabs key whose unread count shows on the tile (nil = no count)
        let tab: String?
        var id: String { key }
        init(_ key: String, _ label: String, _ icon: String, _ route: String, _ argb: UInt32, _ sub: String, _ tab: String? = nil) {
            self.key = key; self.label = label; self.icon = icon; self.route = route; self.argb = argb; self.sub = sub; self.tab = tab
        }
    }

    static let pages: [Page] = [
        Page("news", "News", "news", "cat/news", pink, "Community updates and important UAE news", "news"),
        Page("events", "Events", "events", "cat/events", pink, "Community gatherings, programmes and family events", "events"),
        Page("demise", "Demise News", "demise", "cat/demise", lilac, "Condolence notices and Janaza prayer details", "demise"),
        Page("govt", "UAE Govt", "govt", "govt", sky, "Official UAE rules, advisories and public updates", "govt"),
        Page("help", "Help", "help", "cat/help", pink, "Ask for or offer a helping hand in the UAE", "help"),
        Page("blood", "Blood Needed", "blood", "cat/blood", blood, "Request blood or help as a donor", "blood"),
        Page("volunteer", "Volunteer", "volunteer", "volunteer", pink, "Join hands for community volunteering", "volunteer"),
        Page("picks", "Member Picks", "picks", "cat/member_picks", pink, "Trusted services, shops and places recommended by members", "member_picks"),
        Page("support", "Support Thekkepuram", "support", "support", pink, "Community welfare and support initiatives"),
        Page("classifieds", "Classifieds", "classifieds", "cat/classifieds", yellow, "Items, cars, rooms, school and rides", "classifieds"),
        Page("cars", "Cars", "cars", "cars", yellow, "Buy or sell a used car between members"),
        Page("rooms", "Rooms", "rooms", "cat/rooms", sky, "Rooms, bed spaces, partitions and flats for rent", "rooms"),
        Page("school", "School", "school", "school", sky, "Books, uniforms, school rides, tuition and madrasa", "school"),
        Page("rides", "Rides", "rides", "carpool", sky, "Share daily commutes across the UAE", "carpool"),
        Page("biz", "Our Businesses", "biz", "biz", yellow, "Businesses owned and run by our members"),
        Page("map", "Community Map", "map", "biz?map=1", yellow, "Live traffic, businesses and member spots"),
        Page("offers", "Offers & Deals", "offers", "cat/businesses", yellow, "Special offers from member businesses", "businesses"),
        Page("freebies", "Freebies", "freebies", "cat/freebies", yellow, "Free items, giveaways, events and offers", "freebies"),
        Page("jobs", "Jobs", "jobs", "cat/jobs", yellow, "UAE job openings and members looking for work", "jobs"),
        Page("cv", "CV Maker", "cv", "jobs/cv", yellow, "A one-page CV with AI help"),
        Page("market", "Supermarket", "market", "supermarket", yellow, "Weekly flyers and daily supermarket prices"),
        Page("weather", "Weather", "weather", "weather", sky, "7-day forecast, air quality and dust"),
        Page("w2l", "Where to Live", "w2l", "where2live", sky, "Find affordable UAE areas by salary and rent"),
        Page("uae", "New to the UAE", "uae", "uaeguide", sky, "A starter checklist with official links"),
        Page("flights", "Flights", "flights", "flights", sky, "Compare UAE–Kerala flight fares by date"),
        Page("carry", "Carry for me", "carry", "cat/carry", sky, "Small parcels and documents between UAE and Kerala", "carry"),
        Page("senior", "Senior Travel", "senior", "cat/senior_travel", sky, "A member on the same flight to help elderly parents", "senior_travel"),
        Page("knowledge", "Knowledge", "knowledge", "cat/innovation", lilac, "Quran, Hadith, helpful tips and daily knowledge", "innovation"),
        Page("quran", "Quran", "quran", "cat/innovation?focus=quran", lilac, "Read, search and save ayahs"),
        Page("hadith", "Hadith", "hadith", "cat/innovation?focus=hadith", lilac, "Six books with authenticity grades"),
        Page("dua", "Dua & Adhkar", "dua", "dua", lilac, "Morning, evening and everyday duas"),
        Page("zakat", "Zakat", "zakat", "zakat", lilac, "Gold and salary Zakat, private on your phone"),
        Page("hajj", "Hajj & Umrah", "hajj", "cat/hajj", lilac, "Members travelling for Hajj or Umrah", "hajj"),
        Page("ramadan", "Ramadan", "ramadan", "ramadan", lilac, "Juz tracker, Sehri and Iftar"),
        Page("qibla", "Qibla", "compass", "tools/qibla", lilac, "Direction to Makkah"),
        Page("tips", "Tips", "tips", "cat/innovation?focus=tips", lilac, "Practical tips posted by members", "innovation"),
        Page("dyk", "Did you know", "dyk", "cat/innovation?focus=dyk", lilac, "One sourced fact every day"),
        Page("history", "History", "history", "history", pink, "Memories and heritage of Kuttichira and Thekkepuram"),
        Page("diaries", "Diaries", "diaries", "diaries", pink, "Photos and cherished moments shared by members"),
        Page("podcast", "Podcast", "podcast", "podcast", pink, "Stories and talks from our Thekkepuram family", "podcast"),
        Page("relatives", "My Relatives", "relatives", "relatives", pink, "Find family in the UAE by tharavad name"),
        Page("fun", "Funtime", "fun", "funtime", yellow, "Light games, quizzes and community fun", "funtime"),
        Page("quiz", "Daily Quiz", "quiz", "fun/quiz", yellow, "5 questions a day"),
        Page("fitness", "Walkers", "fitness", "walkers", yellow, "Daily step goals and friendly walking challenges", "walkers"),
        Page("sports", "Sports", "sports", "sports", yellow, "Join friendly cricket, football and badminton games"),
        Page("match", "Member Match", "match", "match", yellow, "Same school, same interests"),
        Page("gems", "Hidden Gems", "gems", "cat/gems", yellow, "Favourite places shared by members", "gems"),
        Page("boards", "Leaderboards", "top", "fun/boards", yellow, "All-time and Daily Quiz scores"),
        Page("tools", "Phone tools", "tools", "tools", yellow, "Ten offline tools that use your phone sensors"),
        Page("ladies", "Ladies Only", "ladies", "ladies", pink, "Safe community space exclusively for our sisters", "ladies"),
        Page("g_news", "News & Events", "bulk", "group/news", pink, "News, events, janaza notices and UAE rules"),
        Page("g_help", "Help & Blood", "care", "group/care", pink, "Ask for help, find a donor or volunteer"),
        Page("g_uae", "UAE & Travel", "uaet", "group/uae", sky, "Prices, weather, living tips and flights"),
        Page("g_faith", "Faith & Knowledge", "knowledge", "group/faith", lilac, "Quran, Hadith, duas, Zakat, Hajj and tips"),
        Page("g_ourt", "Our Thekkepuram", "ourt", "group/ourthekkepuram", pink, "Heritage, photo diaries, podcast and relatives"),
        Page("g_fun", "Fun & Fitness", "party", "group/fun", yellow, "Games, walking, sports, gems and phone tools"),
    ]
    private static let byKey: [String: Page] = Dictionary(uniqueKeysWithValues: pages.map { ($0.key, $0) })
    static func page(_ key: String) -> Page { byKey[key] ?? pages[0] }

    /// The 9 main categories, in Home order, with the pages inside each.
    static let groups: [(key: String, kids: [String])] = [
        (key: "g_news", kids: ["news", "events", "demise", "govt"]),
        (key: "g_help", kids: ["help", "blood", "volunteer", "picks", "support"]),
        (key: "classifieds", kids: ["cars", "rooms", "school", "rides", "biz", "map", "offers", "freebies"]),
        (key: "jobs", kids: ["cv"]),
        (key: "g_uae", kids: ["market", "weather", "w2l", "uae", "flights", "carry", "senior"]),
        (key: "g_faith", kids: ["quran", "hadith", "dua", "zakat", "hajj", "ramadan", "qibla", "tips", "dyk"]),
        (key: "g_ourt", kids: ["history", "diaries", "podcast", "relatives"]),
        (key: "g_fun", kids: ["fun", "quiz", "fitness", "sports", "match", "gems", "boards", "tools"]),
        (key: "ladies", kids: []),
    ]
    static let home: [String] = groups.map { $0.key }
    static func children(_ key: String) -> [Page] { (groups.first { $0.key == key }?.kids ?? []).map { page($0) } }
    static func parentOf(_ key: String) -> String? { groups.first { $0.kids.contains(key) }?.key }

    private static func base(_ r: String) -> String { r.components(separatedBy: "?")[0] }

    /// Page of a route. "cat/rooms?focus=abc" is still Rooms; the Knowledge parts are told apart by their focus.
    static func byRoute(_ route: String) -> Page? {
        let r = route.trimmingCharacters(in: .whitespaces)
        if let p = pages.first(where: { $0.route == r }) { return p }
        let b = base(r)
        if b == "cat/innovation" {
            for f in ["quran", "hadith", "tips", "dyk"] where r.contains("focus=" + f) { return page(f) }
            return page("knowledge")
        }
        return pages.first { base($0.route) == b }
    }

    /// Old group names still arrive from notifications and links of earlier versions.
    static func groupKey(_ k: String) -> String {
        switch k {
        case "news": return "g_news"
        case "care", "helpvol": return "g_help"
        case "uae", "market": return "g_uae"
        case "faith": return "g_faith"
        case "ourthekkepuram": return "g_ourt"
        case "fun", "funfit": return "g_fun"
        case "roomsrides": return "classifieds"
        default: return "g_news"
        }
    }

    /// The page Back should lead to when `route` was opened from a tab, a link or a notification.
    static func parentRoute(_ route: String) -> String? {
        let b = base(route)
        if b == "flyer" || b.hasPrefix("supermarket/") { return page("market").route }
        if b == "sports/new" { return page("sports").route }
        if b == "create" || b.hasPrefix("post/") || b.hasPrefix("group/") { return nil }
        if b.hasPrefix("podcast/") { return page("podcast").route }
        if b.hasPrefix("knowledge/surah") { return page("quran").route }
        if b.hasPrefix("knowledge/hadith") { return page("hadith").route }
        guard let p = byRoute(route), let g = parentOf(p.key) else { return nil }
        return page(g).route
    }

    private static let words: [String: String] = [
        "blood": "donor donate hospital b+ o+ a+ ab",
        "picks": "tailor doctor mechanic plumber electrician tutor movers ac repair",
        "rides": "ride carpool lift car office",
        "market": "grocery price vegetables flyer lulu",
        "jobs": "work vacancy hiring cv",
        "rooms": "flat bed space partition studio rent",
        "flights": "ticket calicut ccj kannur kochi",
        "hajj": "makkah umrah",
        "demise": "death janaza mayyath condolence",
        "school": "books uniform bus tuition madrasa",
        "classifieds": "sell buy furniture used",
        "cars": "sell buy car used vehicle suv nissan toyota honda mulkiya",
        "uae": "visa emirates id bank sim",
        "biz": "shop restaurant typing company",
        "podcast": "audio listen",
        "fitness": "steps walk",
        "sports": "cricket football badminton",
        "relatives": "family tharavad",
        "tools": "torch level compass",
        "carry": "parcel documents",
        "govt": "rules law announcement",
        "offers": "discount deal",
    ]

    /// Every typed word must be in the page's name, line or keywords. Names that start with the text come first.
    static func find(_ q: String, max: Int = 6) -> [Page] {
        let w = q.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let first = w.first else { return [] }
        let hits = pages.filter { p in
            let hay = (p.label + " " + p.sub + " " + (words[p.key] ?? "")).lowercased()
            return w.allSatisfy { hay.contains($0) }
        }
        func score(_ p: Page) -> Int { let l = p.label.lowercased(); return l.hasPrefix(first) ? 2 : w.contains(where: { l.hasPrefix($0) }) ? 1 : 0 }
        let ranked = hits.enumerated().sorted { a, b in score(a.element) != score(b.element) ? score(a.element) > score(b.element) : a.offset < b.offset }
        return Array(ranked.map { $0.element }.prefix(max))
    }

    /// Which bottom tab is lit for a route: home, categories, prayer, emergency or more. "" = none (forms).
    static func tabOf(_ route: String) -> String {
        let b = base(route)
        if ["home", "categories", "prayer", "emergency", "more"].contains(b) { return b }
        if b.hasPrefix("rate/") { return "home" }
        if ["create", "create/podcast", "cars/sell", "sports/new", "supermarket/post"].contains(b) { return "" }
        if b == "committee" || ["profile", "card", "myposts", "saved", "invite", "feedback", "rules", "notifications", "settings", "blocked", "admin"].contains(where: { b.hasPrefix($0) }) { return "more" }
        return "categories"
    }
}

/// 3.0.0 Home shows 9 categories. A member can swap any of them for a page they use more.
enum HomeTiles300 {
    static let count = 9
    static func resolve(_ saved: [String]?) -> [String] {
        let known = Set(V3.pages.map { $0.key })
        var ok: [String] = []
        for k in saved ?? [] where known.contains(k) && !ok.contains(k) { ok.append(k) }
        return ok.count == count ? ok : V3.home
    }
}
