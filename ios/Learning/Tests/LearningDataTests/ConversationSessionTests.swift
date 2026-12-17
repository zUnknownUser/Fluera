import LearningCore
import XCTest

final class ConversationSessionTests: XCTestCase {
    private func choose(_ choice: Int, in session: inout ConversationSession, help: Int = 0) throws {
        let choices = session.guidedChoices
        let text = try XCTUnwrap(choices.indices.contains(choice) ? choices[choice] : nil)
        let request = try session.request(learner: text, help: help)
        try session.commit(request, reply: session.guidedReply(for: request))
    }

    func testGuidedFlightHasTwoVariantsAndReplayRestoresThePromptAndHelp() throws {
        for variant in ConversationVariant.allCases {
            var session = ConversationSession(variant: variant)
            let start = session
            try choose(0, in: &session, help: 2)
            XCTAssertEqual(session.turns.first?.help, 2)
            XCTAssertTrue(session.maya.contains(variant == .standard ? "7:30 p.m." : "fully booked"))
            XCTAssertEqual(session.skills, [.explain])
            let deadline = session
            try choose(1, in: &session)
            XCTAssertEqual(session.skills, [.explain, .deadline])
            XCTAssertTrue(session.maya.contains("5:20 p.m."))
            let booking = session
            try choose(1, in: &session, help: 3)
            XCTAssertTrue(session.completed)
            XCTAssertEqual(session.skills, [.explain, .deadline, .confirm])
            XCTAssertTrue(session.maya.contains("B12"))
            XCTAssertTrue(session.guidedChoices.isEmpty)
            XCTAssertThrowsError(try session.request(learner: "One more question", help: 0))

            let feedback = try XCTUnwrap(session.feedback)
            let confirmed = session.turns[feedback.index]
            try session.replay(at: feedback.index)
            XCTAssertEqual(session, booking)
            XCTAssertEqual(session.maya, confirmed.maya)
            try choose(0, in: &session)
            XCTAssertTrue(session.completed)
            XCTAssertNotEqual(session.turns.last?.learner, confirmed.learner)
            XCTAssertEqual(session.turns.last?.help, 0)
            try session.replay(at: 1)
            XCTAssertEqual(session, deadline)
            try session.replay(at: 0)
            XCTAssertEqual(session, start)
        }
    }

    func testFreeSpeechCannotAdvanceGuidedPracticeOrBeClaimedAsSuccessful() throws {
        let session = ConversationSession()
        let request = try session.request(learner: "I would like an ice cream.", help: 0)
        XCTAssertThrowsError(try session.guidedReply(for: request)) {
            XCTAssertEqual($0 as? ConversationError, .invalidTurn)
        }
        XCTAssertTrue(session.turns.isEmpty)
        XCTAssertFalse(session.completed)
    }

    func testTurnBoundariesAndUnicodeScalars() throws {
        let session = ConversationSession()
        let text = String(repeating: "🌍", count: ConversationSession.maxLearnerLength)
        let request = try session.request(learner: " \(text) \n", help: 3)
        XCTAssertEqual(request.turns.first?.learner, text)
        for (learner, help) in [(" \n ", 0), ("a\0b", 2), (text + "?", 3), ("Hello", -1), ("Hello", 4)] {
            XCTAssertThrowsError(try session.request(learner: learner, help: help)) {
                XCTAssertEqual($0 as? ConversationError, .invalidTurn)
            }
        }
    }

    func testStaleAndInvalidResponsesPreserveTheCurrentAttempt() throws {
        var session = ConversationSession()
        let request = try session.request(learner: session.example, help: 1)
        let reply = try session.guidedReply(for: request)
        let invalid = ConversationReply(
            reply: reply.reply, completed: true, skills: [.explain],
            hint: reply.hint, starter: reply.starter, example: reply.example, feedback: reply.feedback
        )
        XCTAssertThrowsError(try session.commit(request, reply: invalid)) {
            XCTAssertEqual($0 as? ConversationError, .invalidReply)
        }
        XCTAssertTrue(session.turns.isEmpty)
        try session.commit(request, reply: reply)
        let previous = session
        XCTAssertThrowsError(try session.commit(request, reply: reply)) {
            XCTAssertEqual($0 as? ConversationError, .staleRequest)
        }
        XCTAssertThrowsError(try session.replay(at: -1))
        XCTAssertThrowsError(try session.replay(at: 1))
        XCTAssertEqual(session, previous)
    }

    func testLimitEndsPracticeWithoutInventingSuccessAndAllowsReplayOfEarlierFeedback() throws {
        var session = ConversationSession()
        let reply = ConversationReply(
            reply: "What time do you need to be there?", completed: false, skills: [.explain],
            hint: "Informe o horário.", starter: "Before…", example: "Before six.",
            feedback: .init(index: 0, strength: "Explicou o problema.",
                            improvement: "Informe o horário.", alternative: "I need to arrive before six.")
        )
        for _ in 0..<ConversationSession.maxTurns {
            let request = try session.request(learner: "I missed my flight.", help: 0)
            try session.commit(request, reply: reply)
        }
        XCTAssertTrue(session.isFinished)
        XCTAssertFalse(session.completed)
        XCTAssertThrowsError(try session.request(learner: "Before six.", help: 0)) {
            XCTAssertEqual($0 as? ConversationError, .finished)
        }
        let index = try XCTUnwrap(session.feedback?.index)
        try session.replay(at: index)
        XCTAssertEqual(session, ConversationSession())
    }
}
