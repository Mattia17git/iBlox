import SwiftUI

struct RootView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var account: AccountStore
    @Environment(\.horizontalSizeClass) private var hsc
    @AppStorage("sidebarHidden") private var sidebarHidden = false
    @State private var drawerOpen = false

    private var regular: Bool { hsc == .regular }

    var body: some View {
        ZStack(alignment: .leading) {
            Theme.appBackground.ignoresSafeArea()

            if regular {
                HStack(spacing: 0) {
                    if !sidebarHidden {
                        SidebarView(onSelect: {}, onHide: { withAnimation { sidebarHidden = true } })
                            .frame(width: 250)
                            .transition(.move(edge: .leading))
                        Rectangle().fill(Theme.sidebarDivider).frame(width: 1).ignoresSafeArea()
                    }
                    VStack(spacing: 0) {
                        TopBar(showMenuButton: sidebarHidden) { withAnimation { sidebarHidden = false } }
                        content
                    }
                }
            } else {
                VStack(spacing: 0) {
                    TopBar(showMenuButton: true) { withAnimation(.easeOut(duration: 0.2)) { drawerOpen = true } }
                    content
                }
                if drawerOpen {
                    Color.black.opacity(0.5).ignoresSafeArea()
                        .onTapGesture { withAnimation { drawerOpen = false } }
                    SidebarView(onSelect: { withAnimation { drawerOpen = false } }, onHide: { withAnimation { drawerOpen = false } })
                        .frame(width: 270)
                        .background(Theme.sidebar.ignoresSafeArea())
                        .transition(.move(edge: .leading))
                }
            }
        }
        .fullScreenCover(item: $router.openProject) { req in
            EditorContainer(projectID: req.id)
        }
        .sheet(isPresented: $router.showNewExperience) { NewExperienceSheet() }
        .sheet(isPresented: $router.showCreateExperience) { CreateExperienceSheet() }
        .sheet(isPresented: $router.showAccount) { AccountView() }
        .task { if account.isSignedIn && account.remoteGames.isEmpty { await account.refreshGames() } }
    }

    @ViewBuilder private var content: some View {
        switch router.section {
        case .home: HomeView()
        case .recent: ExperiencesView(mode: .recent)
        case .experiences: ExperiencesView(mode: .all)
        case .templates: TemplatesView()
        case .archive: ExperiencesView(mode: .archive)
        }
    }
}

struct TopBar: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var account: AccountStore
    var showMenuButton: Bool
    var onMenu: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            if showMenuButton {
                Button(action: onMenu) {
                    Image(systemName: "sidebar.left").font(.system(size: 18, weight: .medium))
                }
                .foregroundStyle(Theme.textPrimary)
                LogoView(compact: true)
            }
            Spacer()
            Button { router.showAccount = true } label: {
                Image(systemName: "bell.fill").font(.system(size: 15))
            }
            .foregroundStyle(Theme.textPrimary)
            Button { router.showAccount = true } label: { AvatarView(size: 28) }
        }
        .padding(.horizontal, 20)
        .frame(height: 50)
    }
}

struct LogoView: View {
    var compact = false
    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 2).fill(Theme.textPrimary).frame(width: 18, height: 18)
                RoundedRectangle(cornerRadius: 1).fill(Theme.appBackground).frame(width: 6, height: 6)
            }
            .rotationEffect(.degrees(15))
            HStack(spacing: 3) {
                Text("iBLOX").font(.system(size: compact ? 14 : 15, weight: .black)).tracking(0.5)
                Text("Studio").font(.system(size: compact ? 14 : 15, weight: .regular))
            }
            .foregroundStyle(Theme.textPrimary)
        }
    }
}

struct AvatarView: View {
    @EnvironmentObject var account: AccountStore
    var size: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(Theme.pill)
            if let url = account.headshotURL {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { Color.clear }
            } else {
                Image(systemName: "person.fill").font(.system(size: size * 0.5)).foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct SidebarView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var account: AccountStore
    var onSelect: () -> Void
    var onHide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LogoView()
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 26)

            Button { router.showAccount = true; onSelect() } label: {
                row(icon: AnyView(AvatarView(size: 26)), title: account.isSignedIn ? account.username : "Sign In", bold: true)
            }

            Button { router.showNewExperience = true; onSelect() } label: {
                row(icon: AnyView(
                    ZStack {
                        Circle().fill(Theme.accent).frame(width: 24, height: 24)
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                    }), title: "New Experience", bold: true)
            }

            Button { router.showCreateExperience = true; onSelect() } label: {
                row(icon: AnyView(Image(systemName: "globe").font(.system(size: 19))),
                    title: "Create on Roblox", bold: false)
            }

            ForEach([SidebarItem.recent, .home, .experiences, .templates, .archive]) { item in
                let selected = router.section == item
                Button { router.section = item; onSelect() } label: {
                    row(icon: AnyView(Image(systemName: selected ? item.selectedSymbol : item.symbol)
                                        .font(.system(size: 19, weight: .regular))),
                        title: item.title, bold: selected)
                }
            }

            Spacer()

            Button(action: onHide) {
                row(icon: AnyView(Image(systemName: "sidebar.left").font(.system(size: 18))),
                    title: "Hide Sidebar", bold: false)
            }
            .padding(.bottom, 20)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar)
    }

    private func row(icon: AnyView, title: String, bold: Bool) -> some View {
        HStack(spacing: 14) {
            icon.frame(width: 26, height: 26)
            Text(title)
                .font(.studio(15, bold ? .bold : .medium))
                .lineLimit(1)
            Spacer()
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 24)
        .frame(height: 56)
        .contentShape(Rectangle())
    }
}
