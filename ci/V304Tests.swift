import Foundation

// 3.0.4: registration rules, delete lock, WhatsApp copy, document reminders. Same cases as Android V304Test.kt. Run on a Mac:
// cd ios/NammaleThekkepuram && cp ../ci/V304Tests.swift /tmp/main.swift && swiftc Data/EventRules304.swift /tmp/main.swift -o /tmp/v304 && /tmp/v304
var failed = 0
func ok(_ c: Bool, _ m: String = "", line: Int = #line) { if !c { failed += 1; print("FAIL line \(line) \(m)") } }
func ms(_ s: String) -> Int64 { Int64(ISO8601DateFormatter().date(from: s)!.timeIntervalSince1970 * 1000) }

ok(EventRules304.emailError("name@example.com") == nil)
ok(EventRules304.emailError("name@example") != nil)
ok(EventRules304.emailError("") != nil)
ok(EventRules304.emailError("abc@PrivateRelay.AppleID.com")!.contains("hidden Apple email"))
ok(EventRules304.phoneError("+971 50 123 4567") == nil)
ok(EventRules304.phoneError("12345") != nil)

ok(EventRules304.deleteLocked(category: "events", status: "approved", eventDate: "2027-01-17", now: ms("2027-01-17T23:59:00+04:00")))
ok(!EventRules304.deleteLocked(category: "events", status: "approved", eventDate: "2027-01-17", now: ms("2027-01-18T00:00:01+04:00")))
ok(!EventRules304.deleteLocked(category: "events", status: "pending", eventDate: "2027-01-17", now: ms("2027-01-01T10:00:00+04:00")))
ok(!EventRules304.deleteLocked(category: "rooms", status: "approved", eventDate: "2027-01-17", now: ms("2027-01-01T10:00:00+04:00")))

let t = EventRules304.whatsAppText(number: 1000, title: "Family Get-together", eventDate: "2027-01-17", venue: "Sample Park", adults: 2, kids: 1, locked: false)
ok(t.hasPrefix("*Your number: #1000*\nFamily Get-together\nSun, 17 Jan 2027\nSample Park\n2 adults, 1 kid\n"), t)
ok(t.contains("until Sat, 9 Jan 2027."))
ok(!EventRules304.whatsAppText(number: 1000, title: "A", eventDate: "2027-01-17", venue: "", adults: 1, kids: 0, locked: true).contains("change"))

let now = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 10))!
ok(DocRules304.coming("2027-06-01", now: now).map { $0.1 } == [60, 30, 7])
ok(DocRules304.coming("2027-01-20", now: now).map { $0.1 } == [7])
ok(DocRules304.coming("2027-01-05", now: now).isEmpty)
ok(DocRules304.coming("", now: now).isEmpty)
ok(DocRules304.daysLeft("2027-01-05", now: now) == 4)
ok(DocRules304.leftText(DocRules304.daysLeft("2026-12-31", now: now)) == "Expired 1 day ago")
ok(DocRules304.leftText(0) == "Expires today")
ok(DocRules304.merged([Doc304(id: "d1", name: "Licence", date: "2027-01-01")]).count == 5)
print(failed == 0 ? "V304Tests: all passed" : "V304Tests: \(failed) failed"); exit(failed == 0 ? 0 : 1)
