import Foundation
import FirebaseAuth
import FirebaseFirestore

// 2.4.2 #88 Weekly Quiz (port of Android data/WeeklyQuiz.kt). Sets are written every Friday 06:00 (UAE time) by the Worker;
// answers are checked only by the Worker (/v242/quiz-answer), which also keeps the lifelong board (quizBoard). No keys in the app.
struct WqQ: Hashable { let q: String; let o: [String] }
struct WqSet { let topic: String; let title: String; let weekId: String; let qs: [WqQ] }
struct WqAttempt { let picks: [Int]; let score: Int; let correct: Int; let done: Bool }
struct WqResult { let ok: Bool; let correct: Int; let right: Bool; let ref: String; let note: String; let score: Int
    let done: Bool; let total: Int; let error: String; let stale: Bool; let next: Int }

enum WeeklyQuiz {
    static let topics = ["thekkepuram", "uae", "world", "quran", "hadith"]
    static func title(_ t: String) -> String {
        switch t { case "thekkepuram": return "Thekkepuram"; case "uae": return "UAE"; case "world": return "World"; case "quran": return "Quran"; default: return "Hadith" }
    }
    static func emoji(_ t: String) -> String {
        switch t { case "thekkepuram": return "🕌"; case "uae": return "🇦🇪"; case "world": return "🌍"; case "quran": return "📖"; default: return "📜" }
    }
    private static var db: Firestore { Graph.db }

    static func set(_ topic: String) async -> WqSet? {
        guard let d = try? await db.collection("quizSets").document(topic).getDocument(), d.exists, let x = d.data() else { return nil }
        let qs: [WqQ] = ((x["questions"] as? [[String: Any]]) ?? []).compactMap { m in
            guard let q = m["q"] as? String, let o = m["o"] as? [Any] else { return nil }
            return WqQ(q: q, o: o.map { "\($0)" })
        }
        return WqSet(topic: topic, title: (x["title"] as? String) ?? title(topic), weekId: (x["weekId"] as? String) ?? "", qs: qs)
    }
    static func attempt(_ weekId: String, _ topic: String) async -> WqAttempt? {
        guard let uid = Graph.uid, let d = try? await db.collection("quizAttempts").document(weekId + "_" + topic + "_" + uid).getDocument(),
              d.exists, let x = d.data() else { return nil }
        let picks = ((x["picks"] as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.intValue }
        return WqAttempt(picks: picks, score: (x["score"] as? NSNumber)?.intValue ?? 0, correct: (x["correct"] as? NSNumber)?.intValue ?? 0, done: (x["done"] as? Bool) == true)
    }
    /// lifelong leaderboard (never resets)
    static func top(_ n: Int = 50) async -> [BoardRow]? {
        guard let s = try? await db.collection("quizBoard").order(by: "total", descending: true).limit(to: n).getDocuments() else { return nil }
        return s.documents.map { d in BoardRow(uid: d.documentID, name: (d.data()["name"] as? String) ?? "", score: (d.data()["total"] as? NSNumber)?.intValue ?? 0) }
            .filter { $0.score > 0 }
    }
    /// (my lifelong total, my rank); rank 0 = no points yet
    static func mine() async -> (Int, Int) {
        guard let uid = Graph.uid, let d = try? await db.collection("quizBoard").document(uid).getDocument(), d.exists else { return (0, 0) }
        let total = (d.data()?["total"] as? NSNumber)?.intValue ?? 0
        if total <= 0 { return (0, 0) }
        guard let c = try? await db.collection("quizBoard").whereField("total", isGreaterThan: total).count.getAggregation(source: .server) else { return (total, 0) }
        return (total, c.count.intValue + 1)
    }
    static func answer(_ topic: String, _ weekId: String, _ i: Int, _ pick: Int) async -> WqResult? {
        guard let user = Auth.auth().currentUser, let token = try? await user.getIDToken(),
              let url = URL(string: "https://nammale-live-rates.mshahid.workers.dev/v242/quiz-answer") else { return nil }
        var req = URLRequest(url: url); req.httpMethod = "POST"; req.timeoutInterval = 20
        req.setValue("Bearer " + token, forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["topic": topic, "weekId": weekId, "i": i, "pick": pick])
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        func n(_ k: String, _ d: Int = 0) -> Int { (o[k] as? NSNumber)?.intValue ?? d }
        return WqResult(ok: (o["ok"] as? Bool) == true, correct: n("correct", -1), right: (o["right"] as? Bool) == true,
                        ref: (o["ref"] as? String) ?? "", note: (o["note"] as? String) ?? "", score: n("score"), done: (o["done"] as? Bool) == true,
                        total: n("total"), error: (o["error"] as? String) ?? "", stale: (o["stale"] as? Bool) == true, next: n("next", -1))
    }
}
