import Foundation
import SceneKit
import SceneKit.ModelIO
import ModelIO

enum AvatarLoaderError: LocalizedError {
    case notReady
    case badData

    var errorDescription: String? {
        switch self {
        case .notReady: return "Roblox is still generating your 3D avatar. Try again in a moment."
        case .badData: return "Couldn't read the 3D avatar from Roblox."
        }
    }
}

enum AvatarLoader {
    private static let session = RobloxAPI.session

    static func cdnURL(_ hash: String) -> URL? {
        if hash.hasPrefix("http") { return URL(string: hash) }
        var i: UInt32 = 31
        for c in hash.utf8.prefix(32) { i ^= UInt32(c) }
        return URL(string: "https://t\(i % 8).rbxcdn.com/\(hash)")
    }

    private static func json(_ url: URL) async throws -> [String: Any] {
        let (data, response) = try await session.data(from: url)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code),
              let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AvatarLoaderError.badData
        }
        return obj
    }

    private static func manifestURL(userId: Int64) async throws -> URL {
        let url = URL(string: "https://thumbnails.roblox.com/v1/users/avatar-3d?userId=\(userId)")!
        for attempt in 0..<6 {
            let obj = try await json(url)
            let state = obj["state"] as? String ?? ""
            if state == "Completed", let s = obj["imageUrl"] as? String, let u = URL(string: s) { return u }
            if state == "Blocked" || state == "Error" { break }
            try await Task.sleep(nanoseconds: UInt64(1_000_000_000 + attempt * 500_000_000))
        }
        throw AvatarLoaderError.notReady
    }

    private static func download(_ hash: String) async throws -> Data {
        guard let url = cdnURL(hash) else { throw AvatarLoaderError.badData }
        let (data, response) = try await session.data(from: url)
        guard ((response as? HTTPURLResponse)?.statusCode ?? 0) < 300 else { throw AvatarLoaderError.badData }
        return data
    }

    private static func vec(_ any: Any?) -> SIMD3<Float>? {
        guard let d = any as? [String: Any] else { return nil }
        func f(_ k: String) -> Float { Float((d[k] as? NSNumber)?.doubleValue ?? 0) }
        return SIMD3(f("x"), f("y"), f("z"))
    }

    static func load(userId: Int64) async throws -> SCNNode {
        let manifest = try await json(try await manifestURL(userId: userId))
        guard let objHash = manifest["obj"] as? String, let mtlHash = manifest["mtl"] as? String else {
            throw AvatarLoaderError.badData
        }
        let textures = manifest["textures"] as? [String] ?? []

        let fm = FileManager.default
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let safeName = objHash.split(separator: "/").last.map(String.init) ?? "avatar"
        let dir = caches.appendingPathComponent("avatars/\(userId)/\(safeName)", isDirectory: true)
        let objURL = dir.appendingPathComponent("avatar.obj")

        if !fm.fileExists(atPath: objURL.path) {
            try? fm.removeItem(at: dir)
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)

            var texNames: [String: String] = [:]
            for (i, hash) in textures.enumerated() {
                let name = "tex\(i).png"
                texNames[hash] = name
                try await download(hash).write(to: dir.appendingPathComponent(name))
            }

            var mtl = String(decoding: try await download(mtlHash), as: UTF8.self)
            for (hash, name) in texNames {
                mtl = mtl.replacingOccurrences(of: hash, with: name)
            }
            try Data(mtl.utf8).write(to: dir.appendingPathComponent("avatar.mtl"))

            let objText = String(decoding: try await download(objHash), as: UTF8.self)
            let fixed = objText.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
                line.hasPrefix("mtllib") ? "mtllib avatar.mtl" : String(line)
            }.joined(separator: "\n")
            try Data(fixed.utf8).write(to: objURL)
        }

        let asset = MDLAsset(url: objURL)
        asset.loadTextures()
        let loaded = SCNScene(mdlAsset: asset)
        let model = SCNNode()
        for child in loaded.rootNode.childNodes { model.addChildNode(child) }
        model.enumerateHierarchy { node, _ in
            node.geometry?.materials.forEach { m in
                m.lightingModel = .blinn
                m.locksAmbientWithDiffuse = true
                m.isDoubleSided = true
            }
        }

        let (minB, maxB) = model.boundingBox
        let lo = SIMD3<Float>(minB.x, minB.y, minB.z)
        let hi = SIMD3<Float>(maxB.x, maxB.y, maxB.z)
        guard simd_length(hi - lo) > 0.1 else { throw AvatarLoaderError.badData }
        let center = (lo + hi) / 2
        model.simdPosition = SIMD3(-center.x, -lo.y, -center.z)

        let height = hi.y - lo.y
        let scaleNode = SCNNode()
        let scale: Float = height > 20 ? 5.5 / height : 1
        scaleNode.simdScale = SIMD3(repeating: scale)
        scaleNode.addChildNode(model)

        let root = SCNNode()
        root.name = "avatar"
        root.addChildNode(scaleNode)
        if let cam = vec((manifest["camera"] as? [String: Any])?["position"]) {
            let aabbMin = vec((manifest["aabb"] as? [String: Any])?["min"]) ?? lo
            let aabbMax = vec((manifest["aabb"] as? [String: Any])?["max"]) ?? hi
            let mid = (aabbMin + aabbMax) / 2
            let dx = cam.x - mid.x, dz = cam.z - mid.z
            if abs(dx) + abs(dz) > 0.01 {
                let facing = atan2(dx, dz)
                scaleNode.simdOrientation = simd_quatf(angle: Float.pi - facing, axis: SIMD3(0, 1, 0))
            }
        }
        return root
    }
}
