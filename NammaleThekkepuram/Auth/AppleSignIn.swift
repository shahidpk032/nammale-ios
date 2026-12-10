import Foundation
import UIKit
import AuthenticationServices
import CryptoKit
import FirebaseAuth

// iOS only (App Store rule 4.8): Sign in with Apple next to Google, through Firebase Auth's "apple.com" provider with a nonce.
// New Apple members go through the same onboarding, approval and welcome flow as Google members. Apple may hide the
// email (a private relay address is used as the profile email) and gives the name only on the first sign-in, so
// onboarding asks for the full name whenever it is missing.

extension User {
    var isApple: Bool { providerData.contains { $0.providerID == "apple.com" } }
}

enum AppleNonce {
    /// Random nonce; its SHA-256 goes to Apple, the raw value to Firebase.
    static func make(_ length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var out = ""
        while out.count < length {
            var bytes = [UInt8](repeating: 0, count: 16)
            if SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) != errSecSuccess { bytes = (0..<16).map { _ in UInt8.random(in: 0...255) } }
            for b in bytes where out.count < length && Int(b) < chars.count * (256 / chars.count) { out.append(chars[Int(b) % chars.count]) }
        }
        return out
    }
    static func sha(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
}

/// Runs one Apple ID request outside the SwiftUI button (used to revoke the Apple token when an account is deleted).
@MainActor
final class AppleAuthFlow: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var cont: CheckedContinuation<ASAuthorizationAppleIDCredential?, Never>?

    func run(nonce: String) async -> ASAuthorizationAppleIDCredential? {
        let req = ASAuthorizationAppleIDProvider().createRequest()
        req.requestedScopes = []
        req.nonce = AppleNonce.sha(nonce)
        let c = ASAuthorizationController(authorizationRequests: [req])
        c.delegate = self; c.presentationContextProvider = self
        return await withCheckedContinuation { k in cont = k; c.performRequests() }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let cred = authorization.credential as? ASAuthorizationAppleIDCredential
        Task { @MainActor in cont?.resume(returning: cred); cont = nil }
    }
    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        Task { @MainActor in cont?.resume(returning: nil); cont = nil }
    }
    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }.first { $0.isKeyWindow } ?? UIWindow()
        }
    }
}

extension AuthManager {
    /// Called by the Sign in with Apple button once Apple returns a credential.
    func appleSignIn(_ result: Result<ASAuthorization, Error>, rawNonce: String) async -> AuthResult {
        switch result {
        case .failure(let e):
            if let ae = e as? ASAuthorizationError, ae.code == .canceled { return .cancelled }
            return .fail("Apple sign-in did not finish. Please try again.")
        case .success(let auth):
            guard let apple = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = apple.identityToken, let idToken = String(data: tokenData, encoding: .utf8) else {
                return .fail("Apple did not return a sign-in token.")
            }
            let cred = OAuthProvider.appleCredential(withIDToken: idToken, rawNonce: rawNonce, fullName: apple.fullName)
            do {
                let r = try await Graph.auth.signIn(with: cred)
                // Apple gives the name only the first time; keep it as the display name so onboarding can prefill it.
                let name = [apple.fullName?.givenName, apple.fullName?.familyName].compactMap { $0 }.filter { !$0.isBlank }.joined(separator: " ")
                if !name.isBlank && (r.user.displayName ?? "").isBlank {
                    let ch = r.user.createProfileChangeRequest(); ch.displayName = name
                    try? await ch.commitChanges()
                }
                return .ok
            } catch {
                print("NT Apple sign-in failed: \((error as NSError).code)")
                return .fail(Self.friendly(error))
            }
        }
    }

    /// Apple requires the Apple token to be revoked when an account is deleted. Asks Apple once more for a fresh code.
    func revokeAppleIfNeeded() async {
        guard let u = Graph.auth.currentUser, u.isApple else { return }
        let nonce = AppleNonce.make()
        guard let cred = await AppleAuthFlow().run(nonce: nonce),
              let codeData = cred.authorizationCode, let code = String(data: codeData, encoding: .utf8) else { return }
        try? await Graph.auth.revokeToken(withAuthorizationCode: code)
    }
}
