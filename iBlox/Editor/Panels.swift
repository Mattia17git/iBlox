import SwiftUI

struct PanelHeader: View {
    var title: String
    var onClose: (() -> Void)?
    var body: some View {
        ZStack {
            Text(title).font(.studio(12, .medium)).foregroundStyle(Theme.textPrimary)
            HStack {
                Spacer()
                if let onClose {
                    Button(action: onClose) { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 28, height: 28)
                }
            }
        }
        .frame(height: 30)
        .padding(.horizontal, 6)
        .background(Theme.panelHeader)
    }
}

struct ExplorerPanel: View {
    @ObservedObject var editor: EditorState
    var onClose: (() -> Void)? = nil
    @State private var query = ""

    private struct Row: Identifiable { let inst: Instance; let depth: Int; var id: UUID { inst.id } }

    private func sortedChildren(_ i: Instance) -> [Instance] {
        guard i.className == "DataModel" else { return i.children }
        return i.children.sorted {
            (ClassInfo.serviceOrder.firstIndex(of: $0.className) ?? 99) < (ClassInfo.serviceOrder.firstIndex(of: $1.className) ?? 99)
        }
    }

    private var rows: [Row] {
        _ = editor.revision
        if !query.isEmpty {
            return editor.game.descendants
                .filter { $0.name.localizedCaseInsensitiveContains(query) || $0.className.localizedCaseInsensitiveContains(query) }
                .map { Row(inst: $0, depth: 0) }
        }
        var out: [Row] = []
        func walk(_ i: Instance, _ d: Int) {
            for c in sortedChildren(i) {
                out.append(Row(inst: c, depth: d))
                if editor.expanded.contains(c.id) { walk(c, d + 1) }
            }
        }
        walk(editor.game, 0)
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "Explorer", onClose: onClose)
            HStack(spacing: 6) {
                TextField("", text: $query, prompt: Text("Search").foregroundColor(Theme.textMuted))
                    .font(.studio(12))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Menu {
                    Button { editor.expanded.removeAll() } label: { Label("Collapse All", systemImage: "chevron.up") }
                    Button { editor.expanded = Set(editor.game.descendants.filter { !$0.children.isEmpty }.map(\.id)) } label: {
                        Label("Expand All", systemImage: "chevron.down")
                    }
                } label: { Image(systemName: "ellipsis").foregroundStyle(Theme.textSecondary).frame(width: 24, height: 24) }
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 4).fill(Theme.field))
            .padding(6)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { row in
                            ExplorerRow(editor: editor, inst: row.inst, depth: row.depth).id(row.id)
                        }
                    }
                    .padding(.bottom, 20)
                }
                .onChange(of: editor.selection) { _, sel in
                    if let last = sel.last { withAnimation { proxy.scrollTo(last, anchor: .center) } }
                }
            }
        }
        .background(Theme.panel)
    }
}

struct ExplorerRow: View {
    @ObservedObject var editor: EditorState
    let inst: Instance
    let depth: Int
    @State private var renameText = ""
    @FocusState private var renameFocused: Bool

    var body: some View {
        let selected = editor.selection.contains(inst.id)
        let icon = ClassInfo.icon(for: inst.className)
        let isRenaming = editor.renaming == inst.id
        HStack(spacing: 4) {
            Group {
                if !inst.children.isEmpty {
                    Button {
                        if editor.expanded.contains(inst.id) { editor.expanded.remove(inst.id) } else { editor.expanded.insert(inst.id) }
                    } label: {
                        Image(systemName: editor.expanded.contains(inst.id) ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(width: 18, height: 26)
                            .contentShape(Rectangle())
                    }
                } else {
                    Color.clear.frame(width: 18, height: 26)
                }
            }
            Image(systemName: icon.symbol).font(.system(size: 12)).foregroundStyle(icon.color).frame(width: 18)
            if isRenaming {
                TextField("", text: $renameText)
                    .font(.studio(13))
                    .focused($renameFocused)
                    .onAppear { renameText = inst.name; renameFocused = true }
                    .onSubmit { editor.rename(inst, renameText); editor.renaming = nil }
            } else {
                Text(inst.name).font(.studio(13)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.leading, CGFloat(depth) * 14 + 4)
        .frame(height: 26)
        .background(selected ? Theme.rowSelected : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if inst.isScript { editor.openScript(inst.id) } else { editor.select(inst.id); editor.viewport?.focusSelection() }
        }
        .onTapGesture { editor.select(inst.id) }
        .contextMenu { ExplorerContextMenu(editor: editor, inst: inst) }
        .draggable(inst.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let s = items.first, let id = UUID(uuidString: s), let child = editor.instance(id) else { return false }
            editor.reparent(child, to: inst)
            return true
        }
    }
}

struct ExplorerContextMenu: View {
    @ObservedObject var editor: EditorState
    let inst: Instance

    var body: some View {
        if inst.isScript {
            Button { editor.openScript(inst.id) } label: { Label("Open Script", systemImage: "doc.text") }
        }
        Menu {
            ForEach(["Parts", "Organization", "Script", "Effects", "UI"], id: \.self) { cat in
                Section(cat) {
                    ForEach(ClassInfo.insertable.filter { $0.category == cat }) { c in
                        Button {
                            editor.select(inst.id)
                            editor.insert(c)
                        } label: { Label(c.label, systemImage: c.symbol) }
                    }
                }
            }
        } label: { Label("Insert Object", systemImage: "plus") }
        if !inst.isService {
            Button { editor.select(inst.id); editor.renaming = inst.id } label: { Label("Rename", systemImage: "pencil") }
            Button { editor.select(inst.id); editor.duplicateSelection() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button { editor.select(inst.id); editor.copySelection() } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { editor.select(inst.id); editor.cutSelection() } label: { Label("Cut", systemImage: "scissors") }
        }
        Button { editor.select(inst.id); editor.paste() } label: { Label("Paste Into", systemImage: "doc.on.clipboard") }
        if !inst.isService {
            Button { editor.select(inst.id); editor.groupSelection() } label: { Label("Group", systemImage: "square.on.square.dashed") }
            if inst.className == "Model" || inst.className == "Folder" {
                Button { editor.select(inst.id); editor.ungroupSelection() } label: { Label("Ungroup", systemImage: "square.split.2x2") }
            }
            Divider()
            Button(role: .destructive) { editor.select(inst.id); editor.deleteSelection() } label: { Label("Delete", systemImage: "trash") }
        }
    }
}

struct PropertiesPanel: View {
    @ObservedObject var editor: EditorState
    @State private var filter = ""
    @State private var collapsed: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(title: "Properties")
            TextField("", text: $filter, prompt: Text("Filter Properties").foregroundColor(Theme.textMuted))
                .font(.studio(12))
                .foregroundStyle(Theme.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 4).fill(Theme.field))
                .padding(6)
            if let inst = editor.primary {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(sections(for: inst)) { section in
                            Section {
                                if !collapsed.contains(section.id) {
                                    ForEach(section.keys, id: \.self) { key in
                                        PropertyRow(editor: editor, inst: inst, key: key)
                                    }
                                }
                            } header: {
                                Button {
                                    if collapsed.contains(section.id) { collapsed.remove(section.id) } else { collapsed.insert(section.id) }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: collapsed.contains(section.id) ? "chevron.right" : "chevron.down")
                                            .font(.system(size: 9, weight: .bold))
                                        Text(section.id).font(.studio(12, .bold))
                                        Spacer()
                                    }
                                    .foregroundStyle(Theme.textPrimary)
                                    .padding(.horizontal, 8)
                                    .frame(height: 26)
                                    .background(Theme.panelHeader)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 30)
                }
                .id(inst.id)
            } else {
                Spacer()
                Text("Select an object to see its properties")
                    .font(.studio(12))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            }
        }
        .background(Theme.panel)
    }

    struct PropSection: Identifiable { let id: String; let keys: [String] }

    private func sections(for inst: Instance) -> [PropSection] {
        _ = editor.revision
        var keys = ["ClassName", "Parent"] + inst.propertyOrder.filter { $0 != RBXLXWriter.rootExtrasKey }
        if inst["CFrame"] != nil {
            keys.removeAll { $0 == "CFrame" }
            keys += ["Position", "Orientation"]
        }
        if !filter.isEmpty {
            keys = keys.filter { ClassInfo.displayName(forProperty: $0).localizedCaseInsensitiveContains(filter) }
        }
        var dict: [String: [String]] = [:]
        for k in keys {
            let cat = ["ClassName", "Parent"].contains(k) ? "Data" : ClassInfo.category(forProperty: k)
            dict[cat, default: []].append(k)
        }
        return ClassInfo.categoryOrder.compactMap { c in dict[c].map { PropSection(id: c, keys: $0) } }
    }
}

struct PropertyRow: View {
    @ObservedObject var editor: EditorState
    let inst: Instance
    let key: String

    var body: some View {
        HStack(spacing: 0) {
            Text(ClassInfo.displayName(forProperty: key))
                .font(.studio(12))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 18)
            Rectangle().fill(Theme.panelBorder).frame(width: 1)
            editorView
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
        }
        .frame(minHeight: 28)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.panelBorder.opacity(0.6)).frame(height: 1) }
    }

    @ViewBuilder private var editorView: some View {
        switch key {
        case "ClassName":
            Text(inst.className).font(.studio(12)).foregroundStyle(Theme.textMuted)
        case "Parent":
            Text(inst.parent?.name ?? "nil").font(.studio(12)).foregroundStyle(Theme.textMuted)
        case "Position":
            Vec3Field(value: inst.cframe.position) { v in
                var cf = inst.cframe; cf.position = v; editor.set(inst, "CFrame", .cframe(cf))
            }
        case "Orientation":
            Vec3Field(value: inst.cframe.orientationDegrees) { v in
                var cf = inst.cframe; cf.rotation = CFrame.fromOrientation(degrees: v); editor.set(inst, "CFrame", .cframe(cf))
            }
        case "Material":
            Picker("", selection: Binding(get: { inst.material }, set: { editor.set(inst, "Material", .token($0.rawValue)) })) {
                ForEach(RobloxMaterial.allCases) { Text($0.enumName).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu).tint(Theme.textPrimary).font(.studio(12))
        case "shape", "Shape":
            Picker("", selection: Binding(get: { inst.shape }, set: { editor.set(inst, key, .token($0.rawValue)) })) {
                ForEach([PartShape.block, .ball, .cylinder, .wedge, .cornerWedge]) { Text($0.enumName).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu).tint(Theme.textPrimary)
        case "Source":
            Button("Open Script") { editor.openScript(inst.id) }.font(.studio(12))
        default:
            valueEditor
        }
    }

    @ViewBuilder private var valueEditor: some View {
        switch inst[key] {
        case .string(let s)?:
            CommitTextField(text: s) { editor.set(inst, key, .string($0)) }
        case .content(let s)?:
            CommitTextField(text: s) { editor.set(inst, key, .content($0)) }
        case .bool(let b)?:
            Button { editor.set(inst, key, .bool(!b)) } label: {
                Image(systemName: b ? "checkmark.square.fill" : "square")
                    .foregroundStyle(b ? Theme.accent : Theme.textSecondary)
                    .font(.system(size: 15))
            }
        case .float(let d)?:
            NumberField(value: d) { editor.set(inst, key, .float($0)) }
        case .double(let d)?:
            NumberField(value: d) { editor.set(inst, key, .double($0)) }
        case .int(let i)?:
            NumberField(value: Double(i)) { editor.set(inst, key, .int(Int($0))) }
        case .int64(let i)?:
            NumberField(value: Double(i)) { editor.set(inst, key, .int64(Int64($0))) }
        case .token(let t)?:
            NumberField(value: Double(t)) { editor.set(inst, key, .token(Int($0))) }
        case .vector3(let v)?:
            Vec3Field(value: v) { editor.set(inst, key, .vector3($0)) }
        case .color3(let c)?:
            ColorField(color: c) { editor.set(inst, key, .color3($0)) }
        case .color3uint8(let c)?:
            ColorField(color: c) { editor.set(inst, key, .color3uint8($0)) }
        case .cframe(let cf)?:
            Text("\(cf.position.x.studioString), \(cf.position.y.studioString), \(cf.position.z.studioString)")
                .font(.studio(12)).foregroundStyle(Theme.textMuted)
        default:
            Text(inst[key]?.xmlTag ?? "-").font(.studio(12)).foregroundStyle(Theme.textMuted)
        }
    }
}

struct CommitTextField: View {
    let text: String
    var onCommit: (String) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $draft)
            .font(.studio(12))
            .foregroundStyle(Theme.textPrimary)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused)
            .onAppear { draft = text }
            .onChange(of: text) { _, new in if !focused { draft = new } }
            .onChange(of: focused) { _, f in if !f && draft != text { onCommit(draft) } }
            .onSubmit { if draft != text { onCommit(draft) } }
    }
}

struct NumberField: View {
    let value: Double
    var onCommit: (Double) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("", text: $draft)
            .font(.studio(12).monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            .keyboardType(.numbersAndPunctuation)
            .focused($focused)
            .onAppear { draft = value.studioString }
            .onChange(of: value) { _, v in if !focused { draft = v.studioString } }
            .onChange(of: focused) { _, f in if !f { commit() } }
            .onSubmit(commit)
    }

    private func commit() {
        let normalized = draft.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        if let d = Double(normalized), d != value { onCommit(d) } else { draft = value.studioString }
    }
}

struct Vec3Field: View {
    let value: Vec3
    var onCommit: (Vec3) -> Void
    @State private var draft = ""
    @FocusState private var focused: Bool

    private func format(_ v: Vec3) -> String { "\(v.x.studioString), \(v.y.studioString), \(v.z.studioString)" }

    var body: some View {
        TextField("", text: $draft)
            .font(.studio(12).monospacedDigit())
            .foregroundStyle(Theme.textPrimary)
            .keyboardType(.numbersAndPunctuation)
            .focused($focused)
            .onAppear { draft = format(value) }
            .onChange(of: value) { _, v in if !focused { draft = format(v) } }
            .onChange(of: focused) { _, f in if !f { commit() } }
            .onSubmit(commit)
    }

    private func commit() {
        let parts = draft.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " })
            .compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 3 {
            let v = Vec3(x: parts[0], y: parts[1], z: parts[2])
            if v != value { onCommit(v) }
        }
        draft = format(parts.count == 3 ? Vec3(x: parts[0], y: parts[1], z: parts[2]) : value)
    }
}

struct ColorField: View {
    let color: Color3
    var onCommit: (Color3) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ColorPicker("", selection: Binding(
                get: { Color(.sRGB, red: color.r, green: color.g, blue: color.b) },
                set: { new in
                    let ui = UIColor(new)
                    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                    ui.getRed(&r, green: &g, blue: &b, alpha: &a)
                    let c = Color3(r8: Int((r * 255).rounded()), g8: Int((g * 255).rounded()), b8: Int((b * 255).rounded()))
                    if c != color { onCommit(c) }
                }), supportsOpacity: false)
            .labelsHidden()
            .frame(width: 26)
            Text("[\(color.r8), \(color.g8), \(color.b8)]").font(.studio(12).monospacedDigit()).foregroundStyle(Theme.textPrimary)
        }
    }
}

struct OutputPanel: View {
    @ObservedObject var editor: EditorState
    @State private var filter: LogEntry.Level?

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss.SSS"; return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    Button("All Messages") { filter = nil }
                    Button("Warnings") { filter = .warning }
                    Button("Errors") { filter = .error }
                } label: {
                    HStack(spacing: 6) {
                        Text(filterName).font(.studio(11))
                        Image(systemName: "chevron.down").font(.system(size: 8))
                    }
                    .padding(.horizontal, 8).frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: 4).stroke(Theme.panelBorder))
                }
                Spacer()
                Text("Output").font(.studio(12, .medium))
                Spacer()
                Button { editor.clearLogs() } label: { Image(systemName: "trash").font(.system(size: 12)) }
                Button { editor.showOutput = false } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)) }
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(Theme.panelHeader)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(entries) { e in
                            Text("\(Self.timeFormatter.string(from: e.date))  \(e.text)  -  \(e.context)")
                                .font(.system(size: 12, weight: e.level == .info ? .regular : .bold, design: .monospaced))
                                .foregroundStyle(color(e.level))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(e.id)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: editor.logs.count) { _, _ in
                    if let last = entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                }
            }
        }
        .background(Theme.panel)
    }

    private var entries: [LogEntry] { filter.map { f in editor.logs.filter { $0.level == f } } ?? editor.logs }
    private var filterName: String {
        switch filter { case .warning?: return "Warnings"; case .error?: return "Errors"; default: return "All Messages" }
    }
    private func color(_ l: LogEntry.Level) -> Color {
        switch l {
        case .info: return Theme.textPrimary
        case .warning: return Theme.warning
        case .error: return Theme.error
        case .success: return Theme.success
        }
    }
}

struct ToolboxPanel: View {
    @ObservedObject var editor: EditorState
    var onClose: (() -> Void)? = nil
    @State private var query = ""

    private let categories = ["Parts", "Organization", "Script", "Effects", "UI"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelHeader(title: "Toolbox", onClose: onClose ?? { editor.showToolbox = false })
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal")
                        Text("Objects").font(.studio(13, .bold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                        TextField("", text: $query, prompt: Text("Search").foregroundColor(Theme.textMuted))
                            .textInputAutocapitalization(.never)
                    }
                    .font(.studio(13))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Theme.field))

                    ForEach(categories, id: \.self) { cat in
                        let items = ClassInfo.insertable.filter {
                            $0.category == cat && (query.isEmpty || $0.label.localizedCaseInsensitiveContains(query))
                        }
                        if !items.isEmpty {
                            Text(cat).font(.studio(13, .bold)).foregroundStyle(Theme.textPrimary)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(items) { c in
                                    Button { editor.insert(c) } label: {
                                        VStack(spacing: 6) {
                                            Image(systemName: c.symbol).font(.system(size: 18))
                                                .foregroundStyle(ClassInfo.icon(for: c.className).color)
                                            Text(c.label).font(.studio(12, .medium)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 58)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panelHeader))
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(10)
            }
        }
        .background(Theme.panel)
    }
}
