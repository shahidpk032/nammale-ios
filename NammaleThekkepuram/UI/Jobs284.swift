import SwiftUI
import FirebaseFirestore

// =====================================================================================
// 2.8.4 Jobs | Job Seekers (approved previews jobs_split / jobs_seeker_check / jobs_got_job, 16 Dec 2026).
//  - 30-day check: the Worker sets seekerPingAt and pushes; here the poster answers "Still looking" (seekerOpenAt = server time),
//    "Got the job" or "Later". "From outside" closes the post. "Through the app / a member helped" opens "Who helped you?"
//    (Worker /v284/members/search: approved members, short names only) and saves the helper on the post. The Worker then sends
//    the helper a thank-you push with a short dua (POST /v284/job/thanks; its :15 tick is the fallback).
//  - Existing components only (ReportSheet layout, Heading, Pill, Note, Field, PrimaryButton, SecondaryButton). Same as Android ui/Jobs284.kt.
// =====================================================================================
extension Post {
    var jobType: String { xs("jobType") }
    var isSeeker: Bool { JobsLogic.isSeeker(category: category, jobType: jobType) }
    var jobsLabel: String { JobsLogic.label(category: category, jobType: jobType, catLabel: cat.label) }
}

/// The floating button's text on the Jobs page ("Post a job" / "I'm looking for work"); nil = "Post".
func jobsFabLabel(_ r: Route) -> String? {
    if case let .create(cat, _, edit, _, jobType) = r, cat == Cat.jobs.rawValue, edit == nil {
        return JobsLogic.fabLabel(jobType == JobsLogic.seeker ? JobsLogic.fabRoute(1) : JobsLogic.fabRoute(0))
    }
    return nil
}

@MainActor
final class JobsSeeker: ObservableObject {
    static let shared = JobsSeeker()
    /// "Later" on this iPhone: not asked again until the app is opened again.
    @Published var later: Set<String> = []

    static func stillLooking(_ p: Post) async throws {
        try await Graph.db.collection("posts").document(p.id)
            .updateData(["seekerOpenAt": FieldValue.serverTimestamp(), "updatedAt": FieldValue.serverTimestamp()])
    }

    /// Closes the seeker's own post; for a member's help, saves the helper and asks the Worker to send the thanks now.
    static func gotJob(_ p: Post, fromMember: Bool, helperUid: String = "", helperName: String = "") async throws -> Bool {
        guard var m = JobsLogic.gotJobFields(fromMember: fromMember, helperUid: helperUid, helperName: helperName, myUid: Graph.uid ?? "") else { return false }
        m["expiresAt"] = Timestamp(date: Date())
        m["updatedAt"] = FieldValue.serverTimestamp()
        try await Graph.db.collection("posts").document(p.id).updateData(m)
        if fromMember { _ = await V250Api.post("/v284/job/thanks", ["id": p.id]) }   // the Worker's tick is the fallback
        return true
    }

    struct Member: Identifiable, Equatable { let id: String; let name: String }
    static func search(_ q: String) async -> [Member]? {
        let r = await V250Api.post("/v284/members/search", ["q": q])
        guard (r["ok"] as? Bool) == true else { return nil }
        let a = (r["members"] as? [[String: Any]]) ?? []
        return a.compactMap { o in
            let uid = (o["uid"] as? String) ?? ""
            return uid.isEmpty ? nil : Member(id: uid, name: (o["name"] as? String) ?? "")
        }
    }
}

private struct SeekerItem: Identifiable { let p: Post; var id: String { p.id } }

/// Shows the 30-day check for the member's own seeker post (Jobs page and the post page).
struct SeekerCheckModifier: ViewModifier {
    let candidates: [Post]?
    @ObservedObject private var st = JobsSeeker.shared
    private var pending: SeekerItem? {
        let me = Graph.uid ?? ""
        guard !me.isEmpty, let p = candidates?.first(where: { $0.posterUid == me && !st.later.contains($0.id)
            && JobsLogic.promptPending(category: $0.category, jobType: $0.jobType, closed: $0.closed, status: $0.status, pingAt: $0.seekerPingAt, openAt: $0.seekerOpenAt) })
        else { return nil }
        return SeekerItem(p: p)
    }
    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { pending }, set: { v in if v == nil, let p = pending { st.later.insert(p.id) } })) { item in
            SeekerCheckSheet(p: item.p)
        }
    }
}
extension View {
    func seekerCheck(_ candidates: [Post]?) -> some View { modifier(SeekerCheckModifier(candidates: candidates)) }
}

private struct SeekerCheckSheet: View {
    let p: Post
    @Environment(\.dismiss) private var dismiss
    @State private var step = 1   // 1 check, 2 how, 3 who helped
    @State private var q = ""
    @State private var list: [JobsSeeker.Member]? = []
    @State private var busy = false
    @State private var chosen: JobsSeeker.Member? = nil

    private func done() { JobsSeeker.shared.later.insert(p.id); dismiss() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch step {
            case 1:
                Heading("Are you still looking for work?")
                Text("Your post \"" + p.title + "\" has been up for \(JobsLogic.checkDays) days. It stays up until you get a job.")
                    .font(.nt(size: 14)).foregroundColor(.brandText)
                Pill(text: "Still looking", filled: true, expand: true) {
                    let post = p
                    done()
                    launch { do { try await JobsSeeker.stillLooking(post) } catch { Toast.show("Could not save. Please try again.") } }
                }
                Pill(text: "Got the job", filled: false, expand: true) { step = 2 }
                SecondaryButton("Later") { done() }
            case 2:
                Heading("Alhamdulillah! Congratulations \u{1F389}")
                Text("How did you get the job?").font(.nt(size: 14)).foregroundColor(.brandText)
                Pill(text: "From outside", filled: false, expand: true) {
                    let post = p
                    done()
                    launch { do { _ = try await JobsSeeker.gotJob(post, fromMember: false) } catch { Toast.show("Could not save. Please try again.") } }
                }
                Pill(text: "Through the app / a member helped", filled: true, expand: true) { step = 3 }
                Note("Either way, your Job Seeker post will be removed.")
                SecondaryButton("Cancel") { done() }
            default:
                Heading("Who helped you?")
                Field("Search by name", Binding(get: { q }, set: { q = String($0.prefix(40)) }))
                if busy { ProgressView().tint(.accentText) }
                else if list == nil { Note("Could not search right now. Please try again.") }
                else if q.trimmed.count < 2 { Note("Type at least 2 letters of their name.") }
                else if (list ?? []).isEmpty { Note("No members found.") }
                else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(list ?? []) { m in
                                Button { chosen = m } label: {
                                    Text(m.name).font(.nt(size: 15, weight: .semibold)).foregroundColor(.brandText)
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12).padding(.horizontal, 6)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(chosen == m ? Color.lavenderChip : Color.clear))
                                }.buttonStyle(.plain)
                                Divider().background(Color.line)
                            }
                        }
                    }.frame(maxHeight: 280)
                }
                PrimaryButton("Send thanks", enabled: chosen != nil) {
                    guard let m = chosen else { return }
                    let post = p
                    done()
                    launch {
                        let ok = (try? await JobsSeeker.gotJob(post, fromMember: true, helperUid: m.id, helperName: m.name)) ?? false
                        Toast.show(ok ? "Alhamdulillah! We will send " + m.name + " your thanks." : "Could not save. Please try again.")
                    }
                }
                SecondaryButton("Close") { done() }
            }
            Spacer()
        }
        .padding(20).background(Color.lavender.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .task(id: q) {
            let t = q.trimmed
            if t.count < 2 { list = []; busy = false; return }
            try? await Task.sleep(nanoseconds: 400_000_000)   // typing pause
            if Task.isCancelled { return }
            busy = true
            list = await JobsSeeker.search(t)
            busy = false
        }
    }
}
