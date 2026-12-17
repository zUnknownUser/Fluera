import Foundation
import XCTest
import LearningCore
@testable import LearningData

private actor AccountStub: Transport {
    private var replies: [HTTPReply]
    private(set) var requests: [URLRequest] = []
    init(_ replies: [HTTPReply]) { self.replies = replies }
    func send(_ request: URLRequest) async throws -> HTTPReply {
        requests.append(request)
        guard !replies.isEmpty else { throw SyncError.invalidResponse }
        return replies.removeFirst()
    }
}

final class HTTPAccountClientTests: XCTestCase {
    private func reply(_ status: Int, _ body: String = "") -> HTTPReply {
        HTTPReply(status: status, data: Data(body.utf8), requestID: "req-1")
    }
    func testCRUDUsesBearerAndExpectedMethods() async throws {
        let profile = #"{"firebaseUid":"uid-1","displayName":"Ana"}"#
        let stub = AccountStub([reply(404), reply(200, profile), reply(200, profile), reply(200, profile), reply(404)])
        let api = APIClient(baseURL: URL(string: "https://example.org")!, transport: stub)
        let client = try HTTPAccountClient(client: api)
        let missing = try await client.read(token: "token")
        XCTAssertNil(missing)
        let created = try await client.create(token: "token", displayName: "Ana")
        XCTAssertEqual(created.firebaseUid, "uid-1")
        let updated = try await client.update(token: "token", displayName: "Ana")
        XCTAssertEqual(updated.displayName, "Ana")
        try await client.delete(token: "token")
        try await client.delete(token: "token")
        let requests = await stub.requests
        XCTAssertEqual(requests.compactMap(\.httpMethod), ["GET", "POST", "PUT", "DELETE", "DELETE"])
        XCTAssertTrue(requests.allSatisfy { $0.url?.path == "/v1/account" })
        XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer token" })
        for request in requests[1...2] {
            XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
            let body = try XCTUnwrap(request.httpBody)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
            XCTAssertEqual(json, ["displayName": "Ana"])
        }
    }
    func testWriteFailureIsNotRetried() async throws {
        let stub = AccountStub([reply(503), reply(200)])
        let api = APIClient(baseURL: URL(string: "https://example.org")!, transport: stub)
        let client = try HTTPAccountClient(client: api)
        do {
            _ = try await client.create(token: "token", displayName: "Ana")
            XCTFail("Expected failure")
        } catch let error as SyncError {
            XCTAssertEqual(error, .status(503))
        }
        let count = await stub.requests.count
        XCTAssertEqual(count, 1)
    }
}
