import SwiftUI
import FirebaseFirestore

// 2.8.5 Reject request (port of Android ui/Reject285.kt). Declines a join request without blocking; 3 chances in total.
// Block stays the permanent ban. The rejected person's screen is routed from AppRoot (AuthScreens.swift is not touched);
// it copies the waiting screen's layout (logo, card, buttons).

/// The same alert as the other confirmations (Cancel + red action) with an optional reason that the person sees.
struct RejectRequestAlert: ViewModifier {
    @Binding var user: UserProfile?
    var onDone: () -> Void = {}
    @State private var reason = ""
    func body(content: Content) -> some View {
        content.alert("Reject request?", isPresented: Binding(get: { user != nil }, set: { if !$0 { user = nil; reason = "" } })) {
            TextField("Reason (optional, sent to the person)", text: $reason)
            Button("Reject request", role: .destructive) {
                if let u = user {
                    let r = reason
                    launch { try? await Graph.admin.rejectRequest(u, reason: r); onDone() }
                }
                user = nil; reason = ""
            }
            Button("Cancel", role: .cancel) { user = nil; reason = "" }
        } message: {
            Text(RejectLogic.confirmText(user?.rejectCount ?? 0))
        }
    }
}

extension View {
    func rejectRequestAlert(_ user: Binding<UserProfile?>, onDone: @escaping () -> Void = {}) -> some View {
        modifier(RejectRequestAlert(user: user, onDone: onDone))
    }
}

/// The rejected person sends the join request again (rules allow it only while chances are left and not blocked).
@MainActor
func requestAgain() async -> Bool {
    guard let uid = Graph.uid else { return false }
    do {
        try await Graph.db.collection("users").document(uid).updateData(["status": "pending", "requestedAgainAt": FieldValue.serverTimestamp()])
        return true
    } catch { return false }
}

/// "Membership request not approved": the admin's optional reason, chances left and "Send my request again".
struct RejectedScreen: View {
    @EnvironmentObject var auth: AuthManager
    @EnvironmentObject var session: Session
    @State private var busy = false
    @State private var note: String? = nil

    var body: some View {
        let me = session.state.user
        ScrollView(showsIndicators: false) {
            VStack(spacing: Compact.gap) {
                Spacer().frame(height: fit(48))
                VStack(spacing: fit(4)) {
                    Image("LogoFull").resizable().scaledToFit().frame(width: fit(230))
                        .clipShape(RoundedRectangle(cornerRadius: Corner.card)).accessibilityLabel(S.appName)
                    Text(S.initiatedBy).font(.nt(size: 13)).foregroundColor(.muted)
                }
                NtCard {
                    Heading("Membership request not approved")
                    Text("Thank you for your interest. The FCB Dubai admins could not approve this request this time.").foregroundColor(.ink)
                    if let r = me?.rejectReason, !r.isBlank { Text("Reason: " + r).foregroundColor(.ink) }
                    Text(RejectLogic.memberLine(max(me?.rejectCount ?? 1, 1))).font(.nt(size: 15, weight: .semibold)).foregroundColor(.ink)
                    if let n = note { Note(n) }
                }
                if RejectLogic.left(me?.rejectCount ?? 0) > 0 && me?.blocked != true {
                    PrimaryButton("Send my request again", busy: busy) {
                        busy = true
                        launch {
                            note = await requestAgain() ? "Request sent again. You will be told when it is approved." : "Could not send the request right now."
                            await session.refresh(); busy = false
                        }
                    }
                }
                PrimaryButton("Refresh", busy: busy) {
                    busy = true
                    launch { await session.refresh(); busy = false }
                }
                SecondaryButton("Sign out") { auth.signOut() }
            }.padding(fit(16))
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.lavender.ignoresSafeArea())
    }
}
