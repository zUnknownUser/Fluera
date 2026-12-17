import XCTest
@testable import Fluera

@MainActor
final class AccountDeletionCoordinatorTests: XCTestCase {
    private enum TestFailure: Error { case failed }

    private final class Spy: ProfileServicing, AccountIdentityDeleting {
        var calls: [String] = []
        var failAt: String?
        var suggestedName: String { "Alice" }
        func read() async throws -> String? { "Alice" }
        func create(name: String) async throws -> String { name }
        func update(name: String) async throws -> String { name }
        private func step(_ value: String) throws {
            calls.append(value)
            if failAt == value { throw TestFailure.failed }
        }
        func reauthenticate() async throws { try step("reauth") }
        func delete() async throws { try step("profile") }
        func revokeProviderAccess() async throws { try step("revoke") }
        func deleteIdentity() async throws { try step("identity") }
    }

    func testDeletionOrder() async throws {
        let spy = Spy()
        try await AccountDeletionCoordinator(profile: spy, identity: spy).deleteAccount()
        XCTAssertEqual(spy.calls, ["reauth", "profile", "revoke", "identity"])
    }

    func testFailureStopsLaterSteps() async {
        let cases: [(String, [String])] = [
            ("reauth", ["reauth"]), ("profile", ["reauth", "profile"]),
            ("revoke", ["reauth", "profile", "revoke"]),
            ("identity", ["reauth", "profile", "revoke", "identity"])
        ]
        for (failing, expected) in cases {
            let spy = Spy()
            spy.failAt = failing
            do {
                try await AccountDeletionCoordinator(profile: spy, identity: spy).deleteAccount()
                XCTFail("Expected failure at \(failing)")
            } catch {
                if failing == "profile" { guard case AccountDeletionFailure.profile = error else { XCTFail("Wrong error"); continue } }
                if failing == "revoke" { guard case AccountDeletionFailure.provider = error else { XCTFail("Wrong error"); continue } }
                if failing == "identity" { guard case AccountDeletionFailure.identity = error else { XCTFail("Wrong error"); continue } }
            }
            XCTAssertEqual(spy.calls, expected)
        }
    }

    func testPartialFailureIsVisibleAndRetryable() async {
        let spy = Spy()
        let scene = ProfileScene(service: spy, accountDeletion: AccountDeletionCoordinator(profile: spy, identity: spy))
        let session = scene.presenter
        await scene.interactor.load()
        spy.failAt = "revoke"
        await scene.interactor.deleteAccount()
        XCTAssertFalse(session.hasProfile)
        XCTAssertNotNil(session.error)
        XCTAssertTrue(session.canDeleteAccount)
        spy.failAt = nil
        await scene.interactor.deleteAccount()
        XCTAssertNil(session.error)
        XCTAssertEqual(Array(spy.calls.suffix(4)), ["reauth", "profile", "revoke", "identity"])
    }
}
