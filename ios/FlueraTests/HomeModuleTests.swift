import UIKit
import SceneKit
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
    @MainActor
    func testSocialWorldBuildsRigAndRemovesPeers() {
        let world = SocialWorld()
        let root = world.scene.rootNode
        for name in ["social-left-arm", "social-right-arm", "social-left-leg", "social-right-leg"] {
            XCTAssertNotNil(root.childNode(withName: name, recursively: true))
        }
        world.move(.forward)
        XCTAssertEqual(world.currentMove.z, -SocialPosition.step, accuracy: 0.0001)
        let children: () -> [SCNNode] = { root.childNodes(passingTest: { node, _ in node.parent === root }) }
        let originalNodes = children()
        let originalIDs = Set(originalNodes.map(ObjectIdentifier.init))
        let peer = SocialPeer(id: UUID().uuidString, x: 1, z: -1, angle: 0)
        world.showPeers([peer])
        let added = children().filter { !originalIDs.contains(ObjectIdentifier($0)) }
        XCTAssertEqual(added.count, 1)
        let remoteArm = added.first?.childNode(withName: "social-left-arm", recursively: true)
        XCTAssertNotNil(remoteArm)
        world.showPeers([SocialPeer(id: peer.id, x: 2, z: -1, angle: 0)])
        if !UIAccessibility.isReduceMotionEnabled {
            XCTAssertNotNil(remoteArm?.action(forKey: "step"))
        }
        world.showPeers([])
        XCTAssertEqual(children().count, originalNodes.count)
    }

    @MainActor
    func testSignatureBloomAndSharedMotes() throws {
        let root = SocialWorld().scene.rootNode
        let bloom = try XCTUnwrap(root.childNode(withName: "fluera-bloom", recursively: true))
        XCTAssertNotNil(bloom.childNode(withName: "fluera-seed", recursively: true)?.geometry)
        let surfaces = bloom.childNodes.flatMap { $0.childNodes }.compactMap { $0.geometry }
        XCTAssertGreaterThanOrEqual(surfaces.count, 8)
        XCTAssertGreaterThan(surfaces.first?.sources(for: .vertex).first?.vectorCount ?? 0, 3)
        let motes = try XCTUnwrap(bloom.childNode(withName: "fluera-motes", recursively: true))
        XCTAssertEqual(motes.childNodes.count, 12)
        let shared = try XCTUnwrap(motes.childNodes.first?.geometry)
        XCTAssertTrue(motes.childNodes.allSatisfy { $0.geometry === shared })
        if UIAccessibility.isReduceMotionEnabled {
            XCTAssertNil(motes.action(forKey: "drift"))
        } else {
            XCTAssertNotNil(motes.action(forKey: "drift"))
        }
        XCTAssertNotNil(root.childNode(withName: "fluera-avatar-emblem", recursively: true)?.geometry)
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
