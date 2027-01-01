import Foundation

// 2.8.4: unit tests for the Jobs | Job Seekers rules (swiftc Data/JobsLogic.swift main.swift)
var failures = 0
var count = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}
let now: Int64 = 1_800_000_000_000
let d = JobsLogic.day
// missing jobType = vacancy
expect(JobsLogic.isSeeker(category: "jobs", jobType: nil), false, "missing type is vacancy")
expect(JobsLogic.isSeeker(category: "jobs", jobType: "vacancy"), false, "vacancy")
expect(JobsLogic.isSeeker(category: "jobs", jobType: " Seeker "), true, "seeker (trim, case)")
expect(JobsLogic.isSeeker(category: "help", jobType: "seeker"), false, "only Jobs posts can be seekers")
// tabs
let posts: [(String, String, String?)] = [("a", "jobs", nil), ("b", "jobs", "vacancy"), ("c", "jobs", "seeker"), ("e", "jobs", "other")]
expect(posts.filter { JobsLogic.inTab(category: $0.1, jobType: $0.2, tab: 0) }.map { $0.0 }, ["a", "b", "e"], "Jobs tab")
expect(posts.filter { JobsLogic.inTab(category: $0.1, jobType: $0.2, tab: 1) }.map { $0.0 }, ["c"], "Job Seekers tab")
// labels and buttons
expect(JobsLogic.label(category: "jobs", jobType: "seeker", catLabel: "Jobs"), "Job Seeker", "seeker chip")
expect(JobsLogic.label(category: "jobs", jobType: nil, catLabel: "Jobs"), "Jobs", "vacancy chip")
expect(JobsLogic.fabLabel(JobsLogic.fabRoute(0)), "Post a job" as String?, "Jobs button")
expect(JobsLogic.fabLabel(JobsLogic.fabRoute(1)), "I'm looking for work" as String?, "Seekers button")
expect(JobsLogic.fabLabel("create?cat=rooms"), nil as String?, "other button")
expect(JobsLogic.seekerFacts(" Accountant ", "4 years UAE"), "Accountant · 4 years UAE", "seeker facts")
expect(JobsLogic.seekerFacts("Driver", ""), "Driver", "seeker facts no experience")
// 30-day check
let live = now - 30 * d
expect(JobsLogic.checkDue(approvedAt: live, openAt: 0, pingAt: 0, now: now), true, "due at 30 days")
expect(JobsLogic.checkDue(approvedAt: live + 1, openAt: 0, pingAt: 0, now: now), false, "not before 30 days")
expect(JobsLogic.checkDue(approvedAt: live, openAt: now - 2 * d, pingAt: 0, now: now), false, "Still looking resets")
expect(JobsLogic.checkDue(approvedAt: now - 60 * d, openAt: 0, pingAt: now - 29 * d, now: now), false, "no re-ask within 30 days")
expect(JobsLogic.checkDue(approvedAt: now - 60 * d, openAt: 0, pingAt: now - 30 * d, now: now), true, "re-ask after 30 days")
expect(JobsLogic.checkDue(approvedAt: 0, openAt: 0, pingAt: 0, now: now), false, "no dates")
// prompt
expect(JobsLogic.promptPending(category: "jobs", jobType: "seeker", closed: false, status: "approved", pingAt: now, openAt: now - d), true, "prompt pending")
expect(JobsLogic.promptPending(category: "jobs", jobType: "seeker", closed: false, status: "approved", pingAt: now, openAt: now + 1), false, "answered")
expect(JobsLogic.promptPending(category: "jobs", jobType: "seeker", closed: true, status: "approved", pingAt: now, openAt: 0), false, "closed")
expect(JobsLogic.promptPending(category: "jobs", jobType: "seeker", closed: false, status: "approved", pingAt: 0, openAt: 0), false, "no reminder")
expect(JobsLogic.promptPending(category: "jobs", jobType: nil, closed: false, status: "approved", pingAt: now, openAt: 0), false, "vacancy")
// got the job + thanks
let out = JobsLogic.gotJobFields(fromMember: false, helperUid: "", helperName: "", myUid: "me")
expect(out?["gotJob"] as? String, "outside" as String?, "outside")
expect(out?["closed"] as? Bool, true as Bool?, "outside closes")
let m = JobsLogic.gotJobFields(fromMember: true, helperUid: "u2", helperName: "Nayeem Seethy", myUid: "me")
expect(m?["gotJob"] as? String, "member" as String?, "member")
expect(m?["helperUid"] as? String, "u2" as String?, "helper uid")
expect(m?["helperName"] as? String, "Nayeem S." as String?, "helper short name")
expect(JobsLogic.gotJobFields(fromMember: true, helperUid: "me", helperName: "Me", myUid: "me") == nil, true, "cannot thank yourself")
expect(JobsLogic.gotJobFields(fromMember: true, helperUid: " ", helperName: "X", myUid: "me") == nil, true, "helper required")
expect(JobsLogic.thanksBody("Shahid PK"), "Shahid P. got a job with your help! JazakAllahu khairan, may Allah reward you.", "thanks body")
expect(JobsLogic.shortName("  "), "Member", "empty name")
expect(JobsLogic.thanksTitle.hasPrefix("Thank you for helping"), true, "thanks title")
print("\(count - failures)/\(count) passed")
if failures > 0 { exit(1) }
