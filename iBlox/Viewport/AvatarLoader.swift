import Foundation
import SceneKit
import UIKit

enum AvatarLoaderError: LocalizedError {
    case noDescription

    var errorDescription: String? {
        switch self {
        case .noDescription: return "Couldn't read your avatar from Roblox."
        }
    }
}

struct AvatarResult {
    let node: SCNNode
    let limbs: RobloxRig.Limbs
    let loaded: Int
    let skipped: Int
}

enum AvatarLoader {
    private static let session = RobloxAPI.session
    private static let templateSize = CGSize(width: 585, height: 559)

    private static let accessoryTypes: Set<String> = [
        "Hat", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShoulderAccessory",
        "FrontAccessory", "BackAccessory", "WaistAccessory"
    ]

    private static let attachmentParts: [String: (part: String, offset: SIMD3<Float>)] = [
        "HatAttachment": ("Head", SIMD3(0, 0.6, 0)),
        "HairAttachment": ("Head", SIMD3(0, 0.6, 0)),
        "FaceFrontAttachment": ("Head", SIMD3(0, 0, -0.6)),
        "FaceCenterAttachment": ("Head", SIMD3(0, 0, 0)),
        "NeckAttachment": ("Torso", SIMD3(0, 1, 0)),
        "BodyFrontAttachment": ("Torso", SIMD3(0, 0, -0.5)),
        "BodyBackAttachment": ("Torso", SIMD3(0, 0, 0.5)),
        "LeftCollarAttachment": ("Torso", SIMD3(-1, 1, 0)),
        "RightCollarAttachment": ("Torso", SIMD3(1, 1, 0)),
        "WaistFrontAttachment": ("Torso", SIMD3(0, -1, -0.5)),
        "WaistCenterAttachment": ("Torso", SIMD3(0, -1, 0)),
        "WaistBackAttachment": ("Torso", SIMD3(0, -1, 0.5)),
        "LeftShoulderAttachment": ("Left Arm", SIMD3(0, 1, 0)),
        "RightShoulderAttachment": ("Right Arm", SIMD3(0, 1, 0)),
        "LeftFootAttachment": ("Left Leg", SIMD3(0, -1, 0)),
        "RightFootAttachment": ("Right Leg", SIMD3(0, -1, 0))
    ]

    private enum Face: Int { case front = 0, right, back, left, up, down }

    private static let torsoRects: [Face: CGRect] = [
        .up: CGRect(x: 231, y: 8, width: 128, height: 64), .down: CGRect(x: 231, y: 204, width: 128, height: 64),
        .front: CGRect(x: 231, y: 74, width: 128, height: 128), .back: CGRect(x: 427, y: 74, width: 128, height: 128),
        .left: CGRect(x: 361, y: 74, width: 64, height: 128), .right: CGRect(x: 165, y: 74, width: 64, height: 128)
    ]
    private static let rightLimbRects: [Face: CGRect] = [
        .up: CGRect(x: 217, y: 289, width: 64, height: 64), .down: CGRect(x: 217, y: 485, width: 64, height: 64),
        .front: CGRect(x: 217, y: 355, width: 64, height: 128), .left: CGRect(x: 19, y: 355, width: 64, height: 128),
        .back: CGRect(x: 85, y: 355, width: 64, height: 128), .right: CGRect(x: 151, y: 355, width: 64, height: 128)
    ]
    private static let leftLimbRects: [Face: CGRect] = [
        .up: CGRect(x: 308, y: 289, width: 64, height: 64), .down: CGRect(x: 308, y: 485, width: 64, height: 64),
        .front: CGRect(x: 308, y: 355, width: 64, height: 128), .left: CGRect(x: 374, y: 355, width: 64, height: 128),
        .back: CGRect(x: 440, y: 355, width: 64, height: 128), .right: CGRect(x: 506, y: 355, width: 64, height: 128)
    ]

    private static var rawFolder: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("assets/raw", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func assetData(_ id: Int64) async -> Data? {
        let file = rawFolder.appendingPathComponent("\(id).bin")
        if let cached = try? Data(contentsOf: file) { return cached }
        guard let url = URL(string: "https://assetdelivery.roblox.com/v1/asset/?id=\(id)"),
              let (data, response) = try? await session.data(from: url),
              ((response as? HTTPURLResponse)?.statusCode ?? 0) < 300 else { return nil }
        let body = Gzip.inflateIfNeeded(data)
        if body.first == UInt8(ascii: "{") { return nil }
        try? body.write(to: file, options: .atomic)
        return body
    }

    static func model(_ id: Int64) async -> Instance? {
        guard let data = await assetData(id) else { return nil }
        if data.starts(with: Array("<roblox!".utf8)) { return try? RBXMBinaryReader.read(data) }
        if data.starts(with: Array("<roblox".utf8)) { return try? RBXLXReader.read(data) }
        return nil
    }

    static func image(_ content: String?) async -> UIImage? {
        guard let content, let id = RobloxAssetImages.assetId(from: content) else { return nil }
        if let data = await assetData(id), let img = UIImage(data: data) { return img }
        if let data = await RobloxAssetImages.thumbnailData(id) { return UIImage(data: data) }
        return nil
    }

    private static func color(_ any: Any?) -> Color3? {
        guard let s = any as? String, let v = UInt32(s.replacingOccurrences(of: "#", with: ""), radix: 16) else { return nil }
        return Color3(packed: v)
    }

    private static func content(_ inst: Instance?, _ keys: [String]) -> String? {
        guard let inst else { return nil }
        for k in keys { if let s = inst[k]?.stringValue, !s.isEmpty { return s } }
        return nil
    }

    static func load(userId: Int64) async throws -> AvatarResult {
        guard let url = URL(string: "https://avatar.roblox.com/v2/avatar/users/\(userId)/avatar"),
              let (data, _) = try? await session.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AvatarLoaderError.noDescription
        }
        let colors = json["bodyColor3s"] as? [String: Any] ?? [:]
        let grey = RobloxRig.dummyGrey
        let partColors: [String: Color3] = [
            "Head": color(colors["headColor3"]) ?? grey,
            "Torso": color(colors["torsoColor3"]) ?? grey,
            "Left Arm": color(colors["leftArmColor3"]) ?? grey,
            "Right Arm": color(colors["rightArmColor3"]) ?? grey,
            "Left Leg": color(colors["leftLegColor3"]) ?? grey,
            "Right Leg": color(colors["rightLegColor3"]) ?? grey
        ]

        let assets: [(id: Int64, type: String)] = (json["assets"] as? [[String: Any]] ?? []).compactMap { a in
            guard let id = (a["id"] as? NSNumber)?.int64Value,
                  let type = (a["assetType"] as? [String: Any])?["name"] as? String else { return nil }
            return (id, type)
        }

        var loaded = 0
        var skipped = 0
        var shirt: UIImage?, pants: UIImage?, graphic: UIImage?, face: UIImage?

        for asset in assets {
            switch asset.type {
            case "Shirt":
                let m = await model(asset.id)
                shirt = await image(content(m?.descendants.first { $0.className == "Shirt" }, ["ShirtTemplate"]))
                if shirt != nil { loaded += 1 } else { skipped += 1 }
            case "Pants":
                let m = await model(asset.id)
                pants = await image(content(m?.descendants.first { $0.className == "Pants" }, ["PantsTemplate"]))
                if pants != nil { loaded += 1 } else { skipped += 1 }
            case "TShirt":
                let m = await model(asset.id)
                graphic = await image(content(m?.descendants.first { $0.className == "ShirtGraphic" }, ["Graphic"]))
                if graphic != nil { loaded += 1 } else { skipped += 1 }
            case "Face":
                let m = await model(asset.id)
                face = await image(content(m?.descendants.first { $0.className == "Decal" }, ["Texture"]))
                if face != nil { loaded += 1 } else { skipped += 1 }
            default:
                break
            }
        }

        let root = SCNNode()
        root.name = "avatar"
        var partNodes: [String: SCNNode] = [:]

        func boxNode(_ name: String, _ size: SIMD3<Float>, _ rects: [Face: CGRect]?) -> SCNNode {
            let base = partColors[name] ?? grey
            let box = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: 0.02)
            let order: [Face] = [.back, .right, .front, .left, .up, .down]
            box.materials = order.map { f in
                let m = SCNMaterial()
                m.lightingModel = .blinn
                m.specular.contents = UIColor(white: 0.08, alpha: 1)
                m.locksAmbientWithDiffuse = true
                let px = pixelSize(for: f, partSize: size)
                var layers: [UIImage] = []
                if let rects, let r = rects[f] {
                    let limbIsLeg = name.contains("Leg")
                    if name == "Torso" || limbIsLeg, let p = pants, let c = crop(p, r) { layers.append(c) }
                    if name == "Torso" || name.contains("Arm"), let s = shirt, let c = crop(s, r) { layers.append(c) }
                }
                if name == "Torso", f == .front, let g = graphic { layers.append(g) }
                m.diffuse.contents = layers.isEmpty ? SceneBuilder.uiColor(base) : compose(base: base, layers: layers, size: px)
                m.diffuse.mipFilter = .linear
                return m
            }
            let n = SCNNode(geometry: box)
            n.name = name
            return n
        }

        let torso = boxNode("Torso", SIMD3(2, 2, 1), torsoRects)
        torso.position = SCNVector3(0, 3, 0)
        root.addChildNode(torso)
        partNodes["Torso"] = torso

        let headMat = SCNMaterial()
        headMat.lightingModel = .blinn
        headMat.diffuse.contents = SceneBuilder.uiColor(partColors["Head"] ?? grey)
        headMat.specular.contents = UIColor(white: 0.08, alpha: 1)
        headMat.locksAmbientWithDiffuse = true
        let head = RobloxRig.headNode(diameter: 1.25, height: 1.25, material: headMat, face: true, faceImage: face)
        head.name = "Head"
        head.position = SCNVector3(0, 4.5, 0)
        root.addChildNode(head)
        partNodes["Head"] = head

        func limb(_ name: String, x: Float, pivotY: Float, rects: [Face: CGRect]) -> SCNNode {
            let pivot = SCNNode()
            pivot.position = SCNVector3(x, pivotY, 0)
            let part = boxNode(name, SIMD3(1, 2, 1), rects)
            part.position = SCNVector3(0, -1, 0)
            pivot.addChildNode(part)
            root.addChildNode(pivot)
            partNodes[name] = part
            return pivot
        }
        let limbs = RobloxRig.Limbs(
            leftArm: limb("Left Arm", x: -1.5, pivotY: 4, rects: leftLimbRects),
            rightArm: limb("Right Arm", x: 1.5, pivotY: 4, rects: rightLimbRects),
            leftLeg: limb("Left Leg", x: -0.5, pivotY: 2, rects: leftLimbRects),
            rightLeg: limb("Right Leg", x: 0.5, pivotY: 2, rects: rightLimbRects))

        for asset in assets where accessoryTypes.contains(asset.type) {
            if let accessory = await accessoryNode(asset.id, parts: partNodes) {
                accessory.parentNode.addChildNode(accessory.node)
                loaded += 1
            } else {
                skipped += 1
            }
        }

        return AvatarResult(node: root, limbs: limbs, loaded: loaded, skipped: skipped)
    }

    private static func pixelSize(for face: Face, partSize: SIMD3<Float>) -> CGSize {
        let k: CGFloat = 64
        switch face {
        case .front, .back: return CGSize(width: CGFloat(partSize.x) * k, height: CGFloat(partSize.y) * k)
        case .left, .right: return CGSize(width: CGFloat(partSize.z) * k, height: CGFloat(partSize.y) * k)
        case .up, .down: return CGSize(width: CGFloat(partSize.x) * k, height: CGFloat(partSize.z) * k)
        }
    }

    private static func crop(_ image: UIImage, _ rect: CGRect) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let sx = CGFloat(cg.width) / templateSize.width
        let sy = CGFloat(cg.height) / templateSize.height
        let r = CGRect(x: rect.minX * sx, y: rect.minY * sy, width: rect.width * sx, height: rect.height * sy).integral
        guard let piece = cg.cropping(to: r) else { return nil }
        return UIImage(cgImage: piece)
    }

    private static func compose(base: Color3, layers: [UIImage], size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            SceneBuilder.uiColor(base).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for l in layers { l.draw(in: CGRect(origin: .zero, size: size)) }
        }
    }

    private static func translation(_ v: SIMD3<Float>) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = SIMD4(v, 1)
        return m
    }

    private static func scaling(_ v: SIMD3<Float>) -> simd_float4x4 {
        simd_float4x4(diagonal: SIMD4(v, 1))
    }

    private static func accessoryNode(_ id: Int64, parts: [String: SCNNode]) async -> (node: SCNNode, parentNode: SCNNode)? {
        guard let tree = await model(id),
              let accessory = tree.descendants.first(where: { $0.className == "Accessory" || $0.className == "Hat" }),
              let handle = accessory.children.first(where: { $0.name == "Handle" }) else { return nil }

        var meshContent: String?
        var textureContent: String?
        var meshTransform = matrix_identity_float4x4
        var vertexColor = SIMD3<Float>(1, 1, 1)
        var fitSize: SIMD3<Float>?

        if let special = handle.children.first(where: { $0.className == "SpecialMesh" }) {
            let type = special["MeshType"]?.tokenValue ?? 5
            guard type == 5 else { return nil }
            meshContent = content(special, ["MeshId"])
            textureContent = content(special, ["TextureId"])
            let scale = special["Scale"]?.vector3Value ?? Vec3(x: 1, y: 1, z: 1)
            let offset = special["Offset"]?.vector3Value ?? .zero
            meshTransform = translation(offset.simd) * scaling(scale.simd)
            if let vc = special["VertexColor"]?.vector3Value { vertexColor = vc.simd }
        } else if handle.className == "MeshPart" {
            meshContent = content(handle, ["MeshId", "MeshID", "MeshContent"])
            textureContent = content(handle, ["TextureID", "TextureId", "TextureContent"])
            fitSize = handle.size.simd
        } else {
            return nil
        }

        guard let meshId = meshContent.flatMap(RobloxAssetImages.assetId(from:)),
              let meshData = await assetData(meshId),
              let mesh = RobloxMesh.parse(meshData) else { return nil }

        if let target = fitSize {
            let b = mesh.bounds
            var native = b.max - b.min
            if let initial = handle["InitialSize"]?.vector3Value { native = initial.simd }
            let s = SIMD3<Float>(native.x > 0.0001 ? target.x / native.x : 1,
                                 native.y > 0.0001 ? target.y / native.y : 1,
                                 native.z > 0.0001 ? target.z / native.z : 1)
            meshTransform = scaling(s)
        }

        let geometry = mesh.geometry()
        let material = SCNMaterial()
        material.lightingModel = .blinn
        material.isDoubleSided = true
        material.locksAmbientWithDiffuse = true
        material.specular.contents = UIColor(white: 0.1, alpha: 1)
        if let tex = await image(textureContent) {
            material.diffuse.contents = tex
            material.transparencyMode = .aOne
        } else {
            material.diffuse.contents = SceneBuilder.uiColor(handle.color)
        }
        if vertexColor != SIMD3(1, 1, 1) {
            material.multiply.contents = UIColor(red: CGFloat(vertexColor.x), green: CGFloat(vertexColor.y),
                                                 blue: CGFloat(vertexColor.z), alpha: 1)
        }
        let t = handle.transparency
        if t > 0 { material.transparency = CGFloat(1 - min(1, t)) }
        geometry.materials = [material]

        let meshNode = SCNNode(geometry: geometry)
        meshNode.simdTransform = meshTransform
        let handleNode = SCNNode()
        handleNode.name = "Accessory"
        handleNode.addChildNode(meshNode)

        if let att = handle.children.first(where: { $0.className == "Attachment" && attachmentParts[$0.name] != nil }),
           let spot = attachmentParts[att.name], let partNode = parts[spot.part] {
            handleNode.simdTransform = translation(spot.offset) * simd_inverse(att.cframe.matrix)
            return (handleNode, partNode)
        }
        guard let headNode = parts["Head"] else { return nil }
        let point = accessory["AttachmentPoint"]?.cframeValue ?? .identity
        handleNode.simdTransform = translation(SIMD3(0, 0.5, 0)) * simd_inverse(point.matrix)
        return (handleNode, headNode)
    }
}
