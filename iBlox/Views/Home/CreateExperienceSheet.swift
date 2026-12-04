import SwiftUI
import SafariServices

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.dismissButtonStyle = .done
        vc.preferredBarTintColor = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
        vc.preferredControlTintColor = .white
        return vc
    }

    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

struct CreateExperienceSheet: View {
    enum Mode: Equatable {
        case newProject
        case link(UUID)
    }

    var mode: Mode = .newProject
    var onLinked: ((Int64, Int64) -> Void)? = nil

    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss

    @State private var showSafari = false
    @State private var input = ""
    @State private var resolving = false
    @State private var error: String?
    @State private var found: ResolvedExperience?
    @State private var template: PlaceTemplate = .baseplate

    private static let creatorHub = URL(string: "https://create.roblox.com/dashboard/creations")!

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showSafari = true } label: {
                        Label("Open Creator Hub", systemImage: "plus.app.fill")
                            .font(.studio(15, .semibold))
                    }
                } header: {
                    Text("1. Create it on Roblox")
                } footer: {
                    Text("Sign in, tap Create Experience, give it a name and open it. Then copy the page link from the address bar (or the Place ID) and close the browser.")
                }

                Section {
                    HStack {
                        TextField("Experience link or Place ID", text: $input)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .onSubmit { resolve() }
                        Button("Paste") {
                            if let s = UIPasteboard.general.string { input = s; resolve() }
                        }
                        .buttonStyle(.bordered)
                    }
                    Button {
                        resolve()
                    } label: {
                        HStack {
                            Text("Find Experience")
                            if resolving { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || resolving)

                    if let f = found {
                        HStack(spacing: 12) {
                            AsyncImage(url: f.iconURL) { $0.resizable().scaledToFill() } placeholder: { Theme.thumbPlaceholder }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(f.name ?? "Your experience").font(.studio(15, .bold))
                                Text("Universe \(f.universeId) · Place \(f.placeId)")
                                    .font(.studio(12))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    if let e = error {
                        Text(e).font(.studio(12)).foregroundStyle(Theme.error)
                    }
                } header: {
                    Text("2. Paste the link")
                }

                if let f = found {
                    Section {
                        switch mode {
                        case .newProject:
                            Picker("Template", selection: $template) {
                                ForEach(PlaceTemplate.allCases) { Text($0.title).tag($0) }
                            }
                            Button("Create Project") { createProject(f) }
                                .font(.studio(15, .semibold))
                        case .link(let id):
                            Button("Link to This Project") { link(f, to: id) }
                                .font(.studio(15, .semibold))
                        }
                    } header: {
                        Text("3. Start building")
                    } footer: {
                        Text("Publishing from iBlox replaces the place on Roblox with your project.")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.appBackground)
            .navigationTitle("Create Experience")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .fullScreenCover(isPresented: $showSafari, onDismiss: pickUpClipboard) {
                SafariView(url: Self.creatorHub).ignoresSafeArea()
            }
        }
    }

    private func pickUpClipboard() {
        guard found == nil, UIPasteboard.general.hasStrings,
              let s = UIPasteboard.general.string, RobloxAPI.looksLikeExperienceReference(s) else { return }
        input = s
        resolve()
    }

    private func resolve() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        resolving = true
        error = nil
        found = nil
        Task {
            defer { resolving = false }
            do { found = try await RobloxAPI.resolveExperience(from: text) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func createProject(_ f: ResolvedExperience) {
        var m = store.create(name: f.name ?? "Untitled Experience", template: template)
        m.universeId = f.universeId
        m.placeId = f.placeId
        store.update(m)
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.open(m.id) }
    }

    private func link(_ f: ResolvedExperience, to id: UUID) {
        if var m = store.meta(id) {
            m.universeId = f.universeId
            m.placeId = f.placeId
            store.update(m)
        }
        onLinked?(f.universeId, f.placeId)
        dismiss()
    }
}
