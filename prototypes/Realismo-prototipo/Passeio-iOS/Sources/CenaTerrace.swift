import UIKit
import SceneKit

func makeTerrace(root: String) -> SCNScene {
let scene = SCNScene()
scene.background.contents = UIImage(contentsOfFile: root + "/materials/park-2k.jpg")
scene.lightingEnvironment.contents = URL(fileURLWithPath: root + "/materials/park.hdr")
scene.lightingEnvironment.intensity = 0.25
func material(_ name: String, _ repeatScale: CGFloat) -> SCNMaterial { let m = SCNMaterial(); m.lightingModel = name == "rectangular_paving" ? .constant : .physicallyBased; for (prop, suffix) in [(m.diffuse,"Diffuse"), (m.normal,"nor_gl"), (m.roughness,"Rough")] { prop.contents = UIImage(contentsOfFile: root + "/materials/" + name + "_" + suffix + ".jpg"); prop.wrapS = .repeat; prop.wrapT = .repeat; prop.contentsTransform = SCNMatrix4MakeScale(Float(repeatScale),Float(repeatScale),1) }; return m }
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ rough: CGFloat = 0.8) -> SCNMaterial { let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = UIColor(red:r, green:g, blue:b, alpha:1); m.roughness.contents = rough; return m }
let concrete = material("precast_concrete_wall", 2)
let timber = material("wood_floor_deck", 1)
let soil = color(0.14,0.105,0.07)
let metal = color(0.15,0.17,0.16,0.45)
func box(_ w: CGFloat,_ h: CGFloat,_ d: CGFloat,_ x: CGFloat,_ y: CGFloat,_ z: CGFloat,_ mat: SCNMaterial) { let g = SCNBox(width:w,height:h,length:d,chamferRadius:0.015); g.materials = [mat]; let n = SCNNode(geometry:g); n.position = SCNVector3(x,y,z); scene.rootNode.addChildNode(n) }
box(16,0.1,20.5,0,-0.05,-2.75,material("rectangular_paving",2.5))
var templates: [String: SCNNode] = [:]
func asset(_ name: String, _ file: String, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, _ yaw: CGFloat, _ height: CGFloat = 0) {
    let key = name + "/" + file
    let raw: SCNNode
    if let template = templates[key] {
        raw = template.clone()
    } else {
        let url = URL(fileURLWithPath: root + "/" + name + "/" + file + ".usdz")
        guard let source = try? SCNScene(url: url, options: nil) else { print("missing", url.path); return }
        let prototype = SCNNode()
        if name == "pachira_aquatica_01" {
            for suffix in ["leaves_a", "bark_a"] {
                if let n = source.rootNode.childNode(withName: name + "_" + suffix, recursively: true) { prototype.addChildNode(n.clone()) }
            }
        } else if name == "shrub_03" {
            if let n = source.rootNode.childNode(withName: "shrub_03_a_LOD0", recursively: true) { prototype.addChildNode(n.clone()) }
            let m = SCNMaterial(); m.lightingModel = .physicallyBased
            let image = UIImage(contentsOfFile: root + "/shrub_03/textures/shrub_rgba.png")
            m.diffuse.contents = image; m.transparent.contents = image; m.transparencyMode = .aOne
            m.isDoubleSided = true; m.roughness.contents = 0.9
            prototype.enumerateChildNodes { n, _ in
                if let g = n.geometry { n.geometry = g.copy() as? SCNGeometry; n.geometry?.materials = [m] }
            }
        } else {
            for child in source.rootNode.childNodes { prototype.addChildNode(child.clone()) }
        }
        templates[key] = prototype
        raw = prototype.clone()
    }
    let bounds = raw.boundingBox
    let rawHeight = bounds.max.z - bounds.min.z
    let factor: CGFloat = height > 0 && rawHeight > 0 ? height / CGFloat(rawHeight) : 1
    let pivot = SCNNode(); pivot.position = SCNVector3(x, y, z); pivot.eulerAngles.y = Float(yaw)
    let orient = SCNNode(); orient.scale = SCNVector3(factor, factor, factor); orient.eulerAngles.x = -.pi / 2
    raw.position.x = -(bounds.min.x + bounds.max.x) / 2
    raw.position.y = -(bounds.min.y + bounds.max.y) / 2
    raw.position.z = -bounds.min.z
    orient.addChildNode(raw); pivot.addChildNode(orient); scene.rootNode.addChildNode(pivot)
}
for side: CGFloat in [-1,1] { for z: CGFloat in [-4, 0.5] { let x = side * 4.1; box(2.6,0.65,2.2,x,0.325,z,concrete); box(2.32,0.04,1.92,x,0.67,z,soil); asset("pachira_aquatica_01","pachira_aquatica_01",x,0.69,z,side*0.4,2.6); asset("shrub_03","shrub_03",x-side*0.65,0.69,z+0.55,side*0.6,0.52); asset("shrub_03","shrub_03",x+side*0.6,0.69,z-0.5,side*1.7,0.45) } }
for side in [CGFloat(-1), CGFloat(1)] { for z in [CGFloat(-4), CGFloat(0.5)] { for dx in [CGFloat(-0.7), CGFloat(0), CGFloat(0.7)] { for dz in [CGFloat(-0.45), CGFloat(0.45)] { asset("potted_plant_04", "potted_plant_04", side * 4.1 + dx, 0.58, z + dz, dx, 0.65) } } } }; asset("outdoor_table_chair_set_01", "outdoor_table_chair_set_01", -2.0, 0, -8.0, 0.25, 0.88); asset("outdoor_table_chair_set_01", "outdoor_table_chair_set_01", 2.0, 0, -8.2, -0.4, 0.88); asset("painted_wooden_bench","bench",-2.55,0,-2.1,0)
asset("painted_wooden_bench","bench",2.55,0,-2.1,0)
asset("street_lamp_01","street_lamp_01",3.4,0,-7,0)
asset("street_lamp_01","street_lamp_01",-5.8,0,1,0)
for x: CGFloat in [-6.8,-3.4] { for z: CGFloat in [-8,-11.4] { box(0.14,2.9,0.14,x,1.45,z,timber) } }
box(3.7,0.18,0.18,-5.1,2.84,-8,timber); box(3.7,0.18,0.18,-5.1,2.84,-11.4,timber)
for i in 0...9 { box(0.10,0.10,3.5,-6.75+CGFloat(i)*0.37,2.98,-9.7,timber) }
box(3.7,0.14,3.6,-5.1,0.08,-9.7,timber)
asset("painted_wooden_bench","bench",-5.1,0.15,-10.7,0)
box(16,0.6,0.3,0,0.3,-13,concrete)
for i in -7...7 { asset("shrub_03","shrub_03",CGFloat(i)*0.95,0.6,-12.85,CGFloat(i)*0.49,0.95) }; let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional; sun.light?.intensity = 350; sun.light?.color = UIColor(red:1,green:0.93,blue:0.80,alpha:1); sun.light?.castsShadow = true; sun.light?.shadowMode = .forward; sun.light?.shadowColor = UIColor.black.withAlphaComponent(0.35); sun.light?.shadowRadius = 3; sun.eulerAngles = SCNVector3(-0.9,0.65,0); scene.rootNode.addChildNode(sun)

for side: CGFloat in [-1, 1] {
    box(0.3,0.6,20.5,side*7.85,0.3,-2.75,concrete)
    box(0.05,0.05,20.5,side*7.85,1.2,-2.75,metal)
    for i in 0...10 { box(0.05,0.6,0.05,side*7.85,0.9,-12.75+CGFloat(i)*2,metal) }
}
box(16,0.6,0.3,0,0.3,7.35,concrete)
box(16,0.05,0.05,0,1.2,7.35,metal)
for i in 0...8 { box(0.05,0.6,0.05,-7.8+CGFloat(i)*1.95,0.9,7.35,metal) }
let fill = SCNNode(); fill.light = SCNLight(); fill.light?.type = .directional; fill.light?.intensity = 150
fill.light?.color = UIColor(red: 0.78, green: 0.85, blue: 1, alpha: 1)
fill.eulerAngles = SCNVector3(-0.65,-2.3,0); scene.rootNode.addChildNode(fill)
return scene
}
