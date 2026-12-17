import Foundation
import LearningCore
import XCTest
@testable import LearningData

private actor Stub: Transport {
    private var replies: [HTTPReply]
    private(set) var requests: [URLRequest] = []
    private(set) var delays: [Duration] = []

    init(_ replies: [HTTPReply]) { self.replies = replies }

    func send(_ request: URLRequest) async throws -> HTTPReply {
        requests.append(request)
        guard !replies.isEmpty else { throw SyncError.invalidResponse }
        return replies.removeFirst()
    }

    func record(_ duration: Duration) { delays.append(duration) }
}

private let origin = URL(string: "https://example.org")!

private func reply(_ body: String, status: Int = 200, id: String? = "req-1") -> HTTPReply {
    HTTPReply(status: status, data: Data(body.utf8), requestID: id)
}

private func probe(_ stub: Stub) throws -> HTTPSystemProbe {
    try HTTPSystemProbe(
        client: APIClient(baseURL: origin, transport: stub, sleep: { await stub.record($0) })
    )
}

final class HTTPSystemProbeTests: XCTestCase {
    func testContractWithoutNetwork() async throws {
        let stub = Stub([
            reply(#"{"status":"ok"}"#),
            reply(#"{"status":"ready"}"#, id: "req-2"),
            reply(#"{"apiVersion":"v1"}"#, id: "req-3")
        ])
        let service = try probe(stub)
        let health = try await service.check(.health)
        let readiness = try await service.check(.readiness)
        let information = try await service.check(.information)
        XCTAssertEqual(health, SystemReport(requestID: "req-1", result: .healthy))
        XCTAssertEqual(readiness, SystemReport(requestID: "req-2", result: .ready))
        XCTAssertEqual(information, SystemReport(requestID: "req-3", result: .information(apiVersion: "v1")))
        let requests = await stub.requests
        XCTAssertEqual(requests.compactMap { $0.url?.path }, ["/health", "/ready", "/v1/system/info"])
        XCTAssertTrue(requests.allSatisfy { $0.httpMethod == "GET" && $0.httpBody == nil })
        XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Accept") == "application/json" })
        XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil })
    }

    func testReadinessFailureIsConclusive() async throws {
        let stub = Stub([reply(#"{"code":"not_ready","requestId":"req-1"}"#, status: 503)])
        let report = try await probe(stub).check(.readiness)
        XCTAssertEqual(report.result, .notReady)
        let count = await stub.requests.count
        XCTAssertEqual(count, 1)
    }

    func testRejectsMalformedAndIncompatibleResponses() async throws {
        let examples: [(SystemCheck, HTTPReply)] = [
            (.health, reply("invalid")),
            (.health, reply(#"{"status":"ready"}"#)),
            (.health, reply(#"{"status":"ok"}"#, id: nil)),
            (.health, reply(#"{"status":"ok"}"#, id: "req/1")),
            (.health, reply(#"{"status":"ok"}"#, id: String(repeating: "x", count: 65))),
            (.readiness, reply(#"{"code":"not_ready","requestId":"req-2"}"#, status: 503)),
            (.information, reply(#"{"apiVersion":"v2"}"#))
        ]
        for (check, response) in examples {
            do {
                _ = try await probe(Stub([response])).check(check)
                XCTFail("Resposta inválida foi aceita")
            } catch let error as SyncError {
                XCTAssertEqual(error, .invalidResponse)
            }
        }
    }

    func testOriginsAndLocalDebugBoundary() throws {
        for url in [
            "ftp://example.org", "http://example.org", "http://localhost.example.org",
            "https://example.org/path", "https://example.org#fragment", "https://example.org?q=1",
            "https://alice:secret@example.org", "https://example.org:0"
        ] {
            let value = try XCTUnwrap(URL(string: url))
            XCTAssertThrowsError(try HTTPSystemProbe(baseURL: value)) { error in
                XCTAssertEqual(error as? SyncError, .insecureEndpoint)
            }
        }
        let local = try XCTUnwrap(URL(string: "http://localhost:8080"))
        #if DEBUG
        XCTAssertNoThrow(try HTTPSystemProbe(baseURL: local))
        #else
        XCTAssertThrowsError(try HTTPSystemProbe(baseURL: local))
        #endif
    }

    func testTransientErrorsHaveBoundedBackoffWithoutSleeping() async throws {
        let stub = Stub(Array(repeating: HTTPReply(status: 500), count: 4))
        do {
            _ = try await probe(stub).check(.health)
            XCTFail("Esgotamento de tentativas deveria falhar")
        } catch let error as SyncError {
            XCTAssertEqual(error, .status(500))
        }
        let delays = await stub.delays
        let requests = await stub.requests
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(delays.count, 3)
        for (delay, median) in zip(delays, [0.4, 0.8, 1.6]) {
            XCTAssertGreaterThanOrEqual(delay, .seconds(median * 0.8))
            XCTAssertLessThanOrEqual(delay, .seconds(median * 1.2))
        }
    }

    func testRetryAfterPreventsImmediateReplay() async throws {
        let stub = Stub([HTTPReply(status: 429, retryAfter: "120")])
        let client = APIClient(baseURL: origin, transport: stub, now: { Date(timeIntervalSince1970: 0) })
        for expected in [SyncError.status(429), .unavailable] {
            do {
                _ = try await client.request("health")
                XCTFail("Esperava limite de chamadas")
            } catch let error as SyncError {
                XCTAssertEqual(error, expected)
            }
        }
        let count = await stub.requests.count
        XCTAssertEqual(count, 1)
    }

    func testCancellationStopsBackoff() async throws {
        let stub = Stub([HTTPReply(status: 502)])
        let client = APIClient(baseURL: origin, transport: stub, sleep: { _ in throw CancellationError() })
        do {
            _ = try await client.request("health")
            XCTFail("Esperava cancelamento")
        } catch is CancellationError {
            let count = await stub.requests.count
            XCTAssertEqual(count, 1)
        }
    }
}
