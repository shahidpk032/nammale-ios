import UserNotifications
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
            isMemberMade: HomeFeedLogic.memberMade(p),
            isLadiesOnly: p.ladiesOnly || p.category == "ladies" || p.category == "ladiesDiscount"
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
        OffHomeNudge294.markCategoryOpened(k, nowMs: nowMs)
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


/// 2.9.4: Usage-based gentle nudge for off-Home categories.
/// Strictly uses private on-device signals + Cloudflare ReadCache ONLY (zero Firebase/Firestore reads).
enum OffHomeNudge294 {
    struct Candidate {
        let key: String
        let route: String
        let title: String
        let body: String
        let latestAt: Int64
    }

    static let cooldownMs: Int64 = 48 * 60 * 60 * 1000
    static let offHomeCats: [(String, String, String)] = [
        ("freebies", "cat/freebies", "Freebies"),
        ("govt", "govt", "UAE Govt Announcements"),
        ("member_picks", "cat/member_picks", "Member Picks"),
        ("senior_travel", "cat/senior_travel", "Senior Travel"),
        ("gems", "cat/gems", "Hidden Gems"),
        ("carry", "cat/carry", "Carry for me"),
        ("classifieds", "cat/classifieds", "Classifieds"),
        ("innovation", "cat/innovation", "Knowledge"),
        ("businesses", "cat/businesses", "Offers & Deals"),
    ]

    static func isQuietHours(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Bool {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Dubai") ?? .current
        let h = cal.component(.hour, from: Date(timeIntervalSince1970: TimeInterval(nowMs) / 1000.0))
        return h >= 22 || h < 7
    }

    static func markCategoryOpened(_ key: String, nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) {
        let k = key.lowercased()
        let d = UserDefaults.standard
        d.set(nowMs, forKey: "nt294_open_" + k)
        d.set(0, forKey: "nt294_ign_" + k)
    }

    private static func canDeliverAlert(sentTimestamps: [Int64], nowMs: Int64, inQuietHours: Bool) -> Bool {
        if inQuietHours { return false }
        let last48h = sentTimestamps.filter { nowMs - $0 < cooldownMs }
        if !last48h.isEmpty { return false }
        let last7d = sentTimestamps.filter { nowMs - $0 < 7 * 24 * 60 * 60 * 1000 }
        return last7d.count < 3
    }

    static func pickBest(
        candidates: [Candidate],
        visitsByCat: [String: Int],
        lastVisitedByCat: [String: Int64],
        ignoredByCat: [String: Int],
        sentTimestamps: [Int64],
        nowMs: Int64,
        inQuietHours: Bool
    ) -> Candidate? {
        guard canDeliverAlert(sentTimestamps: sentTimestamps, nowMs: nowMs, inQuietHours: inQuietHours) else { return nil }
        let eligible = candidates.filter { c in
            let ign = ignoredByCat[c.key] ?? 0
            let lastV = lastVisitedByCat[c.key] ?? 0
            return ign < 2 && c.latestAt > lastV && (nowMs - lastV) >= cooldownMs
        }
        return eligible.max { a, b in
            let va = visitsByCat[a.key] ?? 0
            let vb = visitsByCat[b.key] ?? 0
            return va != vb ? va < vb : a.latestAt < b.latestAt
        }
    }

    /// Checks Cloudflare ReadCache ONLY (0 Firestore reads) and schedules one gentle local nudge if eligible.
    @MainActor
    static func maybeNotify(nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) async {
        if isQuietHours(nowMs: nowMs) { return }
        let d = UserDefaults.standard
        let cutoff = nowMs - 14 * 24 * 60 * 60 * 1000
        let sent = (d.string(forKey: "nt294_sent_ts") ?? "")
            .split(separator: ",").compactMap { Int64($0) }.filter { $0 >= cutoff && $0 <= nowMs }
        guard canDeliverAlert(sentTimestamps: sent, nowMs: nowMs, inQuietHours: false) else { return }

        // Strictly Cloudflare ReadCache only — zero Firestore reads.
        let cachedPosts = await ReadCache.posts() ?? []
        let cachedGovt = await ReadCache.govt() ?? []
        if cachedPosts.isEmpty && cachedGovt.isEmpty { return }

        var visits: [String: Int] = [:]
        var lastVis: [String: Int64] = [:]
        var ignored: [String: Int] = [:]
        var cands: [Candidate] = []

        for (key, route, label) in offHomeCats {
            let vList = (d.string(forKey: "nt290_v_" + key) ?? "")
                .split(separator: ",").compactMap { Int64($0) }.filter { $0 >= cutoff && $0 <= nowMs }
            visits[key] = vList.count
            let opened = Int64(d.object(forKey: "nt294_open_" + key) as? Int64 ?? 0)
            lastVis[key] = max(opened, vList.max() ?? 0)
            ignored[key] = d.integer(forKey: "nt294_ign_" + key)

            if key == "govt" {
                if let newest = cachedGovt.max(by: { $0.publishedAt < $1.publishedAt }), newest.publishedAt > 0 {
                    cands.append(Candidate(key: key, route: route, title: "New in UAE Govt Announcements", body: String(newest.title.prefix(90)), latestAt: newest.publishedAt))
                }
            } else {
                if let newest = cachedPosts.filter({ $0.category == key && $0.status == "approved" }).max(by: { $0.createdAt < $1.createdAt }), newest.createdAt > 0 {
                    cands.append(Candidate(key: key, route: route, title: "Fresh in \(label)", body: String(newest.title.prefix(90)), latestAt: newest.createdAt))
                }
            }
        }

        guard let pick = pickBest(candidates: cands, visitsByCat: visits, lastVisitedByCat: lastVis, ignoredByCat: ignored, sentTimestamps: sent, nowMs: nowMs, inQuietHours: false) else { return }

        let content = UNMutableNotificationContent()
        content.title = pick.title
        content.body = pick.body
        content.sound = .default
        content.userInfo = ["route": pick.route]
        let req = UNNotificationRequest(identifier: "nt294_nudge_" + pick.key, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false))
        try? await UNUserNotificationCenter.current().add(req)

        let nextSent = (sent + [nowMs]).suffix(20)
        d.set(nextSent.map(String.init).joined(separator: ","), forKey: "nt294_sent_ts")
        d.set((ignored[pick.key] ?? 0) + 1, forKey: "nt294_ign_" + pick.key)
    }
}
