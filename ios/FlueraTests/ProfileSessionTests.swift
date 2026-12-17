import XCTest
@testable import Fluera

@MainActor
private final class FakeProfileService: ProfileServicing {
    var suggestedName = "Sugestão"
    var profile: String?
    var failure: Error?
    var creates = 0
    var updates = 0
    var deletes = 0
    func read() async throws -> String? {
        if let failure { throw failure }
        return profile
    }
    func create(name: String) async throws -> String {
        if let failure { throw failure }
        creates += 1
        profile = name
        return name
    }
    func update(name: String) async throws -> String {
        if let failure { throw failure }
        updates += 1
        profile = name
        return name
    }
    func delete() async throws {
        if let failure { throw failure }
        deletes += 1
        profile = nil
    }
}

final class ProfileSessionTests: XCTestCase {
    private enum Failure: Error { case failed }
    @MainActor
    func testCRUDUsesCreateThenUpdateAndDelete() async {
        let service = FakeProfileService()
        let scene = ProfileScene(service: service)
        let session = scene.presenter
        await scene.interactor.load()
        XCTAssertTrue(session.loaded)
        XCTAssertFalse(session.hasProfile)
        XCTAssertEqual(session.name, "Sugestão")
        XCTAssertEqual(session.displayName, "Sugestão")
        session.name = "Ana"
        XCTAssertEqual(session.displayName, "Sugestão")
        await scene.interactor.save(name: session.name)
        XCTAssertEqual(session.displayName, "Ana")
        XCTAssertTrue(session.hasProfile)
        XCTAssertEqual(service.creates, 1)
        session.name = "Bia"
        await scene.interactor.save(name: session.name)
        XCTAssertEqual(service.updates, 1)
        XCTAssertEqual(session.name, "Bia")
        XCTAssertEqual(session.displayName, "Bia")
        await scene.interactor.delete()
        XCTAssertEqual(service.deletes, 1)
        XCTAssertFalse(session.hasProfile)
        XCTAssertEqual(session.name, "")
        XCTAssertEqual(session.displayName, "")
    }

    @MainActor
    func testHomeKeepsLastSavedNameWhenSavingFails() async {
        let service = FakeProfileService()
        service.profile = "Ana"
        let scene = ProfileScene(service: service)
        await scene.interactor.load()
        scene.presenter.name = "Rascunho"
        service.failure = Failure.failed
        await scene.interactor.save(name: scene.presenter.name)
        XCTAssertEqual(scene.presenter.displayName, "Ana")
        XCTAssertEqual(scene.presenter.name, "Rascunho")
    }
    @MainActor
    func testFailuresAndValidationDoNotChangeProfileState() async {
        let service = FakeProfileService()
        service.profile = "Original"
        let scene = ProfileScene(service: service)
        let session = scene.presenter
        await scene.interactor.load()
        service.failure = Failure.failed
        await scene.interactor.delete()
        XCTAssertTrue(session.hasProfile)
        XCTAssertEqual(session.name, "Original")
        XCTAssertNotNil(session.error)
        XCTAssertFalse(session.busy)
        session.name = String(repeating: "a", count: 101)
        XCTAssertFalse(session.canSave)
        session.name = "x\0"
        XCTAssertFalse(session.canSave)
        service.failure = CancellationError()
        await scene.interactor.load()
        XCTAssertNil(session.error)
        XCTAssertFalse(session.busy)
    }
}
