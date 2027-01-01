import Foundation

// Port of core/Constants.kt (Android 2.0.3). Keep the two files in step: same ids, labels, emoji, order.

/// App links. Every WhatsApp message that leaves the app carries one of these.
enum Links {
    static let host = "https://my-thekkepuram.web.app"
    static let linkDomain = "my-thekkepuram.firebaseapp.com"
    static let play = "https://play.google.com/store/apps/details?id=com.mythekkepuram.app"
    /// Fill in when the iPhone app is live on the App Store (then use it next to the Play link).
    static let appStore = "https://apps.apple.com/ae/app/id6845664119"
    /// 2.3.0 #56: smart link host (opens the app if installed, else Google Play + App Store buttons)
    static let smart = "https://nammale-live-rates.mshahid.workers.dev"
    static var download: String { "\(smart)/open" }
    /// Store links for share texts: Play always, App Store once the iOS app is live (fill appStore then).
    static var storeLinks: String { appStore.isEmpty ? play : "\(play)\niPhone: \(appStore)" }
    static let privacy = "\(host)/privacy.html"
    /// 2.0.5: the nammale-live-rates worker (flight search by date range; the app holds no API token)
    static let worker = "https://nammale-live-rates.mshahid.workers.dev"

    static func post(_ id: String) -> String { "\(smart)/p/\(id)" }
    static func invite(email: String, byUid: String) -> String {
        "\(host)/invite?e=\(enc(email))&by=\(enc(byUid))"
    }
    static func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
}

/// Spec 3.11: false = events go to everybody but a member may turn them off (unless an admin marked the event important).
let EVENTS_LOCKED = false

let MAX_PHOTO_BYTES = 300 * 1024
let MAX_VOICE_SECONDS = 60

struct Emirate: Hashable {
    let code: String
    let name: String
    let nameMl: String
    let lat: Double
    let lng: Double
}

/// Emirates offered at onboarding (order from the prompt). Coordinates reused from 1.1.1 for prayer times.
let EMIRATES: [Emirate] = [
    Emirate(code: "AUH", name: "Abu Dhabi", nameMl: "അബുദാബി", lat: 24.4539, lng: 54.3773),
    Emirate(code: "DXB", name: "Dubai", nameMl: "ദുബായ്", lat: 25.2048, lng: 55.2708),
    Emirate(code: "SHJ", name: "Sharjah", nameMl: "ഷാർജ", lat: 25.3463, lng: 55.4209),
    Emirate(code: "AJM", name: "Ajman", nameMl: "അജ്മാൻ", lat: 25.4052, lng: 55.5136),
    Emirate(code: "UAQ", name: "Umm Al Quwain", nameMl: "ഉമ്മുൽ ഖുവൈൻ", lat: 25.5647, lng: 55.5552),
    Emirate(code: "RAK", name: "Ras Al Khaimah", nameMl: "റാസൽഖൈമ", lat: 25.8007, lng: 55.9762),
    Emirate(code: "FUJ", name: "Fujairah", nameMl: "ഫുജൈറ", lat: 25.1288, lng: 56.3265),
]

/// Prayer times also offer Al Ain, as 1.1.1 did (Abu Dhabi, Al Ain, Dubai, ...).
let PRAYER_PLACES: [Emirate] = [EMIRATES[0], Emirate(code: "AIN", name: "Al Ain", nameMl: "അൽ ഐൻ", lat: 24.2075, lng: 55.7447)]
    + Array(EMIRATES.dropFirst())

func emirateName(_ code: String?) -> String {
    EMIRATES.first { $0.code == code }?.name ?? (code ?? "")
}

let BLOOD_GROUPS = ["A+", "A-", "B+", "B-", "O+", "O-", "AB+", "AB-"]

/// Recipient group -> donor groups that can give to it (red cells). Used by smart alerts.
let BLOOD_DONORS_FOR: [String: [String]] = [
    "O-": ["O-"],
    "O+": ["O-", "O+"],
    "A-": ["O-", "A-"],
    "A+": ["O-", "O+", "A-", "A+"],
    "B-": ["O-", "B-"],
    "B+": ["O-", "O+", "B-", "B+"],
    "AB-": ["O-", "A-", "B-", "AB-"],
    "AB+": BLOOD_GROUPS,
]

let BUSINESS_TYPES = [
    "Restaurant / Cafeteria", "Grocery / Supermarket", "Trading", "Typing & PRO services",
    "Travel & Tourism", "Real estate", "Construction / Contracting", "Engineering / Consultancy",
    "IT / Software", "Auto garage / Spare parts", "Transport / Logistics", "Textiles / Tailoring",
    "Healthcare / Pharmacy", "Education / Tuition", "Accounting / Audit", "Salon / Beauty",
    "Electronics / Mobile", "Cleaning / Maintenance", "Printing / Advertising", "Other",
]

let SKILL_SUGGESTIONS = [
    "Visa/PRO", "Medical", "Legal", "Tuition", "Tech",
    "Accounting", "Sales", "Driving", "Engineering", "IT", "Teaching", "Nursing", "Cooking",
    "Electrician", "Plumbing", "Design", "Marketing", "HR", "Logistics", "Customer service",
]

let ROOM_TYPES = ["Room", "Bed space", "Partition", "Studio", "Family room / flat"]
let CONDITIONS = ["Like new", "Good", "Used"]
let CURRICULA = ["CBSE", "Kerala", "ICSE", "British", "American", "IB", "MOE (UAE)", "Other"]

/// Tile / badge accent colours from the Stitch screens (ARGB like Android).
enum Tint: UInt32 {
    case pink = 0xFFFAB8DC
    case sky = 0xFF7FDCFD
    case yellow = 0xFFFDD95E
    case lav = 0xFFEDE6FA
}

/// Every post category. `expiryDays` drives auto-expiry; 0 = set from a date the member enters.
enum Cat: String, CaseIterable, Identifiable {
    case help = "help"
    case blood = "blood"
    case rooms = "rooms"
    case jobs = "jobs"
    case businesses = "businesses"
    case ourBusinesses = "ourBusinesses"
    case events = "events"
    case demise = "demise"
    case classifieds = "classifieds"
    case news = "news"
    case innovation = "innovation"
    case committee = "committee"
    case support = "support"
    case ladies = "ladies"
    case ladiesDiscount = "ladiesDiscount"
    case schoolBook = "school_book"
    case schoolUniform = "school_uniform"
    case schoolRideRequest = "school_ride_request"
    case schoolRideOffer = "school_ride_offer"
    case schoolTuition = "school_tuition"   // 2.8.0
    case schoolMadrasa = "school_madrasa"   // 2.8.0
    // 2.0.4: work / school carpool for members (separate from the parents' school pick-up & drop)
    case carpoolOffer = "carpool_offer"
    case carpoolRequest = "carpool_request"
    // 2.8.5: Help & Volunteer tiles. Both expire on the member's travel date (mandatory). Hajj & Umrah posts show on Home; Carry for me never does.
    case hajj = "hajj"
    case carry = "carry"
    case gems = "gems"   // 2.8.7 Hidden Gems member places (Fun & Fitness; admin approval, 365 days, never on Home)
    case freebies = "freebies"   // 2.9.0 Freebies inside Market (hidden from Home)
    case memberPicks = "member_picks"   // 2.9.4 Help & Volunteer (30d, hidden from Home)
    case seniorTravel = "senior_travel"   // 2.9.4 Help & Volunteer (travel date, hidden from Home)

    var id: String { rawValue }

    var label: String {
        switch self {
        case .help: return "Help"
        case .blood: return "Blood Needed"
        case .rooms: return "Rooms for Rent"
        case .jobs: return "Jobs"
        case .businesses: return "Offers & Deals"
        case .ourBusinesses: return "Our Businesses"
        case .events: return "Events"
        case .demise: return "Demise News"
        case .classifieds: return "Classifieds"
        case .news: return "News"
        case .innovation: return "Knowledge"   // 2.8.5: Innovation tile renamed Knowledge (Tips are these posts)
        case .committee: return "Committee"
        case .support: return "Support Thekkepuram"
        case .ladies: return "Ladies Only"
        case .ladiesDiscount: return "Ladies Discounts"
        case .schoolBook: return "School books"
        case .schoolUniform: return "School uniforms"
        case .schoolRideRequest: return "Pick-up & drop request"
        case .schoolRideOffer: return "Pick-up & drop offer"
        case .schoolTuition: return "Home Tuition"
        case .schoolMadrasa: return "Madrasa"
        case .carpoolOffer: return "Carpool offer"
        case .carpoolRequest: return "Carpool request"
        case .hajj: return "Hajj & Umrah companions"   // 2.8.5
        case .carry: return "Carry for me"
        case .gems: return "Hidden Gems"
        case .freebies: return "Freebies"
        case .memberPicks: return "Member Picks"
        case .seniorTravel: return "Senior Travel"
        }
    }

    var emoji: String {
        switch self {
        case .help: return "🤝"
        case .blood: return "🩸"
        case .rooms: return "🛏️"
        case .jobs: return "💼"
        case .businesses: return "🏪"
        case .ourBusinesses: return "🏢"
        case .events: return "📅"
        case .demise: return "🕊️"
        case .classifieds: return "🏷️"
        case .news: return "📰"
        case .innovation: return "💡"
        case .committee: return "👥"
        case .support: return "💜"
        case .ladies: return "👩"
        case .ladiesDiscount: return "🛍️"
        case .schoolBook: return "📚"
        case .schoolUniform: return "👕"
        case .schoolRideRequest: return "🚸"
        case .schoolRideOffer: return "🚗"
        case .schoolTuition: return "🧑‍🏫"
        case .schoolMadrasa: return "🕌"
        case .carpoolOffer: return "🚘"
        case .carpoolRequest: return "🙋"
        case .hajj: return "🕋"   // 2.8.5
        case .carry: return "🧳"
        case .gems: return "💎"
        case .freebies: return "🎁"
        case .memberPicks: return "👍"
        case .seniorTravel: return "✈️"
        }
    }

    var tint: Tint {
        switch self {
        case .help, .jobs, .ourBusinesses, .demise, .news, .schoolUniform, .schoolRideOffer, .schoolTuition, .gems, .freebies, .seniorTravel: return .sky
        case .blood, .events, .classifieds, .ladies, .ladiesDiscount, .schoolRideRequest, .carry, .memberPicks: return .pink
        case .rooms, .businesses, .innovation, .schoolBook, .carpoolOffer, .carpoolRequest, .schoolMadrasa, .hajj: return .yellow
        case .committee, .support: return .lav
        }
    }

    var expiryDays: Int {
        switch self {
        case .help: return 14
        case .blood: return 3
        case .rooms, .jobs, .classifieds, .news, .carpoolOffer, .carpoolRequest, .freebies, .memberPicks: return 30
        case .businesses, .ourBusinesses, .gems: return 365
        case .events, .ladiesDiscount, .hajj, .carry, .seniorTravel: return 0   // 2.8.5 / 2.9.4: travel posts end on the travel date
        case .demise: return 7
        case .innovation: return 180
        case .committee, .support: return 3650
        case .ladies, .schoolBook, .schoolUniform, .schoolRideRequest, .schoolRideOffer, .schoolTuition, .schoolMadrasa: return 60
        }
    }

    var ladiesOnly: Bool { self == .ladies || self == .ladiesDiscount }
    var adminPostOnly: Bool { self == .committee || self == .support }
    var canClose: Bool {
        switch self {
        case .help, .blood, .rooms, .jobs, .classifieds, .schoolBook, .schoolUniform, .schoolRideRequest, .schoolRideOffer,
             .carpoolOffer, .carpoolRequest, .schoolTuition, .schoolMadrasa, .hajj, .carry, .freebies, .memberPicks, .seniorTravel: return true
        default: return false
        }
    }
    var isSchool: Bool { rawValue.hasPrefix("school_") }
    var isRide: Bool { self == .schoolRideRequest || self == .schoolRideOffer }
    var isCarpool: Bool { self == .carpoolOffer || self == .carpoolRequest }
    /// 2.8.5: posts that expire on their travel date (Hajj & Umrah companions, Carry for me)
    var isTravel: Bool { self == .hajj || self == .carry || self == .seniorTravel }

    /// 2.9.4: Short 1-line explanation shown directly under every category title.
    var subtitle: String {
        switch self {
        case .help: return "Ask for or offer a helping hand in the UAE"
        case .blood: return "Urgent blood donor requests from our community"
        case .rooms: return "Rooms, bed spaces, partitions and flats for rent"
        case .jobs: return "UAE job openings and members looking for work"
        case .businesses: return "Special offers and deals from member businesses"
        case .ourBusinesses: return "Directory of businesses run by our members"
        case .events: return "Community gatherings, programmes and family events"
        case .demise: return "Condolence notices and Janaza prayer details"
        case .classifieds: return "Buy, sell or give away items with members"
        case .news: return "Community updates and important UAE news"
        case .innovation: return "Quran, Hadith, helpful tips and daily knowledge"
        case .committee: return "Official notices from the FCB Dubai committee"
        case .support: return "Community welfare and support initiatives"
        case .ladies: return "Safe community space exclusively for our sisters"
        case .ladiesDiscount: return "Exclusive discounts and offers for our sisters"
        case .schoolBook: return "Share or find used school textbooks"
        case .schoolUniform: return "Pass on or find school uniforms"
        case .schoolRideRequest, .schoolRideOffer: return "Trusted school pick-up and drop sharing"
        case .schoolTuition: return "Home tuition teachers and study support"
        case .schoolMadrasa: return "Madrasa classes and Islamic studies for kids"
        case .carpoolOffer, .carpoolRequest: return "Share daily commutes and rides across the UAE"
        case .hajj: return "Connect with members travelling for Hajj or Umrah"
        case .carry: return "Free help carrying small parcels or documents between UAE & Kerala"
        case .gems: return "Favourite places and hidden gems shared by members"
        case .freebies: return "Free items, giveaways, events and community offers"
        case .memberPicks: return "Trusted services, shops and places recommended by members"
        case .seniorTravel: return "Find a member on the same UAE–Kerala flight to help elderly parents"
        }
    }

    static func of(_ id: String?) -> Cat { Cat(rawValue: id ?? "") ?? .help }

    /// Categories a member can pick on the general Create Post screen.
    static let postable: [Cat] = [.help, .blood, .rooms,   // 3.0.0: Blood is back (Emergency and Help & Blood)
                                   .jobs, .businesses, .events, .demise, .classifieds, .news, .innovation,
                                  .carpoolOffer, .carpoolRequest, .hajj, .carry, .freebies, .memberPicks, .seniorTravel]   // 2.8.5, 2.9.0, 2.9.4
}

let MEMBER_PICK_TAGS: [String] = [
    "Doctors", "Mechanic", "PRO / Typing", "Shops", "Restaurants", "Tailors",
    "AC / Home Repair", "Tutors", "Driving", "Movers", "Travel", "Other",
]

func sectionSubtitle(_ key: String) -> String? {
    switch key {
    case "all": return "Latest posts from across the community"
    case "market": return "Supermarket prices, member deals and freebies"
    case "ourthekkepuram": return "Our heritage, family diaries and community podcast"
    case "helpvol": return "Help, volunteering, travel companions and trusted picks"
    case "roomsrides": return "Rooms, daily rides and affordable UAE areas"
    case "funfit": return "Games, walking club, sports, tools and hidden gems"
    case "volunteer": return "Join hands for community volunteering opportunities"
    case "carpool": return "Share daily commutes and rides across the UAE"
    case "supermarket": return "Weekly flyers and daily supermarket prices"
    case "govt": return "Official UAE rules, advisories and public updates"
    case "school": return "Books, uniforms, school rides, tuition and madrasa"
    case "sports": return "Join friendly cricket, football and badminton games"
    case "ladies": return "Safe community space exclusively for our sisters"
    case "biz": return "Find businesses owned and run by our members"
    case "flights": return "Compare UAE–Kerala flight fares by date"
    case "walkers": return "Daily step goals and friendly walking challenges"
    case "funtime": return "Light games, quizzes and community fun"
    case "podcast": return "Stories and talks from our Thekkepuram family"
    case "history": return "Memories and heritage of Kuttichira & Thekkepuram"
    case "diaries": return "Photos and cherished moments shared by members"
    case "uaeguide": return "Essential tips for members newly arrived in the UAE"
    default: return nil
    }
}

/// Notification preference keys (Settings + background checks). Locked ones are not listed here.
enum NotifKeys {
    static let events = "events"
    static let jobs = "jobs"
    static let rooms = "rooms"
    static let blood = "blood"
    static let classifieds = "classifieds"
    static let school = "school"
    static let businesses = "businesses"
    static let news = "news"
    static let help = "help"
    static let ladies = "ladies"
    static let rates = "rates"
    static let digest = "digest"
    static let bigmove = "bigmove"   // 2.5.0 #94 automatic >5% gold / exchange move alert (topic alert_bigmove)
    static let carpool = "carpool"
    // 2.0.5: one switch per tab
    static let innovation = "innovation"
    static let volunteer = "volunteer"
    static let govt = "govt"
    static let walkers = "walkers"
    static let members = "members"      // admins: new member waiting for approval

    /// label to key, in the order shown in Settings
    static let choices: [(String, String)] = [
        ("Jobs", jobs), ("Rooms for rent", rooms), ("Blood requests (my group)", blood),
        ("Help requests", help), ("Classifieds", classifieds), ("School", school),
        ("Offers & Deals", businesses), ("News", news), ("Carpool", carpool),
        // 2.0.5
        ("Knowledge (Tips)", innovation), ("Volunteer", volunteer), ("UAE Govt Announcements", govt), ("Walkers", walkers),
    ]

    static func forCategory(_ c: Cat) -> String? {
        switch c {
        case .jobs: return jobs
        case .rooms: return rooms
        case .blood: return blood
        case .help: return help
        case .classifieds: return classifieds
        case .businesses, .ourBusinesses: return businesses
        case .innovation: return innovation
        case .news, .committee, .support: return news
        case .ladies, .ladiesDiscount: return ladies
        case .events: return events
        case .demise: return nil
        case .carpoolOffer, .carpoolRequest: return carpool
        default: return c.isSchool ? school : nil
        }
    }
}

func notifLabel(_ key: String) -> String { NotifKeys.choices.first { $0.1 == key }?.0 ?? key }

/// 2.0.4 Demise News: the relative's WhatsApp number is entered with a country code (any country).
struct Country: Hashable { let name: String; let dial: String }

let COUNTRIES: [Country] = [
    Country(name: "UAE", dial: "971"), Country(name: "India", dial: "91"), Country(name: "Saudi Arabia", dial: "966"),
    Country(name: "Oman", dial: "968"), Country(name: "Qatar", dial: "974"), Country(name: "Kuwait", dial: "965"),
    Country(name: "Bahrain", dial: "973"), Country(name: "UK", dial: "44"), Country(name: "USA / Canada", dial: "1"),
    Country(name: "Other (type the code)", dial: ""),
]

/// 2.0.4 Flights: UAE origins and Kerala / Mangalore destinations (Travelpayouts cached fares).
struct Airport: Hashable { let code: String; let city: String; let chip: String }

let FLIGHT_ORIGINS: [Airport] = [
    Airport(code: "DXB", city: "Dubai", chip: "Dubai DXB"), Airport(code: "SHJ", city: "Sharjah", chip: "Sharjah SHJ"),
    Airport(code: "AUH", city: "Abu Dhabi", chip: "Abu Dhabi AUH"),
    Airport(code: "RKT", city: "Ras Al Khaimah", chip: "Ras Al Khaimah RKT"), Airport(code: "DWC", city: "Al Maktoum", chip: "Al Maktoum DWC"),
]
let FLIGHT_DESTS: [Airport] = [
    Airport(code: "CCJ", city: "Calicut", chip: "Calicut CCJ"), Airport(code: "CNN", city: "Kannur", chip: "Kannur CNN"),
    Airport(code: "COK", city: "Kochi", chip: "Kochi COK"), Airport(code: "IXE", city: "Mangalore", chip: "Mangalore IXE"),
]
/// Travelpayouts / Aviasales affiliate marker for Book links (not an ad: a plain link-out).
let TP_MARKER = "818436"
