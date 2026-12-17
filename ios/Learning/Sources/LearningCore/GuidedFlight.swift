/// Linhas fixas da situação de Heathrow, comuns à conversa e ao roteiro guiado.
public enum FlightPhrase: String, CaseIterable, Sendable {
    case welcome, change, direct, soldOut, connection, confirmed
    case explain, deadline, booking, rebook, connecting, gate

    public var text: String {
        switch self {
        case .welcome: "Good afternoon! Welcome to Heathrow. How can I help you today?"
        case .change: "Hi there! Are you looking to change a flight? Where are you headed?"
        case .direct: "I'm sorry to hear that. The next direct flight gets to Edinburgh at 7:30 p.m. Would that work?"
        case .soldOut: "The direct flight arriving at 7:30 p.m. is fully booked. What time do you need to be in Edinburgh?"
        case .connection: "Before six? There's a flight at 2 p.m. with one stop. It arrives in Edinburgh at 5:20 p.m. Shall I book it for you?"
        case .confirmed: "You're all set! Your flight leaves at 2 p.m. from gate B12. Have a lovely trip to Edinburgh!"
        case .explain: "I missed my flight to Edinburgh. Can you help me?"
        case .deadline: "I need to get there before six. Is there an earlier flight?"
        case .booking: "Yes, please book the two o'clock flight for me."
        case .rebook: "I missed my flight to Edinburgh. Could you rebook me, please?"
        case .connecting: "Is there a connecting flight that gets in before six?"
        case .gate: "Yes, please book that flight. Which gate does it leave from?"
        }
    }
}

/// Prática sem rede com falas de autoria do app. Só as opções deste roteiro avançam o exercício.
extension ConversationSession {
    static let explanationExample = FlightPhrase.explain.text
    private static let deadlineExample = FlightPhrase.deadline.text
    private static let bookingExample = FlightPhrase.booking.text
    private static let rebook = FlightPhrase.rebook.text
    private static let connecting = FlightPhrase.connecting.text
    private static let gate = FlightPhrase.gate.text
    private static let options = [
        [explanationExample, "I've just missed my flight to Edinburgh. Can I get another one?", rebook],
        [deadlineExample, "I have to be in Edinburgh before 6 p.m. What are my options?", connecting],
        [bookingExample, "The connection works for me. I'll take it, thanks.", gate]
    ]

    public var guidedChoices: [String] {
        guard !isFinished, Self.options.indices.contains(turns.count),
              turns.indices.allSatisfy({ Self.options[$0].contains(turns[$0].learner) })
        else { return [] }
        return Self.options[turns.count]
    }

    public func guidedReply(for request: ConversationRequest) throws -> ConversationReply {
        guard accepts(request) else { throw ConversationError.staleRequest }
        guard let choice = request.turns.last?.learner, guidedChoices.contains(choice)
        else { throw ConversationError.invalidTurn }

        let refined = choice == Self.options[turns.count].last
        switch turns.count {
        case 0:
            return ConversationReply(
                reply: variant == .standard
                    ? FlightPhrase.direct.text
                    : FlightPhrase.soldOut.text,
                completed: false, skills: [.explain],
                hint: "Diga que precisa chegar antes das 18h e peça outra opção.",
                starter: "I need to get there before…", example: Self.deadlineExample,
                feedback: ConversationFeedback(
                    index: 0,
                    strength: refined ? "Você explicou o problema e pediu a remarcação com “Could you rebook me?”." : choice == Self.explanationExample
                        ? "Você explicou que perdeu o voo e pediu ajuda com “Can you help me?”."
                        : "Com “I've just missed”, você deixou claro que acabou de perder o voo.",
                    improvement: refined ? "Uma opção mais curta é pedir ajuda logo depois de informar o destino."
                        : "Para pedir uma remarcação, experimente usar o verbo “rebook”.",
                    alternative: refined ? Self.explanationExample : Self.rebook
                )
            )
        case 1:
            return ConversationReply(
                reply: FlightPhrase.connection.text,
                completed: false, skills: [.explain, .deadline],
                hint: "A conexão chega a tempo. Confirme que quer reservar esse voo.",
                starter: "Yes, please book…", example: Self.bookingExample,
                feedback: ConversationFeedback(
                    index: 1,
                    strength: refined ? "Você perguntou por uma conexão sem deixar de mencionar a hora limite." : choice == Self.deadlineExample
                        ? "Você indicou a hora limite e pediu um voo mais cedo com “an earlier flight”."
                        : "Você disse que precisa chegar antes das 18h e perguntou quais opções tem.",
                    improvement: refined ? "Para enfatizar o horário, comece com “I need to get there before six”."
                        : "Você também pode perguntar sobre conexões usando “connecting flight”.",
                    alternative: refined ? Self.deadlineExample : Self.connecting
                )
            )
        case 2:
            return ConversationReply(
                reply: FlightPhrase.confirmed.text,
                completed: true, skills: [.explain, .deadline, .confirm],
                hint: "Agradeça e repita o portão para conferir.",
                starter: "Thank you. That's gate…", example: "Thank you. That's gate B12, right?",
                feedback: ConversationFeedback(
                    index: 2,
                    strength: refined ? "Você confirmou a reserva e já perguntou o portão de embarque." : choice == Self.bookingExample
                        ? "Você confirmou o horário ao pedir a reserva do voo das 14h."
                        : "Com “I'll take it”, você confirmou que aceita a conexão.",
                    improvement: refined ? "Também dá para repetir o horário ao confirmar a reserva."
                        : "Se quiser, aproveite a confirmação para perguntar o portão de embarque.",
                    alternative: refined ? Self.bookingExample : Self.gate
                )
            )
        default:
            throw ConversationError.invalidTurn
        }
    }
}
