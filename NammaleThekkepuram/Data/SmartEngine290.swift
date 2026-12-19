import Foundation
import FirebaseMessaging

/// 2.9.0 app-layer helpers connecting V290Logic with Post, UserDefaults, and silent FCM topics.
enum HomeAllowlist290 {
    static func allowedOnHome(_ p: Post) -> Bool {
        let hide = (p.x["hideFromHome"] as? Bool) == true
        let ruleAlert = (p.x["ruleAlert"] as? Bool) == true
            || (p.x["uaeRuleAlert"] as? Bool) == true
            || (p.x["source"] as? String) == "rule_alert"
            || (p.x["source"] as? String) == "uae_rule_alert"
            || (p.x["kind"] as? String) == "rule_alert"
        let localNews = (p.x["localNews"] as? Bool) == true
        let extJob = (p.x["jobPortal"] as? Bool) == true
            || (p.x["externalJob"] as? Bool) == true
            || (p.x["source"] as? String) == "job_portal"
        return HomeAllowlistLogic290.allowed(
            category: p.category,
            hideFromHome: hide,
            isAuto: p.isAuto,
            isRuleAlert: ruleAlert,
            isLocalNews: localNews,
            isExternalJob: extJob,
            isMemberMade: HomeFeedLogic.memberMade(p)
        )
    }

    static func allowedOnViewAll(_ p: Post) -> Bool { allowedOnHome(p) }
}

enum PostLimit290 {
    static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    static func countToday(posts: [Post], uid: String, nowMs: Int64 = PostLimit290.nowMs()) -> Int {
        guard !uid.isEmpty else { return 0 }
        let today = PostLimitLogic290.dubaiDayKey(nowMs: nowMs)
        return posts.filter { $0.posterUid == uid && $0.createdAt > 0 && PostLimitLogic290.dubaiDayKey(nowMs: $0.createdAt) == today }.count
    }

    static func localTodayCount(uid: String, nowMs: Int64 = PostLimit290.nowMs()) -> Int {
        guard !uid.isEmpty else { return 0 }
        let d = UserDefaults.standard
        let day = PostLimitLogic290.dubaiDayKey(nowMs: nowMs)
        return d.string(forKey: "pl290_day_\(uid)") == day ? d.integer(forKey: "pl290_cnt_\(uid)") : 0
    }

    static func recordLocalPost(uid: String, nowMs: Int64 = PostLimit290.nowMs()) {
        guard !uid.isEmpty else { return }
        let d = UserDefaults.standard
        let day = PostLimitLogic290.dubaiDayKey(nowMs: nowMs)
        let prev = d.string(forKey: "pl290_day_\(uid)") == day ? d.integer(forKey: "pl290_cnt_\(uid)") : 0
        d.set(day, forKey: "pl290_day_\(uid)")
        d.set(prev + 1, forKey: "pl290_cnt_\(uid)")
    }
}

enum SmartEngine290 {
    static let topicSupermarket = "smart_supermarket"
    static let topicFreebies = "smart_freebies"
    private static let windowMs: Int64 = 14 * 24 * 3600 * 1000

    private static func loadVisits(_ key: String, nowMs: Int64) -> [Int64] {
        let raw = UserDefaults.standard.string(forKey: "sm290_v_\(key)") ?? ""
        let cutoff = nowMs - windowMs
        return raw.split(separator: ",").compactMap { Int64($0) }.filter { $0 >= cutoff && $0 <= nowMs }
    }

    static func recordVisit(_ section: String) {
        let k = section.lowercased()
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let next = Array((loadVisits(k, nowMs: nowMs) + [nowMs]).suffix(40))
        UserDefaults.standard.set(next.map(String.init).joined(separator: ","), forKey: "sm290_v_\(k)")
        syncTopics(nowMs: nowMs)
    }

    static func syncTopics(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let d = UserDefaults.standard
        let smActive = loadVisits("supermarket", nowMs: nowMs).count >= 3
        let frActive = loadVisits("freebies", nowMs: nowMs).count >= 3
        if d.bool(forKey: "sm290_sub_sm") != smActive {
            if smActive { Messaging.messaging().subscribe(toTopic: topicSupermarket) }
            else { Messaging.messaging().unsubscribe(fromTopic: topicSupermarket) }
            d.set(smActive, forKey: "sm290_sub_sm")
        }
        if d.bool(forKey: "sm290_sub_fr") != frActive {
            if frActive { Messaging.messaging().subscribe(toTopic: topicFreebies) }
            else { Messaging.messaging().unsubscribe(fromTopic: topicFreebies) }
            d.set(frActive, forKey: "sm290_sub_fr")
        }
    }

    static func spiritualTip(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> AdaptiveTip290? {
        let score = loadVisits("quran", nowMs: nowMs).count
            + loadVisits("hadith", nowMs: nowMs).count
            + loadVisits("prayer", nowMs: nowMs).count
        guard score >= 4 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? TimeZone(secondsFromGMT: 4 * 3600)!
        let d = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
        let dow = cal.component(.weekday, from: d)
        let hour = cal.component(.hour, from: d)
        if dow == 1 && hour >= 16 {
            return AdaptiveTip290(tag: "Sunnah Fasting", title: "Monday Sunnah Fast tomorrow", body: "Tomorrow is Monday — a gentle reminder for the Sunnah fast, if you wish to intend it tonight.")
        }
        if dow == 4 && hour >= 16 {
            return AdaptiveTip290(tag: "Sunnah Fasting", title: "Thursday Sunnah Fast tomorrow", body: "Tomorrow is Thursday — a blessed day for Sunnah fasting.")
        }
        if (6...11).contains(hour) {
            return AdaptiveTip290(tag: "Did you know?", title: "Salat al-Duha — 2 Rak'ahs", body: "Praying 2 rak'ahs after sunrise gives shukr (charity) for all 365 joints in your body.")
        }
        if hour >= 20 {
            return AdaptiveTip290(tag: "Did you know?", title: "Surah Al-Mulk before sleep", body: "Reciting Surah Al-Mulk each night is a quiet protection and comfort before resting.")
        }
        return AdaptiveTip290(tag: "Did you know?", title: "Morning & Evening Adhkar", body: "A few calm minutes of morning and evening adhkar brings barakah and peace to the day.")
    }

    private static let jobsTips: [AdaptiveTip290] = [
        AdaptiveTip290(tag: "UAE Job Tip", title: "Keep your CV UAE-ready", body: "Put your UAE mobile, visa status, and notice period in the top 3 lines of your CV so recruiters see it right away."),
        AdaptiveTip290(tag: "UAE Job Tip", title: "Best time to apply", body: "Applying between 7:30 and 9:30 AM Dubai time puts your email near the top when HR teams start their morning."),
        AdaptiveTip290(tag: "UAE Job Tip", title: "Follow up politely", body: "A short 2-line LinkedIn or email follow-up a few days after applying helps your profile stand out."),
    ]

    private static let roomsTips: [AdaptiveTip290] = [
        AdaptiveTip290(tag: "UAE Rooms Tip", title: "Check Ejari & utilities early", body: "Always confirm whether DEWA, Wi-Fi, and chiller are included before paying a deposit."),
        AdaptiveTip290(tag: "UAE Rooms Tip", title: "Visit in person first", body: "View the room in person and agree on notice period and deposit refund terms clearly."),
    ]

    private static let schoolTip = AdaptiveTip290(tag: "UAE School Tip", title: "Swap books & uniforms early", body: "Posting needed books or uniforms a few weeks before term starts helps families match faster.")
    private static let bizTip = AdaptiveTip290(tag: "Community Tip", title: "Clear photos & emirate", body: "Listings with clear photos, price, and exact area get faster responses from nearby members.")

    static func categoryTip(_ categoryId: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> AdaptiveTip290? {
        let k = categoryId.lowercased()
        guard loadVisits(k, nowMs: nowMs).count >= 3 else { return nil }
        let daySeed = Int(nowMs / (24 * 3600 * 1000))
        switch k {
        case Cat.jobs.rawValue: return jobsTips[daySeed % jobsTips.count]
        case Cat.rooms.rawValue: return roomsTips[daySeed % roomsTips.count]
        case "school", Cat.schoolBook.rawValue, Cat.schoolUniform.rawValue: return schoolTip
        case Cat.businesses.rawValue, Cat.classifieds.rawValue: return bizTip
        default: return nil
        }
    }
}
