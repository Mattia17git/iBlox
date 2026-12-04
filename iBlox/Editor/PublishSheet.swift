import SwiftUI

struct PublishSheet: View {
    @ObservedObject var editor: EditorState
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var account: AccountStore
    @Environment(\.dismiss) private var dismiss

    @State private var placeIdText = ""
    @State private var universeIdText = ""
    @State private var publishLive = true
    @State private var busy = false
    @State private var resolving = false
    @State private var resultVersion: Int?
    @State private var errorText: String?
    @State private var showAccount = false
    @State private var experienceName: String?
    @State private var showCreate = false

    private var placeId: Int64? { Int64(placeIdText.trimmingCharacters(in: .whitespaces)) }
    private var universeId: Int64? { Int64(universeIdText.trimmingCharacters(in: .whitespaces)) }
    private var canPublish: Bool { placeId != nil && universeId != nil && !account.apiKey.isEmpty && !busy }

    var body: some View {
        NavigationStack {
            Form {
                if account.apiKey.isEmpty {
                    Section {
                        Label("You need an Open Cloud API key to publish.", systemImage: "key.fill")
                            .foregroundStyle(Theme.warning)
                        Button("Set Up API Key") { showAccount = true }
                    }
                }

                Section {
                    Button { showCreate = true } label: {
                        Label("Create Experience on Roblox", systemImage: "plus.app.fill")
                    }
                    if !account.remoteGames.isEmpty {
                        Menu {
                            ForEach(account.remoteGames) { g in
                                Button(g.name) {
                                    universeIdText = String(g.id)
                                    placeIdText = String(g.rootPlaceId)
                                    experienceName = g.name
                                }
                            }
                        } label: {
                            Label("Choose from your public experiences", systemImage: "list.bullet")
                        }
                    }
                    HStack {
                        Text("Place ID")
                        TextField("e.g. 1234567890", text: $placeIdText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Universe ID")
                        TextField("automatic", text: $universeIdText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Button {
                        resolveUniverse()
                    } label: {
                        HStack {
                            Text("Find Universe ID from Place ID")
                            if resolving { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(placeId == nil || resolving)
                    if let n = experienceName {
                        LabeledContent("Experience", value: n)
                    }
                } header: {
                    Text("Destination")
                } footer: {
                    Text("The Place ID is the number in the game URL (roblox.com/games/<PlaceID>/...). No experience yet? Use Create Experience on Roblox above.")
                }

                Section {
                    Picker("Type", selection: $publishLive) {
                        Text("Publish").tag(true)
                        Text("Save Only").tag(false)
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(publishLive ? "The new version becomes the live, playable version right away." : "Creates a saved version (visible in Studio version history) without updating the live game.")
                }

                Section {
                    Button {
                        Task { await publish() }
                    } label: {
                        HStack {
                            Spacer()
                            if busy { ProgressView().tint(.white) }
                            Text(busy ? "Publishing..." : (publishLive ? "Publish to Roblox" : "Save to Roblox"))
                                .bold()
                            Spacer()
                        }
                    }
                    .listRowBackground(canPublish ? Theme.accent : Theme.pill)
                    .foregroundStyle(.white)
                    .disabled(!canPublish)
                }

                if let v = resultVersion {
                    Section {
                        Label("Version \(v) \(publishLive ? "published" : "saved") successfully!", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.success)
                        if let pid = placeId, let url = URL(string: "https://www.roblox.com/games/\(pid)") {
                            Link(destination: url) { Label("Open the Game on Roblox", systemImage: "play.circle.fill") }
                        }
                    }
                }
                if let e = errorText {
                    Section { Text(e).foregroundStyle(Theme.error).font(.studio(13)) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.panel)
            .navigationTitle("Publish to Roblox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .sheet(isPresented: $showAccount) { AccountView() }
            .sheet(isPresented: $showCreate) {
                CreateExperienceSheet(mode: .link(editor.projectID)) { universe, place in
                    universeIdText = String(universe)
                    placeIdText = String(place)
                    experienceName = nil
                    Task { experienceName = await RobloxAPI.gameName(universeId: universe) }
                }
            }
            .onAppear {
                if let m = store.meta(editor.projectID) {
                    placeIdText = m.placeId.map { String($0) } ?? ""
                    universeIdText = m.universeId.map { String($0) } ?? ""
                }
            }
        }
    }

    private func resolveUniverse() {
        guard let pid = placeId else { return }
        resolving = true
        errorText = nil
        Task {
            defer { resolving = false }
            do {
                let u = try await RobloxAPI.universeId(forPlace: pid)
                universeIdText = String(u)
                experienceName = await RobloxAPI.gameName(universeId: u)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }

    private func publish() async {
        guard let pid = placeId else { return }
        busy = true
        errorText = nil
        resultVersion = nil
        defer { busy = false }
        do {
            var uid = universeId
            if uid == nil { uid = try await RobloxAPI.universeId(forPlace: pid); universeIdText = String(uid!) }
            guard let universe = uid else { return }
            editor.save(to: store)
            let data = editor.serialized()
            editor.log("Uploading \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)) to place \(pid)...", context: "Publish")
            let version = try await RobloxAPI.publishPlace(apiKey: account.apiKey, universeId: universe, placeId: pid,
                                                           rbxlx: data, publish: publishLive)
            resultVersion = version
            if var m = store.meta(editor.projectID) {
                m.universeId = universe
                m.placeId = pid
                m.lastPublishedVersion = version
                m.lastPublished = Date()
                store.update(m)
            }
            editor.log("Version \(version) \(publishLive ? "published" : "saved") to Roblox", level: .success, context: "Publish")
        } catch {
            errorText = error.localizedDescription
            editor.log("Publish failed: \(error.localizedDescription)", level: .error, context: "Publish")
        }
    }
}
