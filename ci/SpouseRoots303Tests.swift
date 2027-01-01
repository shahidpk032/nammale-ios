import Foundation

// 3.0.3: tests for Spouse's Name + Spouse's Tharavad Name auto-link rules, the same cases as Android SpouseRoots303Test.kt. Run on a Mac:
// cd ios && cp ci/SpouseRoots303Tests.swift /tmp/main.swift && swiftc NammaleThekkepuram/Data/SpouseRoots303.swift /tmp/main.swift -o /tmp/spouse303 && /tmp/spouse303

var failed = 0
var passed = 0
func ok(_ c: Bool, _ m: String = "", line: Int = #line) { if c { passed += 1 } else { failed += 1; print("FAIL line \(line) \(m)") } }
func no(_ c: Bool, _ m: String = "", line: Int = #line) { ok(!c, m, line: line) }
func eq<T: Equatable>(_ want: T, _ got: T, _ m: String = "", line: Int = #line) { ok(want == got, "want \(want), got \(got) \(m)", line: line) }

func c(_ uid: String, _ name: String, _ house: String, _ email: String? = nil) -> SpouseCandidate303 {
    SpouseCandidate303(uid: uid, fullName: name, houseName: house, email: email ?? "\(uid)@example.com")
}
func decide(_ name: String, _ house: String, _ byName: [SpouseCandidate303]?, _ byHouse: [SpouseCandidate303]? = nil) -> SpouseMatchResult303 {
    SpouseRootsLogic303.decide(selfUid: "me", selfEmail: "me@example.com", spouseName: name, spouseHouse: house, byName: byName, byHouse: byHouse)
}

// ---------- normalization ----------
eq("a rahman", SpouseRootsLogic303.normalize("  A.   Rahman "))
eq("fathima beevi", SpouseRootsLogic303.normalize("FATHIMA-BEEVI"))
ok(SpouseRootsLogic303.namesMatch("Mohamed Shahid", "mohamed  shahid"))
no(SpouseRootsLogic303.namesMatch("", " "))
no(SpouseRootsLogic303.namesMatch("Mohamed", "Mohammed"))
eq("puthanveettil", SpouseRootsLogic303.normalizeHouse("Puthan Veettil"))
ok(SpouseRootsLogic303.housesMatch("Puthan Veettil", "puthanveettil"))
ok(SpouseRootsLogic303.housesMatch("Al-Ameen House", "al ameen house"))
no(SpouseRootsLogic303.housesMatch("", ""))
no(SpouseRootsLogic303.housesMatch("Puthan Veettil", "Puthan Veedu"))

// ---------- unique exact match ----------
let unique = [c("s1", "Aysha Rahman", "Puthan Veettil"), c("x1", "Aysha Rahman", "Other House"), c("x2", "Aysha K", "Puthan Veettil")]
let r1 = decide("aysha rahman", "puthanveettil", unique)
eq(SpouseMatchKind303.one, r1.kind)
eq("s1", r1.match?.uid ?? "")
eq(SpouseMatchKind303.none, decide("Aysha Rahman", "Puthan Veettil", [c("x1", "Aysha Rahman", "Other House")]).kind)

// ---------- ambiguous multi-match: must NOT link ----------
let dup = [c("s1", "Aysha Rahman", "Puthan Veettil"), c("s2", "Aysha Rahman", "Puthanveettil")]
let r2 = decide("Aysha Rahman", "Puthan Veettil", dup)
eq(SpouseMatchKind303.ambiguous, r2.kind)
ok(r2.match == nil)
eq(2, r2.count)
let nameFull = [c("s1", "Aysha Rahman", "Puthan Veettil")] + (0..<4).map { c("n\($0)", "Aysha Rahman \($0)", "Somewhere") }
let houseShortDup = [c("s1", "Aysha Rahman", "Puthan Veettil"), c("s2", "AYSHA RAHMAN", "Puthanveettil")]
let r3 = decide("Aysha Rahman", "Puthan Veettil", nameFull, houseShortDup)
eq(SpouseMatchKind303.ambiguous, r3.kind)
ok(r3.match == nil)

// ---------- truncated 5-result pages: must NOT link ----------
let houseFull = [c("s1", "Aysha Rahman", "Puthan Veettil")] + (0..<4).map { c("h\($0)", "Person \($0)", "Puthan Veettil") }
let r4 = decide("Aysha Rahman", "Puthan Veettil", nameFull, houseFull)
eq(SpouseMatchKind303.incomplete, r4.kind)
ok(r4.match == nil)
eq(SpouseMatchKind303.incomplete, decide("Aysha Rahman", "Puthan Veettil", nameFull, nil).kind)
eq(SpouseMatchKind303.one, decide("Aysha Rahman", "Puthan Veettil", nameFull, [c("s1", "Aysha Rahman", "Puthan Veettil")]).kind)
let r5 = decide("Aysha Rahman", "Puthan Veettil", nil, nil)
eq(SpouseMatchKind303.incomplete, r5.kind)
ok(r5.match == nil)

// ---------- never links self ----------
eq(SpouseMatchKind303.none, decide("Aysha Rahman", "Puthan Veettil", [c("me", "Aysha Rahman", "Puthan Veettil", "other@example.com")]).kind)
eq(SpouseMatchKind303.none, decide("Aysha Rahman", "Puthan Veettil", [c("u9", "Aysha Rahman", "Puthan Veettil", "ME@example.com")]).kind)

// ---------- backward compatibility ----------
eq(SpouseMatchKind303.none, decide("", "", unique).kind)
eq(SpouseMatchKind303.none, decide("Aysha Rahman", "", unique).kind)
eq(SpouseMatchKind303.none, decide("", "Puthan Veettil", unique).kind)
eq("", SpouseRootsLogic303.statusText(state: "", spouseName: "", matchedName: "", bothSides: false))

// ---------- manual spouse email is never overwritten ----------
ok(SpouseRootsLogic303.mayAutoLink(currentSpouseEmail: "", autoEmail: ""))
ok(SpouseRootsLogic303.mayAutoLink(currentSpouseEmail: "Spouse@example.com ", autoEmail: "spouse@example.com"))
no(SpouseRootsLogic303.mayAutoLink(currentSpouseEmail: "typed@example.com", autoEmail: ""))
no(SpouseRootsLogic303.mayAutoLink(currentSpouseEmail: "typed@example.com", autoEmail: "auto@example.com"))

// ---------- plain member-facing words ----------
let texts = [
    SpouseRootsLogic303.statusText(state: SpouseRootsLogic303.stateLinked, spouseName: "Aysha", matchedName: "Aysha Rahman", bothSides: true),
    SpouseRootsLogic303.statusText(state: SpouseRootsLogic303.stateLinked, spouseName: "Aysha", matchedName: "Aysha Rahman", bothSides: false),
    SpouseRootsLogic303.statusText(state: SpouseRootsLogic303.stateNotFound, spouseName: "Aysha", matchedName: "", bothSides: false),
    SpouseRootsLogic303.statusText(state: SpouseRootsLogic303.stateAmbiguous, spouseName: "Aysha", matchedName: "", bothSides: false),
    SpouseRootsLogic303.statusText(state: SpouseRootsLogic303.stateRetry, spouseName: "Aysha", matchedName: "", bothSides: false),
]
eq("✓ Linked to Aysha Rahman", texts[0])
for t in texts {
    let words = t.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
    for w in ["server", "cache", "firestore", "database", "api", "sync"] { no(words.contains(w), "\(w) in: \(t)") }
}

print(failed == 0 ? "SpouseRoots303: all \(passed) checks passed" : "SpouseRoots303: \(failed) FAILED, \(passed) passed")
exit(failed == 0 ? 0 : 1)
