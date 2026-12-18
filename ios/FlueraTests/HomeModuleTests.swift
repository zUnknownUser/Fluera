import UIKit
import XCTest
@testable import Fluera

final class HomeModuleTests: XCTestCase {
    @MainActor
    func testCarouselShowsEveryModuleOnce() {
        let modules = ModuleCarousel.modules
        XCTAssertEqual(modules, HomeModule.allCases)
        XCTAssertEqual(Set(modules), Set(HomeModule.allCases))
        XCTAssertEqual(modules.count, HomeModule.allCases.count)
        XCTAssertEqual(modules.last, .social)
    }

    @MainActor
    func testEachModuleHasDistinctTitleAndBundledArtwork() {
        let modules = HomeModule.allCases
        XCTAssertEqual(Set(modules.map(\.title)).count, modules.count)
        for module in modules {
            XCTAssertGreaterThan(UIImage(resource: module.artwork).size.width, 0, module.title)
        }
    }

    @MainActor
    func testNextStepReflectsKnownProfileState() {
        XCTAssertEqual(HomeNextStep.resolve(loaded: false, hasProfile: false, hasError: false), .loading)
        XCTAssertEqual(HomeNextStep.resolve(loaded: false, hasProfile: false, hasError: true), .profileUnavailable)
        XCTAssertEqual(HomeNextStep.resolve(loaded: true, hasProfile: false, hasError: false), .createProfile)
        XCTAssertEqual(HomeNextStep.resolve(loaded: true, hasProfile: true, hasError: false), .startConversation)
        XCTAssertEqual(HomeNextStep.resolve(loaded: true, hasProfile: true, hasError: true), .startConversation)
    }
    func testSocialPositionMovesAndClampsToCourtyard() {
        var position = SocialPosition()
        position.move(.forward)
        XCTAssertEqual(position.z, -SocialPosition.step, accuracy: 0.0001)
        position.move(.backward)
        XCTAssertEqual(position.z, 0, accuracy: 0.0001)
        for _ in 0..<50 { position.move(.right); position.move(.forward) }
        XCTAssertEqual(position.x, SocialPosition.limit, accuracy: 0.0001)
        XCTAssertEqual(position.z, -SocialPosition.limit, accuracy: 0.0001)
        for _ in 0..<50 { position.move(.left); position.move(.backward) }
        XCTAssertEqual(position.x, -SocialPosition.limit, accuracy: 0.0001)
        XCTAssertEqual(position.z, SocialPosition.limit, accuracy: 0.0001)
    }


    func testSocialRetryIsBoundedAndBacksOff() {
        XCTAssertEqual(SocialRetry.delayNanoseconds(failures: 1, jitter: 1), 2_000_000_000)
        XCTAssertEqual(SocialRetry.delayNanoseconds(failures: 2, jitter: 1), 4_000_000_000)
        XCTAssertEqual(SocialRetry.delayNanoseconds(failures: 4, jitter: 1), 16_000_000_000)
        XCTAssertEqual(SocialRetry.delayNanoseconds(failures: 99, jitter: 1.2), 30_000_000_000)
        XCTAssertEqual(SocialRetry.delayNanoseconds(failures: 0, jitter: 0.8), 1_600_000_000)
    }
}
