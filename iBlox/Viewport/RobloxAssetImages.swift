import UIKit

extension Notification.Name {
    static let robloxAssetImageLoaded = Notification.Name("robloxAssetImageLoaded")
}

enum RobloxAssetImages {
    private static var memory: [Int64: UIImage] = [:]
    private static var loading: Set<Int64> = []
    private static var failed: Set<Int64> = []
    private(set) static var version = 0

    static func assetId(from content: String) -> Int64? {
        let s = content.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("rbxasset://") { return nil }
        if let r = s.range(of: "rbxassetid://") {
            return Int64(s[r.upperBound...].prefix { $0.isNumber })
        }
        if let r = s.range(of: "id=", options: .caseInsensitive) {
            return Int64(s[r.upperBound...].prefix { $0.isNumber })
        }
        if s.allSatisfy(\.isNumber) { return Int64(s) }
        return nil
    }

    private static var diskFolder: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("assets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func image(for content: String) -> UIImage? {
        guard let id = assetId(from: content) else { return nil }
        if let img = memory[id] { return img }
        let file = diskFolder.appendingPathComponent("\(id).png")
        if let img = UIImage(contentsOfFile: file.path) {
            memory[id] = img
            return img
        }
        request(id, file: file)
        return nil
    }

    private static func request(_ id: Int64, file: URL) {
        guard !loading.contains(id), !failed.contains(id) else { return }
        loading.insert(id)
        Task { @MainActor in
            let data = await thumbnailData(id)
            loading.remove(id)
            guard let data, let img = UIImage(data: data) else { failed.insert(id); return }
            try? data.write(to: file, options: .atomic)
            memory[id] = img
            version += 1
            NotificationCenter.default.post(name: .robloxAssetImageLoaded, object: nil)
        }
    }

    static func thumbnailData(_ id: Int64) async -> Data? {
        let url = URL(string: "https://thumbnails.roblox.com/v1/assets?assetIds=\(id)&returnPolicy=PlaceHolder&size=420x420&format=Png&isCircular=false")!
        for attempt in 0..<5 {
            guard let (data, _) = try? await RobloxAPI.session.data(from: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let first = (json["data"] as? [[String: Any]])?.first else { return nil }
            let state = first["state"] as? String ?? ""
            if state == "Completed", let s = first["imageUrl"] as? String, let imageURL = URL(string: s) {
                return try? await RobloxAPI.session.data(from: imageURL).0
            }
            if state != "Pending" { return nil }
            try? await Task.sleep(nanoseconds: UInt64(800_000_000 + attempt * 600_000_000))
        }
        return nil
    }

    static func composite(base: Color3, texture: UIImage, tint: Color3, opacity: Double, size: Int = 256) -> UIImage? {
        guard let cg = texture.cgImage else { return nil }
        var px = [UInt8](repeating: 0, count: size * size * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let drawn: Bool = px.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: size * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return nil }
        let baseRGB = [base.r, base.g, base.b]
        let tintRGB = [tint.r, tint.g, tint.b]
        let keep = max(0, min(1, opacity))
        for i in stride(from: 0, to: px.count, by: 4) {
            let a = Double(px[i + 3]) / 255
            let mix = a * keep
            for c in 0..<3 {
                let texColor = a > 0 ? Double(px[i + c]) / 255 / a : 0
                let value = baseRGB[c] * (1 - mix) + texColor * tintRGB[c] * mix
                px[i + c] = UInt8(max(0, min(255, value * 255)))
            }
            px[i + 3] = 255
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let out = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                                space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: out)
    }
}
