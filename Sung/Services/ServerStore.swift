import Foundation

/// Connected servers (Navidrome/Subsonic, Jellyfin, Cider). Non-secret fields live in
/// `Documents/Sung/servers.json`; passwords, tokens and user ids live in the Keychain.
@MainActor
final class ServerStore: ObservableObject {
    @Published var servers: [ServerConfig] = []

    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sung", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("servers.json")
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([ServerConfig].self, from: raw) {
            servers = decoded
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(servers) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }

    func add(_ config: ServerConfig, password: String?) {
        servers.append(config)
        if let password = password, !password.isEmpty {
            KeychainStore.save(password, for: passwordKey(config.id))
        }
        save()
    }

    func update(_ config: ServerConfig) {
        if let index = servers.firstIndex(where: { $0.id == config.id }) {
            servers[index] = config
            save()
        }
    }

    func remove(_ config: ServerConfig) {
        KeychainStore.delete(passwordKey(config.id))
        KeychainStore.delete(tokenKey(config.id))
        KeychainStore.delete(userKey(config.id))
        servers.removeAll { $0.id == config.id }
        save()
    }

    func server(id: UUID?) -> ServerConfig? {
        guard let id = id else { return nil }
        return servers.first { $0.id == id }
    }

    func servers(of kind: ServerKind) -> [ServerConfig] {
        servers.filter { $0.kind == kind && $0.enabled }
    }

    // MARK: - Keychain helpers

    private func passwordKey(_ id: UUID) -> String { "server.\(id.uuidString).password" }
    private func tokenKey(_ id: UUID) -> String { "server.\(id.uuidString).token" }
    private func userKey(_ id: UUID) -> String { "server.\(id.uuidString).userid" }

    func password(for id: UUID) -> String? { KeychainStore.read(passwordKey(id)) }
    func setPassword(_ password: String, for id: UUID) { KeychainStore.save(password, for: passwordKey(id)) }

    func token(for id: UUID) -> String? { KeychainStore.read(tokenKey(id)) }
    func setToken(_ token: String?, for id: UUID) {
        if let token = token { KeychainStore.save(token, for: tokenKey(id)) } else { KeychainStore.delete(tokenKey(id)) }
    }

    func userID(for id: UUID) -> String? { KeychainStore.read(userKey(id)) }
    func setUserID(_ user: String?, for id: UUID) {
        if let user = user { KeychainStore.save(user, for: userKey(id)) } else { KeychainStore.delete(userKey(id)) }
    }

    // MARK: - Client factories

    func navidromeClient(for config: ServerConfig) -> NavidromeClient {
        NavidromeClient(
            address: config.address,
            username: config.username,
            password: password(for: config.id) ?? "",
            serverID: config.id
        )
    }

    func jellyfinClient(for config: ServerConfig) -> JellyfinClient {
        JellyfinClient(
            address: config.address,
            username: config.username,
            password: password(for: config.id) ?? "",
            deviceID: config.deviceID,
            serverID: config.id
        )
    }

    /// Returns a Jellyfin token and user id, authenticating and storing them if needed.
    func jellyfinSession(for config: ServerConfig) async throws -> (token: String, userID: String) {
        if let token = token(for: config.id), let user = userID(for: config.id), !token.isEmpty, !user.isEmpty {
            return (token, user)
        }
        let client = jellyfinClient(for: config)
        let session = try await client.authenticate()
        setToken(session.token, for: config.id)
        setUserID(session.userID, for: config.id)
        return (token: session.token, userID: session.userID)
    }

    func ciderClient(for config: ServerConfig) -> CiderClient {
        CiderClient(address: config.address, token: password(for: config.id))
    }

    func firstCider() -> ServerConfig? {
        servers(of: .cider).first
    }
}
