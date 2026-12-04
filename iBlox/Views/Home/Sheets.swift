import SwiftUI
import UniformTypeIdentifiers

struct NewExperienceSheet: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var name = "Untitled Experience"
    @State private var template: PlaceTemplate = .baseplate
    @State private var importing = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Experience name", text: $name)
                }
                Section("Starting Template") {
                    Picker("Template", selection: $template) {
                        ForEach(PlaceTemplate.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.showCreateExperience = true }
                    } label: {
                        Label("Create Experience on Roblox", systemImage: "globe")
                    }
                } footer: {
                    Text("Creates the experience on your Roblox account and links it, so you can publish to it from iBlox.")
                }
                Section {
                    Button { importing = true } label: {
                        Label("Import .rbxlx File from Roblox Studio", systemImage: "square.and.arrow.down")
                    }
                } footer: {
                    Text("In Roblox Studio desktop: File > Save to File As... > .rbxlx format. Then move the file to your iPhone/iPad (AirDrop, iCloud Drive, etc.).")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.appBackground)
            .navigationTitle("New Experience")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let m = store.create(name: name.isEmpty ? "Untitled Experience" : name, template: template)
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.open(m.id) }
                    }
                    .bold()
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.rbxlx, .xml, .data]) { result in
                if case .success(let url) = result {
                    do {
                        let m = try store.importFile(url)
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.open(m.id) }
                    } catch { self.error = error.localizedDescription }
                }
            }
            .alert("Error", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
        .presentationDetents([.large])
    }
}

struct AccountView: View {
    @EnvironmentObject var account: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var usernameField = ""
    @State private var keyField = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if account.isSignedIn {
                        HStack(spacing: 14) {
                            AvatarView(size: 54)
                            VStack(alignment: .leading) {
                                Text(account.displayName).font(.studio(17, .bold))
                                Text("@\(account.username) · ID \(account.userId)").font(.studio(13)).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        Button("Sign Out", role: .destructive) { account.signOut() }
                    } else {
                        TextField("Roblox username", text: $usernameField)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            busy = true
                            Task { await account.signIn(username: usernameField); busy = false }
                        } label: {
                            HStack { Text("Link Account"); if busy { Spacer(); ProgressView() } }
                        }
                        .disabled(usernameField.isEmpty || busy)
                    }
                } header: {
                    Text("Account")
                } footer: {
                    Text("Only used to show your avatar and public experiences. iBlox never asks for your Roblox password.")
                }

                Section {
                    SecureField("Paste your API key", text: $keyField)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onAppear { keyField = account.apiKey }
                    Button("Save and Verify") {
                        account.saveAPIKey(keyField)
                        Task { await account.checkAPIKey() }
                    }
                    if let info = account.keyInfo {
                        LabeledContent("Name", value: info.name)
                        LabeledContent("Status", value: info.expired ? "Expired" : (info.enabled ? "Active" : "Disabled"))
                        ForEach(info.scopes, id: \.self) { s in
                            Label(s, systemImage: "checkmark.shield").font(.studio(13))
                        }
                        if !info.canPublish {
                            Label("Missing universe-places:write permission", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.warning)
                        }
                    } else if !account.apiKey.isEmpty {
                        Label("API key saved in the Keychain", systemImage: "key.fill").foregroundStyle(Theme.textSecondary)
                    }
                    if let e = account.lastError {
                        Text(e).font(.studio(12)).foregroundStyle(Theme.error)
                    }
                } header: {
                    Text("Publishing (Open Cloud)")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("How to create the key:")
                        Text("1. Open create.roblox.com > Dashboard > Open Cloud > API Keys > Create API Key")
                        Text("2. Access: add \"universe-places\" with the Write operation and pick your experiences")
                        Text("3. Allowed IPs: 0.0.0.0/0 (your phone's IP changes all the time)")
                        Text("4. Copy the key and paste it here")
                        Link("Open the API Keys Page", destination: URL(string: "https://create.roblox.com/dashboard/credentials")!)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.appBackground)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct LinkRemoteSheet: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    let game: RemoteGame
    @State private var template: PlaceTemplate = .baseplate

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AsyncImage(url: game.iconURL) { $0.resizable().scaledToFill() } placeholder: { Theme.thumbPlaceholder }
                            .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(game.name).font(.studio(16, .bold))
                            Text("Universe \(game.id) · Place \(game.rootPlaceId)").font(.studio(12)).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    if let url = URL(string: "https://www.roblox.com/games/\(game.rootPlaceId)") {
                        Link(destination: url) { Label("Open on Roblox", systemImage: "safari") }
                    }
                }
                Section {
                    Picker("Template", selection: $template) {
                        ForEach(PlaceTemplate.allCases) { Text($0.title).tag($0) }
                    }
                    Button("Create Linked Project") {
                        var m = store.create(name: game.name, template: template)
                        m.universeId = game.id
                        m.placeId = game.rootPlaceId
                        store.update(m)
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.open(m.id) }
                    }
                } header: {
                    Text("New Project")
                } footer: {
                    Text("Roblox's public APIs can't download places as XML: to edit the existing place, export it from Studio desktop as .rbxlx and import it. Publishing from iBlox replaces the current version of the place.")
                }
                if !store.active.isEmpty {
                    Section("Link an Existing Project") {
                        ForEach(store.active) { m in
                            Button {
                                var mm = m
                                mm.universeId = game.id
                                mm.placeId = game.rootPlaceId
                                store.update(mm)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(m.name)
                                    Spacer()
                                    if m.placeId == game.rootPlaceId { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.appBackground)
            .navigationTitle("Link Experience")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}
