import Foundation

public enum ConversationVariant: String, Codable, CaseIterable, Sendable {
    case standard, challenge
}

public enum ConversationSkill: String, Codable, CaseIterable, Sendable {
    case explain, deadline, confirm
}

public enum ConversationError: Error, Equatable, Sendable {
    case invalidTurn, finished, invalidReply, staleRequest, tooLarge
}

public struct ConversationTurn: Encodable, Equatable, Sendable {
    public let maya: String
    public let learner: String
    public let help: Int
}

public struct ConversationRequest: Encodable, Equatable, Sendable {
    public let scenario = "missed-flight"
    public let variant: ConversationVariant
    public let turns: [ConversationTurn]
}

public struct ConversationFeedback: Decodable, Equatable, Sendable {
    /// Índice da fala avaliada no histórico desta tentativa, começando em zero.
    public let index: Int
    public let strength: String
    public let improvement: String
    public let alternative: String

    public init(index: Int, strength: String, improvement: String, alternative: String) {
        self.index = index
        self.strength = strength
        self.improvement = improvement
        self.alternative = alternative
    }
}

public struct ConversationReply: Decodable, Equatable, Sendable {
    public let reply: String
    public let completed: Bool
    public let skills: [ConversationSkill]
    public let hint: String
    public let starter: String
    public let example: String
    public let feedback: ConversationFeedback

    public init(
        reply: String, completed: Bool, skills: [ConversationSkill],
        hint: String, starter: String, example: String, feedback: ConversationFeedback
    ) {
        self.reply = reply
        self.completed = completed
        self.skills = skills
        self.hint = hint
        self.starter = starter
        self.example = example
        self.feedback = feedback
    }

    package func isValid(for request: ConversationRequest) -> Bool {
        let texts = [reply, hint, starter, example, feedback.strength, feedback.improvement, feedback.alternative]
        return request.turns.indices.contains(feedback.index)
            && Set(skills).count == skills.count
            && completed == (skills.count == ConversationSkill.allCases.count)
            && texts.allSatisfy { $0.isValidSpeech(maxLength: 300) }
    }
}

package extension String {
    func isValidSpeech(maxLength: Int) -> Bool {
        unicodeScalars.count <= maxLength && !unicodeScalars.contains("\0")
            && !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Cada resposta aceita guarda o estado de Maya, da ajuda e da avaliação naquele ponto.
/// Preparar um pedido ou receber um erro de rede não avança a conversa.
public struct ConversationSession: Equatable, Sendable {
    public static let maxTurns = 10
    public static let maxLearnerLength = 500

    public let variant: ConversationVariant
    public private(set) var turns: [ConversationTurn] = []
    private var replies: [ConversationReply] = []

    public init(variant: ConversationVariant = .standard) {
        self.variant = variant
    }

    public var maya: String {
        if let reply = replies.last { return reply.reply }
        switch variant {
        case .standard: return FlightPhrase.welcome.text
        case .challenge: return FlightPhrase.change.text
        }
    }

    public var hint: String { replies.last?.hint ?? "Conte à Maya que perdeu o voo para Edimburgo." }
    public var starter: String { replies.last?.starter ?? "I missed my flight to…" }
    public var example: String { replies.last?.example ?? Self.explanationExample }
    public var skills: [ConversationSkill] { replies.last?.skills ?? [] }
    public var feedback: ConversationFeedback? { replies.last?.feedback }
    public var completed: Bool { replies.last?.completed ?? false }
    public var isFinished: Bool { completed || turns.count == Self.maxTurns }

    public func request(learner: String, help: Int) throws -> ConversationRequest {
        guard !isFinished else { throw ConversationError.finished }
        let text = learner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isValidSpeech(maxLength: Self.maxLearnerLength), (0...3).contains(help)
        else { throw ConversationError.invalidTurn }
        let turn = ConversationTurn(maya: maya, learner: text, help: help)
        return ConversationRequest(variant: variant, turns: turns + [turn])
    }

    public mutating func commit(_ request: ConversationRequest, reply: ConversationReply) throws {
        guard accepts(request) else { throw ConversationError.staleRequest }
        guard reply.isValid(for: request) else { throw ConversationError.invalidReply }
        turns = request.turns
        replies.append(reply)
    }

    /// Descarta o trecho escolhido e o que veio depois, preservando a pergunta que o iniciou.
    public mutating func replay(at index: Int) throws {
        guard turns.indices.contains(index) else { throw ConversationError.invalidTurn }
        turns.removeSubrange(index...)
        replies.removeSubrange(index...)
    }

    func accepts(_ request: ConversationRequest) -> Bool {
        !isFinished && request.variant == variant && request.turns.last?.maya == maya
            && request.turns.dropLast().elementsEqual(turns)
    }
}
