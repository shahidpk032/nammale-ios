import Foundation
import UIKit
import FirebaseCore
import FirebaseAuth
import GoogleSignIn

enum AuthResult {
    case ok
    case cancelled
    case fail(String)
}

/// Port of auth/AuthManager.kt. Google sign-in only (2.0.4: email + password and email-link sign-in removed; no phone / SMS, no anonymous).
@MainActor
final class AuthManager: ObservableObject {
    static let shared = AuthManager()

    // ---------------- Google ----------------
    /// iOS: GoogleSignIn uses the iOS OAuth client in GoogleService-Info.plist (CLIENT_ID); the URL scheme
    /// REVERSED_CLIENT_ID must be in Info.plist (set through Config/Local.xcconfig).
    func googleSignIn() async -> AuthResult {
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else {
            return .fail("Google sign-in isn't available right now")
        }
        guard let root = Self.topController() else { return .fail("Google sign-in isn't available right now") }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        GIDSignIn.sharedInstance.signOut()          // always show the account picker
        do {
            let r = try await GIDSignIn.sharedInstance.signIn(withPresenting: root)
            guard let idToken = r.user.idToken?.tokenString else { return .fail("Google did not return an ID token.") }
            let cred = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: r.user.accessToken.tokenString)
            _ = try await Graph.auth.signIn(with: cred)
            return .ok
        } catch {
            let ns = error as NSError
            if ns.domain == kGIDSignInErrorDomain && ns.code == GIDSignInError.canceled.rawValue { return .cancelled }
            print("NT Google sign-in failed: \(ns.domain) \(ns.code)")
            return .fail(Self.friendly(error))
        }
    }

    func sendVerification() async -> AuthResult { await guarded { try await Graph.auth.currentUser?.sendEmailVerification() } }

    func signOut() {
        Poller.cancelAll()
        PrayerAlerts.cancelAll()
        GIDSignIn.sharedInstance.signOut()
        try? Graph.auth.signOut()
    }

    /// nil = deleted. Otherwise a message for the member.
    func deleteAccount() async -> String? {
        await revokeAppleIfNeeded()        // iOS: Sign in with Apple accounts revoke their Apple token first
        do {
            try await Graph.users.deleteAccount()
            Poller.cancelAll(); PrayerAlerts.cancelAll()
            return nil
        } catch {
            let ns = error as NSError
            if AuthErrorCode(rawValue: ns.code) == .requiresRecentLogin {
                return "Your data was removed. For security, sign out, sign in again and tap Delete account once more to remove the sign-in itself."
            }
            return "Could not delete the account: \(error.localizedDescription)"
        }
    }

    private func guarded(_ block: () async throws -> Void) async -> AuthResult {
        do { try await block(); return .ok } catch {
            print("NT auth: \((error as NSError).code)")
            return .fail(Self.friendly(error))
        }
    }

    static func friendly(_ e: Error) -> String {
        let ns = e as NSError
        guard ns.domain == AuthErrorDomain, let code = AuthErrorCode(rawValue: ns.code) else {
            return e.localizedDescription.isEmpty ? "Something went wrong. Please try again." : e.localizedDescription
        }
        switch code {
        case .invalidEmail: return "That email address is not valid."
        case .wrongPassword, .invalidCredential, .userNotFound: return "Wrong email or password."
        case .emailAlreadyInUse: return "An account with this email already exists. Sign in instead."
        case .weakPassword: return "Choose a password with at least 6 characters."
        case .userDisabled: return "This account has been disabled."
        case .tooManyRequests: return "Too many attempts. Please try again later."
        case .operationNotAllowed: return "This sign-in method is not switched on yet."
        case .invalidActionCode, .expiredActionCode: return "This sign-in link has expired or was already used."
        case .networkError: return "No internet connection. Please try again."
        default: return e.localizedDescription
        }
    }

    static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var c = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
        while let p = c?.presentedViewController { c = p }
        return c
    }
}
