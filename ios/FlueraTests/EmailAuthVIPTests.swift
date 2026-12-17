import XCTest
@testable import Fluera

@MainActor
private final class FakeEmailAuthenticator: EmailAuthenticating {
    struct Failure: Error {}
    var calls: [String] = []
    var fails = false
    func signIn(email: String, password: String) async throws {
        calls.append("signIn:" + email)
        if fails { throw Failure() }
    }
    func createAccount(email: String, password: String) async throws {
        calls.append("create:" + email)
        if fails { throw Failure() }
    }
    func sendPasswordReset(email: String) async throws {
        calls.append("reset:" + email)
        if fails { throw Failure() }
    }
}

final class EmailAuthVIPTests: XCTestCase {
    @MainActor
    func testInvalidAndMismatchedInputsNeverCallAuthenticator() async {
        let fake = FakeEmailAuthenticator()
        let presenter = EmailAuthPresenter()
        let interactor = EmailAuthInteractor(authenticator: fake, presenter: presenter)
        presenter.email = "invalid"
        await interactor.submit(presenter.request)
        XCTAssertEqual(presenter.errorMessage, "Informe um e-mail válido.")
        interactor.changeMode(.create)
        presenter.email = "person@example.com"
        presenter.password = "123456"
        presenter.confirmation = "different"
        await interactor.submit(presenter.request)
        XCTAssertEqual(presenter.errorMessage, "As senhas não coincidem.")
        XCTAssertTrue(fake.calls.isEmpty)
    }

    @MainActor
    func testSignInTrimsAddressAndClearsSecrets() async {
        let fake = FakeEmailAuthenticator()
        let presenter = EmailAuthPresenter()
        let interactor = EmailAuthInteractor(authenticator: fake, presenter: presenter)
        presenter.email = "  person@example.com  "
        presenter.password = "secret1"
        await interactor.submit(presenter.request)
        XCTAssertEqual(fake.calls, ["signIn:person@example.com"])
        XCTAssertTrue(presenter.shouldDismiss)
        XCTAssertFalse(presenter.busy)
        XCTAssertEqual(presenter.password, "")
    }

    @MainActor
    func testCreateAndResetUseTheirOwnOperations() async {
        let fake = FakeEmailAuthenticator()
        let presenter = EmailAuthPresenter()
        let interactor = EmailAuthInteractor(authenticator: fake, presenter: presenter)
        interactor.changeMode(.create)
        presenter.email = "person@example.com"
        presenter.password = "secret1"
        presenter.confirmation = "secret1"
        await interactor.submit(presenter.request)
        XCTAssertEqual(fake.calls, ["create:person@example.com"])
        XCTAssertTrue(presenter.shouldDismiss)
        let resetPresenter = EmailAuthPresenter()
        let reset = EmailAuthInteractor(authenticator: fake, presenter: resetPresenter)
        reset.changeMode(.reset)
        resetPresenter.email = "person@example.com"
        await reset.submit(resetPresenter.request)
        XCTAssertEqual(fake.calls.last, "reset:person@example.com")
        XCTAssertTrue(resetPresenter.resetSent)
        XCTAssertFalse(resetPresenter.shouldDismiss)
        XCTAssertFalse(resetPresenter.busy)
    }

    @MainActor
    func testFailureAndModeChangeClearTransientState() async {
        let fake = FakeEmailAuthenticator()
        fake.fails = true
        let presenter = EmailAuthPresenter()
        let interactor = EmailAuthInteractor(authenticator: fake, presenter: presenter)
        presenter.email = "person@example.com"
        presenter.password = "secret1"
        await interactor.submit(presenter.request)
        XCTAssertFalse(presenter.busy)
        XCTAssertFalse(presenter.shouldDismiss)
        XCTAssertNotNil(presenter.errorMessage)
        interactor.changeMode(.reset)
        XCTAssertNil(presenter.errorMessage)
        XCTAssertEqual(presenter.password, "")
        XCTAssertEqual(presenter.email, "person@example.com")
    }
}
