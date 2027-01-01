import SwiftUI
import FirebaseAuth

// =====================================================================================
// 2.8.9: Organiser API & shared SwiftUI components for Sports, Events & Volunteer
// =====================================================================================

struct PushResult289 {
    let ok: Bool
    var sent: Int = 0
    var total: Int = 0
    var error: String = ""
}

enum V289Api {
    private static let base = "https://nammale-live-rates.mshahid.workers.dev"

    private static func post(_ path: String, body: [String: Any]) async -> [String: Any]? {
        guard let tok = try? await Graph.auth.currentUser?.getIDToken(),
              let url = URL(string: base + path),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 20
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        req.httpBody = data
        guard let (resData, _) = try? await URLSession.shared.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: resData) as? [String: Any] else { return nil }
        return obj
    }

    static func joined(kind: String, id: String) async -> [JoinedMember]? {
        guard let res = await post("/v289/joined", body: ["kind": kind, "id": id]),
              (res["ok"] as? Bool) == true else { return nil }
        let arr = res["members"] as? [[String: Any]] ?? []
        return arr.map { o in
            let rawName = (o["name"] as? String ?? "").trimmed
            return JoinedMember(
                uid: o["uid"] as? String ?? "",
                name: rawName.isEmpty ? "Member" : rawName,
                phone: o["phone"] as? String ?? "",
                tharavad: o["tharavad"] as? String ?? "",
                attending: (o["attending"] as? Bool) ?? true,
                people: (o["people"] as? NSNumber)?.intValue ?? 1,
                adults: (o["adults"] as? NSNumber)?.intValue ?? 0,
                kids: (o["kids"] as? NSNumber)?.intValue ?? 0,
                food: o["food"] as? String ?? "none",
                foodNotes: o["foodNotes"] as? String ?? "",
                familyComing: (o["familyComing"] as? Bool) == true,
                coupleKey: o["coupleKey"] as? String ?? "",
                updatedAt: (o["updatedAt"] as? NSNumber)?.int64Value ?? 0,
                email: o["email"] as? String ?? ""
            )
        }
    }

    static func removeJoiner(kind: String, id: String, targetUid: String) async -> Bool {
        guard let res = await post("/v289/remove-joiner", body: ["kind": kind, "id": id, "targetUid": targetUid]) else { return false }
        return (res["ok"] as? Bool) == true
    }

    static func notifyJoined(kind: String, id: String, message: String) async -> PushResult289 {
        guard let clean = OrganiserLogic.validatePushMessage(message) else {
            return PushResult289(ok: false, error: "Please type a message.")
        }
        guard let res = await post("/v289/notify-joined", body: ["kind": kind, "id": id, "message": clean]) else {
            return PushResult289(ok: false, error: "Could not connect. Please try again.")
        }
        return PushResult289(
            ok: (res["ok"] as? Bool) == true,
            sent: (res["sent"] as? NSNumber)?.intValue ?? 0,
            total: (res["total"] as? NSNumber)?.intValue ?? 0,
            error: res["error"] as? String ?? ""
        )
    }
}

struct SoftDangerPill: View {
    let text: String
    var enabled: Bool = true
    let onClick: () -> Void
    var body: some View {
        Button(action: onClick) {
            Text(text)
                .font(.nt(size: 13, weight: .semibold))
                .foregroundColor(.urgentRed)
                .padding(.horizontal, fit(12))
                .padding(.vertical, fit(8))
                .background(Color(argb: 0xFFFDECEC))
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct JoinedMemberRow: View {
    let member: JoinedMember
    let kind: String
    let title: String
    var showCall: Bool = false
    var extraSub: String? = nil
    var onRemove: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: fit(6)) {
            Text(member.name.ifBlank("Member"))
                .font(.nt(size: 14, weight: .semibold))
                .foregroundColor(.ink)
            if let extra = extraSub, !extra.isBlank {
                Text(extra).font(.nt(size: 12, weight: .medium)).foregroundColor(.accentText)
            }
            let parts = [member.tharavad.isBlank ? nil : "Tharavad: \(member.tharavad)", member.phone.isBlank ? nil : member.phone].compactMap { $0 }
            if !parts.isEmpty {
                Text(parts.joined(separator: " · ")).font(.nt(size: 12)).foregroundColor(.muted)
            }
            HStack(spacing: fit(8)) {
                if showCall && !member.phone.isBlank {
                    Pill(text: "Call", icon: "phone", filled: false, expand: true) { Outbound.call(member.phone) }
                }
                if !member.phone.isBlank {
                    Pill(text: "WhatsApp", icon: "paperplane", filled: true, expand: true) {
                        Outbound.whatsApp(member.phone, OrganiserLogic.whatsAppGreeting(kind: kind, memberName: member.name, title: title))
                    }
                }
                if let onRemove {
                    SoftDangerPill(text: "Remove", onClick: onRemove)
                }
            }
        }
        .padding(fit(10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cardBg)
        .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(Color.line, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
    }
}

struct PushTarget289: Identifiable {
    let kind: String
    let id: String
    let title: String
    let count: Int
}

struct OrganiserPushSheet: View {
    let target: PushTarget289
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var busy = false
    @State private var error: String? = nil

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: Compact.gap) {
                Heading("Notify joined members")
                Text("Type a custom push notification for all \(target.count) joined member\(target.count == 1 ? "" : "s") of \"\(target.title)\".")
                    .font(.nt(size: 13)).foregroundColor(.muted)
                Field("Custom message", Binding(get: { message }, set: { message = String($0.prefix(OrganiserLogic.maxPushLen)); error = nil }), singleLine: false, minLines: 3)
                HStack {
                    Spacer()
                    Text("\(message.count) / \(OrganiserLogic.maxPushLen)").font(.nt(size: 11)).foregroundColor(.muted)
                }
                if !message.trimmed.isEmpty {
                    VStack(alignment: .leading, spacing: fit(3)) {
                        Text("Preview · \(target.title)").font(.nt(size: 12, weight: .bold)).foregroundColor(.brandText)
                        Text(message.trimmed).font(.nt(size: 12)).foregroundColor(.ink)
                    }
                    .padding(fit(10))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.lavender)
                    .overlay(RoundedRectangle(cornerRadius: fit(12)).stroke(Color.line, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: fit(12)))
                }
                if let e = error {
                    Text(e).font(.nt(size: 12)).foregroundColor(.urgentRed)
                }
                HStack(spacing: Compact.gap) {
                    Pill(text: "Cancel", filled: false, enabled: !busy, expand: true) { dismiss() }
                    Pill(text: busy ? "Sending..." : "Send push", icon: "bell", filled: true, enabled: !busy && !message.trimmed.isEmpty, expand: true) {
                        guard let clean = OrganiserLogic.validatePushMessage(message) else {
                            error = "Please type a message."
                            return
                        }
                        busy = true; error = nil
                        Task {
                            let res = await V289Api.notifyJoined(kind: target.kind, id: target.id, message: clean)
                            busy = false
                            if res.ok {
                                let note = res.total == 0 ? "No other joined members to notify."
                                    : "Push notification sent to \(res.sent) device\(res.sent == 1 ? "" : "s")."
                                Toast.show(note)
                                dismiss()
                            } else {
                                error = res.error.isBlank ? "Could not send notification." : res.error
                            }
                        }
                    }
                }
            }
            .padding(fit(16))
        }
        .background(Color.lavender.ignoresSafeArea())
    }
}

struct OrganiserSearchBar: View {
    @Binding var query: String
    let matchCount: Int
    var body: some View {
        HStack(spacing: fit(8)) {
            HStack(spacing: fit(8)) {
                Image(systemName: "magnifyingglass").foregroundColor(.accentText)
                TextField("Search name, phone or tharavad...", text: $query)
                    .font(.nt(size: 14))
                    .foregroundColor(.ink)
                    .textInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                if !query.isEmpty {
                    Button("Clear") { query = "" }
                        .font(.nt(size: 12, weight: .semibold))
                        .foregroundColor(.muted)
                }
            }
            .padding(.horizontal, fit(12))
            .padding(.vertical, fit(10))
            .background(Color.cardBg)
            .overlay(RoundedRectangle(cornerRadius: fit(14)).stroke(query.isEmpty ? Color.line : Color.violet, lineWidth: 1.5))
            .clipShape(RoundedRectangle(cornerRadius: fit(14)))
            if !query.trimmed.isEmpty {
                TagChip("\(matchCount) found")
            }
        }
    }
}
