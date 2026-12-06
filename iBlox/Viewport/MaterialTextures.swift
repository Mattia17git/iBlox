import UIKit

enum MaterialTextures {
    private static var patternCache: [RobloxMaterial: UIImage] = [:]
    private static var tintCache: [String: UIImage] = [:]
    private static let size = 128

    static func studsPerTile(_ m: RobloxMaterial) -> Double {
        switch m {
        case .sand, .fabric, .diamondPlate, .foil: return 2
        case .plastic, .wood, .granite, .pebble, .grass, .metal: return 4
        default: return 8
        }
    }

    static func hasPattern(_ m: RobloxMaterial) -> Bool {
        switch m {
        case .smoothPlastic, .neon, .glass, .forceField: return false
        default: return true
        }
    }

    static func tinted(_ m: RobloxMaterial, color: Color3) -> UIImage? {
        guard hasPattern(m) else { return nil }
        let key = "\(m.rawValue)-\(color.packed)"
        if let cached = tintCache[key] { return cached }
        guard let pattern = pattern(m) else { return nil }
        let s = CGSize(width: size, height: size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: s, format: format).image { ctx in
            SceneBuilder.uiColor(color).setFill()
            ctx.fill(CGRect(origin: .zero, size: s))
            pattern.draw(in: CGRect(origin: .zero, size: s), blendMode: .multiply, alpha: 1)
        }
        tintCache[key] = img
        return img
    }

    static func pattern(_ m: RobloxMaterial) -> UIImage? {
        if let cached = patternCache[m] { return cached }
        let noise = Noise(seed: UInt64(m.rawValue) &* 2_654_435_761)
        let img = render { u, v in shade(m, u, v, noise) }
        patternCache[m] = img
        return img
    }

    private static func frac(_ x: Double) -> Double { x - floor(x) }

    private static func shade(_ m: RobloxMaterial, _ u: Double, _ v: Double, _ n: Noise) -> Double {
        switch m {
        case .plastic:
            return 1 - 0.06 * n.fbm(u, v, 8)
        case .wood:
            let grain = sin((v * 6 + n.fbm(u, v, 4) * 2.5) * 2 * .pi)
            return 0.82 + 0.12 * (0.5 + 0.5 * grain) - 0.06 * n.value(u, v, 64, 4)
        case .woodPlanks:
            let row = Int(floor(v * 4))
            let lx = frac(u + (row % 2 == 0 ? 0 : 0.5))
            let ly = frac(v * 4)
            let seam = (ly < 0.035 || lx < 0.012) ? 0.6 : 1.0
            let grain = sin((v * 24 + n.fbm(u, v, 4) * 2) * 2 * .pi)
            return seam * (0.8 + 0.1 * (0.5 + 0.5 * grain) + 0.1 * n.hash(row, 7))
        case .brick:
            let row = Int(floor(v * 4))
            let shifted = u + (row % 2 == 0 ? 0 : 0.25)
            let lx = frac(shifted * 2)
            let ly = frac(v * 4)
            if ly < 0.1 || lx < 0.05 { return 0.8 + 0.08 * n.fbm(u, v, 32, 2) }
            let brick = Int(floor(shifted * 2)) % 2
            return 0.72 + 0.14 * n.hash(brick, row) + 0.12 * n.fbm(u, v, 16)
        case .concrete:
            return 0.8 + 0.2 * n.fbm(u, v, 8)
        case .slate:
            let crack = abs(n.value(u, v, 6, 6) - 0.5) < 0.015 ? 0.72 : 1.0
            return (0.7 + 0.3 * n.fbm(u, v, 4)) * crack
        case .granite:
            return 0.72 + 0.18 * n.value(u, v, 64, 64) + 0.1 * n.fbm(u, v, 8)
        case .marble:
            let vein = abs(sin((u * 2 + n.fbm(u, v, 4) * 3) * .pi))
            return 0.76 + 0.24 * pow(vein, 0.35)
        case .pebble:
            let w = n.worley(u, v, 6)
            return (w.1 - w.0) < 0.07 ? 0.66 : 0.8 + 0.2 * (1 - min(1, w.0))
        case .cobblestone:
            let w = n.worley(u, v, 4)
            let edge = min(1, (w.1 - w.0) / 0.12)
            return 0.52 + 0.42 * edge * (0.85 + 0.15 * n.fbm(u, v, 8))
        case .grass:
            return 0.66 + 0.22 * n.fbm(u, v, 16) + 0.12 * n.value(u, v, 64, 64)
        case .sand:
            return 0.85 + 0.09 * n.value(u, v, 64, 64) + 0.06 * n.fbm(u, v, 4)
        case .fabric:
            let a = 0.5 + 0.5 * sin(u * 2 * .pi * 16)
            let b = 0.5 + 0.5 * sin(v * 2 * .pi * 16)
            return 0.8 + 0.12 * max(a, b) + 0.08 * n.value(u, v, 64, 64)
        case .metal:
            return 0.84 + 0.12 * n.value(u, v, 2, 64) + 0.04 * n.value(u, v, 64, 64)
        case .diamondPlate:
            let x = frac(u * 8) - 0.5
            let y = frac(v * 8) - 0.5
            let flip = (Int(floor(u * 8)) + Int(floor(v * 8))) % 2 == 0
            let a = flip ? x : y, b = flip ? y : x
            let raised = abs(a) * 0.45 + abs(b) < 0.2
            return (raised ? 1.0 : 0.78) * (0.94 + 0.06 * n.value(u, v, 32, 32))
        case .corrodedMetal:
            return 0.55 + 0.45 * min(1, n.fbm(u, v, 4, 5) * 1.3)
        case .foil:
            return 0.82 + 0.18 * n.fbm(u, v, 16, 3)
        case .ice:
            return 0.9 + 0.1 * n.fbm(u, v, 4)
        case .smoothPlastic, .neon, .glass, .forceField:
            return 1
        }
    }

    private static func render(_ f: (Double, Double) -> Double) -> UIImage? {
        var px = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size {
            for x in 0..<size {
                let value = max(0, min(1, f(Double(x) / Double(size), Double(y) / Double(size))))
                let b = UInt8(value * 255)
                let i = (y * size + x) * 4
                px[i] = b
                px[i + 1] = b
                px[i + 2] = b
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let cg = CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct Noise {
    let seed: UInt64

    func hash(_ x: Int, _ y: Int) -> Double {
        var h = seed ^ (UInt64(bitPattern: Int64(x)) &* 0x9E37_79B9_7F4A_7C15) ^ (UInt64(bitPattern: Int64(y)) &* 0xC2B2_AE3D_27D4_EB4F)
        h ^= h >> 33
        h &*= 0xFF51_AFD7_ED55_8CCD
        h ^= h >> 33
        h &*= 0xC4CE_B9FE_1A85_EC53
        h ^= h >> 33
        return Double(h >> 11) / 9_007_199_254_740_992.0
    }

    private func wrap(_ a: Int, _ p: Int) -> Int { ((a % p) + p) % p }

    func value(_ u: Double, _ v: Double, _ px: Int, _ py: Int) -> Double {
        let x = u * Double(px), y = v * Double(py)
        let x0 = Int(floor(x)), y0 = Int(floor(y))
        let fx = x - Double(x0), fy = y - Double(y0)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)
        let a = hash(wrap(x0, px), wrap(y0, py))
        let b = hash(wrap(x0 + 1, px), wrap(y0, py))
        let c = hash(wrap(x0, px), wrap(y0 + 1, py))
        let d = hash(wrap(x0 + 1, px), wrap(y0 + 1, py))
        let top = a + (b - a) * sx
        let bottom = c + (d - c) * sx
        return top + (bottom - top) * sy
    }

    func fbm(_ u: Double, _ v: Double, _ period: Int, _ octaves: Int = 4) -> Double {
        var sum = 0.0, amp = 0.5, total = 0.0, p = period
        for _ in 0..<octaves {
            sum += value(u, v, p, p) * amp
            total += amp
            amp *= 0.5
            p *= 2
        }
        return sum / total
    }

    func worley(_ u: Double, _ v: Double, _ cells: Int) -> (Double, Double) {
        let x = u * Double(cells), y = v * Double(cells)
        let cx = Int(floor(x)), cy = Int(floor(y))
        var f1 = 9.0, f2 = 9.0
        for dy in -1...1 {
            for dx in -1...1 {
                let gx = cx + dx, gy = cy + dy
                let wx = wrap(gx, cells), wy = wrap(gy, cells)
                let px = Double(gx) + hash(wx, wy + 1000)
                let py = Double(gy) + hash(wx + 1000, wy)
                let d = ((px - x) * (px - x) + (py - y) * (py - y)).squareRoot()
                if d < f1 { f2 = f1; f1 = d } else if d < f2 { f2 = d }
            }
        }
        return (f1, f2)
    }
}
