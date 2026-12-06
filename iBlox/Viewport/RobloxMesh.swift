import Foundation
import SceneKit

struct RobloxMesh {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    var uvs: [SIMD2<Float>] = []
    var indices: [UInt32] = []

    var bounds: (min: SIMD3<Float>, max: SIMD3<Float>) {
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        for p in positions { lo = simd_min(lo, p); hi = simd_max(hi, p) }
        return (lo, hi)
    }

    func geometry() -> SCNGeometry {
        let v = SCNGeometrySource(vertices: positions.map { SCNVector3($0.x, $0.y, $0.z) })
        let n = SCNGeometrySource(normals: normals.map { SCNVector3($0.x, $0.y, $0.z) })
        let t = SCNGeometrySource(textureCoordinates: uvs.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) })
        let e = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [v, n, t], elements: [e])
    }

    static func parse(_ data: Data) -> RobloxMesh? {
        let b = [UInt8](data)
        guard b.count > 13, let newline = b.firstIndex(of: 0x0A) else { return nil }
        let header = String(decoding: b[0..<newline], as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard header.hasPrefix("version ") else { return nil }
        let version = String(header.dropFirst(8))
        let body = newline + 1
        switch version.first {
        case "1": return parseText(b, from: body, legacyScale: version == "1.00")
        case "2", "3", "4", "5": return parseBinary(b, from: body, major: Int(String(version.first!)) ?? 2)
        case "6", "7": return parseChunked(b, from: body)
        default: return nil
        }
    }

    private static func f32(_ b: [UInt8], _ p: Int) -> Float {
        Float(bitPattern: UInt32(b[p]) | UInt32(b[p + 1]) << 8 | UInt32(b[p + 2]) << 16 | UInt32(b[p + 3]) << 24)
    }

    private static func u32(_ b: [UInt8], _ p: Int) -> Int {
        Int(UInt32(b[p]) | UInt32(b[p + 1]) << 8 | UInt32(b[p + 2]) << 16 | UInt32(b[p + 3]) << 24)
    }

    private static func u16(_ b: [UInt8], _ p: Int) -> Int {
        Int(UInt16(b[p]) | UInt16(b[p + 1]) << 8)
    }

    private static func parseText(_ b: [UInt8], from start: Int, legacyScale: Bool) -> RobloxMesh? {
        let text = String(decoding: b[start...], as: UTF8.self)
        guard let lineEnd = text.firstIndex(of: "\n") else { return nil }
        let rest = text[text.index(after: lineEnd)...]
        var numbers: [Float] = []
        numbers.reserveCapacity(rest.count / 6)
        var current = ""
        for ch in rest {
            if ch.isNumber || ch == "-" || ch == "." || ch == "e" || ch == "E" || ch == "+" {
                current.append(ch)
            } else if !current.isEmpty {
                if let v = Float(current) { numbers.append(v) }
                current = ""
            }
        }
        if let v = Float(current) { numbers.append(v) }
        let scale: Float = legacyScale ? 0.5 : 1
        var mesh = RobloxMesh()
        var k = 0
        while k + 9 <= numbers.count {
            mesh.positions.append(SIMD3(numbers[k], numbers[k + 1], numbers[k + 2]) * scale)
            mesh.normals.append(SIMD3(numbers[k + 3], numbers[k + 4], numbers[k + 5]))
            mesh.uvs.append(SIMD2(numbers[k + 6], numbers[k + 7]))
            k += 9
        }
        let count = mesh.positions.count - mesh.positions.count % 3
        mesh.indices = (0..<UInt32(count)).map { $0 }
        return mesh.positions.isEmpty ? nil : mesh
    }

    private static func readVertices(_ b: [UInt8], at p: Int, count: Int, stride: Int, into mesh: inout RobloxMesh) -> Bool {
        guard stride >= 32, p + count * stride <= b.count else { return false }
        mesh.positions.reserveCapacity(count)
        for i in 0..<count {
            let o = p + i * stride
            mesh.positions.append(SIMD3(f32(b, o), f32(b, o + 4), f32(b, o + 8)))
            mesh.normals.append(SIMD3(f32(b, o + 12), f32(b, o + 16), f32(b, o + 20)))
            mesh.uvs.append(SIMD2(f32(b, o + 24), f32(b, o + 28)))
        }
        return true
    }

    private static func readFaces(_ b: [UInt8], at p: Int, from first: Int, to last: Int, vertexCount: Int, into mesh: inout RobloxMesh) -> Bool {
        guard p + last * 12 <= b.count, first <= last else { return false }
        mesh.indices.reserveCapacity((last - first) * 3)
        for f in first..<last {
            let o = p + f * 12
            let a = u32(b, o), c = u32(b, o + 4), d = u32(b, o + 8)
            guard a < vertexCount, c < vertexCount, d < vertexCount else { continue }
            mesh.indices.append(contentsOf: [UInt32(a), UInt32(c), UInt32(d)])
        }
        return !mesh.indices.isEmpty
    }

    private static func parseBinary(_ b: [UInt8], from start: Int, major: Int) -> RobloxMesh? {
        guard start + 12 <= b.count else { return nil }
        let headerSize = u16(b, start)
        var vertexStride = 40
        var vertexCount = 0
        var faceCount = 0
        var lodCount = 0
        var boneCount = 0
        switch major {
        case 2:
            vertexStride = Int(b[start + 2])
            vertexCount = u32(b, start + 4)
            faceCount = u32(b, start + 8)
        case 3:
            guard start + 16 <= b.count else { return nil }
            vertexStride = Int(b[start + 2])
            lodCount = u16(b, start + 6)
            vertexCount = u32(b, start + 8)
            faceCount = u32(b, start + 12)
        default:
            guard start + 24 <= b.count else { return nil }
            vertexCount = u32(b, start + 4)
            faceCount = u32(b, start + 8)
            lodCount = u16(b, start + 12)
            boneCount = u16(b, start + 14)
        }
        var p = start + headerSize
        var mesh = RobloxMesh()
        guard readVertices(b, at: p, count: vertexCount, stride: vertexStride, into: &mesh) else { return nil }
        p += vertexCount * vertexStride
        if major >= 4 && boneCount > 0 { p += vertexCount * 8 }
        let facesStart = p
        var first = 0, last = faceCount
        if lodCount >= 2 {
            let lodStart = facesStart + faceCount * 12
            if lodStart + lodCount * 4 <= b.count {
                let l0 = u32(b, lodStart), l1 = u32(b, lodStart + 4)
                if l0 < l1 && l1 <= faceCount { first = l0; last = l1 }
            }
        }
        guard readFaces(b, at: facesStart, from: first, to: last, vertexCount: vertexCount, into: &mesh) else { return nil }
        return mesh
    }

    private static func parseChunked(_ b: [UInt8], from start: Int) -> RobloxMesh? {
        var p = start
        while p + 16 <= b.count {
            let type = String(decoding: b[p..<(p + 8)], as: UTF8.self)
            let version = u32(b, p + 8)
            let size = u32(b, p + 12)
            let data = p + 16
            guard data + size <= b.count else { return nil }
            if type.hasPrefix("COREMESH") && version == 1 {
                let vertexCount = u32(b, data)
                var mesh = RobloxMesh()
                guard readVertices(b, at: data + 4, count: vertexCount, stride: 40, into: &mesh) else { return nil }
                let facesAt = data + 4 + vertexCount * 40
                guard facesAt + 4 <= b.count else { return nil }
                let faceCount = u32(b, facesAt)
                guard readFaces(b, at: facesAt + 4, from: 0, to: faceCount, vertexCount: vertexCount, into: &mesh) else { return nil }
                return mesh
            }
            p = data + size
        }
        return nil
    }
}
