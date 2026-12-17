import Foundation
import LearningCore

public struct HTTPSystemProbe: SystemProbing {
    private let client: APIClient

    public init(baseURL: URL) throws {
        try self.init(client: APIClient(baseURL: baseURL))
    }

    init(client: APIClient) throws {
        try client.validateOrigin()
        self.client = client
    }

    public func check(_ check: SystemCheck) async throws -> SystemReport {
        let reply: HTTPReply
        switch check {
        case .health:
            reply = try await client.request("health")
        case .readiness:
            // O 503 com código not_ready é uma resposta conclusiva desta sonda.
            reply = try await client.request("ready", acceptedStatuses: [503])
        case .information:
            reply = try await client.request("v1/system/info")
        }
        return try Self.decode(reply, for: check)
    }

    private struct Status: Decodable { let status: String }
    private struct Info: Decodable { let apiVersion: String }
    private struct Failure: Decodable {
        let code: String
        let requestId: String
    }

    private static let requestIDCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"
    )

    private static func decode(_ reply: HTTPReply, for check: SystemCheck) throws -> SystemReport {
        guard let id = reply.requestID,
              (1...64).contains(id.utf8.count),
              id.unicodeScalars.allSatisfy({ requestIDCharacters.contains($0) })
        else { throw SyncError.invalidResponse }

        let result: SystemReport.Result
        switch (check, reply.status) {
        case (.health, 200):
            guard (try? JSON.decode(Status.self, reply.data))?.status == "ok"
            else { throw SyncError.invalidResponse }
            result = .healthy
        case (.readiness, 200):
            guard (try? JSON.decode(Status.self, reply.data))?.status == "ready"
            else { throw SyncError.invalidResponse }
            result = .ready
        case (.readiness, 503):
            guard let error = try? JSON.decode(Failure.self, reply.data),
                  error.code == "not_ready", error.requestId == id
            else { throw SyncError.invalidResponse }
            result = .notReady
        case (.information, 200):
            guard let info = try? JSON.decode(Info.self, reply.data),
                  info.apiVersion == "v1"
            else { throw SyncError.invalidResponse }
            result = .information(apiVersion: info.apiVersion)
        default:
            throw SyncError.invalidResponse
        }
        return SystemReport(requestID: id, result: result)
    }
}
