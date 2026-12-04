import SwiftUI

extension Date {
    var studioString: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "M/d/yyyy h:mm a"
        return f.string(from: self)
    }
}

struct StatusBadge: View {
    var text: String
    var symbol: String = "lock.fill"
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            Text(text).font(.studio(12, .medium))
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Theme.pill))
    }
}

struct ExperienceCard: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var router: Router
    let meta: ProjectMeta
    var width: CGFloat = 224

    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @State private var exportURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            thumbnail
                .frame(width: width - 24, height: width - 24)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            HStack {
                StatusBadge(text: meta.statusLabel, symbol: meta.lastPublished != nil ? "globe" : "lock.fill")
                Spacer()
                Menu {
                    Button { router.open(meta.id) } label: { Label("Open", systemImage: "arrow.up.right.square") }
                    Button { newName = meta.name; renaming = true } label: { Label("Rename", systemImage: "pencil") }
                    Button { store.duplicate(meta.id) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                    Button { exportURL = store.exportURL(meta.id) } label: { Label("Export .rbxlx", systemImage: "square.and.arrow.up") }
                    Button { store.setArchived(meta.id, !meta.archived) } label: {
                        Label(meta.archived ? "Restore" : "Archive", systemImage: "archivebox")
                    }
                    if let pid = meta.placeId, let url = URL(string: "https://www.roblox.com/games/\(pid)") {
                        Link(destination: url) { Label("Open on Roblox", systemImage: "safari") }
                    }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Theme.textPrimary)
            }
            Text(meta.name)
                .font(.studio(14, .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            VStack(alignment: .leading, spacing: 3) {
                Text("Last modified: \(meta.modified.studioString)")
                Text(account.isSignedIn ? account.username : "iBlox")
            }
            .font(.studio(11))
            .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: width, height: width + 120, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        .contentShape(Rectangle())
        .onTapGesture { router.open(meta.id) }
        .alert("Rename Experience", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { if !newName.isEmpty { store.rename(meta.id, to: newName) } }
        }
        .confirmationDialog("Delete \"\(meta.name)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Permanently", role: .destructive) { store.delete(meta.id) }
        } message: {
            Text("The local file will be deleted. Versions already published to Roblox are not affected.")
        }
        .sheet(item: Binding(get: { exportURL.map { ExportItem(url: $0) } }, set: { exportURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let img = store.thumbnail(meta.id) {
            Image(uiImage: img).resizable().scaledToFill()
        } else {
            ZStack {
                Theme.card
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }
}

struct ExportItem: Identifiable { let url: URL; var id: String { url.path } }

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct RemoteGameCard: View {
    let game: RemoteGame
    var width: CGFloat = 224
    var onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AsyncImage(url: game.iconURL) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Theme.thumbPlaceholder
            }
            .frame(width: width - 24, height: width - 24)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            HStack {
                StatusBadge(text: "Publish", symbol: "globe")
                Spacer()
            }
            Text(game.name).font(.studio(14, .bold)).foregroundStyle(Theme.textPrimary).lineLimit(2)
            VStack(alignment: .leading, spacing: 3) {
                if let u = game.updated { Text("Last modified: \(u.studioString)") }
                Text("\(game.visits) visits")
            }
            .font(.studio(11))
            .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(width: width, height: width + 120, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct TemplateCard: View {
    @ObservedObject private var cache = TemplateThumbnails.shared
    let template: PlaceTemplate
    var width: CGFloat = 224
    var onTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Theme.thumbPlaceholder
                if let img = cache.images[template] {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    ProgressView()
                }
            }
            .frame(width: width - 24, height: width - 24)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(template.title).font(.studio(14, .bold)).foregroundStyle(Theme.textPrimary)
        }
        .padding(12)
        .frame(width: width, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .task { cache.generate(template) }
    }
}

@MainActor
final class TemplateThumbnails: ObservableObject {
    static let shared = TemplateThumbnails()
    @Published var images: [PlaceTemplate: UIImage] = [:]

    func generate(_ t: PlaceTemplate) {
        guard images[t] == nil else { return }
        images[t] = SceneBuilder.renderThumbnail(game: t.build(), size: CGSize(width: 400, height: 400))
    }
}
