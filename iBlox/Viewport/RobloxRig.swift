import SceneKit
import UIKit

enum RobloxRig {
    static let dummyGrey = Color3(r8: 163, g8: 162, b8: 165)
    static let faceTexture = "rbxasset://textures/face.png"

    private static var faceImageCache: UIImage?

    static func smilePoints(count: Int = 48) -> [CGPoint] {
        let cx: CGFloat = 359, top: CGFloat = 438, depth: CGFloat = 122, half: CGFloat = 131
        return (0...count).map { i in
            let t = -1 + 2 * CGFloat(i) / CGFloat(count)
            let y = top + depth * pow(max(0, 1 - pow(abs(t), 1.7)), 1 / 1.7)
            return CGPoint(x: cx + t * half, y: y)
        }
    }

    static func faceImage() -> UIImage {
        if let cached = faceImageCache { return cached }
        let side: CGFloat = 512
        let k = side / 720
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let img = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let c = ctx.cgContext
            c.setFillColor(UIColor.black.cgColor)
            c.fillEllipse(in: CGRect(x: 272 * k, y: 160 * k, width: 48 * k, height: 98 * k))
            c.fillEllipse(in: CGRect(x: 398 * k, y: 160 * k, width: 46 * k, height: 98 * k))
            let pts = smilePoints().map { CGPoint(x: $0.x * k, y: $0.y * k) }
            c.setStrokeColor(UIColor.black.cgColor)
            c.setLineWidth(20 * k)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.addLines(between: pts)
            c.strokePath()
        }
        faceImageCache = img
        return img
    }

    private static func faceMaterial(_ image: UIImage? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = image ?? faceImage()
        m.lightingModel = .blinn
        m.isDoubleSided = false
        m.writesToDepthBuffer = false
        return m
    }

    static func faceNode(width: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: width, height: width)
        plane.materials = [faceMaterial()]
        let n = SCNNode(geometry: plane)
        n.name = "face"
        n.eulerAngles = SCNVector3(0, Float.pi, 0)
        n.renderingOrder = 10
        return n
    }

    static func curvedFaceNode(radius: CGFloat, height: CGFloat, arcWidth: CGFloat, image: UIImage? = nil) -> SCNNode {
        let columns = 24
        let span = Float(arcWidth / radius)
        let r = Float(radius), h = Float(height) / 2
        var verts: [SCNVector3] = []
        var norms: [SCNVector3] = []
        var uvs: [CGPoint] = []
        for i in 0...columns {
            let u = Float(i) / Float(columns)
            let a = span / 2 - span * u
            let x = sin(a), z = -cos(a)
            for (y, v) in [(h, Float(0)), (-h, Float(1))] {
                verts.append(SCNVector3(x * r, y, z * r))
                norms.append(SCNVector3(x, 0, z))
                uvs.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            }
        }
        var idx: [Int32] = []
        for i in 0..<columns {
            let a = Int32(i * 2), d = a + 1, b = a + 2, c = a + 3
            idx += [a, d, c, a, c, b]
        }
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: verts), SCNGeometrySource(normals: norms),
                                      SCNGeometrySource(textureCoordinates: uvs)],
                            elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
        g.materials = [faceMaterial(image)]
        let n = SCNNode(geometry: g)
        n.name = "face"
        n.renderingOrder = 10
        return n
    }

    static func headNode(diameter: CGFloat, height: CGFloat, material: SCNMaterial, face: Bool, faceImage: UIImage? = nil) -> SCNNode {
        let root = SCNNode()
        root.name = "head"
        let r = diameter / 2
        let cap = min(height * 0.22, r)
        let body = SCNCylinder(radius: r, height: max(0.01, height - cap * 2))
        body.radialSegmentCount = 36
        body.materials = [material]
        root.addChildNode(SCNNode(geometry: body))
        for sign: Float in [1, -1] {
            let s = SCNSphere(radius: r)
            s.segmentCount = 36
            s.materials = [material]
            let n = SCNNode(geometry: s)
            n.scale = SCNVector3(1, Float(cap / r), 1)
            n.position = SCNVector3(0, sign * Float((height - cap * 2) / 2), 0)
            root.addChildNode(n)
        }
        if face {
            root.addChildNode(curvedFaceNode(radius: r + 0.012, height: height, arcWidth: diameter, image: faceImage))
        }
        return root
    }

    struct Limbs {
        let leftArm: SCNNode
        let rightArm: SCNNode
        let leftLeg: SCNNode
        let rightLeg: SCNNode
    }

    static func dummyNode(color: Color3 = dummyGrey) -> (SCNNode, Limbs) {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = SceneBuilder.uiColor(color)
        m.specular.contents = UIColor(white: 0.08, alpha: 1)
        m.locksAmbientWithDiffuse = true

        let root = SCNNode()
        root.name = "rig"

        func box(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat) -> SCNNode {
            let b = SCNBox(width: w, height: h, length: d, chamferRadius: 0.02)
            b.materials = [m]
            return SCNNode(geometry: b)
        }
        func limb(_ x: Float, _ pivotY: Float) -> SCNNode {
            let pivot = SCNNode()
            pivot.position = SCNVector3(x, pivotY, 0)
            let part = box(1, 2, 1)
            part.position = SCNVector3(0, -1, 0)
            pivot.addChildNode(part)
            root.addChildNode(pivot)
            return pivot
        }

        let torso = box(2, 2, 1)
        torso.position = SCNVector3(0, 3, 0)
        root.addChildNode(torso)

        let head = headNode(diameter: 1.25, height: 1.25, material: m, face: true)
        head.position = SCNVector3(0, 4.6, 0)
        root.addChildNode(head)

        let limbs = Limbs(leftArm: limb(-1.5, 4), rightArm: limb(1.5, 4),
                          leftLeg: limb(-0.5, 2), rightLeg: limb(0.5, 2))
        return (root, limbs)
    }

    static func nameTag(_ text: String) -> SCNNode {
        let font = UIFont.systemFont(ofSize: 44, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.white]
        let textSize = (text as NSString).size(withAttributes: attrs)
        let size = CGSize(width: ceil(textSize.width) + 24, height: ceil(textSize.height) + 8)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let shadow: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black.withAlphaComponent(0.6)]
            (text as NSString).draw(at: CGPoint(x: 14, y: 6), withAttributes: shadow)
            (text as NSString).draw(at: CGPoint(x: 12, y: 4), withAttributes: attrs)
        }
        let height: CGFloat = 0.7
        let plane = SCNPlane(width: height * size.width / size.height, height: height)
        let m = SCNMaterial()
        m.diffuse.contents = img
        m.lightingModel = .constant
        m.readsFromDepthBuffer = false
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.name = "nameTag"
        n.renderingOrder = 500
        n.constraints = [SCNBillboardConstraint()]
        return n
    }
}

enum DummyBuilder {
    static func make() -> Instance {
        let model = Instance("Model", name: "Dummy")
        func part(_ name: String, _ size: Vec3, _ pos: Vec3) -> Instance {
            let p = ClassInfo.make(className: "Part")
            p.name = name
            p.size = size
            p.cframe = CFrame(position: pos)
            p.color = RobloxRig.dummyGrey
            return p
        }
        let head = part("Head", Vec3(x: 2, y: 1, z: 1), Vec3(x: 0, y: 4.5, z: 0))
        let mesh = Instance("SpecialMesh", name: "Mesh")
        mesh.set("MeshType", .token(0))
        mesh.set("Scale", .vector3(Vec3(x: 1.25, y: 1.25, z: 1.25)))
        head.addChild(mesh)
        let face = Instance("Decal", name: "face")
        face.set("Texture", .content(RobloxRig.faceTexture))
        face.set("Face", .token(5))
        head.addChild(face)
        model.addChild(head)
        model.addChild(part("Torso", Vec3(x: 2, y: 2, z: 1), Vec3(x: 0, y: 3, z: 0)))
        model.addChild(part("Left Arm", Vec3(x: 1, y: 2, z: 1), Vec3(x: -1.5, y: 3, z: 0)))
        model.addChild(part("Right Arm", Vec3(x: 1, y: 2, z: 1), Vec3(x: 1.5, y: 3, z: 0)))
        model.addChild(part("Left Leg", Vec3(x: 1, y: 2, z: 1), Vec3(x: -0.5, y: 1, z: 0)))
        model.addChild(part("Right Leg", Vec3(x: 1, y: 2, z: 1), Vec3(x: 0.5, y: 1, z: 0)))
        let humanoid = Instance("Humanoid")
        humanoid.set("Health", .float(100))
        humanoid.set("MaxHealth", .float(100))
        model.addChild(humanoid)
        return model
    }
}
