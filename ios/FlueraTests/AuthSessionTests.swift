import XCTest
@testable import Fluera

@MainActor
private final class FakeAuthenticationClient: AuthenticationClient {
    var isAuthenticated = false
    var observeCount = 0
    var stopCount = 0
    var onChange: (@MainActor @Sendable (Bool) -> Void)?
    var failure: Error?
    var providerCalls: [String] = []
    func observe(_ onChange: @escaping @MainActor @Sendable (Bool) -> Void) { observeCount += 1; self.onChange = onChange }
    func stopObserving() { stopCount += 1; onChange = nil }
    func signIn(email: String, password: String) async throws { if let failure { throw failure } }
    func createAccount(email: String, password: String) async throws { if let failure { throw failure } }
    func sendPasswordReset(email: String) async throws { if let failure { throw failure } }
    func signInWithGoogle() async throws { providerCalls.append("google"); if let failure { throw failure } }
    func signInWithApple() async throws { providerCalls.append("apple"); if let failure { throw failure } }
    func signOut() throws { if let failure { throw failure } }
    
}

final class AuthSessionTests: XCTestCase {
    @MainActor
    func testObservationTracksStateAndIsIdempotent() {
        let client = FakeAuthenticationClient()
        client.isAuthenticated = true
        let session = AuthSession(client: client)
        XCTAssertTrue(session.signedIn)
        session.start()
        session.start()
        XCTAssertEqual(client.observeCount, 1)
        client.onChange?(false)
        XCTAssertFalse(session.signedIn)
        session.stop()
        session.stop()
        XCTAssertEqual(client.stopCount, 1)
        
    }
    
    private enum TestError: Error { case failed }
    
    @MainActor
    func testFailureAndCancellationResetBusy() async {
        let client = FakeAuthenticationClient()
        let session = AuthSession(client: client)
        let presenter = LoginPresenter()
        let interactor = LoginInteractor(authenticator: session, presenter: presenter)
        client.failure = TestError.failed
        await interactor.signIn(.google)
        XCTAssertFalse(presenter.busy)
        XCTAssertNotNil(presenter.errorMessage)
        client.failure = CancellationError()
        await interactor.signIn(.apple)
        XCTAssertFalse(presenter.busy)
        XCTAssertNil(presenter.errorMessage)
        
    }
    @MainActor
    func testProviderRoutingOnSuccess() async {
        let client = FakeAuthenticationClient()
        let session = AuthSession(client: client)
        let presenter = LoginPresenter()
        let interactor = LoginInteractor(authenticator: session, presenter: presenter)
        await interactor.signIn(.google)
        await interactor.signIn(.apple)
        XCTAssertEqual(client.providerCalls, ["google", "apple"])
        XCTAssertFalse(presenter.busy)
        XCTAssertNil(presenter.errorMessage)
    }

    @MainActor
    func testSignOutFailureAndRetryResetBusy() async {
        let client = FakeAuthenticationClient()
        let session = AuthSession(client: client)
        client.failure = TestError.failed
        await session.signOut()
        XCTAssertFalse(session.busy)
        XCTAssertNotNil(session.errorMessage)
        client.failure = nil
        await session.signOut()
        XCTAssertFalse(session.busy)
        XCTAssertNil(session.errorMessage)
    }

}
