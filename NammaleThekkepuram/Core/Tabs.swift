import Foundation

// Port of core/Tabs.kt (Android 2.0.5): tabs (FCM topic per tab, in-app switch, unread badge), approval model, post life.

/// Every tab has its own FCM topic ("tab_{key}"), an in-app on/off switch (`notifKey`, nil = always on)
/// and an unread count on its home tile.
struct TabDef: Hashable {
    let key: String
    let label: String
    /// home tile / screen this tab opens (same route names as Android)
    let route: String
    let notifKey: String?
    var high: Bool = false
    var topic: String { "tab_\(key)" }
}

enum Tabs {
    static let help = TabDef(key: "help", label: "Help", route: "cat/help", notifKey: NotifKeys.help)
    static let blood = TabDef(key: "blood", label: "Blood Needed", route: "cat/blood", notifKey: NotifKeys.blood, high: true)
    static let rooms = TabDef(key: "rooms", label: "Rooms for Rent", route: "cat/rooms", notifKey: NotifKeys.rooms)
    static let jobs = TabDef(key: "jobs", label: "Jobs", route: "cat/jobs", notifKey: NotifKeys.jobs)
    static let businesses = TabDef(key: "businesses", label: "Offers & Deals", route: "cat/businesses", notifKey: NotifKeys.businesses)
    static let events = TabDef(key: "events", label: "Events", route: "cat/events", notifKey: NotifKeys.events)
    static let demise = TabDef(key: "demise", label: "Demise News", route: "cat/demise", notifKey: nil, high: true)
    static let classifieds = TabDef(key: "classifieds", label: "Classifieds", route: "cat/classifieds", notifKey: NotifKeys.classifieds)
    static let news = TabDef(key: "news", label: "News", route: "cat/news", notifKey: NotifKeys.news)
    static let innovation = TabDef(key: "innovation", label: "Knowledge", route: "cat/innovation", notifKey: NotifKeys.innovation)
    static let committee = TabDef(key: "committee", label: "Committee", route: "cat/committee", notifKey: NotifKeys.news)
    static let ladies = TabDef(key: "ladies", label: "Ladies Only", route: "ladies", notifKey: NotifKeys.ladies)
    static let school = TabDef(key: "school", label: "School", route: "school", notifKey: NotifKeys.school)
    static let carpool = TabDef(key: "carpool", label: "Carpool", route: "carpool", notifKey: NotifKeys.carpool)
    static let volunteer = TabDef(key: "volunteer", label: "Volunteer", route: "volunteer", notifKey: NotifKeys.volunteer)
    static let govt = TabDef(key: "govt", label: "UAE Govt Announcements", route: "govt", notifKey: NotifKeys.govt)
    static let walkers = TabDef(key: "walkers", label: "Walkers", route: "walkers", notifKey: NotifKeys.walkers)
    static let gems = TabDef(key: "gems", label: "Hidden Gems", route: "cat/gems", notifKey: nil)   // 2.8.7
    static let freebies = TabDef(key: "freebies", label: "Freebies", route: "cat/freebies", notifKey: nil)   // 2.9.0
    static let hajj = TabDef(key: "hajj", label: "Hajj & Umrah", route: "cat/hajj", notifKey: nil)   // 2.9.4
    static let carry = TabDef(key: "carry", label: "Carry for me", route: "cat/carry", notifKey: nil)   // 2.9.4
    static let podcast = TabDef(key: "podcast", label: "Thekkepuram Podcast", route: "podcast", notifKey: nil)   // 2.9.4
    static let memberPicks = TabDef(key: "member_picks", label: "Member Picks", route: "cat/member_picks", notifKey: nil)   // 2.9.4
    static let seniorTravel = TabDef(key: "senior_travel", label: "Senior Travel", route: "cat/senior_travel", notifKey: nil)   // 2.9.4
    static let members = TabDef(key: "members", label: "New members", route: "admin/approvals", notifKey: NotifKeys.members, high: true)
    static let yourPosts = TabDef(key: "yourposts", label: "Your posts", route: "myposts", notifKey: nil)

    static let all: [TabDef] = [help, blood, rooms, jobs, businesses, events, demise, classifieds, news, innovation, committee,
                                ladies, school, carpool, volunteer, govt, walkers, gems, freebies, hajj, carry, podcast, memberPicks, seniorTravel, members, yourPosts]

    static func of(_ key: String?) -> TabDef? { all.first { $0.key == key } }

    static func forCat(_ c: Cat) -> TabDef {
        switch c {
        case .help: return help
        case .blood: return blood
        case .rooms: return rooms
        case .jobs: return jobs
        case .businesses, .ourBusinesses: return businesses
        case .events: return events
        case .demise: return demise
        case .classifieds: return classifieds
        case .news: return news
        case .innovation: return innovation
        case .committee, .support: return committee
        case .ladies, .ladiesDiscount: return ladies
        case .carpoolOffer, .carpoolRequest: return carpool
        case .gems: return gems   // 2.8.7
        case .freebies: return freebies   // 2.9.0
        case .hajj: return hajj   // 2.9.4
        case .carry: return carry   // 2.9.4
        case .memberPicks: return memberPicks   // 2.9.4
        case .seniorTravel: return seniorTravel   // 2.9.4
        default: return c.isSchool ? school : help
        }
    }
}

/// 2.0.5 approval model. General posts publish at once. Important posts wait for an admin:
/// Demise News, Blood Needed, emergency (urgent) alerts, Help involving money or charity, and anything that notifies
/// every member (important). Members flagged needsApproval wait once. firestore.rules enforce the same.
enum Approval {
    private static let money: NSRegularExpression = try! NSRegularExpression(
        pattern: "\\b(money|cash|aed|dhs|dirhams?|rupees?|inr|rs\\.?|donat\\w*|charit\\w*|fund\\w*|zakat|zakath|sadaq\\w*|loan|lend|borrow|"
            + "pay|payment|bank|transfer|account|financial|fees?|bill|treatment cost|surgery cost|contribut\\w*)\\b|₹",
        options: [.caseInsensitive])

    static func mentionsMoney(_ text: String) -> Bool {
        money.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func isImportant(_ cat: Cat, priority: String, important: Bool, moneyHelp: Bool) -> Bool {
        cat == .demise || cat == .blood || priority == "urgent" || important || (cat == .help && moneyHelp)
            || cat == .gems   // 2.8.7: every Hidden Gems place waits for an admin
    }

    /// 3.0.0: Regular members get up to 4 direct posts per day; 5th+ post in any category requires admin approval.
    static let maxDirectPerDay = 4

    /// true = the post may go live at once.
    /// Only admins can post directly to Demise, Blood, and Emergency (urgent).
    /// Regular members require admin approval for Demise, Blood, Emergency, and from their 5th post of the day onwards.
    static func instant(_ cat: Cat, priority: String, moneyHelp: Bool, needsApproval: Bool, aiFlagged: Bool, admin: Bool, bloodInstant: Bool = false, dailyDirectCount: Int = 0) -> Bool {
        if admin { return true }
        if cat == .demise || cat == .blood || priority == "urgent" { return false }
        if dailyDirectCount >= maxDirectPerDay { return false }
        return !needsApproval && !aiFlagged && !isImportant(cat, priority: priority, important: false, moneyHelp: moneyHelp)
    }
}

/// 2.0.5 post lifetime: every post lasts 10 days; the poster may extend twice by 10 days (30 days in all).
enum Expiry {
    static let DAY: Int64 = 86_400_000
    static let DAYS: Int64 = 5        // 2.3.0 #40: member posts live 5 days (admins exempt)
    static let MAX_EXTENDS = 1        // 2.3.0 #41: one +5 day extension (10 days in all)
    /// "No expiry" chosen by an admin (far future so the expiresAt > now feed query keeps it).
    static let NEVER_MS: Int64 = 4_102_444_800_000   // 2100-01-01
    static func isNever(_ ms: Int64) -> Bool { ms >= NEVER_MS - DAY }
}

extension Cat {
    /// Mark as resolved applies to these (2.0.5 item 20).
    var canResolve: Bool { [.help, .blood, .rooms, .jobs, .classifieds, .carpoolOffer, .carpoolRequest].contains(self) }
}
