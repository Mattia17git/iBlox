import SwiftUI

struct EditorContainer: View {
    let projectID: UUID
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var editor: EditorState?
    @State private var error: String?

    var body: some View {
        ZStack {
            Theme.panel.ignoresSafeArea()
            if let editor {
                EditorView(editor: editor)
            } else if let error {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(Theme.warning)
                    Text(error).multilineTextAlignment(.center).foregroundStyle(Theme.textPrimary)
                    Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
                }
                .padding(40)
            } else {
                ProgressView("Loading...").tint(.white).foregroundStyle(Theme.textPrimary)
            }
        }
        .task {
            guard editor == nil else { return }
            do { editor = EditorState(projectID: projectID, game: try store.load(projectID)) }
            catch { self.error = error.localizedDescription }
        }
    }
}

struct EditorView: View {
    @ObservedObject var editor: EditorState
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showPublish = false
    @State private var showSettings = false
    @State private var compactPanel: CompactPanel?

    enum CompactPanel { case explorer, toolbox }

    private var meta: ProjectMeta? { store.meta(editor.projectID) }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 1000
            VStack(spacing: 0) {
                menuBar
                RibbonTabs(editor: editor)
                RibbonTools(editor: editor, onPublish: { showPublish = true }, onSettings: { showSettings = true },
                            onToggleToolbox: { toggleToolbox(wide: wide) })
                Rectangle().fill(Theme.panelBorder).frame(height: 1)
                HStack(spacing: 0) {
                    if wide && editor.showToolbox {
                        ToolboxPanel(editor: editor).frame(width: 260)
                        Rectangle().fill(Theme.panelBorder).frame(width: 1)
                    }
                    VStack(spacing: 0) {
                        DocumentTabs(editor: editor, placeName: meta?.name ?? "Place")
                        ZStack(alignment: .topTrailing) {
                            ViewportView(editor: editor)
                                .opacity(editor.activeScript == nil ? 1 : 0)
                                .allowsHitTesting(editor.activeScript == nil)
                            if let sid = editor.activeScript, let s = editor.instance(sid) {
                                ScriptEditorView(editor: editor, script: s).id(sid)
                            }
                            if !wide && editor.activeScript == nil && !editor.playing {
                                compactButtons
                            }
                            if editor.playing {
                                PlayControlsOverlay(input: editor.playInput, playerName: editor.playerName)
                                PlayBadge().padding(10).frame(maxWidth: .infinity, alignment: .top)
                            } else if editor.activeScript == nil {
                                QuickBuildBar(editor: editor)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            }
                        }
                        if editor.showOutput {
                            Rectangle().fill(Theme.panelBorder).frame(height: 1)
                            OutputPanel(editor: editor).frame(height: wide ? 170 : 120)
                        }
                    }
                    if wide && (editor.showExplorer || editor.showProperties) {
                        Rectangle().fill(Theme.panelBorder).frame(width: 1)
                        VStack(spacing: 0) {
                            if editor.showExplorer { ExplorerPanel(editor: editor) }
                            if editor.showExplorer && editor.showProperties { Rectangle().fill(Theme.panelBorder).frame(height: 1) }
                            if editor.showProperties { PropertiesPanel(editor: editor) }
                        }
                        .frame(width: 290)
                    }
                }
                .overlay(alignment: .trailing) {
                    if !wide && compactPanel == .explorer {
                        VStack(spacing: 0) {
                            ExplorerPanel(editor: editor, onClose: { compactPanel = nil })
                            Rectangle().fill(Theme.panelBorder).frame(height: 1)
                            PropertiesPanel(editor: editor)
                        }
                        .frame(width: min(320, geo.size.width * 0.85))
                        .background(Theme.panel)
                        .shadow(color: .black.opacity(0.5), radius: 12)
                        .transition(.move(edge: .trailing))
                    }
                }
                .overlay(alignment: .leading) {
                    if !wide && compactPanel == .toolbox {
                        ToolboxPanel(editor: editor, onClose: { compactPanel = nil })
                            .frame(width: min(300, geo.size.width * 0.8))
                            .shadow(color: .black.opacity(0.5), radius: 12)
                            .transition(.move(edge: .leading))
                    }
                }
                .clipped()
            }
        }
        .background(Theme.panel.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .background(KeyboardShortcuts(editor: editor, save: save))
        .sheet(isPresented: $showPublish) {
            PublishSheet(editor: editor)
        }
        .sheet(isPresented: $showSettings) {
            EditorSettingsSheet(editor: editor)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active && editor.dirty { save() }
        }
        .statusBarHidden(true)
        .onAppear {
            editor.playerName = account.isSignedIn ? account.username : "Player1"
            editor.playerUserId = account.isSignedIn ? account.userId : 0
        }
        .persistentSystemOverlays(.hidden)
    }

    private func toggleToolbox(wide: Bool) {
        if wide { editor.showToolbox.toggle() }
        else { withAnimation(.easeOut(duration: 0.2)) { compactPanel = compactPanel == .toolbox ? nil : .toolbox } }
    }

    private func save() { editor.save(to: store) }

    private var compactButtons: some View {
        VStack(spacing: 8) {
            FloatingButton(symbol: "list.bullet.indent", active: compactPanel == .explorer) {
                withAnimation(.easeOut(duration: 0.2)) { compactPanel = compactPanel == .explorer ? nil : .explorer }
            }
            FloatingButton(symbol: "shippingbox.fill", active: compactPanel == .toolbox) {
                withAnimation(.easeOut(duration: 0.2)) { compactPanel = compactPanel == .toolbox ? nil : .toolbox }
            }
            FloatingButton(symbol: "scope", active: false) { editor.viewport?.focusSelection() }
        }
        .padding(10)
    }

    private var menuBar: some View {
        HStack(spacing: 14) {
            Button {
                if editor.dirty { save() }
                if editor.playing { editor.togglePlay() }
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
                    LogoMark()
                }
            }
            Text(meta?.name ?? "Place")
                .font(.studio(13, .semibold))
                .lineLimit(1)
            if editor.dirty {
                Circle().fill(Theme.textSecondary).frame(width: 6, height: 6)
            }
            Spacer(minLength: 8)
            Group {
                Button { editor.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!editor.canUndo)
                Button { editor.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!editor.canRedo)
                Button { save() } label: { Image(systemName: "square.and.arrow.down") }
                Button { editor.togglePlay() } label: {
                    Image(systemName: editor.playing ? "stop.fill" : "play.fill")
                        .foregroundStyle(editor.playing ? Theme.stop : Theme.play)
                }
                Button { showPublish = true } label: { Image(systemName: "icloud.and.arrow.up") }
                AvatarView(size: 24)
            }
            .font(.system(size: 15, weight: .medium))
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(Theme.menuBar)
    }
}

struct LogoMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(Theme.textPrimary).frame(width: 15, height: 15)
            RoundedRectangle(cornerRadius: 1).fill(Theme.menuBar).frame(width: 5, height: 5)
        }
        .rotationEffect(.degrees(15))
    }
}

struct FloatingButton: View {
    var symbol: String
    var active: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(active ? Theme.accent : Theme.panelHeader.opacity(0.92)))
                .foregroundStyle(.white)
        }
    }
}

struct PlayBadge: View {
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Theme.stop).frame(width: 8, height: 8)
            Text("Testing: press Stop to return to the editor").font(.studio(12, .medium))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black.opacity(0.6)))
    }
}

struct KeyboardShortcuts: View {
    @ObservedObject var editor: EditorState
    var save: () -> Void
    var body: some View {
        ZStack {
            Button("") { editor.undo() }.keyboardShortcut("z", modifiers: .command)
            Button("") { editor.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            Button("") { editor.duplicateSelection() }.keyboardShortcut("d", modifiers: .command)
            Button("") { editor.copySelection() }.keyboardShortcut("c", modifiers: .command)
            Button("") { editor.cutSelection() }.keyboardShortcut("x", modifiers: .command)
            Button("") { editor.paste() }.keyboardShortcut("v", modifiers: .command)
            Button("") { editor.groupSelection() }.keyboardShortcut("g", modifiers: .command)
            Button("") { editor.ungroupSelection() }.keyboardShortcut("u", modifiers: .command)
            Button("") { save() }.keyboardShortcut("s", modifiers: .command)
            Button("") { if editor.activeScript == nil { editor.deleteSelection() } }.keyboardShortcut(.delete, modifiers: .command)
            Button("") { editor.tool = .select }.keyboardShortcut("1", modifiers: .control)
            Button("") { editor.tool = .move }.keyboardShortcut("2", modifiers: .control)
            Button("") { editor.tool = .scale }.keyboardShortcut("3", modifiers: .control)
            Button("") { editor.tool = .rotate }.keyboardShortcut("4", modifiers: .control)
            Button("") { editor.viewport?.focusSelection() }.keyboardShortcut("f", modifiers: [.command, .shift])
            Button("") { editor.togglePlay() }.keyboardShortcut("p", modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }
}

struct DocumentTabs: View {
    @ObservedObject var editor: EditorState
    var placeName: String

    var body: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    tab(title: placeName, symbol: "doc", color: Theme.textPrimary, active: editor.activeScript == nil,
                        onTap: { editor.activeScript = nil }, onClose: nil)
                    ForEach(editor.openScripts, id: \.self) { id in
                        if let s = editor.instance(id) {
                            let icon = ClassInfo.icon(for: s.className)
                            tab(title: s.name, symbol: icon.symbol, color: icon.color, active: editor.activeScript == id,
                                onTap: { editor.activeScript = id }, onClose: { editor.closeScript(id) })
                        }
                    }
                }
                .padding(.horizontal, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 32)
        .background(Theme.panel)
    }

    private func tab(title: String, symbol: String, color: Color, active: Bool, onTap: @escaping () -> Void, onClose: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(color)
            Text(title).font(.studio(12)).lineLimit(1)
            if let onClose {
                Button(action: onClose) { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                    .frame(width: 18, height: 18)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 4).fill(active ? Theme.docTabActive : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct EditorSettingsSheet: View {
    @ObservedObject var editor: EditorState
    @EnvironmentObject var store: ProjectStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Experience") {
                    TextField("Name", text: $name)
                        .onAppear { name = store.meta(editor.projectID)?.name ?? "" }
                        .onSubmit { store.rename(editor.projectID, to: name) }
                    if let m = store.meta(editor.projectID) {
                        LabeledContent("Universe ID", value: m.universeId.map { String($0) } ?? "-")
                        LabeledContent("Place ID", value: m.placeId.map { String($0) } ?? "-")
                        LabeledContent("Latest Version", value: m.lastPublishedVersion.map { "v\($0)" } ?? "-")
                    }
                    Button {
                        editor.save(to: store)
                        exportURL = store.exportURL(editor.projectID)
                    } label: { Label("Export .rbxlx (opens in Roblox Studio)", systemImage: "square.and.arrow.up") }
                }
                Section("Grid Snapping") {
                    Toggle("Snapping On", isOn: $editor.snapEnabled)
                    Picker("Move", selection: $editor.moveSnap) {
                        ForEach([0.1, 0.25, 0.5, 1, 2, 4, 8], id: \.self) { Text("\($0.studioString) studs").tag($0) }
                    }
                    Picker("Rotate", selection: $editor.rotateSnap) {
                        ForEach([1.0, 5, 15, 30, 45, 90], id: \.self) { Text("\($0.studioString)°").tag($0) }
                    }
                }
                Section("Panels") {
                    Toggle("Explorer", isOn: $editor.showExplorer)
                    Toggle("Properties", isOn: $editor.showProperties)
                    Toggle("Output", isOn: $editor.showOutput)
                    Toggle("Toolbox", isOn: $editor.showToolbox)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.panel)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { store.rename(editor.projectID, to: name.isEmpty ? "Experience" : name); dismiss() }
                }
            }
            .sheet(item: Binding(get: { exportURL.map { ExportItem(url: $0) } }, set: { exportURL = $0?.url })) { item in
                ShareSheet(items: [item.url])
            }
        }
    }
}
