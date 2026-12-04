import Foundation
import simd

struct Vec3: Equatable, Codable {
    var x: Double
    var y: Double
    var z: Double

    static let zero = Vec3(x: 0, y: 0, z: 0)

    var simd: SIMD3<Float> { SIMD3(Float(x), Float(y), Float(z)) }
    init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }
    init(_ v: SIMD3<Float>) { x = Double(v.x); y = Double(v.y); z = Double(v.z) }

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
    static func * (a: Vec3, s: Double) -> Vec3 { Vec3(x: a.x * s, y: a.y * s, z: a.z * s) }

    subscript(i: Int) -> Double {
        get { i == 0 ? x : (i == 1 ? y : z) }
        set { if i == 0 { x = newValue } else if i == 1 { y = newValue } else { z = newValue } }
    }
}

struct Color3: Equatable, Codable {
    var r: Double
    var g: Double
    var b: Double

    static let mediumStoneGrey = Color3(r8: 163, g8: 162, b8: 165)
    static let white = Color3(r: 1, g: 1, b: 1)

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(r8: Int, g8: Int, b8: Int) { r = Double(r8) / 255; g = Double(g8) / 255; b = Double(b8) / 255 }

    init(packed: UInt32) {
        self.init(r8: Int((packed >> 16) & 0xFF), g8: Int((packed >> 8) & 0xFF), b8: Int(packed & 0xFF))
    }
    var packed: UInt32 {
        let c = { (v: Double) -> UInt32 in UInt32(max(0, min(255, (v * 255).rounded()))) }
        return 0xFF00_0000 | (c(r) << 16) | (c(g) << 8) | c(b)
    }
    var r8: Int { Int((r * 255).rounded()) }
    var g8: Int { Int((g * 255).rounded()) }
    var b8: Int { Int((b * 255).rounded()) }
}

struct CFrame: Equatable, Codable {
    var position: Vec3
    var r: [Double]

    static let identity = CFrame(position: .zero)

    init(position: Vec3, r: [Double] = [1, 0, 0, 0, 1, 0, 0, 0, 1]) {
        self.position = position
        self.r = r.count == 9 ? r : [1, 0, 0, 0, 1, 0, 0, 0, 1]
    }

    init(x: Double, y: Double, z: Double) { self.init(position: Vec3(x: x, y: y, z: z)) }

    var rotation: simd_float3x3 {
        get {
            simd_float3x3(columns: (
                SIMD3(Float(r[0]), Float(r[3]), Float(r[6])),
                SIMD3(Float(r[1]), Float(r[4]), Float(r[7])),
                SIMD3(Float(r[2]), Float(r[5]), Float(r[8]))
            ))
        }
        set {
            let c = newValue.columns
            r = [Double(c.0.x), Double(c.1.x), Double(c.2.x),
                 Double(c.0.y), Double(c.1.y), Double(c.2.y),
                 Double(c.0.z), Double(c.1.z), Double(c.2.z)]
        }
    }

    var matrix: simd_float4x4 {
        let m = rotation
        return simd_float4x4(columns: (
            SIMD4(m.columns.0, 0),
            SIMD4(m.columns.1, 0),
            SIMD4(m.columns.2, 0),
            SIMD4(position.simd, 1)
        ))
    }

    var rightVector: SIMD3<Float> { rotation.columns.0 }
    var upVector: SIMD3<Float> { rotation.columns.1 }
    var lookVector: SIMD3<Float> { -rotation.columns.2 }

    var orientationDegrees: Vec3 {
        let r12 = max(-1, min(1, r[5]))
        let x = asin(-r12)
        let y = atan2(r[2], r[8])
        let z = atan2(r[3], r[4])
        let d = 180 / Double.pi
        return Vec3(x: (x * d).roundedTo(3), y: (y * d).roundedTo(3), z: (z * d).roundedTo(3))
    }

    static func fromOrientation(degrees o: Vec3) -> simd_float3x3 {
        let k = Float.pi / 180
        let rx = simd_float3x3(simd_quatf(angle: Float(o.x) * k, axis: SIMD3(1, 0, 0)))
        let ry = simd_float3x3(simd_quatf(angle: Float(o.y) * k, axis: SIMD3(0, 1, 0)))
        let rz = simd_float3x3(simd_quatf(angle: Float(o.z) * k, axis: SIMD3(0, 0, 1)))
        return ry * rx * rz
    }

    mutating func orthonormalize() {
        var m = rotation
        var x = simd_normalize(m.columns.0)
        var y = m.columns.1
        y = simd_normalize(y - simd_dot(y, x) * x)
        let z = simd_cross(x, y)
        x = simd_normalize(x)
        m = simd_float3x3(columns: (x, y, z))
        rotation = m
    }
}

extension Double {
    func roundedTo(_ places: Int) -> Double {
        let p = pow(10, Double(places))
        return (self * p).rounded() / p
    }
    var studioString: String {
        if self == self.rounded() && abs(self) < 1e15 { return String(Int64(self)) }
        var s = String(format: "%.3f", self)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
}

enum PropertyValue: Equatable {
    case string(String)
    case protectedString(String)
    case bool(Bool)
    case int(Int)
    case int64(Int64)
    case float(Double)
    case double(Double)
    case token(Int)
    case vector3(Vec3)
    case cframe(CFrame)
    case color3(Color3)
    case color3uint8(Color3)
    case content(String)
    case binaryString(String)
    case raw(tag: String, innerXML: String)

    var xmlTag: String {
        switch self {
        case .string: return "string"
        case .protectedString: return "ProtectedString"
        case .bool: return "bool"
        case .int: return "int"
        case .int64: return "int64"
        case .float: return "float"
        case .double: return "double"
        case .token: return "token"
        case .vector3: return "Vector3"
        case .cframe: return "CoordinateFrame"
        case .color3: return "Color3"
        case .color3uint8: return "Color3uint8"
        case .content: return "Content"
        case .binaryString: return "BinaryString"
        case .raw(let tag, _): return tag
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let s), .protectedString(let s), .content(let s): return s
        default: return nil
        }
    }
    var boolValue: Bool? { if case .bool(let b) = self { return b }; return nil }
    var numberValue: Double? {
        switch self {
        case .float(let d), .double(let d): return d
        case .int(let i), .token(let i): return Double(i)
        case .int64(let i): return Double(i)
        default: return nil
        }
    }
    var vector3Value: Vec3? { if case .vector3(let v) = self { return v }; return nil }
    var cframeValue: CFrame? { if case .cframe(let c) = self { return c }; return nil }
    var colorValue: Color3? {
        switch self {
        case .color3(let c), .color3uint8(let c): return c
        default: return nil
        }
    }
    var tokenValue: Int? { if case .token(let t) = self { return t }; return nil }
}
