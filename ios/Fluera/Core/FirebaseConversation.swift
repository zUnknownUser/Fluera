import FirebaseAuth
import Foundation
import LearningCore
import LearningData

extension ConversationAccess {
    @MainActor
    static func authenticated(client: HTTPConversationClient?) -> Self {
        guard let uid = Auth.auth().currentUser?.uid else { return .init() }
        let history = ConversationHistory(uid: uid)
        guard let client else { return .init(history: history) }
        let session = ConversationIdentity(uid: uid)
        return .init(
            history: history,
            send: { request in
                try await session.perform { token in try await client.turn(request, token: token) }
            },
            synthesize: { text in
                try await session.perform { token in try await client.voice(text: text, token: token) }
            }
        )
    }
}

@MainActor
private struct ConversationIdentity {
    let uid: String

    private func ensureCurrent() throws {
        try Task.checkCancellation()
        guard Auth.auth().currentUser?.uid == uid else { throw ConversationFailure.unauthorized }
    }

    func perform<T: Sendable>(_ operation: @MainActor (String) async throws -> T) async throws -> T {
        try Task.checkCancellation()
        guard let user = Auth.auth().currentUser, user.uid == uid else { throw ConversationFailure.unauthorized }
        do {
            let token = try await user.getIDToken()
            try ensureCurrent()
            let result = try await operation(token)
            try ensureCurrent()
            return result
        } catch SyncError.unauthorized, SyncError.identityChanged {
            throw ConversationFailure.unauthorized
        } catch SyncError.status(429) {
            throw ConversationFailure.limited
        } catch SyncError.status(404), SyncError.status(503) {
            throw ConversationFailure.unavailable
        } catch SyncError.status(413) {
            throw ConversationFailure.tooLong
        }
    }
}
