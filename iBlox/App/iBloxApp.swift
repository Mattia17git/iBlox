import SwiftUI

@main
struct iBloxApp: App {
    @StateObject private var projects = ProjectStore()
    @StateObject private var account = AccountStore()
    @StateObject private var router = Router()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(projects)
                .environmentObject(account)
                .environmentObject(router)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onOpenURL { url in
                    if let m = try? projects.importFile(url) { router.open(m.id) }
                }
        }
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case home, recent, experiences, templates, archive
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: return "Home"
        case .recent: return "Recent"
        case .experiences: return "Experiences"
        case .templates: return "Templates"
        case .archive: return "Archive"
        }
    }
    var symbol: String {
        switch self {
        case .home: return "house"
        case .recent: return "clock"
        case .experiences: return "folder"
        case .templates: return "square.grid.2x2"
        case .archive: return "archivebox"
        }
    }
    var selectedSymbol: String {
        switch self {
        case .home: return "house.fill"
        case .recent: return "clock.fill"
        case .experiences: return "folder.fill"
        case .templates: return "square.grid.2x2.fill"
        case .archive: return "archivebox.fill"
        }
    }
}

@MainActor
final class Router: ObservableObject {
    @Published var section: SidebarItem = .home
    @Published var openProject: OpenRequest?
    @Published var showNewExperience = false
    @Published var showAccount = false
    @Published var showCreateExperience = false

    func open(_ id: UUID) { openProject = OpenRequest(id: id) }
}

struct OpenRequest: Identifiable, Equatable { let id: UUID }
