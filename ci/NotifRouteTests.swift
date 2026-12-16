import Foundation

// 2.8.2: unit tests for the notification tap mapping (run on the Mac runner with: swiftc NotifRoute.swift ci/NotifRouteTests.swift)
var failures = 0
var count = 0
func expect(_ got: String?, _ want: String?, _ name: String) {
    count += 1
    if got != want { failures += 1; print("FAIL \(name): got \(got ?? "nil"), want \(want ?? "nil")") } else { print("ok   \(name)") }
}

expect(NotifRoute.resolve(postId: nil, route: "walkers", kind: "sports", type: "smart"), "sports", "sports alert opens Sports")
expect(NotifRoute.resolve(postId: "", route: "walkers", kind: "sports", type: "smart"), "sports", "sports alert (empty postId)")
expect(NotifRoute.resolve(postId: nil, route: "walkers", kind: nil, type: "smart"), "walkers", "sports alert from older Worker (no kind) keeps route")
expect(NotifRoute.resolve(postId: nil, route: "walkers", kind: "walkers", type: "smart"), "walkers", "walking group stays Walkers")
expect(NotifRoute.resolve(postId: "abc123", route: nil), "post/abc123", "real post opens the post")
expect(NotifRoute.resolve(postId: "ev1", route: "post/ev1", kind: "eventReminder", type: "smart"), "post/ev1", "event reminder opens the event post")
expect(NotifRoute.resolve(postId: "podnew_e1", route: "podcast/e1", kind: "podcast", type: "smart"), "podcast/e1", "new podcast opens the episode")
expect(NotifRoute.resolve(postId: "pod_e1", route: "podcast/e1", kind: "podcast_ok", type: "smart"), "podcast/e1", "podcast approved opens the episode")
expect(NotifRoute.resolve(postId: "dg_2026-12-16", route: "rate/gold", kind: "gold", type: "smart"), "rate/gold", "daily gold opens gold rate")
expect(NotifRoute.resolve(postId: "ann_a1", route: "home", kind: "announcement", type: "smart"), "home", "announcement opens Home")
expect(NotifRoute.resolve(postId: "fog_2026-12-16", route: "home", kind: "fog", type: "smart"), "home", "fog alert opens Home")
expect(NotifRoute.resolve(postId: "wx_2026-12-16_dubai", route: "home", kind: "weather", type: "smart"), "home", "weather alert opens Home")
expect(NotifRoute.resolve(postId: "missed_2026-12-16", route: "home", kind: "missed", type: "smart"), "home", "missed-you opens Home")
expect(NotifRoute.resolve(postId: "bm_gold_2026-12-16", route: "rate/gold", kind: "bigmove", type: "smart"), "rate/gold", "big move opens the rate")
expect(NotifRoute.resolve(postId: "podnew_e1", route: nil, kind: "podcast", type: "smart"), "podcast/e1", "podcast marker without route")
expect(NotifRoute.resolve(postId: "dg_x", route: nil, kind: "gold", type: "smart"), "rate/gold", "gold marker without route")
expect(NotifRoute.resolve(postId: nil, route: "volunteer"), "volunteer", "volunteer tab")
expect(NotifRoute.resolve(postId: nil, route: "govt"), "govt", "govt tab")
expect(NotifRoute.resolve(postId: nil, route: "flights", kind: "holiday", type: "smart"), "flights", "holiday opens Flights")
expect(NotifRoute.resolve(postId: nil, route: "welcome", type: "welcome"), "rules", "welcome opens rules")
expect(NotifRoute.resolve(postId: nil, route: "admin/approvals", type: "newMember"), "admin/approvals", "new member opens approvals")
expect(NotifRoute.resolve(postId: nil, route: "payments", kind: "payment", type: "smart"), "payments", "payment opens Payments")
expect(NotifRoute.resolve(postId: nil, route: nil), nil, "nothing to open")

print("NotifRoute tests: \(count - failures)/\(count) passed")
if failures > 0 { exit(1) }
