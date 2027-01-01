import Foundation

func check(_ cond: Bool, _ msg: String) {
    if !cond { fputs("FAIL: \(msg)\n", stderr); exit(1) }
}

// 1. 10-category Home allowlist
check(HomeAllowlistLogic290.allowed(category: "news", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "member news allowed")
check(!HomeAllowlistLogic290.allowed(category: "news", hideFromHome: false, isAuto: true, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "auto news excluded")
check(HomeAllowlistLogic290.allowed(category: "blood", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "blood allowed")
check(!HomeAllowlistLogic290.allowed(category: "committee", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "3.0.0: committee notes never on Home")
check(!HomeAllowlistLogic290.allowed(category: "committee", hideFromHome: false, isAuto: false, isRuleAlert: true, isLocalNews: false, isExternalJob: false, isMemberMade: false), "rule alert excluded")
check(HomeAllowlistLogic290.allowed(category: "freebies", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "member freebies allowed on Home in 2.9.6")
check(HomeAllowlistLogic290.allowed(category: "school_book", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "member school book allowed on Home in 2.9.6")
check(!HomeAllowlistLogic290.allowed(category: "ladies", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "ladies only kept off Home")
check(!HomeAllowlistLogic290.allowed(category: "help", hideFromHome: false, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true, isLadiesOnly: true), "ladiesOnly flag kept off Home")
check(!HomeAllowlistLogic290.allowed(category: "help", hideFromHome: true, isAuto: false, isRuleAlert: false, isLocalNews: false, isExternalJob: false, isMemberMade: true), "hideFromHome respected")

// 2. 5-posts/day member limit
check(PostLimitLogic290.canPost(todayCount: 4, isAdmin: false), "4 posts allowed")
check(!PostLimitLogic290.canPost(todayCount: 5, isAdmin: false), "6th post blocked for regular member")
check(PostLimitLogic290.canPost(todayCount: 5, isAdmin: true), "admin exempt")
check(PostLimitLogic290.limitMessage == "You did good today — let's start tomorrow!", "exact warm message")

// 3. Silent surprises & whispers
check(SurprisesLogic290.matchesHeritageQuery("Kuttichira"), "kuttichira matches")
check(SurprisesLogic290.matchesHeritageQuery("Thekkepuram"), "thekkepuram matches")
check(!SurprisesLogic290.matchesHeritageQuery("Dubai"), "dubai does not match")
check(SurprisesLogic290.malabarDishes.count >= 6, "malabar dishes populated")

// 4. Smart anti-disturbance gate
let now: Int64 = 1_797_660_000_000
let hr: Int64 = 3600 * 1000
let day: Int64 = 24 * hr
check(!SmartCapLogic290.canDeliverAlert(sentTimestamps: [], nowMs: now, inQuietHours: true, ignoredStreak: 0), "quiet hours blocks")
check(!SmartCapLogic290.canDeliverAlert(sentTimestamps: [], nowMs: now, inQuietHours: false, ignoredStreak: 2), "auto-backoff blocks")
check(SmartCapLogic290.canDeliverAlert(sentTimestamps: [], nowMs: now, inQuietHours: false, ignoredStreak: 0), "fresh allowed")
check(!SmartCapLogic290.canDeliverAlert(sentTimestamps: [now - 5 * hr], nowMs: now, inQuietHours: false, ignoredStreak: 0), "1/day cap")
check(!SmartCapLogic290.canDeliverAlert(sentTimestamps: [now - 2 * day, now - 4 * day, now - 6 * day], nowMs: now, inQuietHours: false, ignoredStreak: 0), "3/week cap")

print("V290Tests: ALL PASSED")
