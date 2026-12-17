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
        XCTAssertEqual(modules.last, .friend)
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
        XCTAssertEqual(HomeNextStep.resolve(loaded: true, hasProfile: true, hasError: false), .previewConversation)
        XCTAssertEqual(HomeNextStep.resolve(loaded: true, hasProfile: true, hasError: true), .previewConversation)
    }
}
