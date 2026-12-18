import Foundation

func check(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
}

// 1. Organiser permissions
check(OrganiserLogic.canManage(ownerUid: "owner1", myUid: "owner1", isAdmin: false), "owner can manage")
check(OrganiserLogic.canManage(ownerUid: "owner1", myUid: "admin1", isAdmin: true), "admin can manage")
check(!OrganiserLogic.canManage(ownerUid: "owner1", myUid: "other1", isAdmin: false), "other cannot manage")
check(!OrganiserLogic.canManage(ownerUid: "", myUid: "", isAdmin: false), "empty cannot manage")
check(OrganiserLogic.canRemove(targetUid: "u2", ownerUid: "owner1", myUid: "owner1", isAdmin: false), "owner can remove")
check(OrganiserLogic.canRemove(targetUid: "u2", ownerUid: "owner1", myUid: "admin1", isAdmin: true), "admin can remove")
check(!OrganiserLogic.canRemove(targetUid: "u2", ownerUid: "owner1", myUid: "other1", isAdmin: false), "other cannot remove")
check(!OrganiserLogic.canRemove(targetUid: "", ownerUid: "owner1", myUid: "owner1", isAdmin: false), "blank target rejected")

// 2. Event search filtering
let sample = [
    JoinedMember(uid: "u1", name: "Faisal Puthiyapurayil", phone: "+971504824120", tharavad: "Puthiyapurayil"),
    JoinedMember(uid: "u2", name: "Niyas Kamakkantakam", phone: "+971567102290", tharavad: "Kamakkantakam"),
    JoinedMember(uid: "u3", name: "Salman V.", phone: "+971507723011", tharavad: "Valiyakath"),
]
check(OrganiserLogic.filterJoined(sample, query: "").count == 3, "empty search returns all")
check(OrganiserLogic.filterJoined(sample, query: "faisal").map { $0.uid } == ["u1"], "name search")
check(OrganiserLogic.filterJoined(sample, query: "kamak").map { $0.uid } == ["u2"], "tharavad search")
check(OrganiserLogic.filterJoined(sample, query: "7723011").map { $0.uid } == ["u3"], "phone search")
check(OrganiserLogic.filterJoined(sample, query: "nobody").isEmpty, "no match returns empty")

// 3. Custom push validation
check(OrganiserLogic.validatePushMessage("") == nil, "empty push rejected")
check(OrganiserLogic.validatePushMessage("   \n  ") == nil, "blank push rejected")
check(OrganiserLogic.validatePushMessage("  Match at 8:30 PM  ") == "Match at 8:30 PM", "push trimmed")
let longMsg = String(repeating: "a", count: 300)
check(OrganiserLogic.validatePushMessage(longMsg)?.count == OrganiserLogic.maxPushLen, "push capped at 240")

// 4. WhatsApp greeting has no promo or links
for kind in ["sports", "event", "volunteer"] {
    let msg = OrganiserLogic.whatsAppGreeting(kind: kind, memberName: "Faisal Puthiyapurayil", title: "Friday Cricket")
    check(msg.contains("Faisal"), "greeting uses first name")
    check(!msg.contains("http://") && !msg.contains("https://"), "no URLs in WhatsApp greeting")
    check(!msg.lowercased().contains("download"), "no promo text in WhatsApp greeting")
}

print("Organiser289Tests: ALL PASSED")
