import Foundation

// 2.8.8: unit tests for Event reminders ("Are you ready?" / "Are you still interested?") & optional registrationLastDate
// (swiftc NammaleThekkepuram/Notify/EventReminderLogic.swift main.swift)
var failures = 0
var count = 0
func expect<T: Equatable>(_ got: T, _ want: T, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got), want \(want)") } else { print("ok   \(name)") }
}
func expectNil<T>(_ got: T?, _ name: String) {
    count += 1
    if got != nil { failures += 1; print("FAIL \(name): expected nil") } else { print("ok   \(name)") }
}
func expectNotNil<T>(_ got: T?, _ name: String) {
    count += 1
    if got == nil { failures += 1; print("FAIL \(name): expected non-nil") } else { print("ok   \(name)") }
}

// ---- Optional registrationLastDate validation
expectNil(EventReminderLogic.validateRegistrationLastDate("", eventDate: "2027-01-20"), "blank last date allowed")
expectNil(EventReminderLogic.validateRegistrationLastDate("   ", eventDate: "2027-01-20"), "whitespace last date allowed")
expectNil(EventReminderLogic.validateRegistrationLastDate("2027-01-15", eventDate: "2027-01-20"), "valid last date before event")
expectNil(EventReminderLogic.validateRegistrationLastDate("2027-01-20", eventDate: "2027-01-20"), "valid last date on event day")
expectNotNil(EventReminderLogic.validateRegistrationLastDate("15-01-2027", eventDate: "2027-01-20"), "bad format rejected")
expectNotNil(EventReminderLogic.validateRegistrationLastDate("2027-02-30", eventDate: "2027-03-01"), "invalid calendar date rejected")
expectNotNil(EventReminderLogic.validateRegistrationLastDate("2027-01-21", eventDate: "2027-01-20"), "last date after event rejected")

let now = EventReminderLogic.dubai9am(2027, 1, 10)

// ---- Opted-in member: "Are you ready?" 1 day before event
let p1 = EventReminderLogic.plan(postId: "ev1", title: "Family Iftar", eventDate: "2027-01-20", registrationLastDate: "2027-01-15", approved: true, optedIn: true, now: now)
expectNotNil(p1, "opted-in plan exists")
expect(p1?.kind, EventReminderLogic.kindOptedIn, "opted-in kind")
expect(p1?.title, "Are you ready?", "opted-in title")
expect(p1?.body.contains("Family Iftar"), true, "opted-in body mentions title")
expect(p1?.fireDate, EventReminderLogic.dubai9am(2027, 1, 19), "opted-in fires 1 day before at 09:00 Dubai")

// ---- Non-opted member WITH registrationLastDate: "Are you still interested?" on registration last date
let p2 = EventReminderLogic.plan(postId: "ev2", title: "Cricket Cup", eventDate: "2027-01-20", registrationLastDate: "2027-01-15", approved: true, optedIn: false, now: now)
expectNotNil(p2, "non-opted deadline plan exists")
expect(p2?.kind, EventReminderLogic.kindNonOptedDeadline, "non-opted deadline kind")
expect(p2?.title, "Are you still interested?", "non-opted deadline title")
expect(p2?.body.contains("Cricket Cup"), true, "non-opted deadline body mentions title")
expect(p2?.fireDate, EventReminderLogic.dubai9am(2027, 1, 15), "non-opted deadline fires on registrationLastDate 09:00 Dubai")

// ---- Non-opted member WITHOUT registrationLastDate: "Are you still interested?" 1 day before event
let p3 = EventReminderLogic.plan(postId: "ev3", title: "Beach Meetup", eventDate: "2027-01-20", registrationLastDate: "", approved: true, optedIn: false, now: now)
expectNotNil(p3, "non-opted no-deadline plan exists")
expect(p3?.kind, EventReminderLogic.kindNonOptedEvent, "non-opted no-deadline kind")
expect(p3?.title, "Are you still interested?", "non-opted no-deadline title")
expect(p3?.body.contains("Beach Meetup"), true, "non-opted no-deadline body mentions title")
expect(p3?.fireDate, EventReminderLogic.dubai9am(2027, 1, 19), "non-opted no-deadline fires 1 day before 09:00 Dubai")

// ---- Past or unapproved event returns nil
let after = EventReminderLogic.dubai9am(2027, 1, 19).addingTimeInterval(60)
expectNil(EventReminderLogic.plan(postId: "ev4", title: "Past", eventDate: "2027-01-20", registrationLastDate: "", approved: true, optedIn: true, now: after), "past reminder not scheduled")
expectNil(EventReminderLogic.plan(postId: "ev5", title: "Pending", eventDate: "2027-01-20", registrationLastDate: "", approved: false, optedIn: true, now: now), "unapproved event returns nil")

print("\n\(count - failures)/\(count) passed")
if failures > 0 { exit(1) }
