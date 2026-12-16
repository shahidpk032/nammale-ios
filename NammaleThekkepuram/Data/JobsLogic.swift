import Foundation

// =====================================================================================
// 2.8.4 Jobs | Job Seekers (approved previews jobs_split / jobs_seeker_check / jobs_got_job, 16 Dec 2026).
// posts.jobType = "vacancy" | "seeker"; a Jobs post without the field (every post before 2.8.4) is a vacancy.
// Seeker posts never expire; the Worker asks every 30 days (seekerPingAt), "Still looking" writes seekerOpenAt.
// "Got the job": gotJob = "outside" | "member" (+ helperUid / helperName); the Worker thanks the helper once.
// Pure rules (Foundation only, tested in CI by ci/JobsLogicTests.swift). Same rules as Android data/Jobs284.kt and the Worker (v284*).
// =====================================================================================
enum JobsLogic {
    static let vacancy = "vacancy"
    static let seeker = "seeker"
    static let day: Int64 = 86_400_000
    static let checkDays = 30
    static let checkMs: Int64 = 30 * 86_400_000
    static let gotOutside = "outside"
    static let gotMember = "member"
    static let neverMs: Int64 = 4_102_444_800_000
    static let jobsCat = "jobs"

    static func typeOf(_ jobType: String?) -> String {
        (jobType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == seeker ? seeker : vacancy
    }
    static func isSeeker(category: String, jobType: String?) -> Bool { category == jobsCat && typeOf(jobType) == seeker }

    /// Jobs tab (0) = vacancies, Job Seekers tab (1) = seekers. Other categories pass through.
    static func inTab(category: String, jobType: String?, tab: Int) -> Bool {
        if category != jobsCat { return true }
        let s = isSeeker(category: category, jobType: jobType)
        return tab == 1 ? s : !s
    }

    /// Card chip label: "Job Seeker" on seeker posts, the category label otherwise.
    static func label(category: String, jobType: String?, catLabel: String) -> String {
        isSeeker(category: category, jobType: jobType) ? "Job Seeker" : catLabel
    }

    static func fabRoute(_ tab: Int) -> String { tab == 1 ? "create?cat=jobs&jt=seeker" : "create?cat=jobs" }
    static func fabLabel(_ route: String?) -> String? {
        guard let r = route else { return nil }
        if r.hasPrefix("create?cat=jobs&jt=seeker") { return "I'm looking for work" }
        if r == "create?cat=jobs" { return "Post a job" }
        return nil
    }

    static func seekerFacts(_ role: String, _ experience: String) -> String {
        [role, experience].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The Worker's 30-day rule: due 30 days after the latest of going live, "Still looking" and the last reminder.
    static func checkDue(approvedAt: Int64, openAt: Int64, pingAt: Int64, now: Int64) -> Bool {
        let last = max(approvedAt, openAt, pingAt)
        return last > 0 && now - last >= checkMs
    }

    /// The in-app prompt shows while the latest reminder has no "Still looking" answer and the post is still up.
    static func promptPending(category: String, jobType: String?, closed: Bool, status: String, pingAt: Int64, openAt: Int64) -> Bool {
        isSeeker(category: category, jobType: jobType) && !closed && status == "approved" && pingAt > 0 && pingAt > openAt
    }

    /// "Nayeem Seethy" -> "Nayeem S." (same short name the Worker uses).
    static func shortName(_ full: String) -> String {
        let w = full.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if w.isEmpty { return "Member" }
        if w.count == 1 { return w[0] }
        return w[0] + " " + String(w[w.count - 1].prefix(1)).uppercased() + "."
    }

    static let thanksTitle = "Thank you for helping \u{1F932}"
    static func thanksBody(_ seekerName: String) -> String {
        shortName(seekerName) + " got a job with your help! JazakAllahu khairan, may Allah reward you."
    }

    /// Fields written on the seeker's own post for "Got the job" (rules: poster only, seeker posts only). nil = not allowed.
    static func gotJobFields(fromMember: Bool, helperUid: String, helperName: String, myUid: String) -> [String: Any]? {
        if !fromMember { return ["closed": true, "gotJob": gotOutside] }
        let h = helperUid.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.isEmpty || h == myUid { return nil }
        return ["closed": true, "gotJob": gotMember, "helperUid": h, "helperName": String(shortName(helperName).prefix(60))]
    }
}
