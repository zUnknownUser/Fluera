import SwiftUI
import FirebaseAuth
import LiveKit
import SceneKit
import simd
import UIKit

enum SocialDirection {
    case forward, backward, left, right
}

struct SocialPosition: Equatable {
    private(set) var x: Float = 0
    private(set) var z: Float = 0
    static let limit: Float = 4.2
    static let step: Float = 0.6

    mutating func move(_ direction: SocialDirection) {
        switch direction {
        case .forward: z = max(-Self.limit, z - Self.step)
        case .backward: z = min(Self.limit, z + Self.step)
        case .left: x = max(-Self.limit, x - Self.step)
        case .right: x = min(Self.limit, x + Self.step)
        }
    }
}

struct SocialWorldView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var world = SocialWorld()
    @StateObject private var presence = SocialPresence()
    @StateObject private var voice = SocialVoice()

    var body: some View {
        ZStack {
            SceneView(scene: world.scene, pointOfView: world.camera)
                .ignoresSafeArea()
                .accessibilityLabel("Átrio em 3D com seu boneco")
            LinearGradient(colors: [.black.opacity(0.72), .clear, .clear, .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                header
                Spacer(minLength: 20)
                bottomControls
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task { await presence.run(world: world) }
        .onDisappear { presence.stop(world: world); voice.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { voice.stop() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 46, height: 46)
                    .background(.black.opacity(0.48), in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.28), lineWidth: 1))
            }
            .accessibilityLabel("Voltar")
            VStack(alignment: .leading, spacing: 3) {
                Text("MUNDO SOCIAL").font(.caption2.weight(.bold)).tracking(1.4)
                    .foregroundStyle(.white.opacity(0.78))
                Text("Praça Fluera").font(.system(.title2, design: .serif).weight(.semibold))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .buttonStyle(.plain)
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(presence.label)
                    .font(.caption2.weight(.bold)).tracking(1.2)
                    .foregroundStyle(Color(red: 0.89, green: 0.76, blue: 0.48))
                Text("Explore a pra\u{00e7}a")
                    .font(.system(.headline, design: .serif))
                Text(presence.detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                voiceControls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            controls
        }
        .foregroundStyle(.white)
    }

    private var voiceControls: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(voice.status).font(.caption2).foregroundStyle(.white.opacity(0.86))
            HStack(spacing: 6) {
                Button {
                    Task {
                        if voice.connected { await voice.toggleMicrophone() }
                        else { await voice.join() }
                    }
                } label: {
                    Label(voice.connected ? (voice.micOn ? "Silenciar" : "Ativar mic") : "Entrar na voz",
                          systemImage: voice.micOn ? "mic.fill" : "mic.slash.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(.black.opacity(0.48), in: Capsule())
                }
                .disabled(voice.busy)
                if voice.connected {
                    Button("Sair") { voice.stop() }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(.black.opacity(0.48), in: Capsule())
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var controls: some View {
        VStack(spacing: 4) {
            directionButton(.forward, symbol: "arrow.up", label: "Caminhar para frente")
            HStack(spacing: 4) {
                directionButton(.left, symbol: "arrow.left", label: "Caminhar para a esquerda")
                Button { world.reset(); presence.queueMove(world.currentMove) } label: { controlIcon("arrow.counterclockwise", primary: false) }
                    .accessibilityLabel("Voltar ao in\u{00ed}cio")
                directionButton(.right, symbol: "arrow.right", label: "Caminhar para a direita")
            }
            directionButton(.backward, symbol: "arrow.down", label: "Caminhar para tr\u{00e1}s")
        }
        .buttonStyle(.plain)
    }

    private func directionButton(_ direction: SocialDirection, symbol: String, label: String) -> some View {
        Button { world.move(direction); presence.queueMove(world.currentMove) } label: { controlIcon(symbol, primary: true) }
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel(label)
            .accessibilityHint("Mantenha pressionado para caminhar.")
    }

    private func controlIcon(_ symbol: String, primary: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 48, height: 48)
            .background(primary ? Color(red: 0.12, green: 0.32, blue: 0.28).opacity(0.94) : .black.opacity(0.52), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
            .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
    }
}

@MainActor
final class SocialWorld: ObservableObject {
    let scene = SCNScene()
    let camera = SCNNode()
    private let focus = SCNNode()
    private let avatar = SCNNode()
    private let leftLeg = SCNNode()
    private let rightLeg = SCNNode()
    private let leftArm = SCNNode()
    private let rightArm = SCNNode()
    private var position = SocialPosition()

    private var currentAngle: Float = 0
    private var remoteNodes: [String: SCNNode] = [:]
    var currentMove: SocialMove { SocialMove(x: position.x, z: position.z, angle: currentAngle) }
    func showPeers(_ peers: [SocialPeer]) {
        let ids = Set(peers.map(\.id))
        for id in remoteNodes.keys.filter({ !ids.contains($0) }) {
            remoteNodes.removeValue(forKey: id)?.removeFromParentNode()
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = UIAccessibility.isReduceMotionEnabled ? 0 : 0.18
        for peer in peers {
            let node: SCNNode
            if let existing = remoteNodes[peer.id] {
                node = existing
            } else {
                node = avatar.clone()
                node.removeAllActions()
                node.enumerateChildNodes { child, _ in child.removeAllActions() }
                node.childNode(withName: "social-left-leg", recursively: true)?.eulerAngles = SCNVector3Zero
                node.childNode(withName: "social-right-leg", recursively: true)?.eulerAngles = SCNVector3Zero
                node.childNode(withName: "social-left-arm", recursively: true)?.eulerAngles = SCNVector3Zero
                node.childNode(withName: "social-right-arm", recursively: true)?.eulerAngles = SCNVector3Zero
                node.position = SCNVector3(peer.x, 0, peer.z)
                node.eulerAngles = SCNVector3(0, peer.angle, 0)
                let ring = SCNTorus(ringRadius: 0.38, pipeRadius: 0.025)
                let material = SCNMaterial()
                material.diffuse.contents = gold
                ring.materials = [material]
                let halo = SCNNode(geometry: ring)
                halo.position = SCNVector3(0, 0.03, 0)
                node.addChildNode(halo)
                remoteNodes[peer.id] = node
                scene.rootNode.addChildNode(node)
            }
            let dx = node.position.x - peer.x
            let dz = node.position.z - peer.z
            if dx * dx + dz * dz > 0.0004 && !UIAccessibility.isReduceMotionEnabled {
                for (name, angle) in [("social-left-leg", 0.3), ("social-right-leg", -0.3), ("social-left-arm", -0.22), ("social-right-arm", 0.22)] {
                    node.childNode(withName: name, recursively: true)?.runAction(
                        .sequence([.rotateTo(x: angle, y: 0, z: 0, duration: 0.09),
                                   .rotateTo(x: 0, y: 0, z: 0, duration: 0.09)]), forKey: "step")
                }
            }
            node.position = SCNVector3(peer.x, 0, peer.z)
            node.eulerAngles = SCNVector3(0, peer.angle, 0)
        }
        SCNTransaction.commit()
    }
    private let ivory = UIColor(red: 0.89, green: 0.85, blue: 0.77, alpha: 1)
    private let cream = UIColor(red: 0.95, green: 0.92, blue: 0.86, alpha: 1)
    private let gold = UIColor(red: 0.68, green: 0.52, blue: 0.30, alpha: 1)
    private let teal = UIColor(red: 0.10, green: 0.40, blue: 0.42, alpha: 1)
    private let deepGreen = UIColor(red: 0.10, green: 0.30, blue: 0.24, alpha: 1)

    init() {
        scene.background.contents = UIColor(red: 0.58, green: 0.76, blue: 0.85, alpha: 1)
        buildFloor()
        buildArcades()
        buildDome()
        buildFountain()
        buildGarden()
        buildDetails()
        buildAtriumPlanting()
        buildGardenBackdrop()
        buildFountainWater()
        buildSignatureGarden()
        buildHangingGarden()
        buildAvatar()
        buildAvatarDetails()
        buildLights()
        let lens = SCNCamera()
        lens.fieldOfView = 62
        lens.zNear = 0.1
        lens.zFar = 80
        camera.camera = lens
        scene.rootNode.addChildNode(focus)
        scene.rootNode.addChildNode(camera)
        let look = SCNLookAtConstraint(target: focus)
        look.isGimbalLockEnabled = true
        camera.constraints = [look]
        placeNodes(angle: 0, animated: false)
    }

    func move(_ direction: SocialDirection) {
        let previous = position
        position.move(direction)
        let angle: Float
        switch direction {
        case .forward: angle = 0
        case .backward: angle = .pi
        case .left: angle = .pi / 2
        case .right: angle = -.pi / 2
        }
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        placeNodes(angle: angle, animated: !reduceMotion)
        if position != previous && !reduceMotion {
            leftLeg.runAction(.sequence([.rotateTo(x: 0.3, y: 0, z: 0, duration: 0.09), .rotateTo(x: 0, y: 0, z: 0, duration: 0.09)]), forKey: "step")
            rightLeg.runAction(.sequence([.rotateTo(x: -0.3, y: 0, z: 0, duration: 0.09), .rotateTo(x: 0, y: 0, z: 0, duration: 0.09)]), forKey: "step")
            leftArm.runAction(.sequence([.rotateTo(x: -0.22, y: 0, z: 0, duration: 0.09), .rotateTo(x: 0, y: 0, z: 0, duration: 0.09)]), forKey: "step")
            rightArm.runAction(.sequence([.rotateTo(x: 0.22, y: 0, z: 0, duration: 0.09), .rotateTo(x: 0, y: 0, z: 0, duration: 0.09)]), forKey: "step")
        }
    }
    func reset() {
        position = SocialPosition()
        placeNodes(angle: 0, animated: !UIAccessibility.isReduceMotionEnabled)
    }
    private func placeNodes(angle: Float, animated: Bool) {
        currentAngle = angle
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.18 : 0
        avatar.position = SCNVector3(position.x, 0, position.z)
        avatar.eulerAngles = SCNVector3(0, angle, 0)
        camera.position = SCNVector3(position.x, 3.0, position.z + 5.8)
        focus.position = SCNVector3(position.x, 2.2, position.z - 2.2)
        SCNTransaction.commit()
    }

    @discardableResult
    private func add(_ geometry: SCNGeometry, at p: SCNVector3, color: UIColor, parent: SCNNode? = nil, roughness: CGFloat = 0.75, metalness: CGFloat = 0) -> SCNNode {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = roughness
        material.metalness.contents = metalness
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position = p
        (parent ?? scene.rootNode).addChildNode(node)
        return node
    }
    private func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, at p: SCNVector3, color: UIColor, parent: SCNNode? = nil) {
        add(SCNBox(width: w, height: h, length: d, chamferRadius: 0.025), at: p, color: color, parent: parent)
    }
    private func beam(_ a: SIMD3<Float>, _ b: SIMD3<Float>, radius: CGFloat, color: UIColor) {
        let delta = b - a
        let length = simd_length(delta)
        guard length > 0.001 else { return }
        let node = add(SCNCylinder(radius: radius, height: CGFloat(length)), at: SCNVector3Zero, color: color)
        node.simdPosition = (a + b) / 2
        node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: simd_normalize(delta))
    }
    @discardableResult
    private func sphere(_ r: CGFloat, at p: SCNVector3, color: UIColor, parent: SCNNode? = nil) -> SCNNode {
        let shape = SCNSphere(radius: r)
        shape.segmentCount = 20
        return add(shape, at: p, color: color, parent: parent)
    }

    private func buildFloor() {
        let grout = UIColor(red: 0.68, green: 0.64, blue: 0.57, alpha: 1)
        box(22, 0.18, 30, at: SCNVector3(0, -0.13, -2), color: grout)
        let pale = UIColor(red: 0.90, green: 0.86, blue: 0.79, alpha: 1)
        let warm = UIColor(red: 0.83, green: 0.79, blue: 0.71, alpha: 1)
        for x in -5...5 {
            for z in -7...7 {
                box(1.97, 0.05, 1.97, at: SCNVector3(Float(x * 2), -0.025, Float(z * 2)), color: (x + z).isMultiple(of: 2) ? pale : warm)
            }
        }
        for x in [-4.4, 4.4] as [Float] {
            box(0.06, 0.035, 22, at: SCNVector3(x, 0.015, -2), color: gold)
        }
        let medallion = add(SCNTorus(ringRadius: 2.3, pipeRadius: 0.045), at: SCNVector3(0, 0.04, -1), color: gold, metalness: 0.35)
        medallion.opacity = 0.9
        add(SCNTorus(ringRadius: 2.0, pipeRadius: 0.025), at: SCNVector3(0, 0.045, -1), color: teal)
    }

    private func column(x: Float, z: Float) {
        box(0.72, 0.16, 0.72, at: SCNVector3(x, 0.08, z), color: ivory)
        box(0.55, 0.14, 0.55, at: SCNVector3(x, 0.23, z), color: gold)
        add(SCNCylinder(radius: 0.22, height: 2.9), at: SCNVector3(x, 1.74, z), color: cream)
        add(SCNCylinder(radius: 0.28, height: 0.12), at: SCNVector3(x, 3.22, z), color: gold, metalness: 0.2)
        box(0.65, 0.20, 0.65, at: SCNVector3(x, 3.38, z), color: ivory)
    }
    private func arch(fixed: Float, center: Float, side: Bool, radius: Float = 1.5) {
        func point(_ t: Float, _ r: Float) -> SIMD3<Float> {
            let horizontal = center + cos(t) * r
            let height = 3.42 + sin(t) * r
            return side ? SIMD3<Float>(fixed, height, horizontal) : SIMD3<Float>(horizontal, height, fixed)
        }
        for i in 0..<20 {
            let a = Float.pi * Float(i) / 20
            let b = Float.pi * Float(i + 1) / 20
            beam(point(a, radius), point(b, radius), radius: 0.16, color: ivory)
            beam(point(a, radius - 0.17), point(b, radius - 0.17), radius: 0.025, color: gold)
        }
    }
    private func buildArcades() {
        let stations: [Float] = [-8, -5, -2, 1, 4, 7]
        for x in [-5.2, 5.2] as [Float] {
            for z in stations { column(x: x, z: z) }
            for i in 0..<(stations.count - 1) {
                arch(fixed: x, center: (stations[i] + stations[i + 1]) / 2, side: true)
            }
            box(0.45, 0.25, 16.2, at: SCNVector3(x, 5.02, -0.5), color: cream)
            box(0.55, 0.10, 16.2, at: SCNVector3(x, 5.22, -0.5), color: gold)
        }
        let back: [Float] = [-4.5, -1.5, 1.5, 4.5]
        for x in back { column(x: x, z: -8.5) }
        for i in 0..<(back.count - 1) {
            arch(fixed: -8.5, center: (back[i] + back[i + 1]) / 2, side: false)
        }
        box(9.6, 0.25, 0.45, at: SCNVector3(0, 5.02, -8.5), color: cream)
    }

    private func buildDome() {
        let centerZ: Float = -2.0
        let rings: [(CGFloat, Float)] = [(4.6, 5.25), (3.4, 5.65), (2.2, 6.0), (1.0, 6.25)]
        for (radius, y) in rings {
            add(SCNTorus(ringRadius: radius, pipeRadius: 0.045), at: SCNVector3(0, y, centerZ), color: gold, metalness: 0.35)
        }
        for i in 0..<20 {
            let angle = Float(i) * 2 * .pi / 20
            func p(_ r: Float, _ y: Float) -> SIMD3<Float> {
                SIMD3<Float>(cos(angle) * r, y, centerZ + sin(angle) * r)
            }
            beam(p(0, 6.4), p(1.0, 6.25), radius: 0.035, color: ivory)
            beam(p(1.0, 6.25), p(2.2, 6.0), radius: 0.035, color: ivory)
            beam(p(2.2, 6.0), p(3.4, 5.65), radius: 0.035, color: ivory)
            beam(p(3.4, 5.65), p(4.6, 5.25), radius: 0.035, color: ivory)
        }
        add(SCNTorus(ringRadius: 1.1, pipeRadius: 0.07), at: SCNVector3(0, 4.65, centerZ), color: gold, metalness: 0.5)
        beam(SIMD3<Float>(0, 6.3, centerZ), SIMD3<Float>(0, 4.65, centerZ), radius: 0.025, color: gold)
        for i in 0..<12 {
            let angle = Float(i) * 2 * .pi / 12
            let x = cos(angle) * 1.1
            let z = centerZ + sin(angle) * 1.1
            beam(SIMD3<Float>(0, 5.05, centerZ), SIMD3<Float>(x, 4.65, z), radius: 0.018, color: gold)
            let bulb = sphere(0.065, at: SCNVector3(x, 4.58, z), color: cream)
            bulb.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.5, green: 0.35, blue: 0.16, alpha: 1)
        }
    }

    private func buildFountain() {
        let z: Float = -6.5
        add(SCNCylinder(radius: 1.68, height: 0.26), at: SCNVector3(0, 0.13, z), color: ivory)
        add(SCNCylinder(radius: 1.50, height: 0.12), at: SCNVector3(0, 0.31, z), color: gold, metalness: 0.25)
        let water = UIColor(red: 0.17, green: 0.56, blue: 0.60, alpha: 1)
        add(SCNCylinder(radius: 1.42, height: 0.045), at: SCNVector3(0, 0.40, z), color: water, roughness: 0.14, metalness: 0.25)
        add(SCNTorus(ringRadius: 1.44, pipeRadius: 0.08), at: SCNVector3(0, 0.42, z), color: cream)
        add(SCNCylinder(radius: 0.20, height: 1.15), at: SCNVector3(0, 0.94, z), color: ivory)
        add(SCNCylinder(radius: 0.65, height: 0.12), at: SCNVector3(0, 1.48, z), color: cream)
        add(SCNTorus(ringRadius: 0.62, pipeRadius: 0.06), at: SCNVector3(0, 1.56, z), color: gold, metalness: 0.3)
        add(SCNCylinder(radius: 0.53, height: 0.035), at: SCNVector3(0, 1.57, z), color: water, roughness: 0.12)
        sphere(0.14, at: SCNVector3(0, 1.78, z), color: gold)
    }

    private func tree(x: Float, z: Float) {
        let bark = UIColor(red: 0.37, green: 0.29, blue: 0.21, alpha: 1)
        add(SCNCylinder(radius: 0.20, height: 2.65), at: SCNVector3(x, 1.33, z), color: bark)
        beam(SIMD3<Float>(x, 1.9, z), SIMD3<Float>(x - 0.65, 2.85, z), radius: 0.11, color: bark)
        beam(SIMD3<Float>(x, 2.1, z), SIMD3<Float>(x + 0.65, 3.0, z), radius: 0.10, color: bark)
        let olive = UIColor(red: 0.20, green: 0.38, blue: 0.27, alpha: 1)
        let sage = UIColor(red: 0.31, green: 0.46, blue: 0.31, alpha: 1)
        let dark = UIColor(red: 0.12, green: 0.30, blue: 0.23, alpha: 1)
        sphere(0.9, at: SCNVector3(x, 3.35, z), color: olive)
        sphere(0.72, at: SCNVector3(x - 0.70, 3.05, z + 0.20), color: dark)
        sphere(0.75, at: SCNVector3(x + 0.68, 3.2, z - 0.12), color: sage)
        sphere(0.60, at: SCNVector3(x - 0.20, 3.9, z - 0.12), color: sage)
        sphere(0.55, at: SCNVector3(x + 0.15, 3.35, z + 0.60), color: dark)
    }
    private func planter(x: Float, z: Float) {
        box(1.05, 0.47, 1.05, at: SCNVector3(x, 0.24, z), color: ivory)
        box(1.16, 0.10, 1.16, at: SCNVector3(x, 0.50, z), color: gold)
        let leaf = UIColor(red: 0.20, green: 0.42, blue: 0.29, alpha: 1)
        for i in 0..<7 {
            let a = Float(i) * 2 * .pi / 7
            let px = x + cos(a) * 0.34
            let pz = z + sin(a) * 0.34
            let clump = sphere(0.36, at: SCNVector3(px, 0.77, pz), color: leaf)
            clump.scale = SCNVector3(0.8, 1.3, 0.8)
        }
        let flower = UIColor(red: 0.73, green: 0.36, blue: 0.43, alpha: 1)
        for i in 0..<5 {
            let a = Float(i) * 2 * .pi / 5
            sphere(0.085, at: SCNVector3(x + cos(a) * 0.34, 1.13, z + sin(a) * 0.34), color: flower)
        }
    }
    private func buildGarden() {
        for x in [-7.2, 7.2] as [Float] {
            for z in [-6.0, 0.0, 6.0] as [Float] { tree(x: x, z: z) }
        }
        for x in [-4.75, 4.75] as [Float] {
            for z in [-5.2, 0.8, 5.2] as [Float] { planter(x: x, z: z) }
        }
        for x in [-5.2, 5.2] as [Float] {
            for z in [-5.0, 1.0, 7.0] as [Float] {
                for i in 0..<5 {
                    let dx = Float(i % 2) * 0.24 - 0.12
                    let y = 3.9 - Float(i) * 0.28
                    sphere(0.19, at: SCNVector3(x + dx, y, z), color: deepGreen)
                }
            }
        }
    }

    private func buildDetails() {
        let glazing = UIColor(red: 0.66, green: 0.79, blue: 0.76, alpha: 1)
        let glassShade = UIColor(red: 0.48, green: 0.66, blue: 0.64, alpha: 1)
        let foliage = [UIColor(red: 0.15, green: 0.35, blue: 0.27, alpha: 1), UIColor(red: 0.27, green: 0.49, blue: 0.34, alpha: 1), UIColor(red: 0.39, green: 0.57, blue: 0.39, alpha: 1)]
        let blossom = UIColor(red: 0.91, green: 0.64, blue: 0.62, alpha: 1)
        // A second glazed arcade gives the end of the hall depth.
        box(12, 5.4, 0.25, at: SCNVector3(0, 2.7, -11.2), color: ivory)
        for x in [-4.5, -1.5, 1.5, 4.5] as [Float] {
            box(2.55, 3.5, 0.10, at: SCNVector3(x, 2.45, -11.03), color: glazing)
            box(2.55, 0.08, 0.12, at: SCNVector3(x, 0.72, -10.96), color: gold)
            box(2.55, 0.08, 0.12, at: SCNVector3(x, 4.18, -10.96), color: gold)
            for dx in [-1.25, 0, 1.25] as [Float] {
                box(0.07, 3.5, 0.12, at: SCNVector3(x + dx, 2.45, -10.96), color: cream)
            }
            box(2.55, 0.06, 0.12, at: SCNVector3(x, 2.55, -10.96), color: cream)
            box(2.5, 0.12, 0.18, at: SCNVector3(x, 0.56, -10.82), color: glassShade)
        }
        // The delicate balustrade sits behind the fountain, not on the walking path.
        box(10.5, 0.12, 0.20, at: SCNVector3(0, 0.97, -9.65), color: ivory)
        box(10.5, 0.07, 0.22, at: SCNVector3(0, 1.06, -9.65), color: gold)
        for i in -12...12 {
            let x = Float(i) * 0.42
            add(SCNCylinder(radius: 0.055, height: 0.85), at: SCNVector3(x, 0.49, -9.65), color: cream)
        }
        // Layered leaves and blossoms break up the clipped topiary.
        for x in [-4.75, 4.75] as [Float] {
            for z in [-5.2, 0.8, 5.2] as [Float] {
                for i in 0..<16 {
                    let a = Float(i) * 2 * .pi / 16
                    let r: Float = i.isMultiple(of: 2) ? 0.38 : 0.24
                    let leaf = sphere(0.25, at: SCNVector3(x + cos(a) * r, 1.13 + Float(i % 3) * 0.06, z + sin(a) * r), color: foliage[i % 3])
                    leaf.scale = SCNVector3(0.42, 1.55, 0.22)
                    leaf.eulerAngles = SCNVector3(0, -a, 0.65)
                }
                for i in 0..<7 {
                    let a = Float(i) * 2 * .pi / 7
                    let px = x + cos(a) * 0.38
                    let pz = z + sin(a) * 0.38
                    sphere(0.085, at: SCNVector3(px, 1.42, pz), color: blossom)
                    sphere(0.035, at: SCNVector3(px, 1.49, pz), color: gold)
                }
            }
        }
        // Two little garden benches invite a pause by the fountain.
        for x in [-3.85, 3.85] as [Float] {
            let edge: Float = x < 0 ? -0.43 : 0.43
            box(0.85, 0.12, 1.5, at: SCNVector3(x, 0.58, -3), color: ivory)
            box(0.09, 0.65, 1.5, at: SCNVector3(x + edge, 0.92, -3), color: cream)
            box(0.08, 0.06, 1.55, at: SCNVector3(x + edge, 1.27, -3), color: gold)
            for z in [-3.55, -2.45] as [Float] {
                box(0.10, 0.55, 0.14, at: SCNVector3(x - edge * 0.7, 0.28, z), color: gold)
                box(0.10, 0.55, 0.14, at: SCNVector3(x + edge * 0.7, 0.28, z), color: gold)
            }
        }
    }

    // Decorative planting stays beyond the walkable area.
    private func buildAtriumPlanting() {
        let leaves = [
            UIColor(red: 0.09, green: 0.31, blue: 0.23, alpha: 1),
            UIColor(red: 0.19, green: 0.43, blue: 0.29, alpha: 1),
            UIColor(red: 0.31, green: 0.52, blue: 0.36, alpha: 1)
        ]
        let blossom = UIColor(red: 0.91, green: 0.62, blue: 0.57, alpha: 1)
        let palePetal = UIColor(red: 0.98, green: 0.83, blue: 0.71, alpha: 1)
        for x in [-2.8, 2.8] as [Float] {
            let z: Float = -8.9
            add(SCNCylinder(radius: 0.48, height: 0.12), at: SCNVector3(x, 0.08, z), color: ivory)
            add(SCNCone(topRadius: 0.44, bottomRadius: 0.28, height: 0.65), at: SCNVector3(x, 0.46, z), color: cream)
            add(SCNTorus(ringRadius: 0.43, pipeRadius: 0.035), at: SCNVector3(x, 0.76, z), color: gold, metalness: 0.35)
            for i in 0..<12 {
                let a = Float(i) * 2 * .pi / 12
                let r: Float = i.isMultiple(of: 2) ? 0.42 : 0.28
                let tip = SIMD3<Float>(x + cos(a) * r, 1.55 + Float(i % 3) * 0.12, z + sin(a) * r)
                beam(SIMD3<Float>(x, 0.80, z), tip, radius: 0.018, color: deepGreen)
                let leaf = sphere(0.28, at: SCNVector3(tip.x, tip.y, tip.z), color: leaves[i % leaves.count])
                leaf.scale = SCNVector3(0.45, 1.45, 0.22)
                leaf.eulerAngles = SCNVector3(0, -a, 0.55)
            }
            for i in 0..<7 {
                let a = Float(i) * 2 * .pi / 7
                let p = SCNVector3(x + cos(a) * 0.38, 1.45 + Float(i % 2) * 0.17, z + sin(a) * 0.38)
                sphere(0.075, at: p, color: i.isMultiple(of: 2) ? blossom : palePetal)
                sphere(0.025, at: SCNVector3(p.x, p.y + 0.06, p.z), color: gold)
            }
        }
        // Hanging planters soften the glass arcade without blocking the route.
        for x in [-1.5, 1.5] as [Float] {
            let z: Float = -10.65
            beam(SIMD3<Float>(x, 4.55, z), SIMD3<Float>(x, 3.82, z), radius: 0.014, color: gold)
            add(SCNCone(topRadius: 0.30, bottomRadius: 0.16, height: 0.28), at: SCNVector3(x, 3.70, z), color: ivory)
            add(SCNTorus(ringRadius: 0.29, pipeRadius: 0.022), at: SCNVector3(x, 3.84, z), color: gold)
            for i in 0..<12 {
                let a = Float(i) * 2 * .pi / 12
                let y = 3.75 - Float(i % 4) * 0.16
                let leaf = sphere(0.17, at: SCNVector3(x + cos(a) * 0.29, y, z + sin(a) * 0.14), color: leaves[i % leaves.count])
                leaf.scale = SCNVector3(0.45, 1.7, 0.3)
                leaf.eulerAngles = SCNVector3(0, 0, cos(a) * 0.55)
            }
            for i in 0..<5 {
                let dx = Float(i - 2) * 0.11
                sphere(0.055, at: SCNVector3(x + dx, 3.48 - Float(i % 2) * 0.12, z + 0.12), color: blossom)
            }
        }
    }

    // A small, bounded set of water details gives the fountain life.
    private func buildFountainWater() {
        let z: Float = -6.5
        let spray = UIColor(red: 0.57, green: 0.88, blue: 0.87, alpha: 1)
        func point(_ angle: Float, _ t: Float) -> SIMD3<Float> {
            let r = 0.16 + 0.92 * t
            return SIMD3<Float>(cos(angle) * r, 1.78 + 0.58 * sin(.pi * t) - 1.30 * t, z + sin(angle) * r)
        }
        for i in 0..<6 {
            let a = Float(i) * 2 * .pi / 6
            for j in 0..<8 {
                beam(point(a, Float(j) / 8), point(a, Float(j + 1) / 8), radius: 0.012, color: spray)
            }
            let drop = sphere(0.035, at: SCNVector3(point(a, 0.45)), color: cream)
            if !UIAccessibility.isReduceMotionEnabled {
                let travel = SCNAction.customAction(duration: 1.8) { node, elapsed in
                    let t = Float(elapsed / 1.8)
                    let r = 0.16 + 0.92 * t
                    node.simdPosition = SIMD3<Float>(cos(a) * r, 1.78 + 0.58 * sin(.pi * t) - 1.30 * t, z + sin(a) * r)
                }
                drop.runAction(.repeatForever(travel))
            }
        }
        for i in 0..<2 {
            let ripple = add(SCNTorus(ringRadius: 0.32, pipeRadius: 0.012), at: SCNVector3(0, 0.435 + Float(i) * 0.002, z), color: spray)
            if !UIAccessibility.isReduceMotionEnabled {
                ripple.scale = SCNVector3(0.5, 1, 0.5)
                ripple.opacity = 0.7
                let expand = SCNAction.customAction(duration: 3.2) { node, elapsed in
                    let phase = (Float(elapsed / 3.2) + Float(i) * 0.5).truncatingRemainder(dividingBy: 1)
                    let scale = 0.5 + phase * 2.8
                    node.scale = SCNVector3(scale, 1, scale)
                    node.opacity = CGFloat((1 - phase) * 0.65)
                }
                ripple.runAction(.repeatForever(expand))
            }
        }
    }

    private func buildGardenBackdrop() {
        let fern = UIColor(red: 0.12, green: 0.36, blue: 0.26, alpha: 1)
        let sage = UIColor(red: 0.29, green: 0.49, blue: 0.32, alpha: 1)
        let bloom = UIColor(red: 0.91, green: 0.66, blue: 0.58, alpha: 1)
        for side in [-1.0, 1.0] as [Float] {
            // Beds and garlands sit behind the rail rather than on the path.
            box(2.5, 0.28, 0.55, at: SCNVector3(side * 2.3, 0.52, -10.10), color: ivory)
            box(2.58, 0.07, 0.60, at: SCNVector3(side * 2.3, 0.68, -10.10), color: gold)
            for i in 0..<11 {
                let x = side * (1.15 + Float(i) * 0.22)
                let y = 0.98 + Float(i % 3) * 0.13
                let leaf = sphere(0.30, at: SCNVector3(x, y, -10.10), color: i.isMultiple(of: 2) ? fern : sage)
                leaf.scale = SCNVector3(0.78, 1.45, 0.58)
                leaf.eulerAngles = SCNVector3(0, 0, side * (i.isMultiple(of: 2) ? 0.35 : -0.28))
                if i.isMultiple(of: 3) {
                    sphere(0.08, at: SCNVector3(x, y + 0.28, -9.92), color: bloom)
                }
            }
            for i in 0..<15 {
                let t = Float(i) / 14
                let x = side * (1.55 + 1.6 * t)
                let y = 3.95 - 0.70 * t - 0.25 * sin(.pi * t)
                let leaf = sphere(0.20, at: SCNVector3(x, y, -10.72), color: i.isMultiple(of: 2) ? sage : fern)
                leaf.scale = SCNVector3(1.25, 0.55, 0.38)
                leaf.eulerAngles = SCNVector3(0, 0, side * (i.isMultiple(of: 2) ? 0.42 : -0.32))
                if i.isMultiple(of: 4) {
                    sphere(0.07, at: SCNVector3(x, y - 0.13, -10.55), color: bloom)
                }
            }
        }
    }

    private func buildAvatar() {
        scene.rootNode.addChildNode(avatar)
        let jacket = UIColor(red: 0.12, green: 0.32, blue: 0.40, alpha: 1)
        let trousers = UIColor(red: 0.11, green: 0.16, blue: 0.22, alpha: 1)
        let skin = UIColor(red: 0.77, green: 0.55, blue: 0.40, alpha: 1)
        let hair = UIColor(red: 0.16, green: 0.12, blue: 0.10, alpha: 1)
        leftLeg.name = "social-left-leg"
        rightLeg.name = "social-right-leg"
        leftLeg.position = SCNVector3(-0.14, 0.74, 0)
        rightLeg.position = SCNVector3(0.14, 0.74, 0)
        avatar.addChildNode(leftLeg)
        avatar.addChildNode(rightLeg)
        for leg in [leftLeg, rightLeg] {
            add(SCNCapsule(capRadius: 0.105, height: 0.58), at: SCNVector3(0, -0.29, 0), color: trousers, parent: leg)
            box(0.20, 0.12, 0.32, at: SCNVector3(0, -0.66, -0.05), color: hair, parent: leg)
            box(0.20, 0.035, 0.33, at: SCNVector3(0, -0.72, -0.05), color: cream, parent: leg)
        }
        add(SCNCapsule(capRadius: 0.27, height: 0.77), at: SCNVector3(0, 1.11, 0), color: jacket, parent: avatar)
        box(0.53, 0.10, 0.42, at: SCNVector3(0, 0.84, 0), color: gold, parent: avatar)
        leftArm.name = "social-left-arm"
        rightArm.name = "social-right-arm"
        leftArm.position = SCNVector3(-0.34, 1.34, 0)
        rightArm.position = SCNVector3(0.34, 1.34, 0)
        avatar.addChildNode(leftArm)
        avatar.addChildNode(rightArm)
        for arm in [leftArm, rightArm] {
            add(SCNCapsule(capRadius: 0.09, height: 0.52), at: SCNVector3(0, -0.26, 0), color: jacket, parent: arm)
            add(SCNCylinder(radius: 0.094, height: 0.06), at: SCNVector3(0, -0.46, 0), color: cream, parent: arm)
            sphere(0.09, at: SCNVector3(0, -0.54, 0), color: skin, parent: arm)
        }
        add(SCNCylinder(radius: 0.10, height: 0.15), at: SCNVector3(0, 1.54, 0), color: skin, parent: avatar)
        sphere(0.24, at: SCNVector3(0, 1.76, 0), color: skin, parent: avatar)
        let cap = sphere(0.245, at: SCNVector3(0, 1.84, 0.035), color: hair, parent: avatar)
        cap.scale = SCNVector3(1, 0.62, 1)
        add(SCNTorus(ringRadius: 0.13, pipeRadius: 0.035), at: SCNVector3(0, 1.48, 0), color: cream, parent: avatar)
        box(0.29, 0.07, 0.05, at: SCNVector3(0, 1.40, 0.25), color: gold, parent: avatar)
        box(0.035, 0.38, 0.035, at: SCNVector3(0, 1.15, 0.27), color: cream, parent: avatar)
    }
    // A sculpted leaf surface, shared by the landmark and its inlaid floor motif.
    private func signatureLeaf(length: Float, width: Float, curve: Float, color: UIColor) -> SCNGeometry {
        let rows = 16
        let columns = 6
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var indices: [Int32] = []
        for row in 0...rows {
            let t = Float(row) / Float(rows)
            let wave = max(0.001, sin(.pi * t))
            for column in 0...columns {
                let s = Float(column) / Float(columns) * 2 - 1
                vertices.append(SCNVector3(s * width * wave, t * length, curve * wave * (1 - s * s)))
                let ds = SIMD3<Float>(width * wave, 0, -2 * curve * wave * s)
                let dt = SIMD3<Float>(s * width * .pi * cos(.pi * t), length, curve * .pi * cos(.pi * t) * (1 - s * s))
                let n = simd_normalize(simd_cross(ds, dt))
                normals.append(SCNVector3(n.x, n.y, n.z))
            }
        }
        for row in 0..<rows {
            for column in 0..<columns {
                let a = Int32(row * (columns + 1) + column)
                let b = a + Int32(columns + 1)
                indices.append(contentsOf: [a, a + 1, b, a + 1, b + 1, b])
            }
        }
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.roughness.contents = 0.38
        material.metalness.contents = 0.18
        material.isDoubleSided = true
        geometry.materials = [material]
        return geometry
    }

    private func buildSignatureGarden() {
        // The fountain becomes a distinctive meeting-place: a bloom cradling a luminous seed.
        let landmark = SCNNode()
        landmark.name = "fluera-bloom"
        landmark.position = SCNVector3(0, 1.78, -6.5)
        landmark.scale = SCNVector3(1.75, 1.75, 1.75)
        scene.rootNode.addChildNode(landmark)
        let pale = signatureLeaf(length: 1.15, width: 0.31, curve: 0.13, color: UIColor(red: 0.93, green: 0.82, blue: 0.60, alpha: 1))
        let jade = signatureLeaf(length: 1.02, width: 0.27, curve: 0.12, color: UIColor(red: 0.20, green: 0.52, blue: 0.45, alpha: 1))
        for i in 0..<8 {
            let radial = SCNNode()
            radial.eulerAngles.y = Float(i) * .pi / 4
            landmark.addChildNode(radial)
            let petal = SCNNode(geometry: i.isMultiple(of: 2) ? pale : jade)
            petal.eulerAngles.x = i.isMultiple(of: 2) ? 0.62 : 0.82
            radial.addChildNode(petal)
        }
        let seed = add(SCNSphere(radius: 0.25), at: SCNVector3(0, 0.73, 0), color: UIColor(red: 0.30, green: 0.72, blue: 0.66, alpha: 1), parent: landmark, roughness: 0.21, metalness: 0.18)
        seed.name = "fluera-seed"
        seed.scale = SCNVector3(0.9, 1.25, 0.9)
        seed.geometry?.firstMaterial?.emission.contents = UIColor(red: 0.06, green: 0.18, blue: 0.15, alpha: 1)
        let orbit = SCNNode()
        orbit.position.y = 0.72
        landmark.addChildNode(orbit)
        for tilt in [-0.38, 0.38] as [Float] {
            let ring = add(SCNTorus(ringRadius: 0.77, pipeRadius: 0.018), at: SCNVector3Zero, color: gold, parent: orbit, roughness: 0.28, metalness: 0.7)
            ring.eulerAngles = SCNVector3(.pi / 2, 0, tilt)
        }
        if !UIAccessibility.isReduceMotionEnabled {
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 32)), forKey: "orbit")
        }
        // Tiny shared-geometry seeds bring the bloom to life without extra lights.
        let motes = SCNNode()
        motes.name = "fluera-motes"
        landmark.addChildNode(motes)
        let moteGeometry = SCNSphere(radius: 0.028)
        moteGeometry.segmentCount = 8
        let moteMaterial = SCNMaterial()
        moteMaterial.diffuse.contents = UIColor(red: 0.95, green: 0.78, blue: 0.39, alpha: 1)
        moteMaterial.emission.contents = UIColor(red: 0.22, green: 0.13, blue: 0.03, alpha: 1)
        moteGeometry.materials = [moteMaterial]
        for i in 0..<12 {
            let angle = Float(i) * .pi / 6
            let radius: Float = i.isMultiple(of: 2) ? 1.06 : 0.91
            let mote = SCNNode(geometry: moteGeometry)
            mote.position = SCNVector3(sin(angle) * radius, 0.28 + Float(i % 4) * 0.29, cos(angle) * radius)
            motes.addChildNode(mote)
        }
        if !UIAccessibility.isReduceMotionEnabled {
            motes.runAction(.repeatForever(.rotateBy(x: 0, y: -.pi * 2, z: 0, duration: 44)), forKey: "drift")
        }

        // Small inlays repeat the same silhouette around the arrival circle.
        let inlay = signatureLeaf(length: 0.62, width: 0.14, curve: 0.006, color: UIColor(red: 0.18, green: 0.43, blue: 0.39, alpha: 1))
        for i in 0..<12 {
            let angle = Float(i) * .pi / 6
            let leaf = SCNNode(geometry: inlay)
            leaf.position = SCNVector3(sin(angle) * 1.32, 0.06, -1 - cos(angle) * 1.32)
            leaf.eulerAngles = SCNVector3(-.pi / 2, angle, 0)
            scene.rootNode.addChildNode(leaf)
        }
    }

    private func buildHangingGarden() {
        let vine = UIColor(red: 0.22, green: 0.30, blue: 0.20, alpha: 1)
        let foliage = signatureLeaf(length: 0.64, width: 0.16, curve: 0.09, color: UIColor(red: 0.13, green: 0.39, blue: 0.30, alpha: 1))
        let youngLeaf = signatureLeaf(length: 0.52, width: 0.13, curve: 0.06, color: UIColor(red: 0.38, green: 0.57, blue: 0.36, alpha: 1))
        for side in [-1, 1] as [Float] {
            for z in [-4.3, -8.0] as [Float] {
                var previous = SIMD3<Float>(side * 3.55, 4.55, z)
                for i in 1...6 {
                    let x = side * (3.55 + 0.18 * sin(Float(i) * 0.74))
                    let y = 4.55 - Float(i) * 0.23
                    let next = SIMD3<Float>(x, y, z)
                    beam(previous, next, radius: 0.018, color: vine)
                    let leaf = SCNNode(geometry: i.isMultiple(of: 2) ? foliage : youngLeaf)
                    leaf.position = SCNVector3(x, y, z)
                    leaf.eulerAngles = SCNVector3(0, 0, -side * (i.isMultiple(of: 2) ? 2.15 : 2.65))
                    scene.rootNode.addChildNode(leaf)
                    previous = next
                }
            }
        }
    }
    private func buildAvatarDetails() {
        let skin = UIColor(red: 0.77, green: 0.55, blue: 0.40, alpha: 1)
        let hair = UIColor(red: 0.16, green: 0.12, blue: 0.10, alpha: 1)
        let ink = UIColor(red: 0.12, green: 0.15, blue: 0.15, alpha: 1)
        for x in [-0.225, 0.225] as [Float] {
            sphere(0.06, at: SCNVector3(x, 1.76, 0), color: skin, parent: avatar)
            sphere(0.024, at: SCNVector3(x * 0.38, 1.77, -0.225), color: ink, parent: avatar)
        }
        box(0.075, 0.012, 0.008, at: SCNVector3(0, 1.68, -0.236), color: hair, parent: avatar)
        for x in [-0.16, -0.08, 0, 0.08, 0.16] as [Float] {
            let curl = sphere(0.085, at: SCNVector3(x, 1.95 - abs(x) * 0.24, 0.04), color: hair, parent: avatar)
            curl.scale = SCNVector3(1, 0.75, 0.85)
        }
        let emblem = SCNNode(geometry: signatureLeaf(length: 0.23, width: 0.055, curve: 0.01, color: gold))
        emblem.name = "fluera-avatar-emblem"
        emblem.position = SCNVector3(0, 1.03, 0.282)
        avatar.addChildNode(emblem)
    }

    private func buildLights() {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor(red: 0.80, green: 0.87, blue: 0.89, alpha: 1)
        ambient.intensity = 420
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
        let sun = SCNLight()
        sun.type = .directional
        sun.color = UIColor(red: 1.0, green: 0.89, blue: 0.72, alpha: 1)
        sun.intensity = 1050
        sun.castsShadow = true
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.shadowRadius = 3
        sun.shadowColor = UIColor.black.withAlphaComponent(0.25)
        sun.orthographicScale = 18
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sunNode)
    }
}

struct SocialMove: Encodable {
    let type = "move"
    let x: Float
    let z: Float
    let angle: Float
}

struct SocialPeer: Decodable {
    let id: String
    let x: Float
    let z: Float
    let angle: Float
    var valid: Bool {
        UUID(uuidString: id) != nil && x.isFinite && z.isFinite && angle.isFinite &&
        abs(x) <= 4.21 && abs(z) <= 4.21 && abs(angle) <= 3.15
    }
}

private struct SocialEvent: Decodable {
    let type: String
    let selfID: String?
    let players: [SocialPeer]?
    let player: SocialPeer?
    let id: String?
    enum CodingKeys: String, CodingKey {
        case type, players, player, id
        case selfID = "self"
    }
}

enum SocialRetry {
    static func delayNanoseconds(failures: Int, jitter: Double) -> UInt64 {
        let exponent = max(0, min(failures, 5) - 1)
        let base = min(30.0, 2.0 * Double(1 << exponent))
        let factor = max(0.8, min(1.2, jitter))
        return UInt64(min(30.0, base * factor) * 1_000_000_000)
    }
}

@MainActor
final class SocialPresence: ObservableObject {
    @Published private(set) var label = "PRÉVIA LOCAL"
    @Published private(set) var detail = "Encontros online e voz ainda estão em desenvolvimento."
    private var socket: URLSessionWebSocketTask?
    private var sender: Task<Void, Never>?
    private var writerID = 0
    private var generation = 0
    private var pending: SocialMove?
    private var selfID: String?
    private var peers: [String: SocialPeer] = [:]
    private var online = false

    private func endpoint() -> URL? {
        guard let origin = Bundle.main.object(forInfoDictionaryKey: "FlueraAPIBaseURL") as? String,
              var url = URLComponents(string: origin), url.scheme == "https",
              url.host != nil, url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil else { return nil }
        url.scheme = "wss"
        let prefix = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        url.path = "/" + [prefix, "v1/social/world"].filter { !$0.isEmpty }.joined(separator: "/")
        return url.url
    }

    func run(world: SocialWorld) async {
        generation += 1
        let runID = generation
        guard let url = endpoint() else {
            label = "PRÉVIA LOCAL"
            detail = "Servidor de encontros não configurado."
            return
        }
        var failures = 0
        while runID == generation && !Task.isCancelled {
            var startedAt: TimeInterval?
            guard let user = Auth.auth().currentUser else {
                label = "PRÉVIA LOCAL"
                detail = "Entre na sua conta para encontrar pessoas."
                return
            }
            let uid = user.uid
            do {
                let token = try await user.getIDToken()
                guard runID == generation, !Task.isCancelled, Auth.auth().currentUser?.uid == uid else { return }
                var request = URLRequest(url: url)
                request.timeoutInterval = 15
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                let connection = URLSession.shared.webSocketTask(with: request)
                socket = connection
                label = "CONECTANDO"
                detail = "Encontros em tempo real."
                connection.resume()
                startedAt = ProcessInfo.processInfo.systemUptime
                let pulse = Task { [weak self, weak world] in
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 15_000_000_000)
                        guard !Task.isCancelled, let self, let world, self.generation == runID else { return }
                        guard Auth.auth().currentUser?.uid == uid else {
                            connection.cancel(with: .goingAway, reason: nil)
                            return
                        }
                        self.queueMove(world.currentMove)
                    }
                }
                do {
                    while runID == generation && !Task.isCancelled {
                        let message = try await connection.receive()
                        guard Auth.auth().currentUser?.uid == uid else { break }
                        accept(message, world: world)
                    }
                } catch { }
                pulse.cancel()
                connection.cancel(with: .goingAway, reason: nil)
            } catch { }
            guard runID == generation, !Task.isCancelled else { return }
            let stable = online && startedAt.map { ProcessInfo.processInfo.systemUptime - $0 >= 30 } == true
            clear(world: world)
            failures = stable ? 0 : min(failures + 1, 5)
            label = "RECONECTANDO"
            detail = "Encontros online indisponíveis."
            try? await Task.sleep(nanoseconds: SocialRetry.delayNanoseconds(
                failures: failures, jitter: Double.random(in: 0.8...1.2)
            ))
        }
        if runID == generation { clear(world: world) }
    }

    func stop(world: SocialWorld) {
        generation += 1
        clear(world: world)
        label = "PRÉVIA LOCAL"
        detail = "Encontros online indisponíveis."
    }

    private func clear(world: SocialWorld) {
        writerID += 1
        sender?.cancel()
        sender = nil
        pending = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        selfID = nil
        peers.removeAll()
        online = false
        world.showPeers([])
    }

    func queueMove(_ move: SocialMove) {
        guard online, let connection = socket else { return }
        pending = move
        guard sender == nil else { return }
        writerID += 1
        let id = writerID
        sender = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.writerID == id, let move = self.pending {
                self.pending = nil
                do {
                    let data = try JSONEncoder().encode(move)
                    guard let text = String(data: data, encoding: .utf8) else { break }
                    try await connection.send(.string(text))
                } catch {
                    connection.cancel(with: .goingAway, reason: nil)
                    break
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            if self.writerID == id { self.sender = nil }
        }
    }

    private func accept(_ message: URLSessionWebSocketTask.Message, world: SocialWorld) {
        guard case .string(let text) = message, text.utf8.count <= 32768,
              let data = text.data(using: .utf8),
              let event = try? JSONDecoder().decode(SocialEvent.self, from: data) else { return }
        switch event.type {
        case "snapshot":
            guard let id = event.selfID, UUID(uuidString: id) != nil else { return }
            selfID = id
            peers.removeAll()
            for peer in (event.players ?? []).prefix(24) where peer.valid && peer.id != id {
                peers[peer.id] = peer
            }
            online = true
            show(world: world)
            queueMove(world.currentMove)
        case "player":
            guard online, let peer = event.player, peer.valid, peer.id != selfID else { return }
            if peers[peer.id] != nil || peers.count < 23 { peers[peer.id] = peer }
            show(world: world)
        case "leave":
            guard online, let id = event.id else { return }
            peers.removeValue(forKey: id)
            show(world: world)
        default: break
        }
    }

    private func show(world: SocialWorld) {
        world.showPeers(Array(peers.values))
        label = "ONLINE - \(peers.count + 1) NA PRA\u{00c7}A"
        detail = "Encontros em tempo real."
    }
}

// A voz é opcional e coletiva; entrar não ativa o microfone.
@MainActor
private final class SocialVoice: ObservableObject {
    @Published private(set) var connected = false
    @Published private(set) var micOn = false
    @Published private(set) var busy = false
    @Published private(set) var status = "Voz coletiva opcional"
    private var room: Room?
    private var generation = 0
    private var monitor: Task<Void, Never>?

    private struct Ticket: Decodable { let url: String; let token: String }

    private func endpoint() -> URL? {
        guard let origin = Bundle.main.object(forInfoDictionaryKey: "FlueraAPIBaseURL") as? String,
              var u = URLComponents(string: origin), u.scheme == "https", u.host != nil,
              u.user == nil, u.password == nil, u.query == nil, u.fragment == nil else { return nil }
        let prefix = u.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        u.path = "/" + [prefix, "v1/social/voice"].filter { !$0.isEmpty }.joined(separator: "/")
        return u.url
    }

    func join() async {
        guard !busy, !connected else { return }
        guard let user = Auth.auth().currentUser, let url = endpoint() else {
            status = "Entre na sua conta para usar voz"
            return
        }
        generation += 1
        let run = generation
        let uid = user.uid
        busy = true
        status = "Conectando a voz..."
        do {
            let auth = try await user.getIDToken()
            guard run == generation else { return }
            guard Auth.auth().currentUser?.uid == uid else { throw VoiceError.unavailable }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 15
            request.setValue("Bearer \(auth)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = Data("{}".utf8)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard run == generation else { return }
            guard Auth.auth().currentUser?.uid == uid else { throw VoiceError.unavailable }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw VoiceError.unavailable }
            let ticket = try JSONDecoder().decode(Ticket.self, from: data)
            guard let media = URLComponents(string: ticket.url), media.scheme == "wss", media.host != nil,
                  media.user == nil, media.password == nil, media.query == nil, media.fragment == nil,
                  !ticket.token.isEmpty else { throw VoiceError.unavailable }
            let candidate = Room()
            room = candidate
            try await candidate.connect(url: ticket.url, token: ticket.token)
            guard run == generation else {
                await candidate.disconnect()
                return
            }
            guard Auth.auth().currentUser?.uid == uid else { throw VoiceError.unavailable }
            connected = true
            micOn = false
            busy = false
            status = "Voz coletiva microfone desligado"
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self, run == self.generation else { return }
                    if candidate.connectionState == .disconnected || Auth.auth().currentUser?.uid != uid {
                        self.stop()
                        self.status = "Voz desconectada"
                        return
                    }
                }
            }
        } catch {
            guard run == generation else { return }
            let failed = room
            room = nil
            if let failed { await failed.disconnect() }
            guard run == generation else { return }
            busy = false
            connected = false
            micOn = false
            status = "Voz indisponível no momento"
        }
    }

    func toggleMicrophone() async {
        guard connected, !busy, let current = room else { return }
        let run = generation
        let enable = !micOn
        busy = true
        do {
            _ = try await current.localParticipant.setMicrophone(enabled: enable)
            guard run == generation else {
                _ = try? await current.localParticipant.setMicrophone(enabled: false)
                await current.disconnect()
                return
            }
            micOn = enable
            status = enable ? "Voz coletiva microfone ligado" : "Voz coletiva microfone desligado"
        } catch {
            guard run == generation else { return }
            stop()
            status = "Microfone indisponível; voz encerrada"
            return
        }
        busy = false
    }

    func stop() {
        generation += 1
        monitor?.cancel()
        monitor = nil
        let previous = room
        room = nil
        connected = false
        micOn = false
        busy = false
        status = "Voz coletiva opcional"
        if let previous { Task { await previous.disconnect() } }
    }
    private enum VoiceError: Error { case unavailable }
}
