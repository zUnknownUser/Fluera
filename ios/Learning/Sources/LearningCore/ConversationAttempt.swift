public enum PracticeLevel: Int, Codable, Sendable {
    case guided, assisted, independent
}

public protocol ConversationProgressStoring {
    var levels: [ConversationSkill: PracticeLevel] { get }
    func save(_ skills: [ConversationSkill], level: PracticeLevel)
    func clear()
}

/// Uma tentativa completa ou um exercício avulso. A pergunta do roteiro pode
/// precisar de contexto anterior, mas as falas preparadas não rendem progresso.
public struct ConversationAttempt: Sendable {
    public enum Mode: Sendable { case live, guided }
    public let mode: Mode
    public let focus: ConversationSkill?
    public private(set) var session: ConversationSession
    public private(set) var help = 0
    public private(set) var rehearsal: ConversationFeedback?

    public init(mode: Mode, variant: ConversationVariant) {
        self.mode = mode
        self.session = ConversationSession(variant: variant)
        self.focus = nil
    }

    public init(practicing skill: ConversationSkill, variant: ConversationVariant) throws {
        mode = .guided
        focus = skill
        session = ConversationSession(variant: variant)
        for _ in ConversationSkill.allCases.prefix(while: { $0 != skill }) {
            let request = try session.request(learner: session.example, help: 3)
            let reply = try session.guidedReply(for: request)
            try session.commit(request, reply: reply)
        }
    }

    public var canFinish: Bool {
        rehearsal == nil && session.feedback != nil && (focus.map { session.skills.contains($0) } ?? true)
    }
    public var finished: Bool { session.isFinished || (focus != nil && canFinish) }
    public var learned: [ConversationSkill] {
        guard canFinish else { return [] }
        return focus.map { [$0] } ?? session.skills
    }
    public var level: PracticeLevel {
        if mode == .guided { return .guided }
        return session.turns.contains { $0.help > 0 } ? .assisted : .independent
    }

    public var choices: [String] {
        guard mode == .guided else { return [] }
        let options = session.guidedChoices
        if let suggestion = rehearsal?.alternative, options.contains(suggestion),
           let other = options.first(where: { $0 != suggestion }) {
            return [suggestion, other]
        }
        return Array(options.prefix(2))
    }

    public mutating func revealHint() { help = min(3, help + 1) }

    public func request(_ learner: String) throws -> ConversationRequest {
        guard !finished else { throw ConversationError.finished }
        if mode == .guided && !choices.contains(learner) { throw ConversationError.invalidTurn }
        return try session.request(learner: learner, help: help)
    }

    public mutating func commit(_ request: ConversationRequest, reply: ConversationReply) throws {
        try session.commit(request, reply: reply)
        rehearsal = nil
        help = 0
    }

    public mutating func replay() throws {
        guard canFinish, let feedback = session.feedback else { throw ConversationError.invalidTurn }
        try session.replay(at: feedback.index)
        rehearsal = feedback
        help = 0
    }
}
