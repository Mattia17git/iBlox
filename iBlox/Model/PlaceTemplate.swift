import Foundation

enum PlaceTemplate: String, CaseIterable, Identifiable {
    case baseplate, classicBaseplate, flatTerrain, obby, empty

    var id: String { rawValue }

    var title: String {
        switch self {
        case .baseplate: return "Baseplate"
        case .classicBaseplate: return "Classic Baseplate"
        case .flatTerrain: return "Flat Terrain"
        case .obby: return "Obby"
        case .empty: return "Empty"
        }
    }

    func build() -> Instance {
        let game = Instance("DataModel", name: "Game")
        for svc in ClassInfo.serviceOrder {
            game.addChild(Instance(svc))
        }
        let workspace = game.findFirstChild(ofClass: "Workspace")!
        workspace.set("Gravity", .float(196.2))

        let lighting = game.findFirstChild(ofClass: "Lighting")!
        lighting.set("ClockTime", .float(14.5))
        lighting.set("Brightness", .float(2))
        lighting.set("GlobalShadows", .bool(true))

        let starterPlayer = game.findFirstChild(ofClass: "StarterPlayer")!
        starterPlayer.addChild(Instance("StarterPlayerScripts"))
        starterPlayer.addChild(Instance("StarterCharacterScripts"))

        switch self {
        case .baseplate:
            workspace.addChild(Self.baseplate(color: Color3(r8: 91, g8: 93, b8: 105), checker: true))
            workspace.addChild(Self.spawn(y: 0.5))
        case .classicBaseplate:
            let bp = Self.baseplate(color: Color3(r8: 99, g8: 95, b8: 98), checker: false)
            bp.set("TopSurface", .token(3))
            workspace.addChild(bp)
            workspace.addChild(Self.spawn(y: 0.5))
        case .flatTerrain:
            let ground = Self.baseplate(color: Color3(r8: 75, g8: 151, b8: 75), checker: false)
            ground.name = "Ground"
            ground.material = .grass
            ground.size = Vec3(x: 1024, y: 16, z: 1024)
            ground.cframe = CFrame(x: 0, y: -8, z: 0)
            workspace.addChild(ground)
            workspace.addChild(Self.spawn(y: 0.5))
        case .obby:
            workspace.addChild(Self.baseplate(color: Color3(r8: 91, g8: 93, b8: 105), checker: true))
            workspace.addChild(Self.spawn(y: 0.5))
            let colors = [Color3(r8: 255, g8: 89, b8: 89), Color3(r8: 255, g8: 176, b8: 0),
                          Color3(r8: 255, g8: 255, b8: 0), Color3(r8: 0, g8: 255, b8: 0),
                          Color3(r8: 0, g8: 162, b8: 255), Color3(r8: 180, g8: 128, b8: 255)]
            let stages = Instance("Folder", name: "Stages")
            for i in 0..<12 {
                let p = ClassInfo.make(className: "Part")
                p.name = "Stage\(i + 1)"
                p.size = Vec3(x: 6, y: 1, z: 6)
                p.color = colors[i % colors.count]
                p.cframe = CFrame(x: Double(i % 2 == 0 ? 0 : 4), y: 3 + Double(i) * 2.5, z: -14 - Double(i) * 9)
                stages.addChild(p)
            }
            workspace.addChild(stages)
            let kill = Instance("Script", name: "KillBricks")
            kill.set("Disabled", .bool(false))
            kill.set("RunContext", .token(0))
            kill.source = """
            for _, part in workspace:GetDescendants() do
            \tif part:IsA("BasePart") and part.Name == "Kill" then
            \t\tpart.Touched:Connect(function(hit)
            \t\t\tlocal humanoid = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
            \t\t\tif humanoid then humanoid.Health = 0 end
            \t\tend)
            \tend
            end

            """
            game.findFirstChild(ofClass: "ServerScriptService")?.addChild(kill)
        case .empty:
            break
        }
        return game
    }

    static func baseplate(color: Color3, checker: Bool) -> Instance {
        let p = ClassInfo.make(className: "Part")
        p.name = "Baseplate"
        p.size = Vec3(x: 2048, y: 16, z: 2048)
        p.cframe = CFrame(x: 0, y: -8, z: 0)
        p.color = color
        p.anchored = true
        p.set("Locked", .bool(true))
        if checker {
            let tex = Instance("Texture")
            tex.set("Texture", .content("rbxassetid://6372755229"))
            tex.set("Face", .token(1))
            tex.set("StudsPerTileU", .float(8))
            tex.set("StudsPerTileV", .float(8))
            tex.set("Transparency", .float(0.8))
            tex.set("Color3", .color3(Color3(r: 0, g: 0, b: 0)))
            p.addChild(tex)
        }
        return p
    }

    static func spawn(y: Double) -> Instance {
        let s = ClassInfo.make(className: "SpawnLocation")
        s.cframe = CFrame(x: 0, y: y, z: 0)
        s.size = Vec3(x: 12, y: 1, z: 12)
        return s
    }
}
