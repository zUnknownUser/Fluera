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
