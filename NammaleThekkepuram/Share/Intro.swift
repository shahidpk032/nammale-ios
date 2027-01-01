import Foundation

// 2.0.4 WhatsApp texts (port of share/Outbound.kt introFor / condolence / contactFor). Foundation only.
extension Outbound {
    /// Auto intro sent to the poster, tailored to the category and the post (2.0.4). Always includes the app link.
    /// Demise News is the exception: its WhatsApp button is the condolence message (see `condolence()`).
    static func introFor(_ p: Post) -> String {
        if p.cat == .demise { return condolence() }
        // 2.3.0 #53: Job Portal jobs get a clean application message (no app name, no link)
        if (p.x["jobPortal"] as? Bool) == true || (p.x["externalJob"] as? Bool) == true {
            return "Hi,\n\nI am writing to apply for the \(p.title.trimmed) position. Please find attached my CV for your consideration. I would welcome the opportunity to discuss my application.\n\nThank you."
        }
        let me = Graph.me.fullName.ifBlank("a member")
        let t = "'\(p.title.trimmed)'"
        let app = "on the Nammale Thekkepuram app"
        func opt(_ v: String, _ f: (String) -> String) -> String { v.isBlank ? "" : f(v) }
        let body: String
        if let reqType = requestTypeLabel(p) {
            body = "I saw your \(reqType) request \(t) \(app). Are you still looking? I can share details."
        } else {
        switch p.cat {
        case .help: body = "I saw your help request \(t) \(app). I would like to help. How can I support?"
        case .blood: body = "I saw your blood request \(t) \(app)\(opt(p.xs("bloodGroup")) { " (\($0))" }). I would like to help. Is blood still needed?"
        case .rooms: body = "I saw your room for rent post \(t) \(app). Is it still available? Please share the details."
        case .jobs: body = "I saw your job post \(t)\(opt(p.xs("role")) { " for the \($0) role" }). I am interested. Is the position still open?"
        case .businesses, .ourBusinesses: body = "I found your business post \(t) \(app). I would like to know more about your products and services."
        case .events: body = "I saw your event \(t) \(app)\(p.isEidEvent ? " on Eid Day" : opt(p.xs("eventDate")) { " on \($0)" }). Please share more details."
        case .classifieds: body = "I saw your classified ad \(t) \(app). Is it still available?"
        case .news: body = "I read your news post \(t) \(app) and would like to know more."
        case .innovation: body = "I saw your tip \(t) \(app). I find it useful and would like to know more."
        case .committee: body = "I saw the committee notice \(t) \(app) and have a question."
        case .support: body = "I saw the Support Thekkepuram post \(t) \(app). I would like to support. Please share details."
        case .ladies: body = "I saw your post \(t) in Ladies Only \(app) and would like to know more."
        case .ladiesDiscount: body = "I saw your discount offer \(t) in Ladies Only \(app). Is the offer still valid?"
        case .schoolBook: body = "I saw your school book listing \(t) \(app). Is it still available?"
        case .schoolUniform: body = "I saw your school uniform listing \(t) \(app). Is it still available?"
        case .schoolRideRequest: body = "I saw your school pick-up & drop request\(opt(p.xs("school")) { " for \($0)" }) \(app). I may be able to help."
        case .schoolRideOffer: body = "I saw your school pick-up & drop offer\(opt(p.xs("school")) { " for \($0)" }) \(app). Is a seat still free?"
        case .carpoolOffer: body = "I saw your carpool offer\(route(p)) \(app). Is a seat still available?"
        case .carpoolRequest: body = "I saw your carpool request\(route(p)) \(app). I am going that way and can offer a ride."
        case .schoolTuition: body = "I saw your home tuition post \(t) \(app). I would like to know more."   // 2.8.0
        case .schoolMadrasa: body = "I saw your madrasa post \(t) \(app). I would like to know more."
        case .hajj: body = "I saw your \(p.xs("tripType").ifBlank("Hajj / Umrah")) post \(t) \(app). I am going around the same time, can we connect?"   // 2.8.5
        case .carry: body = "I saw your Carry for me post \(t) \(app). Could you help me carry a small item? Please let me know."
        case .gems: body = "I saw your Hidden Gems place \(t) \(app). Thanks for sharing, I would like to know more."   // 2.8.7
        case .freebies: body = "I saw your freebie post \(t). Is it still available?"   // 2.9.0
        case .memberPicks: body = "I saw your Member Picks recommendation \(t) and would like to know more."   // 2.9.4
        case .seniorTravel: body = "I saw your Senior Travel flight companion post \(t). I may be able to help or connect."   // 2.9.4
        case .demise: body = ""
        }
        }
        // next build: job applications (Jobs and Job Seekers WhatsApp) never mention the app and carry no app link
        if p.cat == .jobs || p.cat == .freebies { return "Assalamu Alaikum, I'm \(me). \(body)" }
        return "Assalamu Alaikum, I'm \(me). \(body)\n\(Links.post(p.id))"
    }

    /// 3.0.8 Build 77: detect request / wanted / looking-for posts so WhatsApp says "Are you still looking?" instead of "Is it still available?".
    private static func requestTypeLabel(_ p: Post) -> String? {
        let titleLow = p.title.lowercased()
        let postType = p.xs("postType").lowercased().trimmed
        let listType = p.xs("listingType").lowercased().trimmed
        let mode = p.xs("mode").lowercased().trimmed
        let flagged = p.isSeeker
            || (p.x["wanted"] as? Bool) == true
            || (p.x["need"] as? Bool) == true
            || (p.x["isRequest"] as? Bool) == true
            || ["request", "wanted", "need", "looking", "seeker"].contains(postType)
            || ["request", "wanted", "need", "looking"].contains(listType)
            || ["request", "wanted", "need"].contains(mode)
        let kwMatch = ["looking for", "looking", "need", "wanted", "request", "required", "seeking"].contains { titleLow.contains($0) }
        guard flagged || kwMatch else { return nil }
        switch p.cat {
        case .rooms: return "room"
        case .jobs: return "job"
        case .classifieds: return CarLogic.isCar(p) ? "car" : "item"
        case .carpoolOffer, .schoolRideOffer: return "ride"
        case .schoolBook: return "school book"
        case .schoolUniform: return "school uniform"
        case .freebies: return "freebie"
        default: return nil
        }
    }

    private static func route(_ p: Post) -> String {
        let from = p.xs("carpoolFrom"), to = p.xs("carpoolTo"), time = p.xs("carpoolTime")
        let r = !from.isBlank && !to.isBlank ? " from \(from) to \(to)" : ""
        return r + (time.isBlank ? "" : " at \(time)")
    }

    /// 2.0.5 Demise News: the condolence message, signed with the sender's first and last name only
    /// (first and last word of fullName). No link, no app name, no dash.
    static func condolence() -> String { condolenceText(Graph.me.fullName) }

    nonisolated static func condolenceText(_ fullName: String) -> String {
        let w = fullName.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let name = w.isEmpty ? "" : w.count == 1 ? w[0] : "\(w.first!) \(w.last!)"
        return "Innalillahi wa inna ilayhi rajioon. Allahumma yarhamhu." + (name.isEmpty ? "" : "\n\n\(name)")
    }

    /// WhatsApp number for a post's contact buttons: on Demise News ONLY the relative's number entered on the post
    /// (never the poster's contactPhone), else the poster's.
    static func contactFor(_ p: Post) -> String { p.cat == .demise ? p.xs("familyContact").trimmed : p.xs("altPhone").ifBlank(p.contactPhone) }   // 2.3.0 #47

    /// Demise News: Call / Condolence / "Send condolence on WhatsApp" show only when a relative's number was entered.
    /// Every other category always shows its contact buttons.
    static func showsDirectContact(_ p: Post) -> Bool { p.cat != .demise || !p.xs("familyContact").trimmed.isBlank }
}
