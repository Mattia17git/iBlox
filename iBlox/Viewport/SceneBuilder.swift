import SceneKit
import UIKit
import Metal

enum SceneBuilder {
    static let partMask = 1
    static let gizmoMask = 2

    static func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = skyImage()
        scene.fogStartDistance = 600
        scene.fogEndDistance = 2600
        scene.fogColor = Theme.skyBottom

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light!.type = .ambient
        ambient.light!.intensity = 450
        ambient.light!.color = UIColor(white: 0.95, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light!.type = .directional
        sun.light!.intensity = 850
        sun.light!.color = UIColor(red: 1, green: 0.98, blue: 0.94, alpha: 1)
        sun.eulerAngles = SCNVector3(-Float.pi / 3.2, Float.pi / 5, 0)
        scene.rootNode.addChildNode(sun)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light!.type = .directional
        fill.light!.intensity = 250
        fill.eulerAngles = SCNVector3(-Float.pi / 6, Float.pi + Float.pi / 5, 0)
        scene.rootNode.addChildNode(fill)
        return scene
    }

    static func makeCamera() -> SCNNode {
        let cam = SCNCamera()
        cam.fieldOfView = 70
        cam.zNear = 0.1
        cam.zFar = 20000
        let node = SCNNode()
        node.name = "Camera"
        node.camera = cam
        node.simdPosition = SIMD3(0, 22, 34)
        node.simdLook(at: SIMD3(0, 0, 0))
        return node
    }

    private static var skyCache: UIImage?
    static func skyImage() -> UIImage {
        if let s = skyCache { return s }
        let size = CGSize(width: 4, height: 256)
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [Theme.skyTop.cgColor, Theme.skyBottom.cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        skyCache = img
        return img
    }

    static func makePartNode(_ inst: Instance) -> SCNNode {
        let node = SCNNode()
        node.name = inst.id.uuidString
        let geo = SCNNode()
        geo.name = "geo"
        geo.categoryBitMask = partMask
        node.addChildNode(geo)
        updatePartNode(node, inst, force: true)
        return node
    }

    static func signature(_ inst: Instance) -> String {
        let s = inst.size
        let tex = inst.children.first { $0.className == "Texture" || $0.className == "Decal" || $0.className == "SpecialMesh" } != nil
        let light = inst.children.first { ($0.className == "PointLight" || $0.className == "SpotLight") && ($0["Enabled"]?.boolValue ?? true) }
        let lightSig = light.map { "\($0["Range"]?.numberValue ?? 8)-\($0["Brightness"]?.numberValue ?? 1)-\($0.className)" } ?? "-"
        return "\(inst.shape.rawValue)|\(s.x)|\(s.y)|\(s.z)|\(inst.color.packed)|\(inst.material.rawValue)|\(inst.transparency)|\(tex)|\(lightSig)|\(inst["TopSurface"]?.tokenValue ?? 0)|\(tex ? RobloxAssetImages.version : 0)"
    }

    private static let sigTable = NSMapTable<SCNNode, NSString>.weakToStrongObjects()

    static func updatePartNode(_ node: SCNNode, _ inst: Instance, force: Bool = false) {
        node.simdTransform = inst.cframe.matrix
        let sig = signature(inst)
        guard force || (sigTable.object(forKey: node) as String?) != sig,
              let geoNode = node.childNode(withName: "geo", recursively: false) else { return }
        sigTable.setObject(sig as NSString, forKey: node)

        let size = inst.size
        let sx = CGFloat(max(size.x, 0.001)), sy = CGFloat(max(size.y, 0.001)), sz = CGFloat(max(size.z, 0.001))
        let mat = material(for: inst)
        geoNode.eulerAngles = SCNVector3Zero
        geoNode.childNodes.forEach { $0.removeFromParentNode() }

        switch inst.shape {
        case .block:
            let box = SCNBox(width: sx, height: sy, length: sz, chamferRadius: 0)
            let front = textured(mat, inst, u: size.x, v: size.y)
            let side = textured(mat, inst, u: size.z, v: size.y)
            let flat = textured(mat, inst, u: size.x, v: size.z)
            box.materials = surfaceMaterials(inst, base: [front, side, front, side, flat, flat])
            geoNode.geometry = box
        case .ball:
            let r = min(sx, sy, sz) / 2
            let s = SCNSphere(radius: r)
            s.segmentCount = 32
            let d = Double(r) * 2
            s.materials = [textured(mat, inst, u: d * .pi, v: d * .pi / 2)]
            geoNode.geometry = s
        case .cylinder:
            let c = SCNCylinder(radius: min(sy, sz) / 2, height: sx)
            c.radialSegmentCount = 32
            let d = Double(min(sy, sz))
            c.materials = [textured(mat, inst, u: d * .pi, v: size.x)]
            geoNode.geometry = c
            geoNode.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        case .wedge, .cornerWedge:
            let w = wedgeGeometry(Float(sx), Float(sy), Float(sz))
            w.materials = [textured(mat, inst, u: 1, v: 1)]
            geoNode.geometry = w
        }

        let hasFace = inst.children.contains {
            $0.className == "Decal" && ($0["Texture"]?.stringValue ?? "").contains("face") && ($0["Face"]?.tokenValue ?? 5) == 5
        }
        if let mesh = inst.children.first(where: { $0.className == "SpecialMesh" }), (mesh["MeshType"]?.tokenValue ?? 0) == 0 {
            let scale = mesh["Scale"]?.vector3Value ?? Vec3(x: 1, y: 1, z: 1)
            geoNode.geometry = nil
            geoNode.eulerAngles = SCNVector3Zero
            let head = RobloxRig.headNode(diameter: CGFloat(min(size.x, size.z) * scale.x),
                                          height: CGFloat(size.y * scale.y),
                                          material: textured(mat, inst, u: 4, v: 2), face: hasFace)
            geoNode.addChildNode(head)
        } else if hasFace && inst.shape == .block {
            let f = RobloxRig.faceNode(width: min(sx, sy) * 0.8)
            f.position = SCNVector3(0, 0, -Float(sz / 2) - 0.01)
            geoNode.addChildNode(f)
        }

        node.childNode(withName: "light", recursively: false)?.removeFromParentNode()
        if let l = inst.children.first(where: { ($0.className == "PointLight" || $0.className == "SpotLight") && ($0["Enabled"]?.boolValue ?? true) }) {
            let ln = SCNNode()
            ln.name = "light"
            let light = SCNLight()
            light.type = l.className == "SpotLight" ? .spot : .omni
            light.color = l["Color"]?.colorValue.map { UIColor(red: $0.r, green: $0.g, blue: $0.b, alpha: 1) } ?? .white
            light.intensity = CGFloat((l["Brightness"]?.numberValue ?? 1) * 1000)
            light.attenuationStartDistance = 0
            light.attenuationEndDistance = CGFloat(l["Range"]?.numberValue ?? 8)
            if l.className == "SpotLight" {
                light.spotOuterAngle = CGFloat(l["Angle"]?.numberValue ?? 90)
                ln.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
            }
            ln.light = light
            node.addChildNode(ln)
        }
    }

    static func uiColor(_ c: Color3) -> UIColor { UIColor(red: c.r, green: c.g, blue: c.b, alpha: 1) }

    static func material(for inst: Instance) -> SCNMaterial {
        let m = SCNMaterial()
        let color = uiColor(inst.color)
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.locksAmbientWithDiffuse = true
        switch inst.material {
        case .neon:
            m.lightingModel = .constant
            m.emission.contents = color
        case .smoothPlastic:
            m.specular.contents = UIColor(white: 0.25, alpha: 1); m.shininess = 0.4
        case .metal, .diamondPlate, .foil, .corrodedMetal:
            m.specular.contents = UIColor(white: 0.7, alpha: 1); m.shininess = 0.7
        case .glass, .ice:
            m.specular.contents = UIColor(white: 0.9, alpha: 1); m.shininess = 0.9
        case .forceField:
            m.lightingModel = .constant
            m.emission.contents = color.withAlphaComponent(0.5)
        default:
            m.specular.contents = UIColor(white: 0.08, alpha: 1); m.shininess = 0.2
        }
        var t = inst.transparency
        if inst.material == .glass { t = max(t, 0.35) }
        if inst.material == .forceField { t = max(t, 0.5) }
        if t > 0 {
            m.transparency = CGFloat(1 - min(1, t))
            m.transparencyMode = .dualLayer
            m.writesToDepthBuffer = t < 0.99
        }
        m.isDoubleSided = false
        return m
    }

    static func textured(_ base: SCNMaterial, _ inst: Instance, u: Double, v: Double) -> SCNMaterial {
        guard let img = MaterialTextures.tinted(inst.material, color: inst.color) else { return base }
        let m = base.copy() as! SCNMaterial
        let tile = MaterialTextures.studsPerTile(inst.material)
        m.diffuse.contents = img
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(max(u / tile, 0.01)), Float(max(v / tile, 0.01)), 1)
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 16
        return m
    }

    static func boxIndex(forNormalId face: Int) -> Int {
        switch face {
        case 0: return 1
        case 1: return 4
        case 2: return 0
        case 3: return 3
        case 4: return 5
        default: return 2
        }
    }

    static func surfaceMaterials(_ inst: Instance, base: [SCNMaterial]) -> [SCNMaterial] {
        var mats = base
        let size = inst.size
        let dims: [(Double, Double)] = [(size.x, size.y), (size.z, size.y), (size.x, size.y),
                                        (size.z, size.y), (size.x, size.z), (size.x, size.z)]
        for child in inst.children where child.className == "Texture" || child.className == "Decal" {
            let content = child["Texture"]?.stringValue ?? ""
            if content.contains("textures/face") { continue }
            let index = boxIndex(forNormalId: child["Face"]?.tokenValue ?? 5)
            let tint = child["Color3"]?.colorValue ?? .white
            let opacity = 1 - (child["Transparency"]?.numberValue ?? 0)
            guard let img = RobloxAssetImages.image(for: content),
                  let tile = RobloxAssetImages.composite(base: inst.color, texture: img, tint: tint, opacity: opacity) else {
                if child.className == "Texture", index == 4, let fallback = topMaterial(for: inst, base: mats[index]) {
                    mats[index] = fallback
                }
                continue
            }
            let m = mats[index].copy() as! SCNMaterial
            m.diffuse.contents = tile
            m.diffuse.mipFilter = .linear
            m.diffuse.maxAnisotropy = 16
            if child.className == "Texture" {
                let su = max(0.01, child["StudsPerTileU"]?.numberValue ?? 2)
                let sv = max(0.01, child["StudsPerTileV"]?.numberValue ?? 2)
                let (w, h) = dims[index]
                m.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(w / su), Float(h / sv), 1)
                m.diffuse.wrapS = .repeat
                m.diffuse.wrapT = .repeat
            } else {
                m.diffuse.contentsTransform = SCNMatrix4Identity
                m.diffuse.wrapS = .clamp
                m.diffuse.wrapT = .clamp
            }
            mats[index] = m
        }
        return mats
    }

    static func topMaterial(for inst: Instance, base: SCNMaterial) -> SCNMaterial? {
        guard let tex = inst.children.first(where: { $0.className == "Texture" }) else { return nil }
        let studs = tex["StudsPerTileU"]?.numberValue ?? 8
        let alpha = 1 - (tex["Transparency"]?.numberValue ?? 0.8)
        let top = base.copy() as! SCNMaterial
        top.diffuse.contents = checkerImage(color: inst.color, darken: alpha)
        let s = inst.size
        top.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(s.x / (studs * 2)), Float(s.z / (studs * 2)), 1)
        top.diffuse.wrapS = .repeat
        top.diffuse.wrapT = .repeat
        top.diffuse.mipFilter = .linear
        top.diffuse.maxAnisotropy = 16
        return top
    }

    private static var checkerCache: [String: UIImage] = [:]
    static func checkerImage(color: Color3, darken: Double) -> UIImage {
        let key = "\(color.packed)-\(darken)"
        if let c = checkerCache[key] { return c }
        func shaded(_ k: Double) -> UIColor {
            UIColor(red: CGFloat(min(1, color.r * k)), green: CGFloat(min(1, color.g * k)), blue: CGFloat(min(1, color.b * k)), alpha: 1)
        }
        let light = shaded(1.08)
        let dark = shaded(1 - max(0.18, darken))
        let line = shaded(0.68)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format).image { ctx in
            light.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            dark.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            ctx.fill(CGRect(x: 128, y: 128, width: 128, height: 128))
            line.setFill()
            for i in [0, 128] {
                ctx.fill(CGRect(x: i, y: 0, width: 3, height: 256))
                ctx.fill(CGRect(x: 0, y: i, width: 256, height: 3))
            }
        }
        checkerCache[key] = img
        return img
    }

    static func wedgeGeometry(_ sx: Float, _ sy: Float, _ sz: Float) -> SCNGeometry {
        let hx = sx / 2, hy = sy / 2, hz = sz / 2
        let b0 = SIMD3<Float>(-hx, -hy, -hz), b1 = SIMD3<Float>(hx, -hy, -hz)
        let b2 = SIMD3<Float>(hx, -hy, hz), b3 = SIMD3<Float>(-hx, -hy, hz)
        let t0 = SIMD3<Float>(-hx, hy, hz), t1 = SIMD3<Float>(hx, hy, hz)
        let slopeN = simd_normalize(SIMD3<Float>(0, hz, -hy))

        var verts: [SIMD3<Float>] = []
        var norms: [SIMD3<Float>] = []
        var uvs: [CGPoint] = []
        func uv(_ p: SIMD3<Float>, _ n: SIMD3<Float>) -> CGPoint {
            if abs(n.x) > 0.5 { return CGPoint(x: CGFloat(p.z), y: CGFloat(-p.y)) }
            if abs(n.y) > 0.99 { return CGPoint(x: CGFloat(p.x), y: CGFloat(p.z)) }
            if abs(n.z) > 0.99 { return CGPoint(x: CGFloat(p.x), y: CGFloat(-p.y)) }
            return CGPoint(x: CGFloat(p.x), y: CGFloat(-(p.y * abs(n.z) + p.z * abs(n.y))))
        }
        func tri(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ n: SIMD3<Float>) {
            let cr = simd_cross(b - a, c - a)
            let ordered = simd_dot(cr, n) >= 0 ? [a, b, c] : [a, c, b]
            verts += ordered
            norms += [n, n, n]
            uvs += ordered.map { uv($0, n) }
        }
        func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, _ n: SIMD3<Float>) {
            tri(a, b, c, n); tri(a, c, d, n)
        }
        quad(b0, b1, b2, b3, SIMD3(0, -1, 0))
        quad(b3, b2, t1, t0, SIMD3(0, 0, 1))
        quad(b0, b1, t1, t0, slopeN)
        tri(b0, b3, t0, SIMD3(-1, 0, 0))
        tri(b1, b2, t1, SIMD3(1, 0, 0))

        let vSrc = SCNGeometrySource(vertices: verts.map { SCNVector3($0.x, $0.y, $0.z) })
        let nSrc = SCNGeometrySource(normals: norms.map { SCNVector3($0.x, $0.y, $0.z) })
        let tSrc = SCNGeometrySource(textureCoordinates: uvs)
        let idx = (0..<Int32(verts.count)).map { $0 }
        let el = SCNGeometryElement(indices: idx, primitiveType: .triangles)
        return SCNGeometry(sources: [vSrc, nSrc, tSrc], elements: [el])
    }

    static func selectionBox(size: Vec3) -> SCNNode {
        let hx = Float(size.x / 2) + 0.03, hy = Float(size.y / 2) + 0.03, hz = Float(size.z / 2) + 0.03
        let p: [SCNVector3] = [
            SCNVector3(-hx, -hy, -hz), SCNVector3(hx, -hy, -hz), SCNVector3(hx, -hy, hz), SCNVector3(-hx, -hy, hz),
            SCNVector3(-hx, hy, -hz), SCNVector3(hx, hy, -hz), SCNVector3(hx, hy, hz), SCNVector3(-hx, hy, hz)
        ]
        let idx: [Int32] = [0, 1, 1, 2, 2, 3, 3, 0, 4, 5, 5, 6, 6, 7, 7, 4, 0, 4, 1, 5, 2, 6, 3, 7]
        let g = SCNGeometry(sources: [SCNGeometrySource(vertices: p)],
                            elements: [SCNGeometryElement(indices: idx, primitiveType: .line)])
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = Theme.selection
        m.readsFromDepthBuffer = false
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.name = "selection"
        n.renderingOrder = 900
        return n
    }

    static func addParts(of game: Instance, to scene: SCNScene) {
        for inst in game.descendants where inst.isBasePart {
            if inst.transparency >= 1 { continue }
            scene.rootNode.addChildNode(makePartNode(inst))
        }
    }

    static func renderThumbnail(game: Instance, size: CGSize) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scene = makeScene()
        addParts(of: game, to: scene)
        let parts = game.descendants.filter { $0.isBasePart && max($0.size.x, $0.size.z) < 400 }
        var center = SIMD3<Float>(0, 0, 0)
        var radius: Float = 18
        if !parts.isEmpty {
            var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude), hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
            for p in parts {
                let c = p.cframe.position.simd, h = p.size.simd / 2
                lo = simd_min(lo, c - h); hi = simd_max(hi, c + h)
            }
            center = (lo + hi) / 2
            radius = max(10, simd_length(hi - lo) / 2)
        }
        let cam = makeCamera()
        cam.simdPosition = center + simd_normalize(SIMD3<Float>(1, 0.75, 1.1)) * radius * 1.9
        cam.simdLook(at: center)
        scene.rootNode.addChildNode(cam)
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = cam
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }
}
