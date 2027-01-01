import SwiftUI
import PhotosUI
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

enum TharavaduPostType302: String, CaseIterable, Identifiable {
    case update = "update"
    case wedding = "wedding"
    case houseWarming = "house_warming"
    case gathering = "gathering"
    case tharavaduReunion = "tharavadu_reunion"
    case babyNaming = "baby_naming"
    case celebration = "celebration"
    case customEvent = "custom_event"   // 3.0.2: member names their own occasion

    var id: String { rawValue }

    var chipLabel: String {
        switch self {
        case .update: return "Update"
        case .wedding: return "Wedding"
        case .houseWarming: return "House Warming"
        case .gathering: return "Family Gathering"
        case .tharavaduReunion: return "Tharavadu Reunion"
        case .babyNaming: return "Baby / Naming"
        case .celebration: return "Celebration"
        case .customEvent: return "Custom Event"
        }
    }

    var badgeLabel: String {
        switch self {
        case .update: return ""
        case .wedding: return "Wedding Invitation"
        case .houseWarming: return "House Warming"
        case .gathering: return "Family Gathering"
        case .tharavaduReunion: return "Tharavadu Reunion"
        case .babyNaming: return "Baby / Naming"
        case .celebration: return "Celebration"
        case .customEvent: return "Custom Event"
        }
    }

    var titlePlaceholder: String {
        switch self {
        case .update: return "Title (optional)"
        case .wedding: return "Title (e.g. Aisha & Bilal's Wedding)"
        case .houseWarming: return "Title (e.g. New Home House Warming)"
        case .gathering: return "Title (e.g. Family Get-Together)"
        case .tharavaduReunion: return "Title (e.g. Annual Tharavadu Reunion)"
        case .babyNaming: return "Title (e.g. Baby Naming Ceremony)"
        case .celebration: return "Title (e.g. Family Celebration)"
        case .customEvent: return "Title (optional)"
        }
    }

    var badgeBg: Color {
        switch self {
        case .wedding: return Color(red: 0.85, green: 0.24, blue: 0.45).opacity(0.16)
        case .houseWarming: return Color(red: 0.85, green: 0.50, blue: 0.10).opacity(0.16)
        case .babyNaming: return Color(red: 0.08, green: 0.62, blue: 0.56).opacity(0.16)
        default: return .lavenderChip
        }
    }

    var badgeFg: Color {
        switch self {
        case .wedding: return Color(red: 0.85, green: 0.24, blue: 0.45)
        case .houseWarming: return Color(red: 0.80, green: 0.46, blue: 0.08)
        case .babyNaming: return Color(red: 0.08, green: 0.62, blue: 0.56)
        default: return .brandText
        }
    }

    static func from(_ raw: String) -> TharavaduPostType302 {
        TharavaduPostType302(rawValue: raw.trimmed.lowercased()) ?? .update
    }

    static func fromChip(_ label: String) -> TharavaduPostType302 {
        allCases.first { $0.chipLabel == label } ?? .update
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
    let postType: TharavaduPostType302
    let title: String
    let eventDate: String
    let eventTime: String
    let venue: String
    let body: String
    let photoUrls: [String]
    let createdAt: Int64
    var customEventLabel: String = ""   // 3.0.2

    /// Occasion badge: the member's own event name for Custom Event, otherwise the type's label.
    var badgeText: String {
        if postType == .customEvent { return customEventLabel.isBlank ? "Custom Event" : customEventLabel }
        return postType.badgeLabel
    }
}

struct TharavaduRelative302: Identifiable {
    var id: String { uid }
    let uid: String
    let fullName: String
    let area: String
    let emirate: String
}

private struct PickedTharavaduPhoto302: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage
}

@MainActor
private enum TharavaduPhotoStore302 {
    private static let cache: NSCache<NSString, UIImage> = TharavaduPhotoStore302.makeCache()
    private static func makeCache() -> NSCache<NSString, UIImage> {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 64
        return c
    }

    static func load(_ urlStr: String) async -> UIImage? {
        let k = urlStr as NSString
        if let hit = cache.object(forKey: k) { return hit }
        guard let url = URL(string: urlStr),
              let data = await V301.photoData(from: url),
              let img = await PhotoStore.decodeOffMain(data) else { return nil }
        cache.setObject(img, forKey: k)
        return img
    }
}

private struct TharavaduRemotePhoto302: View {
    let url: String
    let single: Bool
    @State private var img: UIImage? = nil
    @State private var failed = false
    @State private var zoom = false

    var body: some View {
        ZStack {
            if let img = img {
                if single {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: fit(320))
                        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
                        .contentShape(RoundedRectangle(cornerRadius: fit(14)))
                        .onTapGesture { zoom = true }
                } else {
                    Color.clear
                        .frame(width: fit(210), height: fit(170))
                        .overlay(Image(uiImage: img).resizable().scaledToFill())
                        .clipShape(RoundedRectangle(cornerRadius: fit(14)))
                        .contentShape(RoundedRectangle(cornerRadius: fit(14)))
                        .onTapGesture { zoom = true }
                }
            } else if !failed {
                RoundedRectangle(cornerRadius: fit(14))
                    .fill(Color.lavenderChip)
                    .frame(width: single ? nil : 210, height: fit(170))
                    .frame(maxWidth: single ? .infinity : 210)
                    .overlay(ProgressView().tint(.accentText))
            }
        }
        .task(id: url) {
            failed = false
            if let loaded = await TharavaduPhotoStore302.load(url) {
                img = loaded
            } else {
                failed = true
            }
        }
        .fullScreenCover(isPresented: $zoom) {
            if let img = img {
                PhotoViewer(img: img) { zoom = false }
            }
        }
    }
}

/// Matching translucent "My Tharavadu" pill for the Home header pill row directly right of the rank pill.
struct HomeTharavaduPillDark: View {
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: fit(4)) {
                Image(systemName: "person.3")
                    .font(.system(size: fit(11), weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                Text("My Tharavadu")
                    .font(.nt(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, fit(10))
            .frame(height: fit(30))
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

    // Composer state
    @State private var postType: TharavaduPostType302 = .update
    @State private var showDetails = false
    @State private var title = ""
    @State private var eventDate = ""
    @State private var eventTime = ""
    @State private var venue = ""
    @State private var customEventLabel = ""   // 3.0.2
    @State private var draft = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var pickedPhotos: [PickedTharavaduPhoto302] = []
    @State private var busy = false

    private var me: UserProfile? { session.state.user }
    private var myUid: String { me?.uid ?? "" }
    private var tharavadu: String { (me?.houseName ?? "").trimmed }
    private var tKey: String { TharavaduHelper302.keyOf(tharavadu) }

    /// One-way Demise routing loaded once off the main thread (never re-read in body).
    @State private var routedDemise: [Post] = []

    private var shouldShowDetails: Bool {
        postType != .update || showDetails
    }

    private var canPost: Bool {
        !draft.trimmed.isEmpty || !title.trimmed.isEmpty || !pickedPhotos.isEmpty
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
                    HStack(spacing: fit(8)) {
                        Image(systemName: "lock").foregroundColor(.white).font(.system(size: fit(15), weight: .semibold))
                        Text(tharavadu).font(.head(20)).foregroundColor(.white)
                    }
                    Text("Strictly private to members of \(tharavadu). Nothing shared here is ever visible to other families or outside this corner.")
                        .font(.nt(size: 13)).foregroundColor(.white.opacity(0.9))
                }

                if !routedDemise.isEmpty {
                    NtCard {
                        HStack(spacing: fit(8)) {
                            TagChip("Demise notice", bg: Color.urgentRed.opacity(0.14), fg: .urgentRed)
                            Text("Shared for your family").font(.nt(size: 12)).foregroundColor(.muted)
                        }
                        ForEach(routedDemise) { dp in
                            Button { nav.go(.post(dp.id)) } label: {
                                VStack(alignment: .leading, spacing: fit(3)) {
                                    Text(dp.title).font(.nt(size: 14.5, weight: .bold)).foregroundColor(.headingInk)
                                    let sub = [dp.xs("deceasedName"), dp.xs("masjid"), dp.xs("prayerTime")].filter { !$0.isBlank }.joined(separator: " · ")
                                    if !sub.isEmpty { Text(sub).font(.nt(size: 12.5)).foregroundColor(.muted) }
                                    Text("Tap to view details ›").font(.nt(size: 12, weight: .semibold)).foregroundColor(.accentText)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(fit(12))
                                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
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
                        composerCard
                        if posts.isEmpty {
                            Empty("No family posts yet. Share an update, wedding invitation, house warming, or family photo above.")
                        } else {
                            PagedList(posts) { p in
                                postCard(p, isCornerAdmin: isCornerAdmin)
                            }
                        }
                    } else if tab == 1 {
                        if relatives.isEmpty {
                            Empty("No other members listed under \(tharavadu) yet.")
                        } else {
                            NtCard {
                                PagedList(indexed: relatives, pageSize: 20, spacing: 4) { idx, r in
                                    if idx > 0 { Divider().background(Color.line) }
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.fullName).font(.nt(size: 14.5, weight: .semibold)).foregroundColor(.headingInk)
                                            let loc = [r.area, r.emirate].filter { !$0.isBlank }.joined(separator: ", ")
                                            if !loc.isEmpty { Text(loc).font(.nt(size: 12)).foregroundColor(.muted) }
                                        }
                                        Spacer()
                                        if c.admins.contains(r.uid) { TagChip("Admin") }
                                    }.padding(.vertical, fit(4))
                                }
                            }
                        }
                    } else {
                        NtCard {
                            Heading("Tharavadu Admins")
                            Text("Internal admins manage private posts and can appoint other relatives from \(tharavadu) as co-admins.")
                                .font(.nt(size: 13)).foregroundColor(.muted)
                            PagedList(relatives, pageSize: 20, spacing: 4) { r in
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
                                }.padding(.vertical, fit(3))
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
        .task(id: tKey) {
            await reload()
            let tName = tharavadu
            if !tName.isEmpty {
                let all = await ReadCache.allPostsOnceAsync()
                routedDemise = Array(all.filter {
                    $0.cat == .demise && $0.status == "approved" && TharavaduHelper302.matchesTharavadu($0, tharavaduName: tName)
                }.prefix(10))
            } else {
                routedDemise = []
            }
        }
        .onChange(of: pickerItems) { newItems in
            guard !newItems.isEmpty else { return }
            let remaining = max(0, 3 - pickedPhotos.count)
            let batch = Array(newItems.prefix(remaining))
            pickerItems = []
            launch {
                for item in batch {
                    if let raw = try? await item.loadTransferable(type: Data.self) {
                        let compressed = Images.compress(raw) ?? raw
                        if let ui = UIImage(data: compressed) {
                            pickedPhotos.append(PickedTharavaduPhoto302(data: compressed, preview: ui))
                        }
                    }
                }
            }
        }
    }

    private var composerCard: some View {
        NtCard {
            Text("Share with \(tharavadu)")
                .font(.nt(size: 14, weight: .bold))
                .foregroundColor(.headingInk)

            ChipRow(
                options: TharavaduPostType302.allCases.map { $0.chipLabel },
                selected: postType.chipLabel
            ) { picked in
                let next = TharavaduPostType302.fromChip(picked)
                postType = next
                if next != .update { showDetails = true }
            }

            if shouldShowDetails {
                if postType == .customEvent {
                    Field(
                        "Event type / name (e.g. Engagement, Nikah, Aqiqah, Iftar)",
                        Binding(get: { customEventLabel }, set: { customEventLabel = String($0.prefix(40)) })
                    )
                }
                Field(
                    postType.titlePlaceholder,
                    Binding(get: { title }, set: { title = String($0.prefix(120)) })
                )
                HStack(spacing: Compact.gap) {
                    Field(
                        "Date (e.g. 15 Jan 2027)",
                        Binding(get: { eventDate }, set: { eventDate = String($0.prefix(60)) })
                    )
                    Field(
                        "Time (e.g. 7:00 PM)",
                        Binding(get: { eventTime }, set: { eventTime = String($0.prefix(40)) })
                    )
                }
                Field(
                    "Venue / Location (optional)",
                    Binding(get: { venue }, set: { venue = String($0.prefix(160)) })
                )
            }

            Field(
                postType == .update
                    ? "Share a private update with \(tharavadu)…"
                    : "Invitation details or family message (optional)…",
                Binding(get: { draft }, set: { draft = String($0.prefix(1500)) }),
                singleLine: false,
                minLines: 3
            )

            HStack(spacing: fit(8)) {
                if pickedPhotos.count < 3 {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: max(1, 3 - pickedPhotos.count),
                        matching: .images
                    ) {
                        HStack(spacing: fit(6)) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: fit(13), weight: .semibold))
                            Text(pickedPhotos.isEmpty ? "Add photo / invitation" : "Add photo (\(pickedPhotos.count)/3)")
                                .font(.nt(size: 13, weight: .semibold))
                        }
                        .foregroundColor(.brandText)
                        .padding(.horizontal, fit(12))
                        .padding(.vertical, fit(8))
                        .background(Capsule().fill(Color.lavenderChip))
                    }
                    .buttonStyle(.plain)
                }

                if postType == .update {
                    Button {
                        showDetails.toggle()
                    } label: {
                        Text(showDetails ? "Hide details" : "+ Add details")
                            .font(.nt(size: 12.5, weight: .semibold))
                            .foregroundColor(.accentText)
                            .padding(.horizontal, fit(10))
                            .padding(.vertical, fit(8))
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            if !pickedPhotos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Compact.gap) {
                        ForEach(pickedPhotos) { item in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: item.preview)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: fit(88), height: fit(88))
                                    .clipShape(RoundedRectangle(cornerRadius: fit(12)))
                                Button {
                                    pickedPhotos.removeAll { $0.id == item.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: fit(20)))
                                        .foregroundColor(.white)
                                        .background(Circle().fill(Color.black.opacity(0.6)))
                                }
                                .buttonStyle(.plain)
                                .padding(fit(4))
                            }
                        }
                    }
                }
            }

            PrimaryButton("Post privately", busy: busy) {
                guard canPost else {
                    Toast.show("Add a message, title, or photo first.")
                    return
                }
                launch {
                    busy = true
                    do {
                        var uploaded: [String] = []
                        for item in pickedPhotos.prefix(3) {
                            guard let url = await V301.uploadPhoto(item.data) else {
                                Toast.show("Could not upload photo right now. Please try again.")
                                busy = false
                                return
                            }
                            uploaded.append(url)
                        }
                        var payload: [String: Any] = [
                            "authorUid": myUid,
                            "authorName": (me?.fullName.isBlank == false ? me!.fullName : "Family member"),
                            "postType": postType.rawValue,
                            "body": draft.trimmed,
                            "createdAt": FieldValue.serverTimestamp(),
                        ]
                        let cleanTitle = title.trimmed
                        let cleanDate = eventDate.trimmed
                        let cleanTime = eventTime.trimmed
                        let cleanVenue = venue.trimmed
                        if !cleanTitle.isEmpty { payload["title"] = cleanTitle }
                        if !cleanDate.isEmpty { payload["eventDate"] = cleanDate }
                        if !cleanTime.isEmpty { payload["eventTime"] = cleanTime }
                        if !cleanVenue.isEmpty { payload["venue"] = cleanVenue }
                        let cleanCustom = String(customEventLabel.trimmed.prefix(40))
                        if postType == .customEvent && !cleanCustom.isEmpty { payload["customEventLabel"] = cleanCustom }
                        if let first = uploaded.first {
                            payload["photoUrl"] = first
                            payload["photoUrls"] = uploaded
                        }
                        _ = try await Graph.db.collection("tharavaduCorners").document(tKey)
                            .collection("posts").addDocument(data: payload)
                        postType = .update
                        showDetails = false
                        title = ""
                        eventDate = ""
                        eventTime = ""
                        venue = ""
                        customEventLabel = ""
                        draft = ""
                        pickedPhotos = []
                        Toast.show("Shared privately with \(tharavadu)")
                        await reload()
                    } catch {
                        Toast.show("Could not post right now.")
                    }
                    busy = false
                }
            }
        }
    }

    @ViewBuilder
    private func postCard(_ p: TharavaduPostDoc302, isCornerAdmin: Bool) -> some View {
        NtCard {
            HStack(alignment: .center, spacing: fit(8)) {
                Text(p.authorName).font(.nt(size: 14, weight: .bold)).foregroundColor(.headingInk)
                if p.postType != .update {
                    TagChip(p.badgeText, bg: p.postType.badgeBg, fg: p.postType.badgeFg)
                }
                Spacer()
                if p.createdAt > 0 {
                    Text(timeAgo(p.createdAt)).font(.nt(size: 11.5)).foregroundColor(.muted)
                }
            }

            if !p.title.isEmpty {
                Text(p.title)
                    .font(.nt(size: 16, weight: .bold))
                    .foregroundColor(.headingInk)
            }

            if !p.eventDate.isEmpty || !p.eventTime.isEmpty || !p.venue.isEmpty {
                VStack(alignment: .leading, spacing: fit(5)) {
                    if !p.eventDate.isEmpty || !p.eventTime.isEmpty {
                        HStack(spacing: Compact.gap) {
                            if !p.eventDate.isEmpty {
                                HStack(spacing: fit(5)) {
                                    Image(systemName: "calendar").font(.system(size: fit(12), weight: .semibold)).foregroundColor(.accentText)
                                    Text(p.eventDate).font(.nt(size: 13, weight: .medium)).foregroundColor(.ink)
                                }
                            }
                            if !p.eventTime.isEmpty {
                                HStack(spacing: fit(5)) {
                                    Image(systemName: "clock").font(.system(size: fit(12), weight: .semibold)).foregroundColor(.accentText)
                                    Text(p.eventTime).font(.nt(size: 13, weight: .medium)).foregroundColor(.ink)
                                }
                            }
                        }
                    }
                    if !p.venue.isEmpty {
                        HStack(alignment: .top, spacing: fit(5)) {
                            Image(systemName: "mappin.and.ellipse").font(.system(size: fit(12), weight: .semibold)).foregroundColor(.accentText)
                            Text(p.venue).font(.nt(size: 13, weight: .medium)).foregroundColor(.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(fit(10))
                .background(RoundedRectangle(cornerRadius: fit(12)).fill(Color.soft))
            }

            if !p.body.isEmpty {
                Text(p.body).font(.nt(size: 14.5)).foregroundColor(.ink)
            }

            if p.photoUrls.count == 1, let first = p.photoUrls.first {
                TharavaduRemotePhoto302(url: first, single: true)
            } else if p.photoUrls.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Compact.gap) {
                        ForEach(p.photoUrls, id: \.self) { url in
                            TharavaduRemotePhoto302(url: url, single: false)
                        }
                    }
                }
            }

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
                    var urls = ((m["photoUrls"] as? [String]) ?? []).filter { $0.hasPrefix("https://") }
                    if urls.isEmpty, let single = m["photoUrl"] as? String, single.hasPrefix("https://") {
                        urls = [single]
                    }
                    return TharavaduPostDoc302(
                        id: p.documentID,
                        authorUid: (m["authorUid"] as? String) ?? "",
                        authorName: ((m["authorName"] as? String) ?? "Family member").ifBlank("Family member"),
                        postType: TharavaduPostType302.from((m["postType"] as? String) ?? ""),
                        title: ((m["title"] as? String) ?? "").trimmed,
                        eventDate: ((m["eventDate"] as? String) ?? "").trimmed,
                        eventTime: ((m["eventTime"] as? String) ?? "").trimmed,
                        venue: ((m["venue"] as? String) ?? "").trimmed,
                        body: ((m["body"] as? String) ?? "").trimmed,
                        photoUrls: Array(urls.prefix(3)),
                        createdAt: Int64(ts * 1000),
                        customEventLabel: ((m["customEventLabel"] as? String) ?? "").trimmed
                    )
                }
                // 3.0.3: route My Tharavadu Relatives through cached Worker endpoint to avoid direct Firestore reads
                if let cachedRels = await V303Api.tharavaduRelatives(house: tharavadu) {
                    relatives = cachedRels.map { m in
                        TharavaduRelative302(
                            uid: m.uid,
                            fullName: m.name.ifBlank("Member"),
                            area: m.city,
                            emirate: m.emirate
                        )
                    }.sorted { $0.fullName.lowercased() < $1.fullName.lowercased() }
                } else {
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
                }
            } else {
                corner = nil
                posts = []
            }
        } catch {}
        loading = false
    }
}
