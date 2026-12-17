import Combine
import LearningCore

extension ConversationSkill {
    var title: String {
        switch self {
        case .explain: "Explicar o problema"
        case .deadline: "Dizer a hora limite"
        case .confirm: "Confirmar o novo voo"
        }
    }
}

extension PracticeLevel {
    var label: String {
        switch self {
        case .guided: "Prática guiada"
        case .assisted: "Com ajuda"
        case .independent: "Sem ajuda"
        }
    }
}

@MainActor
final class ConversationPresenter: ObservableObject, ConversationPresenting {
    enum Stage { case briefing, talking, summary }

    let liveAvailable: Bool
    let canSave: Bool
    @Published private(set) var stage = Stage.briefing
    @Published private(set) var attempt = ConversationAttempt(mode: .live, variant: .standard)
    @Published private(set) var levels: [ConversationSkill: PracticeLevel] = [:]
    @Published private(set) var busy = false
    @Published private(set) var error: String?
    @Published var captions = true

    init(liveAvailable: Bool, canSave: Bool) {
        self.liveAvailable = liveAvailable
        self.canSave = canSave
    }

    func present(_ response: ConversationResponse) {
        busy = false
        error = nil
        switch response {
        case .briefing(let levels):
            self.levels = levels
            attempt = ConversationAttempt(mode: .live, variant: .standard)
            stage = .briefing
        case .talking(let attempt):
            self.attempt = attempt
            stage = .talking
        case .summary(let attempt, let levels):
            self.attempt = attempt
            self.levels = levels
            stage = .summary
        case .sending: busy = true
        case .cancelled: break
        case .failed(let failure): error = message(for: failure)
        }
    }

    private func message(for failure: ConversationFailure) -> String {
        switch failure {
        case .unauthorized:
            "Sua sessão mudou. Entre novamente para conversar com Maya."
        case .limited:
            "O limite de conversas foi atingido. Espere um pouco e tente de novo."
        case .unavailable:
            "A conversa com IA está indisponível. Tente novamente ou use a prática guiada."
        case .tooLong:
            "A conversa ficou longa. Encurte sua resposta ou encerre para ver o resumo."
        case .invalid:
            "Escreva uma resposta de até 500 caracteres."
        case .network:
            "Maya não conseguiu responder. Confira a conexão e tente enviar de novo."
        case .prepare:
            "Não foi possível preparar esse trecho."
        case .replay:
            "Este trecho não está mais disponível."
        }
    }
}
