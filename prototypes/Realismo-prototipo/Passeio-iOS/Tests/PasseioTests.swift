import XCTest
import SceneKit
@testable import PasseioIOS
final class PasseioTests: XCTestCase {
    func testNavigationDirectionAndDiagonalSpeed() {
        var forward = Navigation()
        forward.move(forward: 1, strafe: 0, dt: 1)
        XCTAssertEqual(forward.x, 0, accuracy: 0.001)
        XCTAssertEqual(forward.z, 4.3, accuracy: 0.001)
        var diagonal = Navigation()
        diagonal.move(forward: 1, strafe: 1, dt: 1)
        XCTAssertEqual(hypot(diagonal.x, diagonal.z - 6.5), 2.2, accuracy: 0.001)
    }
    func testBoundsAndObstaclePreventTunneling() {
        var edge = Navigation()
        edge.move(forward: 0, strafe: 1, dt: 10)
        XCTAssertLessThanOrEqual(edge.x, 7.5)
        var obstacle = Navigation()
        obstacle.x = 4.1
        obstacle.z = 3.0
        obstacle.move(forward: 1, strafe: 0, dt: 10)
        XCTAssertGreaterThan(obstacle.z, 1.6)
        XCTAssertFalse(Navigation.blocked(obstacle.x, obstacle.z))
    }
    func testBundledModelsAndScene() throws {
        let root = try XCTUnwrap(Bundle.main.resourceURL?.appendingPathComponent("assets"))
        let names = ["pachira_aquatica_01", "potted_plant_04", "shrub_03", "street_lamp_01", "outdoor_table_chair_set_01", "painted_wooden_bench"]
        for name in names {
            let url = root.appendingPathComponent(name).appendingPathComponent(name + ".usdz")
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), name)
            let model = try SCNScene(url: url, options: nil)
            XCTAssertFalse(model.rootNode.childNodes.isEmpty, name)
        }
        let scene = makeTerrace(root: root.path)
        XCTAssertGreaterThan(scene.rootNode.childNodes.count, 100)
        XCTAssertNotNil(scene.background.contents)
    }
}
final class PasseioLifecycleTests: XCTestCase {
    func testRunsOnlyWhenVisibleActiveAndReady() {
        var state = WalkLifecycle()
        XCTAssertFalse(state.running)
        state.visible = true; state.sceneActive = true
        XCTAssertFalse(state.running)
        state.ready = true
        XCTAssertTrue(state.running)
        state.sceneActive = false
        XCTAssertFalse(state.running)
        state.sceneActive = true
        XCTAssertTrue(state.running)
        state.visible = false
        XCTAssertFalse(state.running)
        state.visible = true; state.ready = false
        XCTAssertFalse(state.running)
    }
    func testSnapshotRoundTripAndYawNormalization() throws {
        var original = Navigation()
        original.x = 1; original.z = 5; original.yaw = 8 * .pi + 0.3; original.pitch = 0.4
        let encoded = try JSONEncoder().encode(WalkSnapshot(original))
        let saved = try JSONDecoder().decode(WalkSnapshot.self, from: encoded)
        let restored = try XCTUnwrap(saved.navigation)
        XCTAssertEqual(restored.x, 1, accuracy: 0.0001)
        XCTAssertEqual(restored.z, 5, accuracy: 0.0001)
        XCTAssertEqual(restored.yaw, 0.3, accuracy: 0.0001)
        XCTAssertEqual(restored.pitch, 0.4, accuracy: 0.0001)
    }
    func testSnapshotRejectsInvalidOrObstructedState() throws {
        let bad = [
            #"{"version":2,"x":0,"z":6.5,"yaw":0,"pitch":0}"#,
            #"{"version":1,"x":100,"z":6.5,"yaw":0,"pitch":0}"#,
            #"{"version":1,"x":-4.1,"z":0.5,"yaw":0,"pitch":0}"#,
            #"{"version":1,"x":0,"z":6.5,"yaw":0,"pitch":1}"#
        ]
        for json in bad {
            let snapshot = try JSONDecoder().decode(WalkSnapshot.self, from: Data(json.utf8))
            XCTAssertNil(snapshot.navigation)
        }
        var nonfinite = Navigation(); nonfinite.x = .infinity
        XCTAssertNil(WalkSnapshot(nonfinite).navigation)
        XCTAssertThrowsError(try JSONDecoder().decode(WalkSnapshot.self, from: Data("broken".utf8)))
    }
}
final class PasseioFrameClockTests: XCTestCase {
    func testResumeDoesNotApplyBackgroundTime() throws {
        var clock = WalkFrameClock()
        XCTAssertNil(clock.delta(10))
        XCTAssertEqual(try XCTUnwrap(clock.delta(10.02)), 0.02, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(clock.delta(11)), 0.05, accuracy: 0.0001)
        clock.reset()
        XCTAssertNil(clock.delta(500))
        XCTAssertEqual(try XCTUnwrap(clock.delta(500.016)), 0.016, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(clock.delta(499)), 0, accuracy: 0.0001)
    }
}
