import SwiftUI

struct InsertableClass: Identifiable, Hashable {
    let className: String
    let label: String
    let symbol: String
    let category: String
    var shape: PartShape? = nil
    var id: String { className + (shape.map { "-\($0.rawValue)" } ?? "") }

    static func == (a: InsertableClass, b: InsertableClass) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum ClassInfo {
    static let basePartClasses: Set<String> = [
        "Part", "SpawnLocation", "Seat", "VehicleSeat", "WedgePart", "CornerWedgePart",
        "TrussPart", "MeshPart", "UnionOperation", "IntersectOperation", "NegateOperation"
    ]

    static let serviceOrder = [
        "Workspace", "Players", "Lighting", "MaterialService", "ReplicatedFirst",
        "ReplicatedStorage", "ServerScriptService", "ServerStorage", "StarterGui",
        "StarterPack", "StarterPlayer", "Teams", "SoundService", "TextChatService"
    ]

    static func icon(for className: String) -> (symbol: String, color: Color) {
        switch className {
        case "Workspace": return ("globe.americas.fill", Theme.serviceIcon)
        case "Players": return ("person.2.fill", Color(hex: 0xE87A5D))
        case "Lighting": return ("lightbulb.fill", Color(hex: 0xF5C542))
        case "MaterialService": return ("square.stack.3d.up.fill", Color(hex: 0xE8A04C))
        case "ReplicatedFirst", "ReplicatedStorage": return ("arrow.triangle.2.circlepath", Color(hex: 0xE8A04C))
        case "ServerScriptService": return ("server.rack", Color(hex: 0x4CC38A))
        case "ServerStorage": return ("externaldrive.fill", Color(hex: 0x4CC38A))
        case "StarterGui": return ("rectangle.on.rectangle", Color(hex: 0xE8B64C))
        case "StarterPack": return ("backpack.fill", Color(hex: 0xE8B64C))
        case "StarterPlayer": return ("figure.stand", Color(hex: 0xE8B64C))
        case "StarterPlayerScripts", "StarterCharacterScripts": return ("folder.fill", Theme.folderIcon)
        case "Teams": return ("flag.2.crossed.fill", Color(hex: 0xEDEDED))
        case "SoundService": return ("speaker.wave.2.fill", Color(hex: 0x5CB3FF))
        case "TextChatService": return ("bubble.left.and.bubble.right.fill", Color(hex: 0x5CB3FF))
        case "Script": return ("doc.text.fill", Theme.scriptIcon)
        case "LocalScript": return ("doc.text.fill", Color(hex: 0x5C9DFF))
        case "ModuleScript": return ("doc.text.fill", Color(hex: 0x6FCF97))
        case "Folder": return ("folder.fill", Theme.folderIcon)
        case "Model": return ("cube.transparent", Color(hex: 0xD0D0D0))
        case "SpawnLocation": return ("figure.stand.line.dotted.figure.stand", Color(hex: 0xC9C9C9))
        case "Camera": return ("camera.fill", Color(hex: 0xC9C9C9))
        case "Terrain": return ("mountain.2.fill", Color(hex: 0x6FBF5A))
        case "PointLight", "SpotLight", "SurfaceLight": return ("lightbulb.max.fill", Color(hex: 0xF5C542))
        case "Fire": return ("flame.fill", Color(hex: 0xFF7A3C))
        case "Smoke": return ("smoke.fill", Color(hex: 0xBBBBBB))
        case "Sparkles": return ("sparkles", Color(hex: 0xF5C542))
        case "Sound": return ("speaker.wave.2.fill", Color(hex: 0x5CB3FF))
        case "Texture", "Decal": return ("photo.fill", Color(hex: 0xC9C9C9))
        case "ScreenGui": return ("rectangle.on.rectangle", Color(hex: 0x6FCF97))
        case "Frame": return ("rectangle", Color(hex: 0x6FCF97))
        case "TextLabel": return ("textformat", Color(hex: 0x6FCF97))
        case "TextButton": return ("button.horizontal.fill", Color(hex: 0x6FCF97))
        case "Team": return ("flag.fill", Color(hex: 0xEDEDED))
        case "Tool": return ("hammer.fill", Color(hex: 0xC9C9C9))
        default:
            if basePartClasses.contains(className) { return ("cube.fill", Color(hex: 0xC9C9C9)) }
            return ("square.dashed", Color(hex: 0xA0A0A0))
        }
    }

    static let insertable: [InsertableClass] = [
        InsertableClass(className: "Part", label: "Block", symbol: "cube.fill", category: "Parts", shape: .block),
        InsertableClass(className: "Part", label: "Sphere", symbol: "circle.fill", category: "Parts", shape: .ball),
        InsertableClass(className: "Part", label: "Cylinder", symbol: "cylinder.fill", category: "Parts", shape: .cylinder),
        InsertableClass(className: "Part", label: "Wedge", symbol: "triangle.fill", category: "Parts", shape: .wedge),
        InsertableClass(className: "SpawnLocation", label: "SpawnLocation", symbol: "figure.stand", category: "Parts"),
        InsertableClass(className: "Seat", label: "Seat", symbol: "chair.fill", category: "Parts"),
        InsertableClass(className: "Model", label: "Model", symbol: "cube.transparent", category: "Organization"),
        InsertableClass(className: "Folder", label: "Folder", symbol: "folder.fill", category: "Organization"),
        InsertableClass(className: "Script", label: "Script", symbol: "doc.text.fill", category: "Script"),
        InsertableClass(className: "LocalScript", label: "LocalScript", symbol: "doc.text.fill", category: "Script"),
        InsertableClass(className: "ModuleScript", label: "ModuleScript", symbol: "doc.text.fill", category: "Script"),
        InsertableClass(className: "PointLight", label: "PointLight", symbol: "lightbulb.max.fill", category: "Effects"),
        InsertableClass(className: "SpotLight", label: "SpotLight", symbol: "flashlight.on.fill", category: "Effects"),
        InsertableClass(className: "Fire", label: "Fire", symbol: "flame.fill", category: "Effects"),
        InsertableClass(className: "Smoke", label: "Smoke", symbol: "smoke.fill", category: "Effects"),
        InsertableClass(className: "Sparkles", label: "Sparkles", symbol: "sparkles", category: "Effects"),
        InsertableClass(className: "Sound", label: "Sound", symbol: "speaker.wave.2.fill", category: "Effects"),
        InsertableClass(className: "ScreenGui", label: "ScreenGui", symbol: "rectangle.on.rectangle", category: "UI"),
        InsertableClass(className: "Frame", label: "Frame", symbol: "rectangle", category: "UI"),
        InsertableClass(className: "TextLabel", label: "TextLabel", symbol: "textformat", category: "UI"),
        InsertableClass(className: "TextButton", label: "TextButton", symbol: "button.horizontal.fill", category: "UI"),
        InsertableClass(className: "Team", label: "Team", symbol: "flag.fill", category: "Organization"),
        InsertableClass(className: "Tool", label: "Tool", symbol: "hammer.fill", category: "Organization"),
    ]

    static func make(_ cls: InsertableClass) -> Instance {
        let i = make(className: cls.className)
        if let s = cls.shape, cls.className == "Part" {
            i.shape = s
            switch s {
            case .ball: i.size = Vec3(x: 2, y: 2, z: 2)
            case .cylinder: i.size = Vec3(x: 2, y: 2, z: 2)
            case .wedge, .cornerWedge: i.size = Vec3(x: 4, y: 1, z: 2)
            case .block: break
            }
        }
        return i
    }

    static func make(className: String) -> Instance {
        let i = Instance(className)
        if basePartClasses.contains(className) {
            i.set("Anchored", .bool(true))
            i.set("CanCollide", .bool(true))
            i.set("CFrame", .cframe(.identity))
            i.set("size", .vector3(Vec3(x: 4, y: 1, z: 2)))
            i.set("Color3uint8", .color3uint8(.mediumStoneGrey))
            i.set("Material", .token(RobloxMaterial.plastic.rawValue))
            i.set("Transparency", .float(0))
            i.set("Reflectance", .float(0))
            i.set("Locked", .bool(false))
            i.set("TopSurface", .token(0))
            i.set("BottomSurface", .token(0))
            if className == "Part" { i.set("shape", .token(PartShape.block.rawValue)) }
        }
        switch className {
        case "SpawnLocation":
            i.size = Vec3(x: 12, y: 1, z: 12)
            i.color = Color3(r8: 163, g8: 162, b8: 165)
            i.set("Duration", .int(10))
            i.set("Neutral", .bool(true))
            i.set("Enabled", .bool(true))
        case "Seat":
            i.size = Vec3(x: 2, y: 1, z: 2)
            i.set("Disabled", .bool(false))
        case "Script":
            i.set("Disabled", .bool(false))
            i.set("RunContext", .token(0))
            i.set("Source", .protectedString("print(\"Hello world!\")\n"))
        case "LocalScript":
            i.set("Disabled", .bool(false))
            i.set("Source", .protectedString("print(\"Hello world!\")\n"))
        case "ModuleScript":
            i.set("Source", .protectedString("local module = {}\n\nreturn module\n"))
        case "PointLight":
            i.set("Brightness", .float(1))
            i.set("Range", .float(8))
            i.set("Color", .color3(.white))
            i.set("Enabled", .bool(true))
            i.set("Shadows", .bool(false))
        case "SpotLight":
            i.set("Brightness", .float(1))
            i.set("Range", .float(16))
            i.set("Angle", .float(90))
            i.set("Color", .color3(.white))
            i.set("Enabled", .bool(true))
        case "Fire", "Smoke", "Sparkles":
            i.set("Enabled", .bool(true))
        case "Sound":
            i.set("SoundId", .content(""))
            i.set("Volume", .float(0.5))
            i.set("Looped", .bool(false))
            i.set("Playing", .bool(false))
        case "ScreenGui":
            i.set("ResetOnSpawn", .bool(true))
            i.set("Enabled", .bool(true))
        case "TextLabel", "TextButton":
            i.set("Text", .string(className == "TextButton" ? "Button" : "Label"))
            i.set("TextSize", .float(14))
            i.set("TextColor3", .color3(Color3(r: 0, g: 0, b: 0)))
            i.set("BackgroundColor3", .color3(.white))
            i.set("Visible", .bool(true))
        case "Frame":
            i.set("BackgroundColor3", .color3(.white))
            i.set("BackgroundTransparency", .float(0))
            i.set("Visible", .bool(true))
        case "Team":
            i.set("AutoAssignable", .bool(true))
        case "Tool":
            i.set("RequiresHandle", .bool(true))
            i.set("CanBeDropped", .bool(true))
        default: break
        }
        return i
    }

    static func defaultParentName(for className: String) -> String {
        switch className {
        case "Script": return "ServerScriptService"
        case "LocalScript": return "StarterPlayer"
        case "ModuleScript": return "ReplicatedStorage"
        case "ScreenGui": return "StarterGui"
        case "Team": return "Teams"
        case "Tool": return "StarterPack"
        case "Sound": return "SoundService"
        default: return "Workspace"
        }
    }

    static func displayName(forProperty key: String) -> String {
        switch key {
        case "size": return "Size"
        case "shape": return "Shape"
        case "Color3uint8": return "Color"
        default: return key
        }
    }

    static func category(forProperty key: String) -> String {
        switch key {
        case "Name", "Archivable": return "Data"
        case "Color3uint8", "Color", "BrickColor", "Material", "Reflectance", "Transparency", "CastShadow",
             "TopSurface", "BottomSurface", "LeftSurface", "RightSurface", "FrontSurface", "BackSurface",
             "BackgroundColor3", "BackgroundTransparency", "TextColor3", "Brightness":
            return "Appearance"
        case "CFrame", "size", "Size", "Position", "Orientation", "shape", "Shape": return "Transform"
        case "Anchored", "CanCollide", "CanTouch", "CanQuery", "Locked", "Massless": return "Behavior"
        case "Source", "Disabled", "RunContext", "Enabled": return "Script"
        default: return "Other"
        }
    }

    static let categoryOrder = ["Data", "Appearance", "Transform", "Behavior", "Script", "Other"]
}
