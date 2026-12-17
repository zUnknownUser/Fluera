import Foundation

public struct AccountProfile: Decodable, Sendable {
    public let firebaseUid: String
    public let displayName: String
}

public struct HTTPAccountClient: Sendable {
    private let client: APIClient
    private struct Name: Encodable { let displayName: String }

    public init(baseURL: URL) throws {
        try self.init(client: APIClient(baseURL: baseURL))
    }
    init(client: APIClient) throws {
        try client.validateOrigin()
        self.client = client
    }

    public func read(token: String) async throws -> AccountProfile? {
        let reply = try await client.request("v1/account", token: token, acceptedStatuses: [404])
        return reply.status == 404 ? nil : try JSON.decode(AccountProfile.self, reply.data)
    }

    public func create(token: String, displayName: String) async throws -> AccountProfile {
        let reply = try await client.request("v1/account", token: token, body: JSON.encode(Name(displayName: displayName)))
        return try JSON.decode(AccountProfile.self, reply.data)
    }

    public func update(token: String, displayName: String) async throws -> AccountProfile {
        let reply = try await client.request("v1/account", token: token, body: JSON.encode(Name(displayName: displayName)), method: "PUT")
        return try JSON.decode(AccountProfile.self, reply.data)
    }

    public func delete(token: String) async throws {
        _ = try await client.request("v1/account", token: token, method: "DELETE", acceptedStatuses: [404])
    }
}
