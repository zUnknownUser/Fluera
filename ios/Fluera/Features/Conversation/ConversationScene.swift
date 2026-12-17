import Foundation
import Combine
import LearningCore

struct ConversationAccess {
    let history: (any ConversationProgressStoring)?
    let send: (@MainActor (ConversationRequest) async throws -> ConversationReply)?
    let synthesize: (@MainActor (String) async throws -> Data)?

    init(
        history: (any ConversationProgressStoring)? = nil,
        send: (@MainActor (ConversationRequest) async throws -> ConversationReply)? = nil,
        synthesize: (@MainActor (String) async throws -> Data)? = nil
    ) {
        self.history = history
        self.send = send
        self.synthesize = synthesize
    }
}

@MainActor
final class ConversationScene: ObservableObject {
    let presenter: ConversationPresenter
    let interactor: ConversationInteractor

    init(access: ConversationAccess) {
        let presenter = ConversationPresenter(liveAvailable: access.send != nil, canSave: access.history != nil)
        self.presenter = presenter
        interactor = ConversationInteractor(access: access, presenter: presenter)
    }
}
