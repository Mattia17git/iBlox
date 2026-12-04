import SwiftUI

struct RibbonTabs: View {
    @ObservedObject var editor: EditorState
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(RibbonTab.allCases, id: \.self) { t in
                    Button { editor.ribbonTab = t } label: {
                        Text(t.rawValue)
                            .font(.studio(13, editor.ribbonTab == t ? .semibold : .regular))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 22)
                            .frame(height: 26)
                            .background(RoundedRectangle(cornerRadius: 5).fill(editor.ribbonTab == t ? Theme.ribbonTabActive : .clear))
                    }
                }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 36)
        .frame(maxWidth: .infinity)
        .background(Theme.menuBar)
    }
}

struct RibbonButton: View {
    var title: String
    var symbol: String
    var active = false
    var tint: Color = Theme.textPrimary
    var disabled = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(disabled ? Theme.textMuted : tint)
                    .frame(height: 24)
                Text(title)
                    .font(.studio(11))
                    .lineLimit(1)
                    .foregroundStyle(disabled ? Theme.textMuted : Theme.textPrimary)
            }
            .frame(minWidth: 52)
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 5).fill(active ? Theme.ribbonTabActive : .clear))
        }
        .disabled(disabled)
    }
}

struct RibbonMenu<Content: View>: View {
    var title: String
    var symbol: String
    var tint: Color = Theme.textPrimary
    @ViewBuilder var content: () -> Content

    var body: some View {
        Menu(content: content) {
            VStack(spacing: 4) {
                HStack(spacing: 2) {
                    Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(tint)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.textSecondary)
                }
                .frame(height: 24)
                Text(title).font(.studio(11)).lineLimit(1).foregroundStyle(Theme.textPrimary)
            }
            .frame(minWidth: 52)
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
        }
    }
}

struct RibbonDivider: View {
    var body: some View { Rectangle().fill(Theme.panelBorder).frame(width: 1, height: 44).padding(.horizontal, 4) }
}

struct RibbonCheckbox: View {
    var title: String
    @Binding var isOn: Bool
    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isOn ? Theme.accent : Theme.textPrimary)
                Text(title).font(.studio(12)).foregroundStyle(Theme.textPrimary)
            }
        }
    }
}

struct RibbonTools: View {
    @ObservedObject var editor: EditorState
    var onPublish: () -> Void
    var onSettings: () -> Void
    var onToggleToolbox: () -> Void

    static let palette: [(String, Color3)] = [
        ("White", Color3(r8: 242, g8: 243, b8: 243)), ("Medium Stone Grey", .mediumStoneGrey),
        ("Dark Stone Grey", Color3(r8: 99, g8: 95, b8: 98)), ("Black", Color3(r8: 27, g8: 42, b8: 53)),
        ("Red", Color3(r8: 196, g8: 40, b8: 28)), ("Orange", Color3(r8: 218, g8: 133, b8: 65)),
        ("Yellow", Color3(r8: 245, g8: 205, b8: 48)), ("Green", Color3(r8: 75, g8: 151, b8: 75)),
        ("Lime Green", Color3(r8: 0, g8: 255, b8: 0)), ("Cyan", Color3(r8: 4, g8: 175, b8: 236)),
        ("Blue", Color3(r8: 13, g8: 105, b8: 172)), ("Purple", Color3(r8: 107, g8: 50, b8: 124)),
        ("Pink", Color3(r8: 255, g8: 102, b8: 204)), ("Brown", Color3(r8: 124, g8: 92, b8: 70))
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 2) {
                switch editor.ribbonTab {
                case .home: homeTools
                case .model: modelTools
                case .script: scriptTools
                case .avatar: avatarTools
                case .test: testTools
                case .ui: uiTools
                case .view: viewTools
                case .plugin: pluginTools
                }
            }
            .padding(.horizontal, 8)
        }
        .frame(height: 62)
        .background(Theme.ribbon)
    }

    @ViewBuilder private var clipboardGroup: some View {
        RibbonButton(title: "Paste", symbol: "doc.on.clipboard") { editor.paste() }
        VStack(alignment: .leading, spacing: 6) {
            Button { editor.cutSelection() } label: { Label("Cut", systemImage: "scissors") }
            Button { editor.copySelection() } label: { Label("Copy", systemImage: "doc.on.doc") }
        }
        .font(.studio(12))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 4)
        RibbonButton(title: "Duplicate", symbol: "plus.square.on.square") { editor.duplicateSelection() }
    }

    @ViewBuilder private var toolGroup: some View {
        ForEach(EditTool.allCases, id: \.self) { t in
            RibbonButton(title: t.title, symbol: t.symbol, active: editor.tool == t) { editor.tool = t }
        }
    }

    @ViewBuilder private var partMenu: some View {
        RibbonMenu(title: "Part", symbol: "cube.fill") {
            ForEach(ClassInfo.insertable.filter { $0.category == "Parts" }) { c in
                Button { editor.insert(c) } label: { Label(c.label, systemImage: c.symbol) }
            }
        }
    }

    @ViewBuilder private var colorMenu: some View {
        RibbonMenu(title: "Color", symbol: "paintpalette.fill") {
            ForEach(Self.palette.indices, id: \.self) { i in
                Button { editor.applyColor(Self.palette[i].1) } label: {
                    Label(Self.palette[i].0, systemImage: "circle.fill")
                }
            }
        }
    }

    @ViewBuilder private var materialMenu: some View {
        RibbonMenu(title: "Material", symbol: "circle.hexagongrid.fill") {
            ForEach(RobloxMaterial.allCases) { m in
                Button(m.enumName) { editor.applyMaterial(m) }
            }
        }
    }

    @ViewBuilder private var anchorButton: some View {
        let anchored = !editor.affectedParts.isEmpty && editor.affectedParts.allSatisfy(\.anchored)
        RibbonButton(title: "Anchor", symbol: anchored ? "lock.fill" : "lock.open", active: anchored) {
            editor.setAnchored(!anchored)
        }
    }

    @ViewBuilder private var playGroup: some View {
        RibbonButton(title: "Play", symbol: "play.fill", tint: Theme.play, disabled: editor.playing) { editor.togglePlay() }
        RibbonButton(title: "Stop", symbol: "stop.fill", tint: Theme.stop, disabled: !editor.playing) { editor.togglePlay() }
    }

    @ViewBuilder private var homeTools: some View {
        clipboardGroup
        RibbonDivider()
        toolGroup
        VStack(alignment: .leading, spacing: 8) {
            RibbonCheckbox(title: "Collisions", isOn: $editor.collisions)
            RibbonCheckbox(title: "Snap", isOn: $editor.snapEnabled)
        }
        .padding(.horizontal, 6)
        RibbonDivider()
        RibbonButton(title: "Toolbox", symbol: "shippingbox.fill", active: editor.showToolbox, action: onToggleToolbox)
        partMenu
        RibbonMenu(title: "UI", symbol: "rectangle.on.rectangle") {
            ForEach(ClassInfo.insertable.filter { $0.category == "UI" }) { c in
                Button { editor.insert(c) } label: { Label(c.label, systemImage: c.symbol) }
            }
        }
        RibbonDivider()
        colorMenu
        materialMenu
        anchorButton
        RibbonDivider()
        playGroup
        RibbonDivider()
        RibbonButton(title: "Settings", symbol: "gearshape", action: onSettings)
        RibbonButton(title: "Publish", symbol: "icloud.and.arrow.up", tint: Theme.play, action: onPublish)
    }

    @ViewBuilder private var modelTools: some View {
        toolGroup
        RibbonDivider()
        RibbonMenu(title: "Move \(editor.moveSnap.studioString)", symbol: "ruler") {
            ForEach([0.1, 0.25, 0.5, 1, 2, 4, 8], id: \.self) { v in
                Button("\(v.studioString) studs") { editor.moveSnap = v; editor.snapEnabled = true }
            }
            Button("Turn Off Snapping") { editor.snapEnabled = false }
        }
        RibbonMenu(title: "Rotate \(editor.rotateSnap.studioString)°", symbol: "angle") {
            ForEach([1.0, 5, 15, 30, 45, 90], id: \.self) { v in
                Button("\(v.studioString)°") { editor.rotateSnap = v; editor.snapEnabled = true }
            }
        }
        RibbonDivider()
        RibbonButton(title: "Group", symbol: "square.on.square.dashed") { editor.groupSelection() }
        RibbonButton(title: "Ungroup", symbol: "square.split.2x2") { editor.ungroupSelection() }
        anchorButton
        RibbonDivider()
        partMenu
        colorMenu
        materialMenu
        RibbonMenu(title: "Effects", symbol: "sparkles") {
            ForEach(ClassInfo.insertable.filter { $0.category == "Effects" }) { c in
                Button { editor.insert(c) } label: { Label(c.label, systemImage: c.symbol) }
            }
        }
        RibbonMenu(title: "Insert", symbol: "plus.square") {
            ForEach(ClassInfo.insertable) { c in
                Button { editor.insert(c) } label: { Label(c.label, systemImage: c.symbol) }
            }
        }
    }

    @ViewBuilder private var scriptTools: some View {
        RibbonButton(title: "Script", symbol: "doc.text.fill", tint: Theme.scriptIcon) { editor.insert(ClassInfo.insertable.first { $0.className == "Script" }!) }
        RibbonButton(title: "LocalScript", symbol: "doc.text.fill", tint: Color(hex: 0x5C9DFF)) { editor.insert(ClassInfo.insertable.first { $0.className == "LocalScript" }!) }
        RibbonButton(title: "ModuleScript", symbol: "doc.text.fill", tint: Color(hex: 0x6FCF97)) { editor.insert(ClassInfo.insertable.first { $0.className == "ModuleScript" }!) }
        RibbonDivider()
        RibbonMenu(title: "Open Script", symbol: "list.bullet.rectangle") {
            let scripts = editor.game.descendants.filter(\.isScript)
            if scripts.isEmpty { Text("No scripts") }
            ForEach(scripts) { s in
                Button { editor.openScript(s.id) } label: { Label(s.fullName, systemImage: "doc.text") }
            }
        }
        RibbonButton(title: "Close All", symbol: "xmark.square") {
            editor.openScripts.removeAll(); editor.activeScript = nil
        }
    }

    @ViewBuilder private var avatarTools: some View {
        RibbonButton(title: "Dummy", symbol: "figure.stand") { editor.insert(DummyBuilder.make()) }
        RibbonButton(title: "SpawnLocation", symbol: "figure.stand.line.dotted.figure.stand") {
            editor.insert(ClassInfo.insertable.first { $0.className == "SpawnLocation" }!)
        }
        RibbonButton(title: "Tool", symbol: "hammer.fill") { editor.insert(ClassInfo.insertable.first { $0.className == "Tool" }!) }
    }

    @ViewBuilder private var testTools: some View {
        playGroup
        RibbonDivider()
        RibbonButton(title: "Output", symbol: "text.alignleft", active: editor.showOutput) { editor.showOutput.toggle() }
        RibbonButton(title: "Clear", symbol: "trash") { editor.clearLogs() }
    }

    @ViewBuilder private var uiTools: some View {
        ForEach(ClassInfo.insertable.filter { $0.category == "UI" }) { c in
            RibbonButton(title: c.label, symbol: c.symbol) { editor.insert(c) }
        }
    }

    @ViewBuilder private var viewTools: some View {
        RibbonButton(title: "Explorer", symbol: "list.bullet.indent", active: editor.showExplorer) { editor.showExplorer.toggle() }
        RibbonButton(title: "Properties", symbol: "slider.horizontal.3", active: editor.showProperties) { editor.showProperties.toggle() }
        RibbonButton(title: "Output", symbol: "text.alignleft", active: editor.showOutput) { editor.showOutput.toggle() }
        RibbonButton(title: "Toolbox", symbol: "shippingbox.fill", active: editor.showToolbox, action: onToggleToolbox)
        RibbonDivider()
        RibbonButton(title: "Focus", symbol: "scope") { editor.viewport?.focusSelection() }
    }

    @ViewBuilder private var pluginTools: some View {
        HStack(spacing: 8) {
            Image(systemName: "puzzlepiece.extension").foregroundStyle(Theme.textSecondary)
            Text("Roblox Studio desktop plugins can't run on iOS.")
                .font(.studio(12))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 12)
    }
}

enum DummyBuilder {
    static func make() -> Instance {
        let model = Instance("Model", name: "Dummy")
        func part(_ name: String, _ size: Vec3, _ pos: Vec3, _ color: Color3) -> Instance {
            let p = ClassInfo.make(className: "Part")
            p.name = name
            p.size = size
            p.cframe = CFrame(position: pos)
            p.color = color
            return p
        }
        let skin = Color3(r8: 234, g8: 184, b8: 146)
        let shirt = Color3(r8: 13, g8: 105, b8: 172)
        let pants = Color3(r8: 40, g8: 127, b8: 71)
        let head = part("Head", Vec3(x: 2, y: 1, z: 1), Vec3(x: 0, y: 4.5, z: 0), skin)
        model.addChild(head)
        model.addChild(part("Torso", Vec3(x: 2, y: 2, z: 1), Vec3(x: 0, y: 3, z: 0), shirt))
        model.addChild(part("Left Arm", Vec3(x: 1, y: 2, z: 1), Vec3(x: -1.5, y: 3, z: 0), skin))
        model.addChild(part("Right Arm", Vec3(x: 1, y: 2, z: 1), Vec3(x: 1.5, y: 3, z: 0), skin))
        model.addChild(part("Left Leg", Vec3(x: 1, y: 2, z: 1), Vec3(x: -0.5, y: 1, z: 0), pants))
        model.addChild(part("Right Leg", Vec3(x: 1, y: 2, z: 1), Vec3(x: 0.5, y: 1, z: 0), pants))
        let hum = Instance("Humanoid")
        model.addChild(hum)
        return model
    }
}
