import SwiftUI

@MainActor
protocol AuthenticationClient: AnyObject {
    var isAuthenticated: Bool { get }
    func observe(_ onChange: @escaping @MainActor @Sendable (Bool) -> Void)
    func stopObserving()
    func signInWithGoogle() async throws
    func signInWithApple() async throws
    func signIn(email: String, password: String) async throws
    func createAccount(email: String, password: String) async throws
    func sendPasswordReset(email: String) async throws
    func signOut() throws
}

@MainActor
final class AuthSession: ObservableObject {
    @Published private(set) var signedIn: Bool
    @Published private(set) var busy = false
    @Published var errorMessage: String?
    private let client: any AuthenticationClient
    private var observing = false
    
    init(client: any AuthenticationClient) {
        self.client = client
        signedIn = client.isAuthenticated
    }
    
    var account: AccountIdentity? { (client as? any AccountSecurityClient)?.account }

    func changePassword(current: String, new: String) async throws {
        guard let security = client as? any AccountSecurityClient else { throw AccountSecurityError.unavailable }
        try await security.changePassword(current: current, new: new)
    }

    func start() {
        guard !observing else { return }
        observing = true
        signedIn = client.isAuthenticated
        client.observe { [weak self] signedIn in self?.signedIn = signedIn }
    }
    
    func stop() {
        guard observing else { return }
        client.stopObserving()
        observing = false
    }
    
    func signIn(email: String, password: String) async throws { try await client.signIn(email: email, password: password) }
    func createAccount(email: String, password: String) async throws { try await client.createAccount(email: email, password: password) }
    func sendPasswordReset(email: String) async throws { try await client.sendPasswordReset(email: email) }

    func signInWithGoogle() async throws { try await client.signInWithGoogle() }
    func signInWithApple() async throws { try await client.signInWithApple() }
    func signOut() async { await perform { try client.signOut() } }
    
    private func perform(_ operation: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        defer { busy = false }
        do { try await operation() }
        catch is CancellationError { }
        catch { errorMessage = "Não foi possível concluir. Tente novamente." }
    }
}

struct AccountIdentity: Equatable {
    let email: String?
    let emailVerified: Bool
    let providers: [String]
    var hasPassword: Bool { providers.contains("password") }
    var providerDescription: String {
        let names = providers.map { provider in
            switch provider {
            case "password": return "E-mail e senha"
            case "google.com": return "Google"
            case "apple.com": return "Apple"
            default: return "Outro provedor"
            }
        }
        return names.isEmpty ? "Não disponível" : names.joined(separator: " ")
    }
}

enum AccountSecurityError: Error {
    case unavailable, invalidCredentials, weakPassword, network, rateLimited, failed
}

@MainActor
protocol AccountSecurityClient: AnyObject {
    var account: AccountIdentity? { get }
    func changePassword(current: String, new: String) async throws
}

extension AuthSession: AccountSecurityClient {}
