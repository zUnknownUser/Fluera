import AppKit
import SceneKit
import Foundation

func testNavigation() {
    var n = Navigation()
    n.move(forward: 1, strafe: 1, dt: 1)
    precondition(abs(hypot(n.x, n.z - 6.5) - 2.2) < 0.001, "diagonal speed")
    n = Navigation(); n.move(forward: -1, strafe: 0, dt: 10)
    precondition(n.z <= 7.0 && n.z > 6.9, "boundary")
    n = Navigation(); n.x = 4.1; n.z = 2.2
    n.move(forward: 1, strafe: 0, dt: 3)
    precondition(n.z >= 1.88 && !Navigation.blocked(n.x, n.z), "no tunneling")
    n = Navigation(); n.x = 2.0; n.z = 1.6
    n.move(forward: 1, strafe: 1, dt: 1)
    precondition(n.x < 2.53 && n.z < 1.0, "slide")
    n = Navigation(); n.yaw = .pi / 2
    n.move(forward: 1, strafe: 0, dt: 1)
    precondition(n.x < -2.19 && abs(n.z - 6.5) < 0.001, "heading")
    print("Navigation tests passed")
}
if CommandLine.arguments.contains("--self-test") { testNavigation(); exit(0) }
let assetRoot = FileManager.default.currentDirectoryPath + "/assets"
guard FileManager.default.fileExists(atPath: assetRoot + "/materials/park-2k.jpg") else {
    fputs("Execute a partir da pasta Realismo-prototipo, com assets disponíveis.\n", stderr)
    exit(1)
}

final class WalkView: SCNView, NSWindowDelegate {
    var navigation = Navigation()
    var keys = Set<UInt16>()
    var lastTime = ProcessInfo.processInfo.systemUptime
    var lastMouse = NSPoint.zero
    let cameraNode = SCNNode()
    var clock: Timer?
    override var acceptsFirstResponder: Bool { true }
    func start() {
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 58
        cameraNode.camera?.zFar = 150
        scene?.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode
        syncCamera()
        clock = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
    }
    func syncCamera() {
        cameraNode.position = SCNVector3(Float(navigation.x), 1.7, Float(navigation.z))
        cameraNode.eulerAngles = SCNVector3(Float(navigation.pitch), Float(navigation.yaw), 0)
    }
    func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(max(now - lastTime, 0), 0.05); lastTime = now
        let f = (keys.contains(13) ? 1.0 : 0.0) - (keys.contains(1) ? 1.0 : 0.0)
        let s = (keys.contains(2) ? 1.0 : 0.0) - (keys.contains(0) ? 1.0 : 0.0)
        navigation.yaw += ((keys.contains(123) ? 1.0 : 0.0) - (keys.contains(124) ? 1.0 : 0.0)) * 1.5 * dt
        navigation.pitch += ((keys.contains(126) ? 1.0 : 0.0) - (keys.contains(125) ? 1.0 : 0.0)) * dt
        navigation.pitch = min(0.85, max(-0.85, navigation.pitch))
        navigation.move(forward: f, strafe: s, dt: dt)
        syncCamera()
    }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 15 && !event.isARepeat { navigation = Navigation(); syncCamera(); return }
        if event.keyCode == 35 && !event.isARepeat { showsStatistics.toggle(); return }
        keys.insert(event.keyCode)
    }
    override func keyUp(with event: NSEvent) { keys.remove(event.keyCode) }
    override func mouseDown(with event: NSEvent) { lastMouse = event.locationInWindow }
    override func mouseDragged(with event: NSEvent) {
        let p = event.locationInWindow
        navigation.yaw -= Double(p.x - lastMouse.x) * 0.004
        navigation.pitch = min(0.85, max(-0.85, navigation.pitch + Double(p.y - lastMouse.y) * 0.004))
        lastMouse = p; syncCamera()
    }
    func windowDidResignKey(_ notification: Notification) { keys.removeAll() }
    func windowWillClose(_ notification: Notification) { clock?.invalidate(); NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
window.title = "Fluera - passeio local (prototipo)"
let view = WalkView(frame: window.contentView!.bounds)
view.autoresizingMask = [.width, .height]
view.scene = makeTerrace(root: assetRoot)
view.rendersContinuously = true
view.preferredFramesPerSecond = 60
view.antialiasingMode = .multisampling4X
window.contentView = view
window.delegate = view
view.start()
let hint = NSTextField(labelWithString: "WASD: andar  |  Setas ou arraste: olhar  |  R: reiniciar  |  P: estatisticas")
hint.font = NSFont.systemFont(ofSize: 13, weight: .medium)
hint.textColor = .white
hint.backgroundColor = NSColor.black.withAlphaComponent(0.65)
hint.drawsBackground = true
hint.alignment = .center
hint.frame = NSRect(x: 12, y: 12, width: 520, height: 28)
hint.autoresizingMask = [.maxXMargin, .maxYMargin]
view.addSubview(hint)
window.center()
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(view)
app.activate(ignoringOtherApps: true)
app.run()
