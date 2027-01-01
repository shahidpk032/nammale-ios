import Foundation
import FirebaseFirestore

// 3.0.5: event games, talking to the server. The phones only listen to eventGames/{postId}, which holds registration numbers and never names.

struct HostInfo305 { var names: [Int: String], here: Int, total: Int, questions: [Question305] }

enum GamesApi305 {
    static func ref(_ postId: String) -> DocumentReference { Graph.db.collection("eventGames").document(postId) }

    private static func ask(_ postId: String, _ act: String, _ more: [String: Any] = [:]) async -> (ok: [String: Any]?, error: String?) {
        var b = more
        b["postId"] = postId; b["do"] = act
        guard let r = await Api304.post("/v305/games", b) else { return (nil, "Could not connect. Check your internet and try again.") }
        return (r["ok"] as? Bool) == true ? (r, nil) : (nil, (r["error"] as? String) ?? "Something went wrong. Please try again.")
    }
    /// nil = done, otherwise what went wrong, ready to show.
    static func send(_ postId: String, _ act: String, _ more: [String: Any] = [:]) async -> String? { await ask(postId, act, more).error }

    /// 3.0.9: tells all registered members, with a notification that opens the game. Returns how many phones were reached (-1 = called less than
    /// 10 minutes ago), or what went wrong.
    static func call(_ postId: String, _ game: String) async -> (sent: Int, error: String?) {
        var next = 0, sent = 0
        for _ in 0..<20 {
            let r = await ask(postId, "call", ["game": game, "offset": next])
            guard let ok = r.ok else { return (sent, r.error) }
            if (ok["soon"] as? Bool) == true { return (-1, nil) }
            sent += (ok["sent"] as? NSNumber)?.intValue ?? 0
            next = (ok["next"] as? NSNumber)?.intValue ?? 0
            if next <= 0 { break }
        }
        return (sent, nil)
    }

    static func ticket(_ postId: String) async -> (g: String, t: [Int])? {
        guard let r = await ask(postId, "ticket").ok, let t = r["t"] as? [Any] else { return nil }
        return (r["g"] as? String ?? "", t.map { ($0 as? NSNumber)?.intValue ?? 0 })
    }
    static func answered(_ postId: String, _ g: String, _ i: Int) async -> Int? { (await ask(postId, "quizCount", ["g": g, "i": i]).ok?["n"] as? NSNumber)?.intValue }

    static func host(_ postId: String) async -> HostInfo305? {
        guard let r = await ask(postId, "host").ok else { return nil }
        var names: [Int: String] = [:]
        for (k, v) in (r["names"] as? [String: Any] ?? [:]) { if let n = Int(k) { names[n] = v as? String ?? "" } }
        let qs = (r["qs"] as? [[String: Any]] ?? []).map { Question305(q: $0["q"] as? String ?? "", o: $0["o"] as? [String] ?? [], a: ($0["a"] as? NSNumber)?.intValue ?? 0) }
        return HostInfo305(names: names, here: (r["here"] as? NSNumber)?.intValue ?? 0, total: (r["total"] as? NSNumber)?.intValue ?? 0, questions: qs)
    }
    static func saveQuestions(_ postId: String, _ list: [Question305]) async -> String? {
        let qs: [[String: Any]] = list.map { ["q": $0.q, "o": $0.o, "a": $0.a] }
        return await send(postId, "quizSave", ["qs": qs])
    }
}

/// What this member marked and answered, kept while the app is open.
@MainActor enum MyGames305 {
    static var tickets: [String: [Int]] = [:]
    static var marks: [String: Set<Int>] = [:]
    static var answers: [String: Int] = [:]
}
