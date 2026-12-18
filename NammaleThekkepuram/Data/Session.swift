import Foundation
import FirebaseAuth
import FirebaseFirestore

/// Port of data/Graph.kt (service locator + session gate).
enum Graph {
    static let local = Local()
    static var auth: Auth { Auth.auth() }
    static var db: Firestore { Firestore.firestore() }
    static var uid: String? { auth.currentUser?.uid }

    static let users = UserRepo()
    static let posts = PostRepo()
    static let invites = InviteRepo()
    static let rates = RatesRepo()
    static let admin = AdminRepo()
    // 2.0.4
    static let flights = FlightsRepo()
    static let events = EventsRepo()
    // 2.1.1 family details, spouse link, event headcount, profile ring
    static let family = FamilyRepo()
    static let profileLocal = ProfileLocal()
    // 2.0.5
    static let local205 = Local205()
    static let engage = EngageRepo()
    static let community = CommunityRepo()
    static let volunteer = VolunteerRepo()
    static let walkers = WalkersRepo()
    static let gov = GovRepo()

    @MainActor static var session: Session { Session.shared }
    /// The signed-in member's profile, or an empty one.
    @MainActor static var me: UserProfile { Session.shared.state.user ?? UserProfile() }
    @MainActor static var config: AppConfig { Session.shared.state.config }
    @MainActor static var isAdmin: Bool { Session.shared.state.isAdmin }
}

/// Who can open the women-only area. 2.0.3: female members. The owner asked for admins too (as in 2.0.4).
/// Firestore rules still decide what a non-female admin can actually read; a denied read shows an empty list.
enum Access {
    @MainActor static func canSeeLadies() -> Bool { Graph.me.isFemale || Graph.isAdmin }
}

enum Gate { case loading, signedOut, onboarding, pending, rejected, approved }

struct SessionState {
    var gate: Gate = .loading
    var user: UserProfile? = nil
    var config = AppConfig()
    var email = ""
    var isAdmin = false
}

extension User {
    var isGoogle: Bool { providerData.contains { $0.providerID == GoogleAuthProviderID } }
}

/// Watches auth + users/{uid} + config/app and decides which gate the user is at:
/// signed out -> onboarding (mandatory profile) -> pending -> approved.
@MainActor
final class Session: ObservableObject {
    static let shared = Session()
    @Published private(set) var state = SessionState()

    private var authHandle: AuthStateDidChangeListenerHandle?
    private var userReg: ListenerRegistration?
    private var configReg: ListenerRegistration?
    private var profile: UserProfile?
    private var userLoaded = false
    private var config = AppConfig()
    private var enteredFor = ""

    func start() {
        #if SCREENSHOTS
        state = DemoData.state; return
        #endif
        guard authHandle == nil else { return }
        authHandle = Graph.auth.addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.onAuth(user) }
        }
    }

    private func onAuth(_ u: User?) {
        userReg?.remove(); configReg?.remove()
        profile = nil; userLoaded = false
        guard let u = u else {
            enteredFor = ""
            Graph.local.clearProfile()
            state = SessionState(gate: .signedOut)
            return
        }
        state = SessionState(gate: .loading, email: (u.email ?? "").lowercased())
        configReg = Graph.db.document("config/app").addSnapshotListener { [weak self] s, e in
            guard let self = self, e == nil else { return }
            self.config = AppConfig.from(s?.data()); self.recompute()
        }
        userReg = Graph.db.collection("users").document(u.uid).addSnapshotListener { [weak self] s, e in
            guard let self = self else { return }
            if let e = e { print("NT user doc: \(e.localizedDescription)"); return }
            if let s = s, s.exists { self.profile = UserProfile.from(id: s.documentID, data: s.data()) } else { self.profile = nil }
            self.userLoaded = true
            self.recompute()
        }
    }

    private func recompute() {
        guard let u = Graph.auth.currentUser, userLoaded else { return }
        let email = (u.email ?? "").lowercased()
        let isAdmin = !email.isEmpty && config.admins.contains(email) && (u.isEmailVerified || u.isGoogle || u.isApple)
        let p = profile
        let gate: Gate
        if p == nil || !(p!.profileComplete) { gate = .onboarding }
        else if p!.blocked { gate = .signedOut }
        else if isAdmin { gate = .approved }            // FCB Dubai admins do not wait for approval
        else if p!.status == "approved" { gate = .approved }
        else if p!.status == "rejected" { gate = .rejected }
        else { gate = .pending }
        if let p = p, p.blocked { try? Graph.auth.signOut(); return }
        V270Rules.adminCache = isAdmin   // 2.7.0: read by the feed filter (#104 #111)
        state = SessionState(gate: gate, user: p, config: config, email: email, isAdmin: isAdmin)

        if gate == .approved, var p = p {
            p.status = "approved"
            Graph.local.saveProfile(p, isAdmin: isAdmin)
            if enteredFor != u.uid {
                enteredFor = u.uid
                onEnterApp(profile!, isAdmin: isAdmin)
            }
        }
    }

    /// Runs once per sign-in when the member is let into the app.
    private func onEnterApp(_ p: UserProfile, isAdmin: Bool) {
        Poller.schedule()
        Task {
            await Poller.pollNow()
            await PrayerAlerts.reschedule()
            await EventAlerts.syncAll()
            do {
                if isAdmin && p.status != "approved" {
                    try await Graph.db.collection("users").document(p.uid).updateData([
                        "status": "approved", "approvedBy": p.uid, "approvedAt": FieldValue.serverTimestamp(),
                    ])
                }
                await Graph.users.syncDirectory(p)
                // 2.1.1: so a spouse can find this member by email (once per account on this phone)
                if Graph.profileLocal.emailIndexedFor != p.uid {
                    await Graph.family.indexMyEmail(); Graph.profileLocal.emailIndexedFor = p.uid
                }
                await Graph.users.pullNotificationSettings()
                await AppLang.sync(p)   // 2.6.0: app language for the server (cleaned_text)
                if isAdmin {
                    await Graph.admin.cleanupExpired()
                    await Graph.rates.refreshInrIfDue()
                }
            } catch { print("NT onEnterApp: \(error.localizedDescription)") }
        }
    }

    /// Re-reads the user document (the "Refresh" button on the waiting screen).
    func refresh() async {
        guard let u = Graph.auth.currentUser else { return }
        try? await u.reload()
        if let s = try? await Graph.db.collection("users").document(u.uid).getDocument() {
            profile = s.exists ? UserProfile.from(id: s.documentID, data: s.data()) : nil
            userLoaded = true; recompute()
        }
    }
}

// ---------- Firestore listeners for SwiftUI view models ----------
/// Keeps one live query and publishes its mapped result. null snapshot (error / not permitted) gives [].
@MainActor
final class LiveList<T>: ObservableObject {
    @Published var items: [T] = []
    @Published var loaded = false
    private var reg: ListenerRegistration?
    private let map: (QuerySnapshot) -> [T]
    private var lastSnap: QuerySnapshot?
    private var blockedObs: NSObjectProtocol?

    init(_ q: Query?, map: @escaping (QuerySnapshot) -> [T]) {
        self.map = map
        attach(q)
        // 2.0.6: block / unblock re-maps the last snapshot at once (the map hides blocked members)
        blockedObs = NotificationCenter.default.addObserver(forName: .ntBlockedChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self = self, let s = self.lastSnap else { return }
                self.items = self.map(s)
            }
        }
    }

    func attach(_ q: Query?) {
        #if SCREENSHOTS
        if let d = DemoData.list(T.self) { items = d; loaded = true; return }
        #endif
        reg?.remove(); reg = nil
        guard let q = q else { items = []; loaded = true; return }
        reg = q.addSnapshotListener { [weak self] s, e in
            guard let self = self else { return }
            if let e = e { print("NT query listener: \(e.localizedDescription)") }
            self.lastSnap = s
            self.items = s.map(self.map) ?? []
            self.loaded = true
        }
    }

    deinit { reg?.remove(); if let o = blockedObs { NotificationCenter.default.removeObserver(o) } }
}

@MainActor
final class LiveDoc<T>: ObservableObject {
    @Published var value: T?
    @Published var loaded = false
    private var reg: ListenerRegistration?

    init(_ ref: DocumentReference, map: @escaping (DocumentSnapshot) -> T?) {
        #if SCREENSHOTS
        if let d = DemoData.single(T.self, id: ref.documentID) { value = d; loaded = true; return }
        #endif
        reg = ref.addSnapshotListener { [weak self] s, _ in
            guard let self = self else { return }
            self.value = s.flatMap { $0.exists ? map($0) : nil }
            self.loaded = true
        }
    }

    deinit { reg?.remove() }
}
