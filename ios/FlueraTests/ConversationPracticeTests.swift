import AVFoundation
import LearningCore
import XCTest
@testable import Fluera

@MainActor
final class ConversationPracticeTests: XCTestCase {
    func testMayaRecordingsCoverTheScript() throws {
        for phrase in FlightPhrase.allCases {
            let data = try XCTUnwrap(MayaSpeech.recording(for: phrase.text), phrase.rawValue)
            let player = try AVAudioPlayer(data: data)
            XCTAssertGreaterThan(player.duration, 1, phrase.rawValue)
            XCTAssertEqual(player.format.sampleRate, 24_000, phrase.rawValue)
            XCTAssertEqual(player.numberOfChannels, 1, phrase.rawValue)
        }
        XCTAssertNil(MayaSpeech.recording(for: "A new question."))
    }

    func testOpeningDoesNotRequestAnotherSynthesis() async {
        let voice = ConversationVoice()
        defer { voice.cleanup() }
        voice.synthesize = { _ in
            XCTFail("A abertura já acompanha o app.")
            return Data()
        }
        voice.speak(FlightPhrase.welcome.text)
        XCTAssertFalse(voice.isLoadingVoice)
        await Task.yield()
    }

    func testFailedSpeechRetriesAudioOnlyAndCachesRecovery() async throws {
        let voice = ConversationVoice()
        defer { voice.cleanup() }
        let clip = try XCTUnwrap(MayaSpeech.recording(for: FlightPhrase.direct.text))
        let line = "Your next flight arrives at seven. Would that work?"
        var turns = 0
        var spoken: [String] = []
        let scene = ConversationScene(access: .init(
            send: { _ in
                turns += 1
                return ConversationReply(
                    reply: line, completed: false, skills: [.explain],
                    hint: "Informe seu horário.", starter: "I need to", example: "I need to arrive before six.",
                    feedback: .init(index: 0, strength: "Você explicou o problema.",
                                    improvement: "Informe o destino.", alternative: "I missed my flight to Edinburgh.")
                )
            },
            synthesize: { text in
                spoken.append(text)
                if spoken.count == 1 { throw ConversationFailure.unavailable }
                return clip
            }
        ))
        scene.interactor.begin(.live, variant: .standard)
        voice.synthesize = scene.interactor.synthesizer
        let accepted = await scene.interactor.submit("I missed my flight.")
        XCTAssertTrue(accepted)
        await voice.speak(scene.presenter.attempt.session.maya)?.value
        XCTAssertNotNil(voice.speechError)
        XCTAssertFalse(voice.isSpeaking)
        XCTAssertFalse(voice.isLoadingVoice)
        XCTAssertEqual(spoken, [line])
        XCTAssertEqual(scene.presenter.attempt.session.maya, line)

        await voice.retrySpeech()?.value
        XCTAssertNil(voice.speechError)
        XCTAssertTrue(voice.isSpeaking)
        XCTAssertNil(voice.retrySpeech())
        await voice.speak(line, slowly: true)?.value
        XCTAssertEqual(spoken, [line, line])
        XCTAssertEqual(turns, 1)
        XCTAssertEqual(scene.presenter.attempt.session.turns.count, 1)
    }

    func testUnavailableOrInvalidAudioLeavesSpeechSilentAndCanBeDiscarded() async {
        let voice = ConversationVoice()
        await voice.speak("Where are you going?")?.value
        XCTAssertNotNil(voice.speechError)
        XCTAssertFalse(voice.isSpeaking)
        voice.synthesize = { _ in Data() }
        await voice.retrySpeech()?.value
        XCTAssertNotNil(voice.speechError)
        XCTAssertFalse(voice.isSpeaking)
        XCTAssertFalse(voice.isLoadingVoice)
        voice.cleanup()
        XCTAssertNil(voice.speechError)
        XCTAssertNil(voice.retrySpeech())
    }

    func testArtworkAndVoicePermissions() throws {
        XCTAssertGreaterThan(UIImage(resource: .mayaAirport).size.width, 0)
        XCTAssertGreaterThan(UIImage(resource: .heathrow).size.width, 0)
        for key in ["NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription"] {
            XCTAssertFalse(try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: key) as? String).isEmpty)
        }
    }

    func testGuidedFlightAndReplayRestoreTheRightQuestion() async throws {
        let scene = ConversationScene(access: .init())
        scene.interactor.begin(.guided, variant: .challenge)
        for _ in 0..<3 {
            let accepted = await scene.interactor.submit(scene.presenter.attempt.session.example)
            XCTAssertTrue(accepted)
        }
        XCTAssertEqual(scene.presenter.stage, .summary)
        let last = try XCTUnwrap(scene.presenter.attempt.session.turns.last)
        let tip = try XCTUnwrap(scene.presenter.attempt.session.feedback?.alternative)
        scene.interactor.replay()
        XCTAssertEqual(scene.presenter.attempt.choices.first, tip)
        XCTAssertFalse(scene.presenter.attempt.canFinish)
        XCTAssertEqual(scene.presenter.stage, .talking)
        XCTAssertEqual(scene.presenter.attempt.session.maya, last.maya)
        XCTAssertEqual(scene.presenter.attempt.session.turns.count, 2)
        let line = try XCTUnwrap(scene.presenter.attempt.choices.first)
        await scene.interactor.submit(line)
        XCTAssertEqual(scene.presenter.attempt.session.turns.last?.learner, line)
        XCTAssertNotEqual(scene.presenter.attempt.session.feedback?.alternative, tip)
        XCTAssertEqual(scene.presenter.attempt.level, .guided)
    }

    func testSingleSkillDoesNotCreditThePrefilledContext() async {
        let scene = ConversationScene(access: .init())
        scene.interactor.begin(.guided, variant: .standard, focus: .confirm)
        scene.interactor.finish()
        XCTAssertEqual(scene.presenter.stage, .talking)
        await scene.interactor.submit(scene.presenter.attempt.session.example)
        XCTAssertEqual(scene.presenter.stage, .summary)
        XCTAssertEqual(scene.presenter.attempt.learned, [.confirm])
        scene.interactor.replay()
        XCTAssertFalse(scene.presenter.attempt.canFinish)
    }

    func testNoImplicitSwitchOrAdvancementOnError() async {
        let scene = ConversationScene(access: .init(send: { _ in throw URLError(.timedOut) }))
        scene.interactor.begin(.live, variant: .standard)
        for _ in 0..<4 { scene.interactor.revealHint() }
        await scene.interactor.submit("I missed my flight.")
        XCTAssertEqual(scene.presenter.attempt.help, 3)
        XCTAssertNotNil(scene.presenter.error)
        XCTAssertTrue(scene.presenter.attempt.session.turns.isEmpty)
        XCTAssertEqual(scene.presenter.attempt.mode, .live)
        XCTAssertFalse(scene.presenter.busy)
    }

    func testGuidedFlightNeverUsesTheOnlineVoice() async throws {
        var received: [String] = []
        let scene = ConversationScene(access: .init(
            send: { _ in throw URLError(.timedOut) },
            synthesize: { text in received.append(text); return Data() }
        ))
        scene.interactor.begin(.live, variant: .standard)
        let speak = try XCTUnwrap(scene.interactor.synthesizer)
        _ = try await speak(scene.presenter.attempt.session.maya)
        scene.interactor.begin(.guided, variant: .standard)
        XCTAssertNil(scene.interactor.synthesizer)
        XCTAssertEqual(received, [scene.presenter.attempt.session.maya])
    }

    func testClosingWhileMayaLoadsStopsPlayback() async throws {
        let voice = ConversationVoice()
        voice.synthesize = { _ in
            try await Task.sleep(for: .seconds(5))
            return Data()
        }
        voice.speak("Hello!")
        await Task.yield()
        XCTAssertTrue(voice.isLoadingVoice)
        voice.cleanup()
        await Task.yield()
        XCTAssertFalse(voice.isLoadingVoice)
        XCTAssertFalse(voice.isSpeaking)
        XCTAssertNil(voice.speechError)
        XCTAssertNil(voice.retrySpeech())
    }

    func testLateReplyCannotEnterAnotherAttempt() async {
        var scene: ConversationScene!
        scene = ConversationScene(access: .init(send: { request in
            scene.interactor.begin(.guided, variant: .challenge)
            return try ConversationSession().guidedReply(for: request)
        }))
        scene.interactor.begin(.live, variant: .standard)
        let accepted = await scene.interactor.submit(scene.presenter.attempt.session.example)
        XCTAssertFalse(accepted)
        XCTAssertTrue(scene.presenter.attempt.session.turns.isEmpty)
        XCTAssertFalse(scene.presenter.busy)
        XCTAssertEqual(scene.presenter.attempt.session.variant, .challenge)
        scene = nil
    }
}
