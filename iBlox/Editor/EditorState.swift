import SwiftUI
import simd

enum EditTool: String, CaseIterable {
    case select, move, scale, rotate
    var title: String {
        switch self {
        case .select: return "Select"
        case .move: return "Move"
        case .scale: return "Scale"
        case .rotate: return "Rotate"
        }
    }
    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .move: return "arrow.up.and.down.and.arrow.left.and.right"
        case .scale: return "arrow.up.left.and.arrow.down.right"
        case .rotate: return "arrow.triangle.2.circlepath"
        }
    }
}

enum RibbonTab: String, CaseIterable {
    case home = "Home", model = "Model", script = "Script", avatar = "Avatar", test = "Test", ui = "UI", view = "View", plugin = "Plugin"
}

struct LogEntry: Identifiable {
    enum Level { case info, warning, error, success }
    let id = UUID()
    let date = Date()
    let text: String
    let level: Level
    let context: String
}

@MainActor
final class EditorState: ObservableObject {
    let projectID: UUID
    @Published private(set) var game: Instance
    @Published private(set) var revision = 0
    @Published var selection: [UUID] = []
    @Published var tool: EditTool = .select
    @Published var ribbonTab: RibbonTab = .home
    @Published var openScripts: [UUID] = []
    @Published var activeScript: UUID?
    @Published private(set) var logs: [LogEntry] = []
    @Published var expanded: Set<UUID> = []
    @Published var showExplorer = true
    @Published var showProperties = true
    @Published var showOutput = true
    @Published var showToolbox = false
    @Published var snapEnabled = true
    @Published var moveSnap: Double = 1
    @Published var rotateSnap: Double = 15
    @Published var collisions = false
    @Published var playing = false
    @Published var dirty = false
    @Published var renaming: UUID?
    @Published var multiSelect = false
    @Published var placing: InsertableClass?
    let playInput = PlayInput()
    var playerName = "Player1"
    var playerUserId: Int64 = 0

    private var undoStack: [Instance] = []
    private var redoStack: [Instance] = []
    private var clipboard: [Instance] = []
    private var lastScriptEdit: UUID?
    weak var viewport: ViewportController?

    init(projectID: UUID, game: Instance) {
        self.projectID = projectID
        self.game = game
        if let ws = workspace { expanded.insert(ws.id) }
        log("Experience loaded", context: "Studio")
    }

    var workspace: Instance? { game.findFirstChild(ofClass: "Workspace") }
    func service(_ cls: String) -> Instance? { game.findFirstChild(ofClass: cls) }
    func instance(_ id: UUID) -> Instance? { game.find(id: id) }
    var selected: [Instance] { selection.compactMap { instance($0) } }
    var primary: Instance? { selection.last.flatMap { instance($0) } }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var affectedParts: [Instance] {
        var seen = Set<UUID>()
        var out: [Instance] = []
        for s in selected {
            let list = s.isBasePart ? [s] + s.descendants.filter(\.isBasePart) : s.descendants.filter(\.isBasePart)
            for p in list where !seen.contains(p.id) { seen.insert(p.id); out.append(p) }
        }
        return out
    }

    func checkpoint() {
        undoStack.append(game.clone(keepIDs: true))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack.removeAll()
        lastScriptEdit = nil
    }

    func changed() {
        revision &+= 1
        dirty = true
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(game.clone(keepIDs: true))
        game = prev
        lastScriptEdit = nil
        afterTreeReplace()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(game.clone(keepIDs: true))
        game = next
        lastScriptEdit = nil
        afterTreeReplace()
    }

    private func afterTreeReplace() {
        selection = selection.filter { instance($0) != nil }
        openScripts = openScripts.filter { instance($0) != nil }
        if let a = activeScript, instance(a) == nil { activeScript = nil }
        changed()
    }

    func set(_ inst: Instance, _ key: String, _ value: PropertyValue, undoable: Bool = true) {
        if inst[key] == value { return }
        if undoable { checkpoint() }
        inst.set(key, value)
        changed()
    }

    func rename(_ inst: Instance, _ name: String) {
        guard !name.isEmpty, name != inst.name else { return }
        checkpoint()
        inst.name = name
        changed()
    }

    func updateSource(_ inst: Instance, _ text: String) {
        if lastScriptEdit != inst.id { checkpoint(); lastScriptEdit = inst.id }
        inst.source = text
        dirty = true
    }

    func place(_ cls: InsertableClass, at position: Vec3) {
        insert(ClassInfo.make(cls), at: position)
    }

    func selectMany(_ ids: [UUID], additive: Bool) {
        var result = additive ? selection : []
        for id in ids where !result.contains(id) { result.append(id) }
        selection = result
    }

    func select(_ id: UUID?, additive: Bool = false) {
        guard let id else { if !additive { selection = [] }; return }
        if additive {
            if let i = selection.firstIndex(of: id) { selection.remove(at: i) } else { selection.append(id) }
        } else {
            selection = [id]
        }
        var p = instance(id)?.parent
        while let cur = p { expanded.insert(cur.id); p = cur.parent }
    }

    func selectionTarget(forPart part: Instance) -> Instance {
        var target = part
        var cur = part.parent
        while let c = cur, c.className != "Workspace", c.className != "DataModel" {
            if c.className == "Model" { target = c }
            cur = c.parent
        }
        return target
    }

    func insert(_ cls: InsertableClass) {
        let inst = ClassInfo.make(cls)
        insert(inst)
    }

    func insert(_ inst: Instance, at position: Vec3? = nil) {
        checkpoint()
        let parent: Instance
        if inst.isBasePart || ["Model", "Folder"].contains(inst.className) {
            if let p = primary, ["Model", "Folder", "Workspace"].contains(p.className) { parent = p }
            else { parent = workspace ?? game }
        } else if let p = primary, !p.isService || ClassInfo.defaultParentName(for: inst.className) == p.className ||
                    ["Folder", "Model", "Workspace", "ServerScriptService", "ReplicatedStorage", "ServerStorage", "StarterGui", "StarterPack"].contains(p.className) {
            parent = p
        } else {
            var target = service(ClassInfo.defaultParentName(for: inst.className)) ?? workspace ?? game
            if inst.className == "LocalScript", let sp = target.findFirstChild(ofClass: "StarterPlayerScripts") { target = sp }
            parent = target
        }
        if inst.isBasePart {
            let pos = position ?? viewport?.insertionPoint(forSize: inst.size) ?? Vec3(x: 0, y: inst.size.y / 2, z: 0)
            var cf = inst.cframe
            cf.position = pos
            inst.cframe = cf
        }
        if !inst.isBasePart {
            let parts = inst.descendants.filter(\.isBasePart)
            if !parts.isEmpty {
                let minY = parts.map { $0.cframe.position.y - $0.size.y / 2 }.min() ?? 0
                let cx = parts.map { $0.cframe.position.x }.reduce(0, +) / Double(parts.count)
                let cz = parts.map { $0.cframe.position.z }.reduce(0, +) / Double(parts.count)
                let target = viewport?.insertionPoint(forSize: Vec3(x: 0, y: 0, z: 0)) ?? .zero
                let offset = Vec3(x: target.x - cx, y: target.y - minY, z: target.z - cz)
                for p in parts { var cf = p.cframe; cf.position = cf.position + offset; p.cframe = cf }
            }
        }
        parent.addChild(inst)
        expanded.insert(parent.id)
        select(inst.id)
        if inst.isScript { openScript(inst.id) }
        log("Inserted \(inst.className) into \(parent.name)", context: "Studio")
        changed()
    }

    func deleteSelection() {
        let items = selected.filter { !$0.isService && $0.className != "DataModel" }
        guard !items.isEmpty else { return }
        checkpoint()
        for i in items {
            i.removeFromParent()
            openScripts.removeAll { $0 == i.id }
            if activeScript == i.id { activeScript = nil }
        }
        selection = []
        changed()
    }

    func duplicateSelection() {
        let items = selected.filter { !$0.isService }
        guard !items.isEmpty else { return }
        checkpoint()
        var newIDs: [UUID] = []
        for i in items {
            let c = i.clone()
            if c.isBasePart {
                var cf = c.cframe
                cf.position.y += c.size.y
                c.cframe = cf
            }
            i.parent?.addChild(c)
            newIDs.append(c.id)
        }
        selection = newIDs
        changed()
    }

    func copySelection() {
        clipboard = selected.filter { !$0.isService }.map { $0.clone() }
        if !clipboard.isEmpty { log("Copied \(clipboard.count) objects", context: "Studio") }
    }

    func cutSelection() {
        copySelection()
        deleteSelection()
    }

    func paste() {
        guard !clipboard.isEmpty else { return }
        checkpoint()
        let target = primary.flatMap { $0.isService || ["Model", "Folder"].contains($0.className) ? $0 : $0.parent } ?? workspace ?? game
        var ids: [UUID] = []
        for c in clipboard {
            let copy = c.clone()
            target.addChild(copy)
            ids.append(copy.id)
        }
        selection = ids
        changed()
    }

    func groupSelection() {
        let items = selected.filter { !$0.isService }
        guard let first = items.first, let parent = first.parent else { return }
        checkpoint()
        let model = Instance("Model")
        parent.addChild(model)
        for i in items { model.addChild(i) }
        selection = [model.id]
        expanded.insert(model.id)
        changed()
    }

    func ungroupSelection() {
        let models = selected.filter { $0.className == "Model" || $0.className == "Folder" }
        guard !models.isEmpty else { return }
        checkpoint()
        var ids: [UUID] = []
        for m in models {
            guard let parent = m.parent else { continue }
            for c in m.children { parent.addChild(c); ids.append(c.id) }
            m.removeFromParent()
        }
        selection = ids
        changed()
    }

    func setAnchored(_ value: Bool) {
        let parts = affectedParts
        guard !parts.isEmpty else { return }
        checkpoint()
        for p in parts { p.anchored = value }
        changed()
    }

    func applyColor(_ c: Color3) {
        let parts = affectedParts
        guard !parts.isEmpty else { return }
        checkpoint()
        for p in parts { p.color = c }
        changed()
    }

    func applyMaterial(_ m: RobloxMaterial) {
        let parts = affectedParts
        guard !parts.isEmpty else { return }
        checkpoint()
        for p in parts { p.material = m }
        changed()
    }

    func reparent(_ child: Instance, to newParent: Instance) {
        guard child !== newParent, !newParent.isDescendant(of: child), !child.isService else { return }
        checkpoint()
        newParent.addChild(child)
        expanded.insert(newParent.id)
        changed()
    }

    func applyTransforms(_ updates: [(Instance, CFrame?, Vec3?)]) {
        for (inst, cf, size) in updates {
            if let cf { inst.cframe = cf }
            if let size { inst.size = size }
        }
        changed()
    }

    func openScript(_ id: UUID) {
        if !openScripts.contains(id) { openScripts.append(id) }
        activeScript = id
    }

    func closeScript(_ id: UUID) {
        openScripts.removeAll { $0 == id }
        if activeScript == id { activeScript = openScripts.last }
    }

    func log(_ text: String, level: LogEntry.Level = .info, context: String = "Studio") {
        logs.append(LogEntry(text: text, level: level, context: context))
        if logs.count > 500 { logs.removeFirst(logs.count - 500) }
    }

    func clearLogs() { logs.removeAll() }

    func togglePlay() {
        playing.toggle()
        playInput.move = .zero
        playInput.jump = false
        if playing {
            selection = []
            placing = nil
            log("Test started: physics on (unanchored parts fall).", context: "Test")
            let scripts = game.descendants.filter(\.isScript).count
            if scripts > 0 {
                log("Luau scripts (\(scripts)) run on Roblox servers: publish and play to test them.", level: .warning, context: "Test")
            }
        } else {
            log("Test stopped", context: "Test")
        }
    }

    func serialized() -> Data { RBXLXWriter.write(game) }

    func save(to store: ProjectStore) {
        let thumb = viewport?.snapshot()
        store.save(projectID, game: game, thumbnail: thumb)
        dirty = false
        log("Saved locally", level: .success, context: "Studio")
    }
}
