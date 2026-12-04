import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let rbxlx = UTType(importedAs: "com.roblox.rbxlx", conformingTo: .xml)
}

struct HomeView: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var router: Router
    @State private var linkGame: RemoteGame?
    @Environment(\.horizontalSizeClass) private var hsc

    private var cardWidth: CGFloat { hsc == .regular ? 224 : 180 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Welcome, \(account.greetingName)")
                    .font(.studio(hsc == .regular ? 28 : 24, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 12)
                    .padding(.bottom, 30)

                SectionHeader(title: "My Recent Experiences") { router.section = .recent }
                if store.active.isEmpty {
                    EmptyRecents()
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(store.active.prefix(12)) { m in ExperienceCard(meta: m, width: cardWidth) }
                        }
                    }
                }

                if !account.remoteGames.isEmpty {
                    SectionHeader(title: "Published on Roblox") { router.section = .experiences }
                        .padding(.top, 34)
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 10) {
                            ForEach(account.remoteGames) { g in
                                RemoteGameCard(game: g, width: cardWidth) { linkGame = g }
                            }
                        }
                    }
                }

                SectionHeader(title: "Open a Template") { router.section = .templates }
                    .padding(.top, 34)
                Text("See what's possible on Roblox with a ready-made starting point, or build your experience from scratch.")
                    .font(.studio(14))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, -6)
                    .padding(.bottom, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(PlaceTemplate.allCases) { t in
                            TemplateCard(template: t, width: cardWidth) {
                                let m = store.create(name: t == .empty ? "Untitled Experience" : t.title, template: t)
                                router.open(m.id)
                            }
                        }
                    }
                }

                Text("Discover Studio")
                    .font(.studio(20, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 34)
                Text("Learn Studio quickly with official tutorials and resources, and find out how to turn your ideas into reality.")
                    .font(.studio(14))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.top, 6)
                    .padding(.bottom, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        LearnCard(title: "Creator Documentation", symbol: "book.fill", url: "https://create.roblox.com/docs")
                        LearnCard(title: "Luau Guide", symbol: "chevron.left.forwardslash.chevron.right", url: "https://create.roblox.com/docs/luau")
                        LearnCard(title: "Open Cloud API Key", symbol: "key.fill", url: "https://create.roblox.com/dashboard/credentials")
                        LearnCard(title: "Creator Dashboard", symbol: "square.grid.3x3.fill", url: "https://create.roblox.com/dashboard/creations")
                    }
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, hsc == .regular ? 26 : 16)
        }
        .refreshable { await account.refreshGames() }
        .sheet(item: $linkGame) { g in LinkRemoteSheet(game: g) }
    }
}

struct SectionHeader: View {
    var title: String
    var action: () -> Void
    var body: some View {
        HStack {
            Text(title).font(.studio(20, .bold)).foregroundStyle(Theme.textPrimary)
            Spacer()
            Button("See All", action: action)
                .font(.studio(14, .medium))
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.bottom, 16)
    }
}

struct EmptyRecents: View {
    @EnvironmentObject var router: Router
    var body: some View {
        Button { router.showNewExperience = true } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus.circle.fill").font(.system(size: 40)).foregroundStyle(Theme.accent)
                Text("Create your first experience").font(.studio(15, .bold)).foregroundStyle(Theme.textPrimary)
                Text("Or import an .rbxlx file exported from Roblox Studio").font(.studio(12)).foregroundStyle(Theme.textSecondary)
                Button { router.showCreateExperience = true } label: {
                    Label("Create on Roblox", systemImage: "globe").pill()
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        }
    }
}

struct LearnCard: View {
    var title: String
    var symbol: String
    var url: String
    var body: some View {
        Link(destination: URL(string: url)!) {
            VStack(alignment: .leading, spacing: 12) {
                ZStack {
                    LinearGradient(colors: [Theme.accent, Color(hex: 0x1C2E7A)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(.white)
                }
                .frame(width: 200, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(title).font(.studio(14, .bold)).foregroundStyle(Theme.textPrimary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        }
    }
}

struct ExperiencesView: View {
    enum Mode { case all, recent, archive }
    enum Tab: String, CaseIterable { case mine = "Experiences", online = "On Roblox", local = "Local Files" }
    enum Sort: String, CaseIterable { case modified = "Last Modified", name = "Name", created = "Date Created" }

    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var account: AccountStore
    @EnvironmentObject var router: Router
    @Environment(\.horizontalSizeClass) private var hsc
    var mode: Mode

    @State private var query = ""
    @State private var tab: Tab = .mine
    @State private var sort: Sort = .modified
    @State private var listLayout = false
    @State private var importing = false
    @State private var importError: String?
    @State private var linkGame: RemoteGame?

    private var title: String {
        switch mode { case .all: return "Experiences"; case .recent: return "Recent"; case .archive: return "Archive" }
    }

    private var items: [ProjectMeta] {
        var list: [ProjectMeta]
        switch mode {
        case .archive: list = store.archived
        case .recent: list = Array(store.active.prefix(30))
        case .all: list = tab == .local ? store.active.filter(\.imported) : store.active
        }
        if !query.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(query) } }
        switch sort {
        case .modified: list.sort { $0.modified > $1.modified }
        case .name: list.sort { $0.name.localizedCompare($1.name) == .orderedAscending }
        case .created: list.sort { $0.created > $1.created }
        }
        return list
    }

    private var games: [RemoteGame] {
        query.isEmpty ? account.remoteGames : account.remoteGames.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if mode == .all {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(Tab.allCases, id: \.self) { t in
                            Button { tab = t } label: { Text(t.rawValue).pill(selected: tab == t) }
                        }
                        Spacer(minLength: 20)
                        controls
                    }
                    .padding(.horizontal, hsc == .regular ? 26 : 16)
                }
                .padding(.bottom, 16)
            } else {
                HStack { Spacer(); controls }.padding(.horizontal, 16).padding(.bottom, 16)
            }

            ScrollView {
                if mode == .all && tab == .online {
                    onlineGrid
                } else {
                    if mode == .all && tab == .local {
                        Button { importing = true } label: {
                            Label("Import .rbxlx File", systemImage: "square.and.arrow.down").pill()
                        }
                        .padding(.bottom, 12)
                    }
                    if items.isEmpty {
                        ContentUnavailableView(mode == .archive ? "No archived experiences" : "No experiences",
                                               systemImage: "square.dashed",
                                               description: Text(mode == .archive ? "Archived experiences show up here." : "Create a new experience or import an .rbxlx file."))
                            .padding(.top, 40)
                    } else if listLayout {
                        LazyVStack(spacing: 2) { ForEach(items) { ExperienceRow(meta: $0) } }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: hsc == .regular ? 224 : 165), spacing: 16)], spacing: 16) {
                            ForEach(items) { m in ExperienceCard(meta: m, width: hsc == .regular ? 224 : 165) }
                        }
                    }
                }
            }
            .padding(.horizontal, hsc == .regular ? 26 : 16)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.rbxlx, .xml, .data]) { result in
            switch result {
            case .success(let url):
                do { let m = try store.importFile(url); router.open(m.id) }
                catch { importError = error.localizedDescription }
            case .failure(let e): importError = e.localizedDescription
            }
        }
        .alert("Import Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(importError ?? "") }
        .sheet(item: $linkGame) { g in LinkRemoteSheet(game: g) }
    }

    private var header: some View {
        Group {
            if hsc == .regular {
                HStack(spacing: 20) {
                    Text(title).font(.studio(28, .bold)).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    SearchField(text: $query).frame(maxWidth: 340)
                    Spacer()
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text(title).font(.studio(24, .bold)).foregroundStyle(Theme.textPrimary)
                    SearchField(text: $query)
                }
            }
        }
        .padding(.horizontal, hsc == .regular ? 26 : 16)
        .padding(.top, 10)
        .padding(.bottom, 20)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(Sort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                HStack(spacing: 18) {
                    Text(sort.rawValue).font(.studio(13))
                    Image(systemName: "chevron.down").font(.system(size: 11))
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 6).stroke(Theme.searchBorder))
            }
            Button { listLayout = false } label: {
                Image(systemName: "square.grid.3x3").frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(listLayout ? Color.clear : Theme.pill))
            }
            Button { listLayout = true } label: {
                Image(systemName: "list.bullet").frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(listLayout ? Theme.pill : Color.clear))
            }
        }
        .foregroundStyle(Theme.textPrimary)
    }

    @ViewBuilder private var onlineGrid: some View {
        if !account.isSignedIn {
            ContentUnavailableView {
                Label("Link Your Account", systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text("Enter your Roblox username to see your public experiences.")
            } actions: {
                Button("Sign In") { router.showAccount = true }.buttonStyle(.borderedProminent)
            }
            .padding(.top, 40)
        } else if account.loadingGames {
            ProgressView().padding(.top, 60).frame(maxWidth: .infinity)
        } else if games.isEmpty {
            ContentUnavailableView("No public experiences", systemImage: "globe",
                                   description: Text("Only public experiences are visible without signing in. You can always link a project by entering its Place ID when publishing."))
                .padding(.top, 40)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: hsc == .regular ? 224 : 165), spacing: 16)], spacing: 16) {
                ForEach(games) { g in RemoteGameCard(game: g, width: hsc == .regular ? 224 : 165) { linkGame = g } }
            }
        }
    }
}

struct SearchField: View {
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField("", text: $text, prompt: Text("Search").foregroundColor(Theme.textMuted))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }.foregroundStyle(Theme.textMuted)
            }
        }
        .font(.studio(15))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 14)
        .frame(height: 38)
        .background(Capsule().fill(Theme.searchField))
        .overlay(Capsule().stroke(Theme.searchBorder))
    }
}

struct ExperienceRow: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var router: Router
    let meta: ProjectMeta
    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let img = store.thumbnail(meta.id) { Image(uiImage: img).resizable().scaledToFill() }
                else { Theme.thumbPlaceholder }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 4) {
                Text(meta.name).font(.studio(15, .bold))
                Text("Last modified: \(meta.modified.studioString)").font(.studio(12)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            StatusBadge(text: meta.statusLabel)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.card))
        .contentShape(Rectangle())
        .onTapGesture { router.open(meta.id) }
    }
}

struct TemplatesView: View {
    @EnvironmentObject var store: ProjectStore
    @EnvironmentObject var router: Router
    @Environment(\.horizontalSizeClass) private var hsc

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Templates").font(.studio(28, .bold)).foregroundStyle(Theme.textPrimary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: hsc == .regular ? 224 : 165), spacing: 16)], spacing: 16) {
                    ForEach(PlaceTemplate.allCases) { t in
                        TemplateCard(template: t, width: hsc == .regular ? 224 : 165) {
                            let m = store.create(name: t == .empty ? "Untitled Experience" : t.title, template: t)
                            router.open(m.id)
                        }
                    }
                }
            }
            .padding(.horizontal, hsc == .regular ? 26 : 16)
            .padding(.top, 10)
        }
    }
}
