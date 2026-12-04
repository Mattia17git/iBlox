import Foundation

final class Instance: Identifiable {
    let id: UUID
    var className: String
    var referent: String?
    private(set) var properties: [String: PropertyValue] = [:]
    private(set) var propertyOrder: [String] = []
    private(set) var children: [Instance] = []
    private(set) weak var parent: Instance?

    init(_ className: String, name: String? = nil, id: UUID = UUID()) {
        self.id = id
        self.className = className
        set("Name", .string(name ?? className))
    }

    subscript(key: String) -> PropertyValue? {
        get { properties[key] }
        set {
            if let v = newValue { self.set(key, v) } else { removeProperty(key) }
        }
    }

    func set(_ key: String, _ value: PropertyValue) {
        if properties[key] == nil { propertyOrder.append(key) }
        properties[key] = value
    }

    func removeProperty(_ key: String) {
        properties[key] = nil
        propertyOrder.removeAll { $0 == key }
    }

    var name: String {
        get { properties["Name"]?.stringValue ?? className }
        set { self.set("Name", .string(newValue)) }
    }

    func addChild(_ child: Instance, at index: Int? = nil) {
        child.removeFromParent()
        child.parent = self
        if let i = index, i >= 0, i <= children.count {
            children.insert(child, at: i)
        } else {
            children.append(child)
        }
    }

    func removeFromParent() {
        guard let p = parent else { return }
        p.children.removeAll { $0 === self }
        parent = nil
    }

    var root: Instance { parent?.root ?? self }

    func isDescendant(of other: Instance) -> Bool {
        var p = parent
        while let cur = p {
            if cur === other { return true }
            p = cur.parent
        }
        return false
    }

    var descendants: [Instance] {
        var out: [Instance] = []
        func walk(_ i: Instance) { for c in i.children { out.append(c); walk(c) } }
        walk(self)
        return out
    }

    func findFirstChild(_ name: String) -> Instance? { children.first { $0.name == name } }
    func findFirstChild(ofClass cls: String) -> Instance? { children.first { $0.className == cls } }

    func find(id: UUID) -> Instance? {
        if self.id == id { return self }
        for c in children { if let f = c.find(id: id) { return f } }
        return nil
    }

    var fullName: String {
        var parts: [String] = []
        var cur: Instance? = self
        while let c = cur, c.className != "DataModel" { parts.insert(c.name, at: 0); cur = c.parent }
        return parts.joined(separator: ".")
    }

    func clone(keepIDs: Bool = false) -> Instance {
        let copy = Instance(className, id: keepIDs ? id : UUID())
        if keepIDs { copy.referent = referent }
        copy.properties = properties
        copy.propertyOrder = propertyOrder
        for c in children { copy.addChild(c.clone(keepIDs: keepIDs)) }
        return copy
    }
}

extension Instance {
    var isBasePart: Bool { ClassInfo.basePartClasses.contains(className) }
    var isService: Bool { parent?.className == "DataModel" }
    var isScript: Bool { ["Script", "LocalScript", "ModuleScript"].contains(className) }

    var cframe: CFrame {
        get { properties["CFrame"]?.cframeValue ?? .identity }
        set { self.set("CFrame", .cframe(newValue)) }
    }

    var size: Vec3 {
        get { (properties["size"] ?? properties["Size"])?.vector3Value ?? Vec3(x: 4, y: 1, z: 2) }
        set { self.set(properties["Size"] != nil && properties["size"] == nil ? "Size" : "size", .vector3(newValue)) }
    }

    var color: Color3 {
        get {
            if let c = (properties["Color3uint8"] ?? properties["Color"])?.colorValue { return c }
            if let bc = properties["BrickColor"]?.numberValue { return BrickColorTable.color(for: Int(bc)) }
            return .mediumStoneGrey
        }
        set { self.set("Color3uint8", .color3uint8(newValue)) }
    }

    var transparency: Double {
        get { properties["Transparency"]?.numberValue ?? 0 }
        set { self.set("Transparency", .float(newValue)) }
    }

    var anchored: Bool {
        get { properties["Anchored"]?.boolValue ?? false }
        set { self.set("Anchored", .bool(newValue)) }
    }

    var canCollide: Bool {
        get { properties["CanCollide"]?.boolValue ?? true }
        set { self.set("CanCollide", .bool(newValue)) }
    }

    var material: RobloxMaterial {
        get { RobloxMaterial(rawValue: (properties["Material"]?.tokenValue) ?? 256) ?? .plastic }
        set { self.set("Material", .token(newValue.rawValue)) }
    }

    var shape: PartShape {
        get {
            switch className {
            case "WedgePart": return .wedge
            case "CornerWedgePart": return .cornerWedge
            default:
                let t = (properties["shape"] ?? properties["Shape"])?.tokenValue ?? 1
                return PartShape(rawValue: t) ?? .block
            }
        }
        set { self.set("shape", .token(newValue.rawValue)) }
    }

    var source: String {
        get { properties["Source"]?.stringValue ?? "" }
        set { self.set("Source", .protectedString(newValue)) }
    }
}

enum PartShape: Int, CaseIterable, Identifiable {
    case ball = 0, block = 1, cylinder = 2, wedge = 3, cornerWedge = 4
    var id: Int { rawValue }
    var displayName: String {
        switch self {
        case .ball: return "Sphere"
        case .block: return "Block"
        case .cylinder: return "Cylinder"
        case .wedge: return "Wedge"
        case .cornerWedge: return "Corner Wedge"
        }
    }
    var enumName: String {
        switch self {
        case .ball: return "Ball"
        case .block: return "Block"
        case .cylinder: return "Cylinder"
        case .wedge: return "Wedge"
        case .cornerWedge: return "CornerWedge"
        }
    }
    var symbol: String {
        switch self {
        case .ball: return "circle.fill"
        case .block: return "cube.fill"
        case .cylinder: return "cylinder.fill"
        case .wedge: return "triangle.fill"
        case .cornerWedge: return "triangle.lefthalf.filled"
        }
    }
}

enum RobloxMaterial: Int, CaseIterable, Identifiable {
    case plastic = 256, smoothPlastic = 272, neon = 288
    case wood = 512, woodPlanks = 528
    case marble = 784, slate = 800, concrete = 816, granite = 832, brick = 848, pebble = 864, cobblestone = 880
    case corrodedMetal = 1040, diamondPlate = 1056, foil = 1072, metal = 1088
    case grass = 1280, sand = 1296, fabric = 1312
    case ice = 1536, glass = 1568, forceField = 1584

    var id: Int { rawValue }
    var enumName: String {
        switch self {
        case .plastic: return "Plastic"
        case .smoothPlastic: return "SmoothPlastic"
        case .neon: return "Neon"
        case .wood: return "Wood"
        case .woodPlanks: return "WoodPlanks"
        case .marble: return "Marble"
        case .slate: return "Slate"
        case .concrete: return "Concrete"
        case .granite: return "Granite"
        case .brick: return "Brick"
        case .pebble: return "Pebble"
        case .cobblestone: return "Cobblestone"
        case .corrodedMetal: return "CorrodedMetal"
        case .diamondPlate: return "DiamondPlate"
        case .foil: return "Foil"
        case .metal: return "Metal"
        case .grass: return "Grass"
        case .sand: return "Sand"
        case .fabric: return "Fabric"
        case .ice: return "Ice"
        case .glass: return "Glass"
        case .forceField: return "ForceField"
        }
    }
}

enum BrickColorTable {
    static func color(for id: Int) -> Color3 {
        switch id {
        case 1: return Color3(r8: 242, g8: 243, b8: 243)
        case 21: return Color3(r8: 196, g8: 40, b8: 28)
        case 23: return Color3(r8: 13, g8: 105, b8: 172)
        case 24: return Color3(r8: 245, g8: 205, b8: 48)
        case 26: return Color3(r8: 27, g8: 42, b8: 53)
        case 28: return Color3(r8: 40, g8: 127, b8: 71)
        case 37: return Color3(r8: 75, g8: 151, b8: 75)
        case 106: return Color3(r8: 218, g8: 133, b8: 65)
        case 194: return Color3(r8: 163, g8: 162, b8: 165)
        case 199: return Color3(r8: 99, g8: 95, b8: 98)
        case 1003: return Color3(r8: 17, g8: 17, b8: 17)
        default: return .mediumStoneGrey
        }
    }
}
