import Foundation
import LearningCore

enum ConversationFailure: Error {
    case unauthorized, limited, unavailable, tooLong, invalid, network, prepare, replay
}

enum ConversationResponse {
    case briefing([ConversationSkill: PracticeLevel])
    case talking(ConversationAttempt)
    case summary(ConversationAttempt, [ConversationSkill: PracticeLevel])
    case sending, cancelled, failed(ConversationFailure)
}

@MainActor
protocol ConversationPresenting: AnyObject {
    func present(_ response: ConversationResponse)
}

@MainActor
final class ConversationInteractor {
    private let access: ConversationAccess
    private let presenter: any ConversationPresenting
    private var attempt: ConversationAttempt?
    private var activeRequest: UUID?
    private var reviewing = false

    init(access: ConversationAccess, presenter: any ConversationPresenting) {
        self.access = access
        self.presenter = presenter
        presenter.present(.briefing(access.history?.levels ?? [:]))
    }

    var synthesizer: (@MainActor (String) async throws -> Data)? {
        attempt?.mode == .live ? access.synthesize : nil
    }

    func begin(_ mode: ConversationAttempt.Mode, variant: ConversationVariant, focus: ConversationSkill? = nil) {
        guard mode == .guided || access.send != nil else { return }
        do {
            let attempt: ConversationAttempt
            if mode == .guided, let focus {
                attempt = try ConversationAttempt(practicing: focus, variant: variant)
            } else {
                attempt = ConversationAttempt(mode: mode, variant: variant)
            }
            activeRequest = nil
            reviewing = false
            self.attempt = attempt
            presenter.present(.talking(attempt))
        } catch {
            presenter.present(.failed(.prepare))
        }
    }

    func revealHint() {
        guard var attempt, !reviewing, activeRequest == nil else { return }
        attempt.revealHint()
        self.attempt = attempt
        presenter.present(.talking(attempt))
    }

    @discardableResult
    func submit(_ learner: String) async -> Bool {
        guard var attempt, !reviewing, activeRequest == nil else { return false }
        let id = UUID()
        activeRequest = id
        presenter.present(.sending)
        do {
            let request = try attempt.request(learner)
            let reply: ConversationReply
            switch attempt.mode {
            case .live:
                guard let send = access.send else { throw ConversationFailure.unavailable }
                reply = try await send(request)
            case .guided:
                reply = try attempt.session.guidedReply(for: request)
            }
            try Task.checkCancellation()
            guard activeRequest == id else { return false }
            try attempt.commit(request, reply: reply)
            activeRequest = nil
            self.attempt = attempt
            if attempt.finished { finish() }
            else { presenter.present(.talking(attempt)) }
            return true
        } catch {
            guard activeRequest == id else { return false }
            activeRequest = nil
            switch error {
            case is CancellationError: presenter.present(.cancelled)
            case ConversationError.tooLarge: presenter.present(.failed(.tooLong))
            case ConversationError.invalidTurn: presenter.present(.failed(.invalid))
            default: presenter.present(.failed(error as? ConversationFailure ?? .network))
            }
            return false
        }
    }

    func finish() {
        guard let attempt, !reviewing, activeRequest == nil, attempt.canFinish else { return }
        reviewing = true
        access.history?.save(attempt.learned, level: attempt.level)
        presenter.present(.summary(attempt, access.history?.levels ?? [:]))
    }

    func replay() {
        guard var attempt, reviewing else { return }
        do {
            try attempt.replay()
            self.attempt = attempt
            reviewing = false
            presenter.present(.talking(attempt))
        } catch {
            presenter.present(.failed(.replay))
        }
    }

    func cancel() {
        guard activeRequest != nil else { return }
        activeRequest = nil
        presenter.present(.cancelled)
    }

    func close() {
        activeRequest = nil
        attempt = nil
        reviewing = false
        presenter.present(.briefing(access.history?.levels ?? [:]))
    }

    func clearHistory() {
        guard attempt == nil else { return }
        access.history?.clear()
        presenter.present(.briefing([:]))
    }
}
