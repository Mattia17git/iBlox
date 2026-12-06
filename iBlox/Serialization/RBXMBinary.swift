import Foundation

enum LZ4 {
    static func decompressBlock(_ src: [UInt8], size: Int) -> [UInt8]? {
        var out = [UInt8]()
        out.reserveCapacity(size)
        var i = 0
        let n = src.count
        while i < n {
            let token = Int(src[i]); i += 1
            var literal = token >> 4
            if literal == 15 {
                while i < n {
                    let b = Int(src[i]); i += 1
                    literal += b
                    if b != 255 { break }
                }
            }
            guard i + literal <= n else { return nil }
            out.append(contentsOf: src[i..<(i + literal)])
            i += literal
            if i >= n { break }
            guard i + 1 < n else { return nil }
            let offset = Int(src[i]) | (Int(src[i + 1]) << 8)
            i += 2
            var match = token & 15
            if match == 15 {
                while i < n {
                    let b = Int(src[i]); i += 1
                    match += b
                    if b != 255 { break }
                }
            }
            match += 4
            let start = out.count - offset
            guard offset > 0, start >= 0 else { return nil }
            for k in 0..<match { out.append(out[start + k]) }
        }
        return out.count == size ? out : nil
    }
}

enum Gzip {
    static func inflateIfNeeded(_ data: Data) -> Data {
        let b = [UInt8](data.prefix(10))
        guard b.count == 10, b[0] == 0x1F, b[1] == 0x8B, b[2] == 8 else { return data }
        let bytes = [UInt8](data)
        let flags = b[3]
        var p = 10
        if flags & 4 != 0, p + 2 <= bytes.count { p += 2 + Int(bytes[p]) + (Int(bytes[p + 1]) << 8) }
        if flags & 8 != 0 { while p < bytes.count && bytes[p] != 0 { p += 1 }; p += 1 }
        if flags & 16 != 0 { while p < bytes.count && bytes[p] != 0 { p += 1 }; p += 1 }
        if flags & 2 != 0 { p += 2 }
        guard p < bytes.count - 8 else { return data }
        let raw = Data(bytes[p..<(bytes.count - 8)])
        if let out = try? (raw as NSData).decompressed(using: .zlib) as Data { return out }
        return data
    }
}

enum RBXMError: Error { case invalid }

final class RBXMBinaryReader {
    private static let rotations: [UInt8: [Double]] = [
        0x02: [1, 0, 0, 0, 1, 0, 0, 0, 1], 0x03: [1, 0, 0, 0, 0, -1, 0, 1, 0],
        0x05: [1, 0, 0, 0, -1, 0, 0, 0, -1], 0x06: [1, 0, 0, 0, 0, 1, 0, -1, 0],
        0x07: [0, 1, 0, 1, 0, 0, 0, 0, -1], 0x09: [0, 0, 1, 1, 0, 0, 0, 1, 0],
        0x0a: [0, -1, 0, 1, 0, 0, 0, 0, 1], 0x0c: [0, 0, -1, 1, 0, 0, 0, -1, 0],
        0x0d: [0, 1, 0, 0, 0, 1, 1, 0, 0], 0x0e: [0, 0, -1, 0, 1, 0, 1, 0, 0],
        0x10: [0, -1, 0, 0, 0, -1, 1, 0, 0], 0x11: [0, 0, 1, 0, -1, 0, 1, 0, 0],
        0x14: [-1, 0, 0, 0, 1, 0, 0, 0, -1], 0x15: [-1, 0, 0, 0, 0, 1, 0, 1, 0],
        0x17: [-1, 0, 0, 0, -1, 0, 0, 0, 1], 0x18: [-1, 0, 0, 0, 0, -1, 0, -1, 0],
        0x19: [0, 1, 0, -1, 0, 0, 0, 0, 1], 0x1b: [0, 0, -1, -1, 0, 0, 0, 1, 0],
        0x1c: [0, -1, 0, -1, 0, 0, 0, 0, -1], 0x1e: [0, 0, 1, -1, 0, 0, 0, -1, 0],
        0x1f: [0, 1, 0, 0, 0, -1, -1, 0, 0], 0x20: [0, 0, 1, 0, 1, 0, -1, 0, 0],
        0x22: [0, -1, 0, 0, 0, 1, -1, 0, 0], 0x23: [0, 0, -1, 0, -1, 0, -1, 0, 0]
    ]

    private var classes: [UInt32: [Int32]] = [:]
    private var instances: [Int32: Instance] = [:]
    private var order: [Int32] = []

    static func read(_ data: Data) throws -> Instance {
        let reader = RBXMBinaryReader()
        return try reader.parse([UInt8](data))
    }

    private func u32(_ b: [UInt8], _ p: Int) -> UInt32 {
        UInt32(b[p]) | UInt32(b[p + 1]) << 8 | UInt32(b[p + 2]) << 16 | UInt32(b[p + 3]) << 24
    }

    private func interleaved(_ b: [UInt8], _ p: Int, _ n: Int) -> [UInt32]? {
        guard p + n * 4 <= b.count else { return nil }
        return (0..<n).map { i in
            UInt32(b[p + i]) << 24 | UInt32(b[p + n + i]) << 16 | UInt32(b[p + 2 * n + i]) << 8 | UInt32(b[p + 3 * n + i])
        }
    }

    private func zigzag(_ x: UInt32) -> Int32 {
        Int32(bitPattern: (x >> 1) ^ (0 &- (x & 1)))
    }

    private func robloxFloat(_ x: UInt32) -> Double {
        Double(Float(bitPattern: (x >> 1) | (x << 31)))
    }

    private func referents(_ b: [UInt8], _ p: Int, _ n: Int) -> [Int32]? {
        guard let raw = interleaved(b, p, n) else { return nil }
        var acc: Int32 = 0
        return raw.map { acc = acc &+ zigzag($0); return acc }
    }

    private func floats(_ b: [UInt8], _ p: Int, _ n: Int) -> [Double]? {
        interleaved(b, p, n)?.map(robloxFloat)
    }

    private func parse(_ b: [UInt8]) throws -> Instance {
        guard b.count > 32, Array(b[0..<8]) == Array("<roblox!".utf8) else { throw RBXMError.invalid }
        var p = 32
        while p + 16 <= b.count {
            let name = String(decoding: b[p..<(p + 4)], as: UTF8.self)
            let compressed = Int(u32(b, p + 4))
            let size = Int(u32(b, p + 8))
            let length = compressed == 0 ? size : compressed
            guard p + 16 + length <= b.count else { throw RBXMError.invalid }
            let raw = Array(b[(p + 16)..<(p + 16 + length)])
            p += 16 + length
            if name.hasPrefix("END") { break }
            var chunk = raw
            if compressed != 0 {
                if raw.count >= 4 && raw[0] == 0x28 && raw[1] == 0xB5 && raw[2] == 0x2F && raw[3] == 0xFD { continue }
                guard let out = LZ4.decompressBlock(raw, size: size) else { throw RBXMError.invalid }
                chunk = out
            }
            switch name {
            case "INST": readInst(chunk)
            case "PROP": readProp(chunk)
            case "PRNT": readParents(chunk)
            default: break
            }
        }
        let root = Instance("DataModel", name: "Model")
        for ref in order {
            guard let inst = instances[ref] else { continue }
            if inst.parent == nil { root.addChild(inst) }
        }
        return root
    }

    private func readString(_ b: [UInt8], _ p: inout Int) -> String? {
        guard p + 4 <= b.count else { return nil }
        let len = Int(u32(b, p))
        guard p + 4 + len <= b.count else { return nil }
        let s = String(decoding: b[(p + 4)..<(p + 4 + len)], as: UTF8.self)
        p += 4 + len
        return s
    }

    private func readInst(_ b: [UInt8]) {
        guard b.count >= 8 else { return }
        var p = 4
        let classId = u32(b, 0)
        guard let className = readString(b, &p), p + 5 <= b.count else { return }
        let count = Int(u32(b, p + 1))
        p += 5
        guard let refs = referents(b, p, count) else { return }
        classes[classId] = refs
        for r in refs {
            let inst = Instance(className)
            inst.removeProperty("Name")
            instances[r] = inst
            order.append(r)
        }
    }

    private func readProp(_ b: [UInt8]) {
        guard b.count >= 9 else { return }
        var p = 4
        let classId = u32(b, 0)
        guard let refs = classes[classId], let propName = readString(b, &p), p < b.count else { return }
        let type = b[p]
        p += 1
        let n = refs.count
        var values: [PropertyValue] = []
        switch type {
        case 0x01:
            for _ in 0..<n {
                guard let s = readString(b, &p) else { return }
                values.append(.string(s))
            }
        case 0x02:
            guard p + n <= b.count else { return }
            values = (0..<n).map { .bool(b[p + $0] != 0) }
        case 0x03:
            guard let raw = interleaved(b, p, n) else { return }
            values = raw.map { .int(Int(zigzag($0))) }
        case 0x04:
            guard let f = floats(b, p, n) else { return }
            values = f.map { .float($0) }
        case 0x0C:
            guard let r = floats(b, p, n), let g = floats(b, p + 4 * n, n), let bl = floats(b, p + 8 * n, n) else { return }
            values = (0..<n).map { .color3(Color3(r: r[$0], g: g[$0], b: bl[$0])) }
        case 0x0E:
            guard let x = floats(b, p, n), let y = floats(b, p + 4 * n, n), let z = floats(b, p + 8 * n, n) else { return }
            values = (0..<n).map { .vector3(Vec3(x: x[$0], y: y[$0], z: z[$0])) }
        case 0x10:
            var rots: [[Double]] = []
            for _ in 0..<n {
                guard p < b.count else { return }
                let id = b[p]
                p += 1
                if id == 0 {
                    guard p + 36 <= b.count else { return }
                    rots.append((0..<9).map { k in Double(Float(bitPattern: u32(b, p + k * 4))) })
                    p += 36
                } else {
                    rots.append(Self.rotations[id] ?? [1, 0, 0, 0, 1, 0, 0, 0, 1])
                }
            }
            guard let x = floats(b, p, n), let y = floats(b, p + 4 * n, n), let z = floats(b, p + 8 * n, n) else { return }
            values = (0..<n).map { .cframe(CFrame(position: Vec3(x: x[$0], y: y[$0], z: z[$0]), r: rots[$0])) }
        case 0x12:
            guard let raw = interleaved(b, p, n) else { return }
            values = raw.map { .token(Int($0)) }
        case 0x1A:
            guard p + 3 * n <= b.count else { return }
            values = (0..<n).map { .color3uint8(Color3(r8: Int(b[p + $0]), g8: Int(b[p + n + $0]), b8: Int(b[p + 2 * n + $0]))) }
        default:
            return
        }
        guard values.count == n else { return }
        let key = propName == "Size" ? "size" : propName
        for (r, v) in zip(refs, values) { instances[r]?.set(key, v) }
    }

    private func readParents(_ b: [UInt8]) {
        guard b.count >= 5 else { return }
        let n = Int(u32(b, 1))
        guard let children = referents(b, 5, n), let parents = referents(b, 5 + 4 * n, n) else { return }
        for (c, par) in zip(children, parents) {
            guard let child = instances[c], let parent = instances[par] else { continue }
            parent.addChild(child)
        }
    }
}
