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
expect(NotifRoute.resolve(postId: nil, route: "payments", kind: "payment", type: "smart"), nil, "3.0.0: money pages removed, an old payment alert only opens the app")
expect(NotifRoute.resolve(postId: nil, route: nil), nil, "nothing to open")

// Next build: tolerant notification tap mapping
expect(NotifRoute.resolve(postId: nil, route: nil, category: "jobs"), "cat/jobs", "category only opens Jobs")
expect(NotifRoute.resolve(postId: nil, route: nil, category: "job"), "cat/jobs", "category alias job")
expect(NotifRoute.resolve(postId: nil, route: nil, category: "seeker"), "cat/jobs", "seeker opens Jobs")
expect(NotifRoute.resolve(postId: nil, route: nil, category: "demise"), "cat/demise", "demise category")
expect(NotifRoute.resolve(postId: nil, route: nil, category: "school_book"), "school", "school category")
expect(NotifRoute.resolve(postId: nil, route: "jobs"), "cat/jobs", "bare category route")
expect(NotifRoute.normalizeRoute("cat/job"), "cat/jobs", "cat/job alias")
expect(NotifRoute.route(from: ["post_id": "p1", "category": "jobs"]), "post/p1", "post_id key")
expect(NotifRoute.route(from: ["data": ["postId": "p2", "category": "demise"]]), "post/p2", "nested data postId")
expect(NotifRoute.route(from: ["data": ["route": "cat/committee"]]), "govt", "3.0.0: rule alerts open UAE Govt")
expect(NotifRoute.route(from: ["gcm.notification.route": "govt"]), "govt", "gcm.notification key")
expect(NotifRoute.route(from: ["route": "walkers", "kind": "sports", "ntype": "smart"]), "sports", "sports still Sports")
expect(NotifRoute.route(from: ["aps": ["alert": "x"]]), nil, "alert without target stays")
_ = NotifRoute.resolve(postId: "p9", route: nil, category: "demise")
expect(NotifRoute.fallbackRoute, "cat/demise", "post remembers its category")


print("NotifRoute tests: \(count - failures)/\(count) passed")
if failures > 0 { exit(1) }

// 3.0.6 notification deep-link coverage
assert(NotifRoute.route(from: ["surah": "2", "ayah": "255"]) == "knowledge/surah/2?a=255", "surah+ayah deep link")
assert(NotifRoute.route(from: ["type": "petrol"]) == "rate/petrol", "petrol deep link")
assert(NotifRoute.route(from: ["type": "quiz"]) == "daily_quiz", "quiz deep link")
assert(NotifRoute.route(from: ["eventId": "ev123"]) == "post/ev123", "eventId deep link")
assert(NotifRoute.route(from: ["type": "azan"]) == "prayer", "azan deep link")
assert(NotifRoute.route(from: ["type": "approvals"]) == "admin/approvals", "approvals deep link")
assert(NotifRoute.route(from: ["type": "settings"]) == "settings", "settings deep link")
print("3.0.6 NotifRouteTests passed!")
