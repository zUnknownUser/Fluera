import Foundation
import LearningCore
import XCTest
@testable import Fluera

final class AppServicesTests: XCTestCase {
    func testMissingOriginDisablesClient() throws {
        XCTAssertNil(try AppServices(origin: nil).system)
        XCTAssertNil(try AppServices(origin: nil).conversation)
        XCTAssertNil(try AppServices(origin: "").system)
    }

    func testConfiguredOriginIsExpandedInTheHostBundle() throws {
        let service = try AppServices.configured(in: Bundle.main).system
        XCTAssertNotNil(try AppServices.configured(in: Bundle.main).conversation)
        XCTAssertNotNil(service, "Defina FLUERA_DEBUG_API no xcconfig para executar os testes de Debug.")
    }

    func testRejectedOrigins() {
        for value in ["http://example.org", "https://user@example.org", "https://example.org/v1"] {
            XCTAssertThrowsError(try AppServices(origin: value))
        }
    }
}

final class ServiceIntegrationTests: XCTestCase {
    func testRunningAPIAndDatabase() async throws {
        guard ProcessInfo.processInfo.environment["FLUERA_RUN_INTEGRATION"] == "1" else {
            throw XCTSkip("Selecione o scheme FlueraIntegration para usar a API real.")
        }
        let services = try AppServices.configured(in: Bundle.main)
        let system = try XCTUnwrap(services.system)
        let health = try await system.check(.health)
        let readiness = try await system.check(.readiness)
        let information = try await system.check(.information)
        XCTAssertEqual(health.result, .healthy)
        XCTAssertEqual(readiness.result, .ready)
        XCTAssertEqual(information.result, .information(apiVersion: "v1"))
        XCTAssertEqual(Set([health.requestID, readiness.requestID, information.requestID]).count, 3)
    }
}
