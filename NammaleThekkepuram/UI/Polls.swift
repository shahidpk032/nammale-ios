import SwiftUI
import UIKit
import FirebaseFirestore

// =====================================================================================
// 2.8.3 Admin polls on Home. Created from the floating "Announce" button (Poll option in "Post announcement").
// Open polls are pinned at the top of Home in the pinned announcement card style; once ended they unpin and show
// final results (under the "Latest posts" heading) for 3 days. Admins can end early or deactivate. Same as Android ui/Polls.kt.
// =====================================================================================
private func ms(_ t: Timestamp?) -> Int64 { t.map { Int64($0.dateValue().timeIntervalSince1970 * 1000) } ?? 0 }

extension Poll {
    static func from(id: String, data d: [String: Any]) -> Poll {
        Poll(id: id, question: d["question"] as? String ?? "", options: (d["options"] as? [Any])?.compactMap { $0 as? String } ?? [],
             endsAt: ms(d["endsAt"] as? Timestamp), createdAt: ms(d["createdAt"] as? Timestamp),
             createdBy: d["createdBy"] as? String ?? "", active: d["active"] as? Bool ?? true)
    }
}

/// Live list of recent polls plus a 30 s clock, so a poll unpins on time without a reload.
@MainActor
final class PollFeed: ObservableObject {
    static let shared = PollFeed()
    @Published var items: [Poll] = []
    @Published var now: Int64 = nowMs()
    private var reg: ListenerRegistration? = nil
    private var timer: Timer? = nil
    var pinned: [Poll] { PollLogic.pinned(items, now: now) }
    var ended: [Poll] { PollLogic.recentlyEnded(items, now: now) }

    func start() {
        if reg == nil {
            reg = Graph.db.collection("polls").order(by: "createdAt", descending: true).limit(to: 20)
                .addSnapshotListener { [weak self] s, _ in
                    guard let s = s else { return }
                    let list = s.documents.map { Poll.from(id: $0.documentID, data: $0.data()) }
                    Task { @MainActor in self?.items = list; self?.now = nowMs() }
                }
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self = self, !self.items.isEmpty, UIApplication.shared.applicationState == .active else { return }
                    self.now = nowMs()
                }
            }
        }
    }
    deinit { timer?.invalidate(); reg?.remove() }
}

/// 3.0.4 scaling: cached poll tallies + this member's single vote doc (no 5,000-doc listener).
@MainActor
final class PollVotes: ObservableObject {
    @Published var counts: [Int: Int] = [:]
    @Published var myVote: Int? = nil
    private var reg: ListenerRegistration? = nil
    private var pollTask: Task<Void, Never>? = nil
    private var started = false
    private var firstSnap = true

    func start(_ pollId: String) {
        if started || pollId.isEmpty { return }
        started = true
        if let uid = Graph.uid, !uid.isEmpty {
            reg = Graph.db.collection("polls").document(pollId).collection("votes").document(uid)
                .addSnapshotListener { [weak self] d, _ in
                    let opt = (d?.data()?["option"] as? NSNumber)?.intValue
                    Task { @MainActor [weak self] in
                        guard let self = self else { return }
                        self.myVote = opt
                        if self.firstSnap { self.firstSnap = false } else { await self.refresh(pollId) }
                    }
                }
        }
        pollTask = Task { [weak self] in
            guard let self = self else { return }
            await self.refresh(pollId)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: ReadCache.jitterNs(30_000_000_000))
                if Task.isCancelled { return }
                await self.refresh(pollId)
            }
        }
    }

    private func refresh(_ pollId: String) async {
        if let remote = await Api304.pollSummary(pollId) {
            self.counts = remote
        }
    }

    deinit {
        pollTask?.cancel()
        reg?.remove()
    }
}

enum PollRepo {
    /// Admins only (enforced by the rules). Returns the new id.
    static func create(question: String, options: [String], endsAt: Int64, notify: Bool) async throws -> String {
        let ref = Graph.db.collection("polls").document()
        try await ref.setData([
            "question": String(question.trimmed.prefix(PollLogic.questionMax)),
            "options": PollLogic.cleanOptions(options),
            "endsAt": Timestamp(date: Date(timeIntervalSince1970: TimeInterval(endsAt) / 1000)),
            "createdAt": FieldValue.serverTimestamp(),
            "createdBy": Graph.uid ?? "",
            "active": true,
        ])
        if notify { _ = await V250Api.post("/v282/poll/notify", ["id": ref.documentID]) }
        return ref.documentID
    }

    /// One vote per member: the rules allow only create (no change of vote).
    static func vote(_ pollId: String, option: Int) async throws {
        guard let uid = Graph.uid else { throw AppError("Please sign in") }
        try await Graph.db.collection("polls").document(pollId).collection("votes").document(uid)
            .setData(["option": option, "at": FieldValue.serverTimestamp()])
        await Api304.pollBust(pollId)
    }

    static func endNow(_ id: String) async throws {
        try await Graph.db.collection("polls").document(id).updateData(["endsAt": FieldValue.serverTimestamp()])
    }

    static func deactivate(_ id: String) async throws {
        try await Graph.db.collection("polls").document(id).updateData(["active": false])
    }
}

/// Poll fields inside the existing "Post announcement" sheet (same Field / ChipRow / Pill / DatePicker components).
struct PollFormFields: View {
    @Binding var question: String
    @Binding var options: [String]
    @Binding var endsAt: Date
    var body: some View {
        Field("Question", Binding(get: { question }, set: { question = String($0.prefix(PollLogic.questionMax)) }), singleLine: false, minLines: 2)
        ForEach(options.indices, id: \.self) { i in
            Field("Option \(i + 1)" + (i >= PollLogic.minOptions ? " (optional)" : ""),
                  Binding(get: { i < options.count ? options[i] : "" }, set: { v in if i < options.count { options[i] = String(v.prefix(PollLogic.optionMax)) } }))
        }
        HStack(spacing: fit(8)) {
            if options.count < PollLogic.maxOptions { Pill(text: "+ Option", filled: false, expand: true) { options.append("") } }
            if options.count > PollLogic.minOptions { Pill(text: "- Option", filled: false, expand: true) { options.removeLast() } }
        }
        DatePicker("Poll ends", selection: $endsAt, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            .font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText).tint(.brandText)
    }
}

/// Poll card: the pinned announcement card (NtCard, TagChip, fonts) with a poll emblem.
struct PollCard: View {
    let p: Poll
    let now: Int64
    let pinned: Bool
    var compact: Bool = false
    @EnvironmentObject var session: Session
    @StateObject private var live = PollVotes()
    @State private var sending: Int? = nil
    @State private var spec: ConfirmSpec? = nil

    var body: some View {
        let myVote = live.myVote ?? sending
        let open = PollLogic.isOpen(p, now: now)
        let showResults = PollLogic.showResults(p, myVote: myVote, now: now)
        let counts = (0..<p.options.count).map { idx -> Int in
            let base = live.counts[idx] ?? 0
            return (live.myVote == nil && sending == idx) ? base + 1 : base
        }
        let pct = PollLogic.percents(counts)
        let total = counts.reduce(0, +)
        NtCard {
            HStack(spacing: fit(6)) {
                Image(systemName: "chart.bar").font(.system(size: fit(14))).foregroundColor(.brandText).accessibilityLabel("Poll")
                TagChip("Poll")
                if pinned { TagChip("Pinned") }
                Spacer()
                Text(PollLogic.endsText(p, now: now)).font(.nt(size: 12)).foregroundColor(.muted)
                if session.state.isAdmin {
                    Menu {
                        if open {
                            Button {
                                let id = p.id
                                spec = ConfirmSpec(title: "End this poll now?", text: "Voting closes and the final results stay on Home for 3 days.", confirm: "End poll") {
                                    launch { do { try await PollRepo.endNow(id); Toast.show("Poll ended") } catch { Toast.show("Could not update the poll") } }
                                }
                            } label: { Label("End poll now", systemImage: "stop.circle") }
                        }
                        Button(role: .destructive) {
                            let id = p.id
                            spec = ConfirmSpec(title: "Deactivate this poll?", text: "Members will no longer see this poll.", confirm: "Deactivate") {
                                launch { do { try await PollRepo.deactivate(id); Toast.show("Poll deactivated") } catch { Toast.show("Could not update the poll") } }
                            }
                        } label: { Label("Deactivate poll", systemImage: "eye.slash") }
                    } label: {
                        Image(systemName: "ellipsis").font(.system(size: fit(15), weight: .bold)).foregroundColor(.muted)
                            .frame(width: fit(30), height: fit(24)).contentShape(Rectangle())
                    }
                    .confirm($spec)
                }
            }
            Text(p.question).font(.nt(size: 16, weight: .bold)).foregroundColor(.ink)
            if compact && !showResults {
                let cols = Array(repeating: GridItem(.flexible(), spacing: 8), count: min(max(p.options.count, 1), 2))
                LazyVGrid(columns: cols, spacing: fit(6)) {
                    ForEach(Array(p.options.enumerated()), id: \.offset) { i, o in
                        Button {
                            guard sending == nil, Graph.uid != nil else { return }
                            sending = i
                            let id = p.id
                            launch {
                                do { try await PollRepo.vote(id, option: i) }
                                catch { sending = nil; Toast.show("Could not vote: \(error.localizedDescription)") }
                            }
                        } label: {
                            Text(o).font(.nt(size: 12.5, weight: .semibold)).foregroundColor(.brandText)
                                .lineLimit(1).minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.horizontal, fit(10)).padding(.vertical, fit(7))
                                .background(RoundedRectangle(cornerRadius: fit(10)).fill(Color.lavenderChip))
                        }.buttonStyle(.plain)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                    ForEach(Array(p.options.enumerated()), id: \.offset) { i, o in
                        if !showResults {
                            Button {
                                guard sending == nil, Graph.uid != nil else { return }
                                sending = i
                                let id = p.id
                                launch {
                                    do { try await PollRepo.vote(id, option: i) }
                                    catch { sending = nil; Toast.show("Could not vote: \(error.localizedDescription)") }
                                }
                            } label: {
                                Text(o).font(.nt(size: 14, weight: .semibold)).foregroundColor(.brandText)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Compact.card).padding(.vertical, fit(9))
                                    .background(Capsule().fill(Color.lavenderChip))
                            }.buttonStyle(.plain)
                        } else {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text((myVote == i ? "✓ " : "") + o).font(.nt(size: compact ? 12.5 : 14, weight: myVote == i ? .semibold : .regular))
                                        .foregroundColor(myVote == i ? .brandText : .ink).lineLimit(1)
                                    Spacer()
                                    Text("\(i < pct.count ? pct[i] : 0)%").font(.nt(size: compact ? 12 : 13, weight: .semibold)).foregroundColor(.accentText)
                                }
                                ProgressView(value: Double(i < pct.count ? pct[i] : 0) / 100).tint(.accentText)
                            }
                        }
                    }
                }
            }
            if compact {
                Text(!open ? "Final · \(total) \(total == 1 ? "vote" : "votes")"
                     : (myVote != nil ? "Voted · \(total) \(total == 1 ? "vote" : "votes")" : "Tap to vote"))
                    .font(.nt(size: 11)).foregroundColor(.muted)
            } else {
                Note(!open ? "Final results · \(total) \(total == 1 ? "vote" : "votes")"
                     : (myVote != nil ? "Thank you for voting · \(total) \(total == 1 ? "vote" : "votes")"
                        : "Tap an option to vote. One vote per member. Results show after you vote."))
            }
        }
        .onAppear { live.start(p.id) }
    }
}
