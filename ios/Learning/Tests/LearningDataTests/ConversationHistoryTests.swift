import LearningCore
import LearningData
import XCTest

final class ConversationHistoryTests: XCTestCase {
    func testIndependentResultSurvivesGuidedPracticeAndIsScopedToAccount() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = ConversationHistory(uid: "one", defaults: defaults)
        let other = ConversationHistory(uid: "two", defaults: defaults)
        history.save([.deadline], level: .independent)
        history.save([.deadline, .explain], level: .guided)
        XCTAssertEqual(history.levels, [.deadline: .independent, .explain: .guided])
        XCTAssertTrue(other.levels.isEmpty)
        history.clear()
        XCTAssertTrue(history.levels.isEmpty)
    }
}
