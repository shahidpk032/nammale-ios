import SwiftUI
import FirebaseFirestore

/// 3.0.2 Private Tharavadu Corner (100% parity with Android V302Tharavadu.kt)
enum TharavaduHelper302 {
    static func keyOf(_ raw: String) -> String {
        raw.trimmed.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    static func matchesTharavadu(_ p: Post, tharavaduName: String) -> Bool {
        let clean = tharavaduName.trimmed.lowercased()
        guard clean.count >= 2 else { return false }
        let hay = [p.title, p.description, p.xs("deceasedName"), p.xs("tharavad"), p.xs("familyName")]
            .joined(separator: " ").lowercased()
        return hay.contains(clean)
    }
}

struct TharavaduCornerDoc302 {
    let key: String
    let name: String
    let admins: [String]
    let createdBy: String
}

struct TharavaduPostDoc302: Identifiable {
    let id: String
    let authorUid: String
    let authorName: String
    let body: String
    let createdAt: Int64
}

struct TharavaduRelative302: Identifiable {
    var id: String { uid }
    let uid: String
    let fullName: String
    let area: String
    let emirate: String
}

/// Matching translucent "My Tharavadu" pill for the Home header pill row directly right of the rank pill.
struct HomeTharavaduPillDark: View {
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 4) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                Text("My Tharavadu")
                    .font(.nt(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Color.white.opacity(0.14)))
        }
        .buttonStyle(.plain)
    }
}

struct TharavaduCornerScreen: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var session: Session
    @State private var loading = true
    @State private var corner: TharavaduCornerDoc302? = nil
    @State private var posts: [TharavaduPostDoc302] = []
    @State private var relatives: [TharavaduRelative302] = []
    @State private var tab = 0
    @State private var draft = ""
    @State private var busy = false

    private var me: UserProfile? { session.state.user }
    private var myUid: String { me?.uid ?? "" }
    private var tharavadu: String { (me?.houseName ?? "").trimmed }
    private var tKey: String { TharavaduHelper302.keyOf(tharavadu) }

    /// One-way Demise routing from already-loaded cached posts (zero extra Firestore reads).
    private var routedDemise: [Post] {
        guard !tharavadu.isEmpty else { return [] }
        return Array(ReadCache.allPostsOnce().filter {
            $0.cat == .demise && $0.status == "approved" && TharavaduHelper302.matchesTharavadu($0, tharavaduName: tharavadu)
        }.prefix(10))
    }

    var body: some View {
        Screen("My Tharavadu", onBack: { nav.back() }) {
            if tharavadu.isEmpty {
                NtCard {
                    Heading("Tharavadu not set")
                    Text("Your profile does not list a tharavadu yet. Request a tharavadu update from your Profile to join your private family corner.")
                        .font(.nt(size: 14)).foregroundColor(.muted)
                    PrimaryButton("Open Profile") { nav.go(.profile) }
                }
            } else {
                GradientCard {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.fill").foregroundColor(.white).font(.system(size: 15, weight: .semibold))
                        Text(tharavadu).font(.head(20)).foregroundColor(.white)
                    }
                    Text("Strictly private to members of \(tharavadu). Nothing shared here is ever visible to other families or outside this corner.")
                        .font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                }

                if !routedDemise.isEmpty {
                    NtCard {
                        HStack(spacing: 8) {
                            TagChip("Demise notice", bg: Color.urgentRed.opacity(0.14), fg: .urgentRed)
                            Text("Shared for your family").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        ForEach(routedDemise) { dp in
                            Button { nav.go(.post(dp.id)) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dp.title).font(.nt(size: 14.5, weight: .bold)).foregroundColor(.headingInk)
                                    let sub = [dp.xs("deceasedName"), dp.xs("masjid"), dp.xs("prayerTime")].filter { !$0.isBlank }.joined(separator: " · ")
                                    if !sub.isEmpty { Text(sub).font(.nt(size: 12.5)).foregroundColor(.muted) }
                                    Text("Tap to view details ›").font(.nt(size: 12, weight: .semibold)).foregroundColor(.accentText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.soft))
                            }.buttonStyle(.plain)
                        }
                    }
                }

                if loading {
                    Note("Loading your family corner…")
                } else if let c = corner {
                    let isCornerAdmin = c.admins.contains(myUid) || session.state.isAdmin
                    let labels = ["Family feed", "Relatives (\(relatives.count))", "Admins"]
                    ChipRow(options: labels, selected: labels[tab]) { l in
                        if l.hasPrefix("Relatives") { tab = 1 } else if l == "Admins" { tab = 2 } else { tab = 0 }
                    }

                    if tab == 0 {
                        NtCard {
                            Field("Share a private update with \(tharavadu)…", Binding(get: { draft }, set: { draft = String($0.prefix(1500)) }), singleLine: false, minLines: 3)
                            PrimaryButton("Post privately", busy: busy) {
                                let text = draft.trimmed
                                guard !text.isEmpty else { return }
                                launch {
                                    busy = true
                                    do {
                                        _ = try await Graph.db.collection("tharavaduCorners").document(tKey).collection("posts").addDocument(data: [
                                            "authorUid": myUid,
                                            "authorName": (me?.fullName.isBlank == false ? me!.fullName : "Family member"),
                                            "body": text,
                                            "createdAt": FieldValue.serverTimestamp(),
                                        ])
                                        draft = ""
                                        await reload()
                                    } catch { Toast.show("Could not post right now.") }
                                    busy = false
                                }
                            }
                        }
                        if posts.isEmpty {
                            Empty("No family posts yet. Share the first private update above.")
                        } else {
                            ForEach(posts) { p in
                                NtCard {
                                    HStack {
                                        Text(p.authorName).font(.nt(size: 14, weight: .bold)).foregroundColor(.headingInk)
                                        Spacer()
                                        if p.createdAt > 0 { Text(timeAgo(p.createdAt)).font(.nt(size: 11.5)).foregroundColor(.muted) }
                                    }
                                    Text(p.body).font(.nt(size: 14.5)).foregroundColor(.ink)
                                    if p.authorUid == myUid || isCornerAdmin {
                                        Button("Delete") {
                                            launch {
                                                try? await Graph.db.collection("tharavaduCorners").document(tKey).collection("posts").document(p.id).delete()
                                                await reload()
                                            }
                                        }.font(.nt(size: 12, weight: .semibold)).foregroundColor(.urgentRed)
                                    }
                                }
                            }
                        }
                    } else if tab == 1 {
                        if relatives.isEmpty {
                            Empty("No other members listed under \(tharavadu) yet.")
                        } else {
                            NtCard {
                                ForEach(Array(relatives.enumerated()), id: \.element.id) { idx, r in
                                    if idx > 0 { Divider().background(Color.line) }
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.fullName).font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.headingInk)
                                            let loc = [r.area, r.emirate].filter { !$0.isBlank }.joined(separator: ", ")
                                            if !loc.isEmpty { Text(loc).font(.nt(size: 12)).foregroundColor(.muted) }
                                        }
                                        Spacer()
                                        if c.admins.contains(r.uid) { TagChip("Admin") }
                                    }.padding(.vertical, 4)
                                }
                            }
                        }
                    } else {
                        NtCard {
                            Heading("Tharavadu Admins")
                            Text("Internal admins manage private posts and can appoint other relatives from \(tharavadu) as co-admins.")
                                .font(.nt(size: 13)).foregroundColor(.muted)
                            ForEach(relatives) { r in
                                let isAdm = c.admins.contains(r.uid)
                                HStack {
                                    Text(r.fullName).font(.nt(size: 14, weight: .medium)).foregroundColor(.ink)
                                    Spacer()
                                    if isCornerAdmin && r.uid != myUid {
                                        Pill(text: isAdm ? "Remove admin" : "Make admin", filled: !isAdm) {
                                            launch {
                                                let next = isAdm ? c.admins.filter { $0 != r.uid } : Array(Set(c.admins + [r.uid]))
                                                guard !next.isEmpty else { return }
                                                try? await Graph.db.collection("tharavaduCorners").document(tKey).updateData(["admins": next])
                                                await reload()
                                            }
                                        }
                                    } else if isAdm {
                                        TagChip("Admin")
                                    }
                                }.padding(.vertical, 3)
                            }
                        }
                    }
                } else {
                    NtCard {
                        Heading("Start your private family corner")
                        Text("No private corner has been started for \(tharavadu) yet. You can start it now and invite relatives from \(tharavadu), or appoint co-admins anytime.")
                            .font(.nt(size: 14)).foregroundColor(.muted)
                        PrimaryButton("Start \(tharavadu) Corner", busy: busy) {
                            launch {
                                busy = true
                                do {
                                    try await Graph.db.collection("tharavaduCorners").document(tKey).setData([
                                        "name": tharavadu,
                                        "createdBy": myUid,
                                        "admins": [myUid],
                                        "createdAt": FieldValue.serverTimestamp(),
                                    ])
                                    Toast.show("\(tharavadu) corner started")
                                    await reload()
                                } catch { Toast.show("Could not start corner right now.") }
                                busy = false
                            }
                        }
                    }
                }
            }
        }
        .task(id: tKey) { await reload() }
    }

    private func reload() async {
        guard !tKey.isEmpty else { loading = false; return }
        loading = true
        do {
            let doc = try await Graph.db.collection("tharavaduCorners").document(tKey).getDocument()
            if doc.exists, let d = doc.data() {
                let adm = (d["admins"] as? [String]) ?? []
                corner = TharavaduCornerDoc302(
                    key: tKey,
                    name: ((d["name"] as? String) ?? tharavadu).ifBlank(tharavadu),
                    admins: adm,
                    createdBy: (d["createdBy"] as? String) ?? ""
                )
                let pSnap = try await Graph.db.collection("tharavaduCorners").document(tKey)
                    .collection("posts").order(by: "createdAt", descending: true).limit(to: 40).getDocuments()
                posts = pSnap.documents.map { p in
                    let m = p.data()
                    let ts = (m["createdAt"] as? Timestamp)?.dateValue().timeIntervalSince1970 ?? 0
                    return TharavaduPostDoc302(
                        id: p.documentID,
                        authorUid: (m["authorUid"] as? String) ?? "",
                        authorName: ((m["authorName"] as? String) ?? "Family member").ifBlank("Family member"),
                        body: (m["body"] as? String) ?? "",
                        createdAt: Int64(ts * 1000)
                    )
                }
                let rSnap = try await Graph.db.collection("users")
                    .whereField("status", isEqualTo: "approved")
                    .whereField("houseName", isEqualTo: tharavadu)
                    .limit(to: 100).getDocuments()
                relatives = rSnap.documents.map { r in
                    let m = r.data()
                    return TharavaduRelative302(
                        uid: r.documentID,
                        fullName: ((m["fullName"] as? String) ?? "Member").ifBlank("Member"),
                        area: (m["area"] as? String) ?? "",
                        emirate: (m["emirate"] as? String) ?? ""
                    )
                }.sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
            } else {
                corner = nil
                posts = []
            }
        } catch {}
        loading = false
    }
}
