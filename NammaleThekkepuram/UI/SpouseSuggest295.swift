import SwiftUI

// 2.9.5: smart one-tap spouse suggestions under "Link spouse". Uses the shared member list kept for suggestions,
// so it adds no per-member reads. Only masked emails are shown; tapping a chip fills the spouse email.
struct SpouseSuggestion295: Identifiable, Hashable {
    var id: String { uid }
    let uid: String
    let fullName: String
    let houseName: String
    let emirate: String
    let maskedEmail: String
    let email: String
    let addedYou: Bool
}

enum SpouseSuggestApi295 {
    static func load(_ q: String) async -> [SpouseSuggestion295] {
        let enc = q.trimmingCharacters(in: .whitespaces).addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&=+?"))) ?? ""
        guard let obj = await V221Api.get("/v295/spouse-suggestions?q=\(enc)"), let arr = obj["suggestions"] as? [[String: Any]] else { return [] }
        return arr.map { o in
            SpouseSuggestion295(uid: o["uid"] as? String ?? "", fullName: o["fullName"] as? String ?? "", houseName: o["houseName"] as? String ?? "",
                                emirate: o["emirate"] as? String ?? "", maskedEmail: o["maskedEmail"] as? String ?? "",
                                email: o["email"] as? String ?? "", addedYou: o["addedYou"] as? Bool ?? false)
        }.filter { !$0.email.isEmpty }
    }
}

struct SpouseSuggestions295: View {
    let typed: String
    let onPick: (String) -> Void
    @State private var items: [SpouseSuggestion295] = []
    @State private var picked: SpouseSuggestion295? = nil

    private var q: String { typed.trimmingCharacters(in: .whitespaces) }
    private var looksComplete: Bool { q.contains("@") && (q.components(separatedBy: "@").last ?? "").contains(".") }

    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            if let c = picked, c.email == q.lowercased() {
                Note("✓ \(c.fullName) selected as your spouse. Tap Save to link.")
            } else if !items.isEmpty {
                Text("Suggested for you — tap to choose").font(.nt(size: 13, weight: .semibold)).foregroundColor(.brandText)
                ForEach(items) { s in
                    Pill(text: label(s), filled: s.addedYou) { picked = s; onPick(s.email) }
                }
                Note("Type your spouse's name or Tharavad Name to see more matches.")
            }
        }
        .task(id: q) {
            if looksComplete && picked?.email != q.lowercased() { items = []; return }
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            items = await SpouseSuggestApi295.load(looksComplete ? "" : q)
        }
    }

    private func label(_ s: SpouseSuggestion295) -> String {
        let place = [s.houseName, emirateName(s.emirate)].filter { !$0.isEmpty }.joined(separator: ", ")
        var t = s.addedYou ? "Added you — tap to link · " : ""
        t += s.fullName
        if !place.isEmpty { t += " · " + place }
        if !s.maskedEmail.isEmpty { t += " · " + s.maskedEmail }
        return t
    }
}
