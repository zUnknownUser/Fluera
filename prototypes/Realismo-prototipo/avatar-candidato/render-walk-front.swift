import AppKit
import SceneKit
import Metal
let url = URL(fileURLWithPath: "/Users/lucas/Documents/Fluere/Realismo-prototipo/avatar-candidato/avatar-walk-test.usdz")
let model = try SCNScene(url: url, options: nil)
let scene = SCNScene()
scene.background.contents = NSColor(calibratedRed: 0.20, green: 0.23, blue: 0.25, alpha: 1)
let holder = SCNNode()
holder.eulerAngles.x = -.pi / 2
holder.addChildNode(model.rootNode)
scene.rootNode.addChildNode(holder)
let floor = SCNNode(geometry: SCNFloor())
floor.geometry?.firstMaterial?.diffuse.contents = NSColor(calibratedWhite: 0.28, alpha: 1)
(floor.geometry as? SCNFloor)?.reflectivity = 0; floor.position.y = -0.03
scene.rootNode.addChildNode(floor)
let target = SCNNode()
target.position = SCNVector3(0, 0.9, 0)
scene.rootNode.addChildNode(target)
let camera = SCNNode()
camera.camera = SCNCamera()
camera.camera?.fieldOfView = 36
camera.position = SCNVector3(0, 1.1, 4.2)
camera.constraints = [SCNLookAtConstraint(target: target)]
scene.rootNode.addChildNode(camera)
let ambient = SCNNode()
ambient.light = SCNLight()
ambient.light?.type = .ambient
ambient.light?.intensity = 250
scene.rootNode.addChildNode(ambient)
let key = SCNNode()
key.light = SCNLight()
key.light?.type = .omni
key.light?.intensity = 800
key.position = SCNVector3(2, 3.5, 3)
scene.rootNode.addChildNode(key)
let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = camera
renderer.isPlaying = true
for (index, t) in [0.0, 0.25, 0.5].enumerated() {
    let image = renderer.snapshot(atTime: t, with: CGSize(width: 600, height: 800), antialiasingMode: .multisampling4X)
    let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/fluera130-walk-front-\(index).png"))
}
