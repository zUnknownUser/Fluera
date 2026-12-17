import Foundation
import LearningCore
import XCTest
@testable import LearningData

private actor ConversationStub: Transport {
    private(set) var requests: [URLRequest] = []
    let result: HTTPReply

    init(_ status: Int, body: String = "") {
        result = HTTPReply(status: status, data: Data(body.utf8))
    }

    init(_ response: HTTPReply) { result = response }

    func send(_ request: URLRequest) async throws -> HTTPReply {
        requests.append(request)
        return result
    }
}

final class HTTPConversationClientTests: XCTestCase {
    private let body = """
        {
          "reply":"What time do you need to arrive?",
          "completed":false, "skills":["explain"],
          "hint":"Informe o horário.", "starter":"Before…", "example":"Before six.",
          "feedback":{"index":0, "strength":"Explicou o problema.",
            "improvement":"Informe o horário.", "alternative":"I need to arrive before six."}
        }
        """

    private func makeClient(_ transport: ConversationStub) throws -> HTTPConversationClient {
        let url = try XCTUnwrap(URL(string: "https://example.org"))
        return try HTTPConversationClient(client: APIClient(baseURL: url, transport: transport))
    }

    func testPostsOnlyScenarioAndConversationWithBearerAndPreservesHistory() async throws {
        var session = ConversationSession(variant: .challenge)
        let stub = ConversationStub(200, body: body)
        let client = try makeClient(stub)
        let first = try session.request(learner: "I missed my flight.", help: 1)
        let reply = try await client.turn(first, token: "test-token")
        try session.commit(first, reply: reply)
        XCTAssertEqual(session.skills, [.explain])
        XCTAssertEqual(session.feedback?.strength, "Explicou o problema.")
        let second = try session.request(learner: "Before six.", help: 3)
        _ = try await client.turn(second, token: "test-token")

        let requests = await stub.requests
        XCTAssertEqual(requests.count, 2)
        let request = try XCTUnwrap(requests.last)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/v1/conversation/turn")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.timeoutInterval, 12)
        let payload = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: payload) as? NSDictionary)
        let expected: NSDictionary = [
            "scenario": "missed-flight", "variant": "challenge",
            "turns": [
                ["maya": session.turns[0].maya, "learner": "I missed my flight.", "help": 1],
                ["maya": reply.reply, "learner": "Before six.", "help": 3]
            ]
        ]
        XCTAssertEqual(json, expected)
    }

    func testFailureDoesNotRetryBilledRequestOrSwitchToGuidedPractice() async throws {
        let request = try ConversationSession().request(learner: "Can you help?", help: 0)
        for status in [400, 401, 404, 413, 429, 503] {
            let stub = ConversationStub(status)
            do {
                _ = try await makeClient(stub).turn(request, token: "test-token")
                XCTFail("Falha HTTP aceita")
            } catch let error as SyncError {
                XCTAssertEqual(error, status == 401 ? .unauthorized : .status(status))
            }
            let count = await stub.requests.count
            XCTAssertEqual(count, 1)
        }
    }

    func testRejectsUnusableFeedbackInvalidSkillsAndMalformedText() async throws {
        let request = try ConversationSession().request(learner: "Can you help?", help: 0)
        let invalid = [
            "invalid",
            body.replacingOccurrences(of: #""index":0"#, with: #""index":1"#),
            body.replacingOccurrences(of: #""index":0"#, with: #""index":-1"#),
            body.replacingOccurrences(of: "explain", with: "book"),
            body.replacingOccurrences(of: "explain", with: #"explain","explain"#),
            body.replacingOccurrences(of: "false", with: "true"),
            body.replacingOccurrences(of: "Before…", with: "  "),
            body.replacingOccurrences(of: "Before…", with: String(repeating: "a", count: 301))
        ]
        for value in invalid {
            let client = try makeClient(ConversationStub(200, body: value))
            do {
                _ = try await client.turn(request, token: "test-token")
                XCTFail("Resposta inválida aceita")
            } catch let error as SyncError {
                XCTAssertEqual(error, .invalidResponse)
            }
        }
    }

    func testInvalidCredentialsAndOversizedHistoryNeverLeaveDevice() async throws {
        let stub = ConversationStub(200, body: body)
        let client = try makeClient(stub)
        var session = ConversationSession()
        let question = try session.request(learner: "Can you help?", help: 0)
        for token in ["", "invalid\nheader"] {
            do {
                _ = try await client.turn(question, token: token)
                XCTFail("Credencial inválida aceita")
            } catch let error as SyncError {
                XCTAssertEqual(error, .unauthorized)
            }
        }

        let text = String(repeating: "🌍", count: 500)
        let reply = try JSON.decode(ConversationReply.self, Data(body.utf8))
        for _ in 0..<8 {
            let request = try session.request(learner: text, help: 0)
            try session.commit(request, reply: reply)
        }
        let oversized = try session.request(learner: text, help: 0)
        do {
            _ = try await client.turn(oversized, token: "test-token")
            XCTFail("Corpo longo demais aceito")
        } catch let error as ConversationError {
            XCTAssertEqual(error, .tooLarge)
        }
        let count = await stub.requests.count
        XCTAssertEqual(count, 0)
    }

    func testVoiceUsesBearerAndSendsOnlyMayaTextAsJSON() async throws {
        let wave = testWave()
        let stub = ConversationStub(HTTPReply(status: 200, data: wave, contentType: "audio/wav"))
        let text = String(repeating: "🌍", count: 300)
        let response = try await makeClient(stub).voice(text: text, token: "test-token")
        XCTAssertEqual(response, wave)
        let requests = await stub.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.url?.path, "/v1/conversation/voice")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.timeoutInterval, 10)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer test-token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "audio/wav")
        let data = try XCTUnwrap(request.httpBody)
        XCTAssertEqual(try JSON.decode([String: String].self, data), ["text": text])
    }

    func testVoiceRejectsInvalidInputBeforeSendingAndDoesNotRetry() async throws {
        let stub = ConversationStub(503)
        let client = try makeClient(stub)
        for text in ["\n ", "x\0y", String(repeating: "a", count: 301)] {
            do {
                _ = try await client.voice(text: text, token: "test-token")
                XCTFail("Texto inválido aceito")
            } catch let error as ConversationError {
                XCTAssertEqual(error, .invalidTurn)
            }
        }
        do {
            _ = try await client.voice(text: "Hello", token: "")
            XCTFail("Credencial inválida aceita")
        } catch let error as SyncError { XCTAssertEqual(error, .unauthorized) }
        do {
            _ = try await client.voice(text: "Hello", token: "test-token")
            XCTFail("Falha HTTP aceita")
        } catch let error as SyncError { XCTAssertEqual(error, .status(503)) }
        let count = await stub.requests.count
        XCTAssertEqual(count, 1)
    }

    func testVoiceRejectsWrongMIMEInvalidWAVAndInconsistentSizes() async throws {
        let wave = testWave()
        var invalid = [Data(), testWave(44), testWave(45), testWave(1_572_866)]
        for offset in [0, 4, 8, 16, 20, 22, 24, 28, 32, 34, 36, 40] {
            var broken = wave
            broken[offset] ^= 1
            invalid.append(broken)
        }
        var replies = invalid.map { HTTPReply(status: 200, data: $0, contentType: "audio/wav") }
        replies.append(HTTPReply(status: 200, data: wave, contentType: "application/json"))
        for reply in replies {
            let client = try makeClient(ConversationStub(reply))
            do {
                _ = try await client.voice(text: "Hello", token: "test-token")
                XCTFail("Áudio inválido aceito")
            } catch let error as SyncError { XCTAssertEqual(error, .invalidResponse) }
        }
    }
}
