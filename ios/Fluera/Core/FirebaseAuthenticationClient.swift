import LearningData
import UIKit
import FirebaseCore
import FirebaseAuth
import GoogleSignIn
import AuthenticationServices
import CryptoKit
import Security

private enum AuthenticationIntegrationError: Error { case configuration, presentation, token, random }

@MainActor
final class FirebaseAuthenticationClient: AuthenticationClient {
    private var listener: AuthStateDidChangeListenerHandle?
    private var appleAuthorization: AppleAuthorization?
    var isAuthenticated: Bool { Auth.auth().currentUser != nil }
    
    func observe(_ onChange: @escaping @MainActor @Sendable (Bool) -> Void) {
        guard listener == nil else { return }
        listener = Auth.auth().addStateDidChangeListener { _, user in
            let signedIn = user != nil
            Task { @MainActor in onChange(signedIn) }
        }
    }
    
    func stopObserving() {
        if let listener { Auth.auth().removeStateDidChangeListener(listener); self.listener = nil }
    }
    
    func signIn(email: String, password: String) async throws {
        _ = try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func createAccount(email: String, password: String) async throws {
        _ = try await Auth.auth().createUser(withEmail: email, password: password)
    }

    func sendPasswordReset(email: String) async throws {
        Auth.auth().languageCode = "pt-BR"
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    func signInWithGoogle() async throws {
        guard let clientID = FirebaseApp.app()?.options.clientID else { throw AuthenticationIntegrationError.configuration }
        guard var root = Presentation.window()?.rootViewController else { throw AuthenticationIntegrationError.presentation }
        while let presented = root.presentedViewController { root = presented }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        let result: GIDSignInResult
        // Google Sign-In documents -5 as a user-canceled request.
        do { result = try await GIDSignIn.sharedInstance.signIn(withPresenting: root) }
        catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == -5 { throw CancellationError() }
        guard let token = result.user.idToken?.tokenString else { throw AuthenticationIntegrationError.token }
        let credential = GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString)
        _ = try await Auth.auth().signIn(with: credential)
    }
    
    func signInWithApple() async throws {
        guard let window = Presentation.window() else { throw AuthenticationIntegrationError.presentation }
        let authorization = AppleAuthorization(anchor: window)
        appleAuthorization = authorization
        defer { appleAuthorization = nil }
        let identity = try await authorization.authorize()
        let credential = OAuthProvider.appleCredential(withIDToken: identity.token, rawNonce: identity.nonce, fullName: identity.fullName)
        _ = try await Auth.auth().signIn(with: credential)
    }
    
    func signOut() throws {
        try Auth.auth().signOut()
        GIDSignIn.sharedInstance.signOut()
    }
}

@MainActor
private enum Presentation {
    static func window() -> UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }
    }
}
private struct AppleIdentity: Sendable {
    let token: String
    let nonce: String
    let fullName: PersonNameComponents?
    let authorizationCode: String?
}

@MainActor
private final class AppleAuthorization: NSObject, @preconcurrency ASAuthorizationControllerDelegate, @preconcurrency ASAuthorizationControllerPresentationContextProviding {
    private let anchor: UIWindow
    private var nonce: String?
    private var continuation: CheckedContinuation<AppleIdentity, Error>?
    private var controller: ASAuthorizationController?
    
    init(anchor: UIWindow) { self.anchor = anchor }
    
    func authorize() async throws -> AppleIdentity {
        guard continuation == nil else { throw AuthenticationIntegrationError.presentation }
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = bytes.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, base)
        }
        guard status == errSecSuccess else { throw AuthenticationIntegrationError.random }
        let rawNonce = bytes.map { String(format: "%02x", $0) }.joined()
        nonce = rawNonce
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(rawNonce.utf8)).map { String(format: "%02x", $0) }.joined()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(throwing: CancellationError()); return }
                self.continuation = continuation
                let controller = ASAuthorizationController(authorizationRequests: [request])
                self.controller = controller
                controller.delegate = self
                controller.presentationContextProvider = self
                controller.performRequests()
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel() }
        }
    }
    
    private func cancel() {
        controller?.cancel()
        finish(.failure(CancellationError()))
    }
    
    private func finish(_ result: Result<AppleIdentity, Error>) {
        let pending = continuation
        continuation = nil
        controller = nil
        nonce = nil
        pending?.resume(with: result)
    }
    
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { anchor }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let apple = authorization.credential as? ASAuthorizationAppleIDCredential,
              let data = apple.identityToken, let token = String(data: data, encoding: .utf8), let nonce else {
            finish(.failure(AuthenticationIntegrationError.token))
            return
        }
        finish(.success(AppleIdentity(token: token, nonce: nonce, fullName: apple.fullName, authorizationCode: apple.authorizationCode.flatMap { String(data: $0, encoding: .utf8) })))
    }
    
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if let error = error as? ASAuthorizationError, error.code == .canceled { finish(.failure(CancellationError())) }
        else { finish(.failure(error)) }
    }
}

@MainActor
final class FirebaseIdentityDeletion: AccountIdentityDeleting {
    private let uid = Auth.auth().currentUser?.uid
    private var appleAuthorization: AppleAuthorization?
    private var appleCode: String?

    private func currentUser() throws -> User {
        try Task.checkCancellation()
        guard let uid, let user = Auth.auth().currentUser, user.uid == uid else { throw CancellationError() }
        return user
    }

    private func reauthenticate(_ user: User, with credential: AuthCredential) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            user.reauthenticate(with: credential) { _, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    func reauthenticate() async throws {
        appleCode = nil
        let user = try currentUser()
        let providers = Set(user.providerData.map(\.providerID))
        let credential: AuthCredential
        if providers.contains("apple.com") {
            guard let window = Presentation.window() else { throw AuthenticationIntegrationError.presentation }
            let authorization = AppleAuthorization(anchor: window)
            appleAuthorization = authorization
            defer { appleAuthorization = nil }
            let identity = try await authorization.authorize()
            guard let code = identity.authorizationCode, !code.isEmpty else { throw AuthenticationIntegrationError.token }
            credential = OAuthProvider.appleCredential(withIDToken: identity.token, rawNonce: identity.nonce, fullName: identity.fullName)
            _ = try currentUser()
            try await reauthenticate(user, with: credential)
            _ = try currentUser()
            appleCode = code
        } else if providers.contains("google.com") {
            guard let clientID = FirebaseApp.app()?.options.clientID else { throw AuthenticationIntegrationError.configuration }
            guard var root = Presentation.window()?.rootViewController else { throw AuthenticationIntegrationError.presentation }
            while let presented = root.presentedViewController { root = presented }
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result: GIDSignInResult
            do { result = try await GIDSignIn.sharedInstance.signIn(withPresenting: root) }
            catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == -5 { throw CancellationError() }
            guard let token = result.user.idToken?.tokenString else { throw AuthenticationIntegrationError.token }
            credential = GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString)
            _ = try currentUser()
            try await reauthenticate(user, with: credential)
            _ = try currentUser()
        } else {
            throw AuthenticationIntegrationError.configuration
        }
    }

    func revokeProviderAccess() async throws {
        _ = try currentUser()
        guard let code = appleCode else { return }
        defer { appleCode = nil }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Auth.auth().revokeToken(withAuthorizationCode: code) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
        _ = try currentUser()
    }

    func deleteIdentity() async throws {
        let user = try currentUser()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            user.delete { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
        ConversationHistory(uid: user.uid).clear()
        GIDSignIn.sharedInstance.signOut()
    }
}

extension FirebaseAuthenticationClient: AccountSecurityClient {
    var account: AccountIdentity? {
        guard let user = Auth.auth().currentUser else { return nil }
        return AccountIdentity(email: user.email, emailVerified: user.isEmailVerified,
                               providers: user.providerData.map(\.providerID))
    }

    func changePassword(current: String, new: String) async throws {
        guard let user = Auth.auth().currentUser, let email = user.email,
              user.providerData.contains(where: { $0.providerID == "password" }) else {
            throw AccountSecurityError.unavailable
        }
        do {
            let credential = EmailAuthProvider.credential(withEmail: email, password: current)
            let uid = user.uid
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                user.reauthenticate(with: credential) { _, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
            guard Auth.auth().currentUser?.uid == uid else { throw AccountSecurityError.unavailable }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                user.updatePassword(to: new) { error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                }
            }
        } catch let error as AccountSecurityError {
            throw error
        } catch {
            let nsError = error as NSError
            guard nsError.domain == AuthErrorDomain else { throw AccountSecurityError.failed }
            switch AuthErrorCode(rawValue: nsError.code) {
            case .wrongPassword, .invalidCredential: throw AccountSecurityError.invalidCredentials
            case .weakPassword: throw AccountSecurityError.weakPassword
            case .networkError: throw AccountSecurityError.network
            case .tooManyRequests: throw AccountSecurityError.rateLimited
            default: throw AccountSecurityError.failed
            }
        }
    }
}
