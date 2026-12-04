import Foundation

@MainActor
final class AccountStore: ObservableObject {
    @Published var username: String = UserDefaults.standard.string(forKey: "username") ?? ""
    @Published var displayName: String = UserDefaults.standard.string(forKey: "displayName") ?? ""
    @Published var userId: Int64 = Int64(UserDefaults.standard.integer(forKey: "userId"))
    @Published var headshotURL: URL? = UserDefaults.standard.url(forKey: "headshotURL")
    @Published var remoteGames: [RemoteGame] = []
    @Published var loadingGames = false
    @Published var lastError: String?
    @Published var apiKey: String = Keychain.get("openCloudApiKey") ?? ""
    @Published var keyInfo: APIKeyInfo?

    var isSignedIn: Bool { userId > 0 }
    var greetingName: String { username.isEmpty ? "creator" : username }

    func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = trimmed
        Keychain.set(trimmed, for: "openCloudApiKey")
        keyInfo = nil
    }

    func checkAPIKey() async {
        guard !apiKey.isEmpty else { keyInfo = nil; return }
        do { keyInfo = try await RobloxAPI.introspect(apiKey: apiKey); lastError = nil }
        catch { lastError = error.localizedDescription; keyInfo = nil }
    }

    func signIn(username name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let u = try await RobloxAPI.user(named: trimmed)
            username = u.name
            displayName = u.displayName
            userId = u.id
            headshotURL = try? await RobloxAPI.headshotURL(userId: u.id)
            let d = UserDefaults.standard
            d.set(u.name, forKey: "username")
            d.set(u.displayName, forKey: "displayName")
            d.set(Int(u.id), forKey: "userId")
            d.set(headshotURL, forKey: "headshotURL")
            lastError = nil
            await refreshGames()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func signOut() {
        username = ""; displayName = ""; userId = 0; headshotURL = nil; remoteGames = []
        for k in ["username", "displayName", "userId", "headshotURL"] { UserDefaults.standard.removeObject(forKey: k) }
    }

    func refreshGames() async {
        guard isSignedIn else { return }
        loadingGames = true
        defer { loadingGames = false }
        do { remoteGames = try await RobloxAPI.games(ofUser: userId) }
        catch { lastError = error.localizedDescription }
    }
}
