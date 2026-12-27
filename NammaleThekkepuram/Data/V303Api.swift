import Foundation
import FirebaseAuth

struct OnlineMember303: Identifiable, Hashable {
    let uid: String
    let name: String
    let houseName: String
    let emirate: String
    let city: String
    let lastActive: Int64
    var id: String { uid }
}

struct OnlineList303 {
    let count: Int
    let members: [OnlineMember303]
    let updatedAt: Int64
}

struct QuizQuestion303: Identifiable {
    let id: String
    let topic: String
    let q: String
    let opts: [String]
    let correctIndex: Int?
}

struct QuizAttempt303 {
    let score: Int
    let correct: Int
    let total: Int
    let elapsedMs: Int64
}

struct QuizToday303 {
    let dateKey: String
    let weekKey: String
    let timeLimitSec: Int
    let questions: [QuizQuestion303]
    let myAttempt: QuizAttempt303?
}

struct QuizSubmitResult303 {
    let ok: Bool
    let alreadyPlayed: Bool
    let score: Int
    let correct: Int
    let total: Int
    let elapsedMs: Int64
    let correctAnswers: [Int]
    let error: String
}

struct QuizIndividualRow303: Identifiable {
    let uid: String
    let name: String
    let houseName: String
    let score: Int
    let correct: Int
    let daysPlayed: Int
    var id: String { uid }
}

struct QuizTharavaduRow303: Identifiable {
    let houseName: String
    let totalScore: Int
    let membersCount: Int
    let avgScore: Int
    var id: String { houseName }
}

struct QuizLeaderboard303 {
    let weekKey: String
    let individual: [QuizIndividualRow303]
    let tharavadu: [QuizTharavaduRow303]
}

struct MemberOffer303: Identifiable {
    let id: String
    let businessName: String
    let title: String
    let discount: String
    let category: String
    let description: String
    let validUntil: String
    let mapUrl: String
    let lat: Double?
    let lng: Double?
    let phone: String
    let whatsapp: String
    let emirate: String
    let status: String
    let submittedByUid: String
    let submittedByName: String
    let createdAt: Int64
}

struct OffersBundle303 {
    let offers: [MemberOffer303]
    let pendingOffers: [MemberOffer303]
    let categories: [String]
    let isAdmin: Bool
}

enum V303Api {
    private static let base = "https://nammale-live-rates.mshahid.workers.dev"

    private static func token() async -> String? {
        try? await Auth.auth().currentUser?.getIDToken()
    }

    private static func get(_ path: String) async -> [String: Any]? {
        guard let tok = await token(), let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 12
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    private static func post(_ path: String, body: [String: Any]) async -> [String: Any]? {
        guard let tok = await token(), let url = URL(string: base + path) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "authorization")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    static func online() async -> OnlineList303? {
        guard let o = await get("/v303/online"), (o["ok"] as? Bool) == true else { return nil }
        let arr = o["members"] as? [[String: Any]] ?? []
        let members = arr.map { m in
            OnlineMember303(
                uid: m["uid"] as? String ?? "",
                name: m["name"] as? String ?? "",
                houseName: m["houseName"] as? String ?? "",
                emirate: m["emirate"] as? String ?? "",
                city: m["city"] as? String ?? "",
                lastActive: (m["lastActive"] as? NSNumber)?.int64Value ?? 0
            )
        }
        return OnlineList303(
            count: (o["count"] as? NSNumber)?.intValue ?? members.count,
            members: members,
            updatedAt: (o["updatedAt"] as? NSNumber)?.int64Value ?? 0
        )
    }

    static func tharavaduRelatives(house: String) async -> [OnlineMember303]? {
        let q = house.trimmingCharacters(in: .whitespacesAndNewlines)
            .addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        guard let o = await get("/v303/tharavadu/relatives?house=\(q)"), (o["ok"] as? Bool) == true else { return nil }
        let arr = o["members"] as? [[String: Any]] ?? []
        return arr.map { m in
            OnlineMember303(
                uid: m["uid"] as? String ?? "",
                name: m["name"] as? String ?? "",
                houseName: m["houseName"] as? String ?? "",
                emirate: m["emirate"] as? String ?? "",
                city: m["city"] as? String ?? "",
                lastActive: 0
            )
        }
    }

    static func quizToday() async -> QuizToday303? {
        guard let o = await get("/v303/quiz/today"), (o["ok"] as? Bool) == true else { return nil }
        let arr = o["questions"] as? [[String: Any]] ?? []
        let qs = arr.map { q in
            QuizQuestion303(
                id: q["id"] as? String ?? "",
                topic: q["topic"] as? String ?? "",
                q: q["q"] as? String ?? "",
                opts: q["opts"] as? [String] ?? [],
                correctIndex: (q["correctIndex"] as? NSNumber)?.intValue
            )
        }
        let att: QuizAttempt303? = (o["myAttempt"] as? [String: Any]).map { a in
            QuizAttempt303(
                score: (a["score"] as? NSNumber)?.intValue ?? 0,
                correct: (a["correct"] as? NSNumber)?.intValue ?? 0,
                total: (a["total"] as? NSNumber)?.intValue ?? 5,
                elapsedMs: (a["elapsedMs"] as? NSNumber)?.int64Value ?? 0
            )
        }
        return QuizToday303(
            dateKey: o["dateKey"] as? String ?? "",
            weekKey: o["weekKey"] as? String ?? "",
            timeLimitSec: (o["timeLimitSec"] as? NSNumber)?.intValue ?? 60,
            questions: qs,
            myAttempt: att
        )
    }

    static func quizSubmit(dateKey: String, answers: [Int], elapsedMs: Int64) async -> QuizSubmitResult303 {
        guard let o = await post("/v303/quiz/submit", body: [
            "dateKey": dateKey,
            "answers": answers,
            "elapsedMs": elapsedMs,
        ]) else {
            return QuizSubmitResult303(ok: false, alreadyPlayed: false, score: 0, correct: 0, total: 5, elapsedMs: elapsedMs, correctAnswers: [], error: "Could not submit right now. Please try again.")
        }
        guard (o["ok"] as? Bool) == true else {
            return QuizSubmitResult303(ok: false, alreadyPlayed: false, score: 0, correct: 0, total: 5, elapsedMs: elapsedMs, correctAnswers: [], error: o["error"] as? String ?? "Could not submit.")
        }
        let ca = (o["correctAnswers"] as? [NSNumber] ?? []).map { $0.intValue }
        return QuizSubmitResult303(
            ok: true,
            alreadyPlayed: (o["alreadyPlayed"] as? Bool) == true,
            score: (o["score"] as? NSNumber)?.intValue ?? 0,
            correct: (o["correct"] as? NSNumber)?.intValue ?? 0,
            total: (o["total"] as? NSNumber)?.intValue ?? 5,
            elapsedMs: (o["elapsedMs"] as? NSNumber)?.int64Value ?? elapsedMs,
            correctAnswers: ca,
            error: ""
        )
    }

    static func quizLeaderboard() async -> QuizLeaderboard303? {
        guard let o = await get("/v303/quiz/leaderboard"), (o["ok"] as? Bool) == true else { return nil }
        let ind = (o["individual"] as? [[String: Any]] ?? []).map { r in
            QuizIndividualRow303(
                uid: r["uid"] as? String ?? "",
                name: r["name"] as? String ?? "",
                houseName: r["houseName"] as? String ?? "",
                score: (r["score"] as? NSNumber)?.intValue ?? 0,
                correct: (r["correct"] as? NSNumber)?.intValue ?? 0,
                daysPlayed: (r["daysPlayed"] as? NSNumber)?.intValue ?? 0
            )
        }
        let th = (o["tharavadu"] as? [[String: Any]] ?? []).map { r in
            QuizTharavaduRow303(
                houseName: r["houseName"] as? String ?? "",
                totalScore: (r["totalScore"] as? NSNumber)?.intValue ?? 0,
                membersCount: (r["membersCount"] as? NSNumber)?.intValue ?? 0,
                avgScore: (r["avgScore"] as? NSNumber)?.intValue ?? 0
            )
        }
        return QuizLeaderboard303(weekKey: o["weekKey"] as? String ?? "", individual: ind, tharavadu: th)
    }

    private static func parseOffer(_ m: [String: Any]) -> MemberOffer303 {
        MemberOffer303(
            id: m["id"] as? String ?? "",
            businessName: m["businessName"] as? String ?? "",
            title: m["title"] as? String ?? "",
            discount: m["discount"] as? String ?? "",
            category: m["category"] as? String ?? "",
            description: m["description"] as? String ?? "",
            validUntil: m["validUntil"] as? String ?? "",
            mapUrl: m["mapUrl"] as? String ?? "",
            lat: (m["lat"] as? NSNumber)?.doubleValue,
            lng: (m["lng"] as? NSNumber)?.doubleValue,
            phone: m["phone"] as? String ?? "",
            whatsapp: m["whatsapp"] as? String ?? "",
            emirate: m["emirate"] as? String ?? "",
            status: m["status"] as? String ?? "",
            submittedByUid: m["submittedByUid"] as? String ?? "",
            submittedByName: m["submittedByName"] as? String ?? "",
            createdAt: (m["createdAt"] as? NSNumber)?.int64Value ?? 0
        )
    }

    static func offers() async -> OffersBundle303? {
        guard let o = await get("/v303/offers"), (o["ok"] as? Bool) == true else { return nil }
        let offers = (o["offers"] as? [[String: Any]] ?? []).map(parseOffer)
        let pending = (o["pendingOffers"] as? [[String: Any]] ?? []).map(parseOffer)
        let cats = (o["categories"] as? [String] ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        return OffersBundle303(offers: offers, pendingOffers: pending, categories: cats, isAdmin: (o["isAdmin"] as? Bool) == true)
    }

    static func submitOffer(
        businessName: String,
        title: String,
        discount: String,
        category: String,
        description: String,
        validUntil: String,
        mapUrl: String,
        lat: Double?,
        lng: Double?,
        phone: String,
        whatsapp: String,
        emirate: String
    ) async -> (Bool, String) {
        var body: [String: Any] = [
            "businessName": businessName.trimmingCharacters(in: .whitespacesAndNewlines),
            "title": title.trimmingCharacters(in: .whitespacesAndNewlines),
            "discount": discount.trimmingCharacters(in: .whitespacesAndNewlines),
            "category": category.trimmingCharacters(in: .whitespacesAndNewlines),
            "description": description.trimmingCharacters(in: .whitespacesAndNewlines),
            "validUntil": validUntil.trimmingCharacters(in: .whitespacesAndNewlines),
            "mapUrl": mapUrl.trimmingCharacters(in: .whitespacesAndNewlines),
            "phone": phone.trimmingCharacters(in: .whitespacesAndNewlines),
            "whatsapp": whatsapp.trimmingCharacters(in: .whitespacesAndNewlines),
            "emirate": emirate.trimmingCharacters(in: .whitespacesAndNewlines),
        ]
        if let lat, let lng { body["lat"] = lat; body["lng"] = lng }
        guard let o = await post("/v303/offers/submit", body: body) else {
            return (false, "Could not submit your offer right now. Please try again.")
        }
        if (o["ok"] as? Bool) == true {
            return (true, "Offer sent for admin approval.")
        }
        return (false, o["error"] as? String ?? "Could not submit your offer.")
    }

    static func moderateOffer(offerId: String, action: String) async -> Bool {
        let o = await post("/v303/offers/moderate", body: ["offerId": offerId, "action": action])
        return (o?["ok"] as? Bool) == true
    }
}
