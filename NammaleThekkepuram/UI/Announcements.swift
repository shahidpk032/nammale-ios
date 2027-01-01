import SwiftUI
import FirebaseFirestore

// =====================================================================================
// 2.8.2 Admin Announcements (owner: "next build add announcement by admin option", "just one speaker emblem only for admin").
// announcements/{id}: title, body, link, createdAt, createdBy (admin uid), active.
// Rules: any signed-in member reads; only admins write. Push to topic "all" is sent by the Worker.
// =====================================================================================
struct Announcement: Identifiable, Equatable {
    let id: String
    var title: String
    var body: String
    var link: String
    var createdAt: Int64
    var createdBy: String
    var active: Bool

    static func from(id: String, data d: [String: Any]) -> Announcement {
        Announcement(id: id, title: d["title"] as? String ?? "", body: d["body"] as? String ?? "", link: d["link"] as? String ?? "",
                     createdAt: (d["createdAt"] as? Timestamp).map { Int64($0.dateValue().timeIntervalSince1970 * 1000) } ?? 0,
                     createdBy: d["createdBy"] as? String ?? "", active: d["active"] as? Bool ?? true)
    }
}

enum AnnouncementLogic {
    static let titleMax = 140
    static let bodyMax = 2000
    static let linkMax = 500

    /// Newest active announcement (the one pinned on Home), or nil.
    static func newestActive(_ list: [Announcement]) -> Announcement? {
        list.filter { $0.active && !$0.title.isBlank }.max { $0.createdAt < $1.createdAt }
    }

    /// Link as typed -> https URL, or "" when blank / not a web link. "example.com" gets https://.
    static func cleanLink(_ raw: String) -> String {
        let t = raw.trimmed
        if t.isEmpty { return "" }
        let lower = t.lowercased()
        let u: String
        if lower.hasPrefix("https://") || lower.hasPrefix("http://") { u = t }
        else if t.contains("://") { return "" }
        else { u = "https://" + t }
        guard let r = u.range(of: "://") else { return "" }
        let rest = String(u[r.upperBound...])
        let host = String(rest.prefix { $0 != "/" && $0 != "?" })
        let ok = host.contains(".") && !u.contains(where: { $0.isWhitespace }) && u.count <= linkMax
        return ok ? u : ""
    }

    /// nil when the form is valid, otherwise the message to show.
    static func validate(title: String, body: String, link: String) -> String? {
        if title.trimmed.count < 3 { return "Enter a title" }
        if body.trimmed.isEmpty { return "Enter the announcement text" }
        if !link.trimmed.isEmpty && cleanLink(link).isEmpty { return "Enter a valid link, for example https://example.com" }
        return nil
    }
}

/// Live list of recent announcements; the newest active one is picked on the device (no composite index needed).
@MainActor
final class AnnouncementFeed: ObservableObject {
    static let shared = AnnouncementFeed()
    @Published var items: [Announcement] = []
    private var reg: ListenerRegistration? = nil
    var pinned: Announcement? { AnnouncementLogic.newestActive(items) }

    func start() {
        if reg != nil { return }
        reg = Graph.db.collection("announcements").order(by: "createdAt", descending: true).limit(to: 20)
            .addSnapshotListener { [weak self] s, _ in
                guard let s = s else { return }
                let list = s.documents.map { Announcement.from(id: $0.documentID, data: $0.data()) }
                Task { @MainActor in self?.items = list }
            }
    }
}

enum AnnouncementRepo {
    /// Admins only (enforced by the rules). Returns the new id.
    static func post(title: String, body: String, link: String) async throws -> String {
        let ref = Graph.db.collection("announcements").document()
        try await ref.setData([
            "title": String(title.trimmed.prefix(AnnouncementLogic.titleMax)),
            "body": String(body.trimmed.prefix(AnnouncementLogic.bodyMax)),
            "link": AnnouncementLogic.cleanLink(link),
            "createdAt": FieldValue.serverTimestamp(),
            "createdBy": Graph.uid ?? "",
            "active": true,
        ])
        // Push to every member (topic "all") through the Worker; the Worker's cron is the backup if this call fails.
        _ = await V250Api.post("/v282/announcement/notify", ["id": ref.documentID])
        return ref.documentID
    }

    static func deactivate(_ id: String) async throws {
        try await Graph.db.collection("announcements").document(id).updateData(["active": false])
    }
}

/// 2.8.2: floating "Announce" button for admins only, stacked directly above the Home "+ Post" button.
/// Same style as the Post button (indigo, rounded 16, same shadow, semibold label), about 18% smaller like the Post button.
struct AdminAnnounceFab: View {
    @ObservedObject private var session = Session.shared
    @State private var open = false
    var body: some View {
        if session.state.isAdmin {
            Button { open = true } label: {
                Image(systemName: "megaphone")
                    .font(.system(size: fit(18), weight: .semibold))
                    .foregroundColor(.brandText)
                    .frame(width: fit(48), height: fit(48))
                    .background(Circle().fill(Color.cardBg))
                    .overlay(Circle().stroke(Color.line, lineWidth: 1))
                    .shadow(color: .black.opacity(0.14), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Post announcement")
            .sheet(isPresented: $open) { AnnouncementSheet() }
        }
    }
}

struct AnnouncementSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var text = ""
    @State private var link = ""
    @State private var busy = false
    @State private var error: String? = nil
    // 2.8.3: Poll option in the same sheet (owner: "add poll build in annocument tab, by admin")
    @State private var mode = "Announcement"
    @State private var question = ""
    @State private var options = ["", ""]
    @State private var endsAt = Date().addingTimeInterval(86_400)
    @State private var notifyAll = true
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: fit(8)) {
                Heading(mode == "Poll" ? "Post poll" : "Post announcement")
                ChipRow(options: ["Announcement", "Poll"], selected: mode) { mode = $0; error = nil }
                if mode == "Poll" {
                    PollFormFields(question: $question, options: $options, endsAt: $endsAt)
                    ChipRow(options: ["Notify all members", "No notification"], selected: notifyAll ? "Notify all members" : "No notification") { notifyAll = $0 == "Notify all members" }
                    if let e = error { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }
                    Note("The poll is pinned at the top of Home until it ends. Each member votes once and then sees the results.")
                    PrimaryButton("Post", enabled: !busy, busy: busy) {
                        let end = Int64(endsAt.timeIntervalSince1970 * 1000)
                        if let e = PollLogic.validate(question: question, options: options, endsAt: end, now: nowMs()) { error = e; return }
                        error = nil; busy = true
                        let q = question, o = options, n = notifyAll
                        launch {
                            do {
                                _ = try await PollRepo.create(question: q, options: o, endsAt: end, notify: n)
                                Toast.show("Poll posted and pinned on Home.")
                                dismiss()
                            } catch { Toast.show("Could not post: \(error.localizedDescription)") }
                            busy = false
                        }
                    }
                    SecondaryButton("Cancel") { dismiss() }
                } else {
                Field("Title", Binding(get: { title }, set: { title = String($0.prefix(AnnouncementLogic.titleMax)) }))
                Field("Announcement", Binding(get: { text }, set: { text = String($0.prefix(AnnouncementLogic.bodyMax)) }), singleLine: false, minLines: 4)
                Field("Link (optional)", Binding(get: { link }, set: { link = String($0.prefix(AnnouncementLogic.linkMax)) }), keyboard: .URL)
                if let e = error { Text(e).font(.nt(size: 13)).foregroundColor(.urgentRed) }
                Note("Every member gets a notification, and the announcement is pinned at the top of Home.")
                PrimaryButton("Post", enabled: !busy, busy: busy) {
                    if let e = AnnouncementLogic.validate(title: title, body: text, link: link) { error = e; return }
                    error = nil; busy = true
                    let t = title, b = text, l = link
                    launch {
                        do {
                            _ = try await AnnouncementRepo.post(title: t, body: b, link: l)
                            Toast.show("Announcement posted. Members will be notified.")
                            dismiss()
                        } catch { Toast.show("Could not post: \(error.localizedDescription)") }
                        busy = false
                    }
                }
                SecondaryButton("Cancel") { dismiss() }
                }
            }.padding(fit(16))
        }.background(Color.lavender.ignoresSafeArea())
    }
}

/// Pinned announcement card: the existing post card (NtCard, TagChip, fonts) with a small speaker emblem.
struct AnnouncementCard: View {
    let a: Announcement
    var compact: Bool = false
    @EnvironmentObject var session: Session
    @State private var spec: ConfirmSpec? = nil
    @State private var showDetail = false
    var body: some View {
        // Tapping any announcement (with or without a link) opens the full announcement
        NtCard(onClick: { showDetail = true }) {
            HStack(spacing: fit(6)) {
                Image(systemName: "megaphone").font(.system(size: fit(14))).foregroundColor(.brandText).accessibilityLabel("Announcement")
                TagChip("Announcement")
                Spacer()
                Text(timeAgo(a.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
                if session.state.isAdmin {
                    Menu {
                        Button(role: .destructive) {
                            let id = a.id
                            spec = ConfirmSpec(title: "Deactivate this announcement?", text: "Members will no longer see it on Home.", confirm: "Deactivate") {
                                launch {
                                    do { try await AnnouncementRepo.deactivate(id); Toast.show("Announcement deactivated") }
                                    catch { Toast.show("Could not deactivate the announcement") }
                                }
                            }
                        } label: { Label("Deactivate announcement", systemImage: "eye.slash") }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: fit(15), weight: .bold)).foregroundColor(.muted)
                            .frame(width: fit(30), height: fit(24)).contentShape(Rectangle())
                    }
                    .confirm($spec)
                }
            }
            Text(a.title).font(.nt(size: compact ? 14.5 : 16, weight: .bold)).foregroundColor(.ink).lineLimit(compact ? 1 : nil)
            if !a.body.isBlank { Text(a.body).font(.nt(size: compact ? 12.5 : 14)).foregroundColor(.ink).lineLimit(compact ? 2 : nil) }
            if !a.link.isBlank {
                Text(a.link).font(.nt(size: 13)).foregroundColor(.brandText).underline().lineLimit(compact ? 1 : nil)
            }
        }
        .sheet(isPresented: $showDetail) { AnnouncementDetailSheet(a: a) }
    }
}

/// Full announcement: speaker + "Announcement" tag + time, the complete title and message (scrollable),
/// an "Open link" button when a link was added, and Done.
struct AnnouncementDetailSheet: View {
    let a: Announcement
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: Compact.gap) {
            HStack(spacing: fit(6)) {
                Image(systemName: "megaphone").font(.system(size: fit(16))).foregroundColor(.brandText).accessibilityLabel("Announcement")
                TagChip("Announcement")
                Spacer()
                Text(timeAgo(a.createdAt)).font(.nt(size: 12)).foregroundColor(.muted)
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: Compact.gap) {
                    Text(a.title).font(.nt(size: 19, weight: .bold)).foregroundColor(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if !a.body.isBlank {
                        Text(a.body).font(.nt(size: 15)).foregroundColor(.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !a.link.isBlank {
                PrimaryButton("Open link") { Outbound.openUrl(a.link) }
            }
            SecondaryButton("Done") { dismiss() }
        }
        .padding(fit(16))
        .background(Color.lavender.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }
}
