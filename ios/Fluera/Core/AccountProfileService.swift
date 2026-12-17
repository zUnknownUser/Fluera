import FirebaseAuth
import LearningData

@MainActor
final class AccountProfileService: ProfileServicing {
    private let client: HTTPAccountClient
    private let uid: String?
    let suggestedName: String

    init(client: HTTPAccountClient) {
        self.client = client
        let user = Auth.auth().currentUser
        uid = user?.uid
        suggestedName = user?.displayName ?? ""
    }

    private func ensureCurrent() throws {
        try Task.checkCancellation()
        guard let uid, Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
    }

    private func token() async throws -> String {
        try ensureCurrent()
        guard let user = Auth.auth().currentUser else { throw CancellationError() }
        let token = try await user.getIDToken()
        try ensureCurrent()
        return token
    }

    func read() async throws -> String? {
        let result = try await client.read(token: token())
        try ensureCurrent()
        return result?.displayName
    }
    func create(name: String) async throws -> String {
        let result = try await client.create(token: token(), displayName: name)
        try ensureCurrent()
        return result.displayName
    }
    func update(name: String) async throws -> String {
        let result = try await client.update(token: token(), displayName: name)
        try ensureCurrent()
        return result.displayName
    }
    func delete() async throws {
        try await client.delete(token: token())
        try ensureCurrent()
    }
}
