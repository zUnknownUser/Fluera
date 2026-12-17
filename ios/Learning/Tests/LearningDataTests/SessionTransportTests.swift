import Foundation
import XCTest
@testable import LearningData

func testWave(_ bytes: Int = 48) -> Data {
    var wave = Data("RIFF".utf8)
    wave.append(contentsOf: withUnsafeBytes(of: UInt32(bytes - 8).littleEndian, Array.init))
    wave.append(contentsOf: "WAVEfmt ".utf8)
    wave.append(contentsOf: [16, 0, 0, 0, 1, 0, 1, 0, 192, 93, 0, 0, 128, 187, 0, 0, 2, 0, 16, 0])
    wave.append(contentsOf: "data".utf8)
    wave.append(contentsOf: withUnsafeBytes(of: UInt32(bytes - 44).littleEndian, Array.init))
    wave.append(Data(count: bytes - 44))
    return wave
}

/// Injeta só a origem dos bytes. A sessão e o delegate da aplicação participam do teste.
private final class ChunkedProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        var headers = ["Content-Type": "application/json", "X-Request-Id": "probe"]
        let body: Data
        switch url.path {
        case "/wait": return
        case "/redirect":
            let target = url.deletingLastPathComponent().appendingPathComponent("health")
            let redirect = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil,
                                           headerFields: ["Location": target.absoluteString])!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: redirect)
            return
        case "/oversized":
            headers["Content-Length"] = "524289"
            body = Data()
        case "/overflow":
            body = Data(count: request.value(forHTTPHeaderField: "Accept") == "audio/wav" ? 1_572_865 : 524_289)
        case "/v1/conversation/voice":
            headers["Content-Type"] = "audio/wav"
            body = testWave(1_572_864)
        default:
            body = Data(#"{"status":"ok"}"#.utf8)
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for offset in stride(from: 0, to: body.count, by: 16_384) {
            client?.urlProtocol(self, didLoad: body[offset..<min(offset + 16_384, body.count)])
        }
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class SessionTransportTests: XCTestCase {
    private func makeClient() -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ChunkedProtocol.self]
        return APIClient(baseURL: URL(string: "https://example.org")!, transport: SessionTransport(configuration: config))
    }

    func testConcurrentJSONAndAudioTransfersKeepTheirOwnDataAndHeaders() async throws {
        let api = makeClient()
        let client = try HTTPConversationClient(client: api)
        let probe = try HTTPSystemProbe(client: api)
        async let health = probe.check(.health)
        async let audio = client.voice(text: "Hello", token: "test-token")
        let (report, wave) = try await (health, audio)
        XCTAssertEqual(report.result, .healthy)
        XCTAssertEqual(report.requestID, "probe")
        XCTAssertEqual(wave, testWave(1_572_864))
    }

    func testRejectsExcessDeclaredOrStreamedBytes() async throws {
        let api = makeClient()
        for (path, format) in [("oversized", ResponseFormat.json), ("overflow", .json), ("overflow", .wave)] {
            do {
                _ = try await api.request(path, accept: format)
                XCTFail("Limite de bytes excedido")
            } catch let error as SyncError { XCTAssertEqual(error, .invalidResponse) }
        }
    }

    func testDoesNotFollowRedirect() async throws {
        do {
            _ = try await makeClient().request("redirect")
            XCTFail("Redirecionamento seguido")
        } catch let error as SyncError { XCTAssertEqual(error, .status(302)) }
    }

    func testCancellationInterruptsWaitingForResponse() async throws {
        let api = makeClient()
        let task = Task { try await api.request("wait") }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Cancelamento ignorado")
        } catch is CancellationError {}
    }
}
