import Foundation

struct Block {
    let minX: Double, maxX: Double, minZ: Double, maxZ: Double
    init(_ x: Double, _ z: Double, _ w: Double, _ d: Double) {
        let r = 0.28
        minX = x - w / 2 - r; maxX = x + w / 2 + r
        minZ = z - d / 2 - r; maxZ = z + d / 2 + r
    }
    func contains(_ x: Double, _ z: Double) -> Bool {
        x > minX && x < maxX && z > minZ && z < maxZ
    }
}

struct Navigation {
    var x = 0.0, z = 6.5, yaw = 0.0, pitch = -0.04
    let speed = 2.2
    static let blocks: [Block] = {
        var b: [Block] = []
        for x in [-4.1, 4.1] {
            for z in [-4.0, 0.5] { b.append(Block(x, z, 2.6, 2.2)) }
        }
        for x in [-2.55, 2.55] { b.append(Block(x, -2.1, 1.4, 0.8)) }
        for x in [-2.0, 2.0] { b.append(Block(x, -8.2, 1.5, 1.5)) }
        for x in [-6.8, -3.4] {
            for z in [-8.0, -11.4] { b.append(Block(x, z, 0.14, 0.14)) }
        }
        b.append(Block(-5.1, -10.7, 1.4, 0.8))
        return b
    }()
    static func blocked(_ x: Double, _ z: Double) -> Bool {
        x < -7.5 || x > 7.5 || z < -12.6 || z > 7.0 || blocks.contains { $0.contains(x, z) }
    }
    mutating func move(forward: Double, strafe: Double, dt: Double) {
        guard dt > 0 else { return }
        let length = hypot(forward, strafe)
        guard length > 0 else { return }
        let f = forward / max(1, length), s = strafe / max(1, length)
        let dx = (-sin(yaw) * f + cos(yaw) * s) * speed * dt
        let dz = (-cos(yaw) * f - sin(yaw) * s) * speed * dt
        let count = max(1, Int(ceil(max(abs(dx), abs(dz)) / 0.08)))
        for _ in 0..<count {
            let nx = x + dx / Double(count), nz = z + dz / Double(count)
            if !Self.blocked(nx, z) { x = nx }
            if !Self.blocked(x, nz) { z = nz }
        }
    }
}

struct WalkLifecycle {
    var visible = false
    var sceneActive = false
    var ready = false
    var running: Bool { visible && sceneActive && ready }
}
struct WalkSnapshot: Codable, Equatable {
    let version: Int
    let x: Double, z: Double, yaw: Double, pitch: Double
    init(_ navigation: Navigation) {
        version = 1
        x = navigation.x; z = navigation.z
        yaw = navigation.yaw.truncatingRemainder(dividingBy: 2 * .pi)
        pitch = navigation.pitch
    }
    var navigation: Navigation? {
        guard version == 1, x.isFinite, z.isFinite, yaw.isFinite, pitch.isFinite,
              !Navigation.blocked(x, z), (-0.85...0.85).contains(pitch) else { return nil }
        var result = Navigation()
        result.x = x; result.z = z
        result.yaw = yaw.truncatingRemainder(dividingBy: 2 * .pi)
        result.pitch = pitch
        return result
    }
}

struct WalkFrameClock {
    private var last: TimeInterval?
    mutating func delta(_ timestamp: TimeInterval) -> TimeInterval? {
        defer { last = timestamp }
        guard let last = last else { return nil }
        return min(max(timestamp - last, 0), 0.05)
    }
    mutating func reset() { last = nil }
}
