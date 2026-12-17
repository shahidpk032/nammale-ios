import Foundation

// Store screenshots only. This whole file is compiled ONLY when the build setting SWIFT_ACTIVE_COMPILATION_CONDITIONS
// contains SCREENSHOTS (the "Store screenshots" CI job, on an iOS Simulator). Release / TestFlight builds never contain it.
// It shows an approved demo member with made-up sample posts, without touching Firebase or any real member's data.
#if SCREENSHOTS
enum DemoData {
    static let me: UserProfile = {
        var u = UserProfile()
        u.uid = "demo"; u.fullName = "Demo Member"; u.houseName = UserDefaults.standard.string(forKey: "ntHouse") ?? "Sample House";   // 2.8.6 screenshots: -ntHouse K shows the tharavad suggestions u.profession = "Engineer"; u.phone = "+971500000000"
        u.email = "demo@example.com"; u.emirate = "DXB"; u.area = "Al Nahda"; u.workplace = "Dubai"; u.gender = "male"; u.bloodGroup = "O+"
        u.status = "approved"; u.profileComplete = true; u.rulesAgreedAt = 1; u.rulesVersion = 1
        // 2.1.1 previews: family filled in, spouse linked, skills still empty (profile 91%)
        u.family = FamilyInfo(hasSpouse: true, kids: [FamilyKid(gender: Kid.son, ageGroup: Kid.child), FamilyKid(gender: Kid.daughter, ageGroup: Kid.adult)])
        u.spouseEmail = "wife@example.com"; u.linkedSpouseUid = "demo_wife"
        return u
    }()

    @MainActor static var state: SessionState {
        var s = SessionState(); s.gate = .approved; s.user = me; s.email = me.email; return s
    }

    private static func post(_ id: String, _ cat: Cat, _ title: String, _ desc: String, area: String, emirate: String = "DXB",
                             hoursAgo: Double, views: Int, x: Doc = [:], urgent: Bool = false, name: String) -> Post {
        var p = Post()
        p.id = id; p.category = cat.rawValue; p.title = title; p.description = desc; p.area = area; p.emirate = emirate
        p.posterUid = "u_" + id; p.posterName = name; p.status = "approved"; p.priority = urgent ? "urgent" : "normal"
        p.createdAt = nowMs() - Int64(hoursAgo * 3_600_000); p.approvedAt = p.createdAt
        p.expiresAt = nowMs() + 8 * 86_400_000; p.views = views; p.x = x
        return p
    }

    static let posts: [Post] = [
        post("demo1", .help, "Need a lift to Calicut airport on Friday", "Travelling with family, two bags. Happy to share fuel cost. Please call if you are going that way.", area: "Al Qusais", hoursAgo: 2, views: 41, name: "Member"),
        post("demo2", .blood, "O+ blood donor needed", "Required for a family member at the hospital. Please contact if you can donate this week.", area: "Karama", hoursAgo: 5, views: 88,
             x: ["bloodGroup": "O+", "hospital": "Rashid Hospital", "unitsNeeded": "2"], urgent: true, name: "Member"),
        post("demo3", .rooms, "Bed space available near Al Nahda metro", "Clean shared room, Wi-Fi and water included, walking distance to the metro. Family or working professionals.", area: "Al Nahda", emirate: "SHJ", hoursAgo: 9, views: 63,
             x: ["roomType": "Bed space", "rent": "450"], name: "Member"),
        post("demo4", .jobs, "Accountant needed, Sharjah", "Trading company looking for an accountant with UAE experience. Send your CV on WhatsApp.", area: "Sharjah", emirate: "SHJ", hoursAgo: 20, views: 120,
             x: ["role": "Accountant", "company": "Trading company"], name: "Member"),
        post("demo5", .events, "Community get-together this Saturday", "Families and friends meet for tea and a short programme. Everyone is welcome.", area: "Al Mamzar", hoursAgo: 30, views: 150,
             x: ["eventDate": "Sat 18 Dec, 5:00 PM", "venue": "Al Mamzar Park"], name: "Member"),
        post("demo6", .classifieds, "Study table and chair for sale", "Good condition, moving out. Pick-up from Deira.", area: "Deira", hoursAgo: 44, views: 37, name: "Member"),
        post("demo7", .news, "Weekend traffic update on Sheikh Zayed Road", "Expect slow traffic near Business Bay on Saturday morning. Plan your journey early.", area: "Dubai", hoursAgo: 52, views: 96, name: "Member"),
    ]

    /// 2.1.1 sample headcount: "12 attending · 8 adults, 4 kids"
    static let rsvps: [RsvpRow] = [
        RsvpRow(uid: "a", attending: true, familyComing: true, spouse: true, childKids: 2),
        RsvpRow(uid: "b", attending: true, familyComing: true, spouse: true, childKids: 1),
        RsvpRow(uid: "c", attending: true, familyComing: true, childKids: 1),
        RsvpRow(uid: "d", attending: true),
        RsvpRow(uid: "e", attending: true, familyComing: true, spouse: true, coupleKey: "e_f"),
        RsvpRow(uid: "f", attending: true, coupleKey: "e_f"),
    ]

    @MainActor static func list<T>(_ t: T.Type) -> [T]? {
        if t == Post.self { return posts as? [T] }
        if t == RsvpRow.self { return rsvps as? [T] }
        return nil
    }
    @MainActor static func single<T>(_ t: T.Type, id: String) -> T? { t == Post.self ? (posts.first { $0.id == id } as? T) : nil }
}
#endif
