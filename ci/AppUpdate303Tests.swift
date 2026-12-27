import Foundation

// 3.0.3 Build 64: tests for the "Update Available" popup rules. Run on a Mac:
// cd ios && cp ci/AppUpdate303Tests.swift /tmp/main.swift && swiftc NammaleThekkepuram/Data/AppUpdateLogic303.swift /tmp/main.swift -o /tmp/appupdate303 && /tmp/appupdate303

var failed = 0
var passed = 0
func ok(_ c: Bool, _ m: String = "", line: Int = #line) { if c { passed += 1 } else { failed += 1; print("FAIL line \(line) \(m)") } }
func no(_ c: Bool, _ m: String = "", line: Int = #line) { ok(!c, m, line: line) }

let L = AppUpdateLogic303.self
let now = Date(timeIntervalSince1970: 1_800_000_000)

// ---------- version comparison ----------
ok(L.compare("3.0.2", "3.0.3") == -1, "3.0.2 < 3.0.3")
ok(L.compare("3.0.3", "3.0.3") == 0, "3.0.3 == 3.0.3")
ok(L.compare("3.0.3", "3.0.2") == 1, "3.0.3 > 3.0.2")
ok(L.compare("3.0.9", "3.0.10") == -1, "3.0.9 < 3.0.10")
ok(L.compare("3.0", "3.0.0") == 0, "3.0 == 3.0.0")
ok(L.compare("2.9.7", "3.0.0") == -1, "2.9.7 < 3.0.0")
ok(L.compare("3.10.0", "3.9.9") == 1, "3.10.0 > 3.9.9")
ok(L.compare("", "3.0.3") == nil, "empty is not a version")
ok(L.compare("3.0.3-beta", "3.0.3") == nil, "suffix is not a clean version")

// ---------- update available ----------
ok(L.isUpdateAvailable(installed: "3.0.2", liveVersion: "3.0.3"), "older install -> update")
no(L.isUpdateAvailable(installed: "3.0.3", liveVersion: "3.0.3"), "same -> no")
no(L.isUpdateAvailable(installed: "3.0.3", liveVersion: "3.0.2"), "newer install (test build) -> no")
ok(L.isUpdateAvailable(installed: "3.0.9", liveVersion: "3.0.10"))
no(L.isUpdateAvailable(installed: "3.0.2", liveVersion: ""), "empty live version -> never")
no(L.isUpdateAvailable(installed: "3.0.2", liveVersion: "Varies"), "unclean live version -> never")

// ---------- Later: 24-hour cooldown ----------
ok(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.3", dismissedVersion: nil, dismissedAt: nil, now: now), "never dismissed -> show")
no(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.3", dismissedVersion: "3.0.3", dismissedAt: now.addingTimeInterval(-3600), now: now), "Later 1 h ago -> hidden")
no(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.3", dismissedVersion: "3.0.3", dismissedAt: now.addingTimeInterval(-23 * 3600), now: now), "Later 23 h ago -> hidden")
ok(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.3", dismissedVersion: "3.0.3", dismissedAt: now.addingTimeInterval(-24 * 3600), now: now), "Later 24 h ago -> show again")
ok(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.3", dismissedVersion: "3.0.3", dismissedAt: now.addingTimeInterval(-25 * 3600), now: now), "Later 25 h ago -> show again")
ok(L.shouldShow(installed: "3.0.2", liveVersion: "3.0.4", dismissedVersion: "3.0.3", dismissedAt: now.addingTimeInterval(-3600), now: now), "even newer live version -> ask again straight away")
no(L.shouldShow(installed: "3.0.3", liveVersion: "3.0.3", dismissedVersion: "3.0.2", dismissedAt: now.addingTimeInterval(-48 * 3600), now: now), "already up to date -> never")
no(L.shouldShow(installed: "3.0.2", liveVersion: "", dismissedVersion: nil, dismissedAt: nil, now: now), "no live version -> never")

// ---------- check at most every 6 hours ----------
ok(L.shouldCheck(lastCheck: nil, now: now))
no(L.shouldCheck(lastCheck: now.addingTimeInterval(-5 * 3600), now: now))
ok(L.shouldCheck(lastCheck: now.addingTimeInterval(-6 * 3600), now: now))

// ---------- worker answer ----------
let good = #"{"ios":{"liveVersion":"3.0.2","storeUrl":"https://apps.apple.com/app/id6845664119"},"android":{"liveVersion":"","storeUrl":"https://play.google.com/store/apps/details?id=com.mythekkepuram.app"},"checkedAt":"2026-12-27T15:49:50.256Z"}"#
let g = L.parse(Data(good.utf8))
ok(g?.liveVersion == "3.0.2" && g?.storeUrl == "https://apps.apple.com/app/id6845664119", "reads iPhone part")
let empty = #"{"ios":{"liveVersion":"","storeUrl":"https://apps.apple.com/app/id6845664119"}}"#
ok(L.parse(Data(empty.utf8))?.liveVersion == "", "empty live version stays empty")
let bad = #"{"ios":{"liveVersion":"3.0.2","storeUrl":"https://example.com/"}}"#
ok(L.parse(Data(bad.utf8))?.storeUrl == L.defaultStoreUrl, "unknown store link -> App Store link")
ok(L.parse(Data("not json".utf8)) == nil)

print("AppUpdate303Tests: \(passed) passed, \(failed) failed")
if failed > 0 { exit(1) }
