import UIKit

/// Loads and caches cover art from local files, YouTube thumbnails, Apple Music artwork or
/// the configured music servers (Subsonic getCoverArt / Jellyfin Items/{id}/Images/Primary).
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    private let cache = NSCache<NSString, UIImage>()
    private var inFlight: [String: Task<UIImage?, Never>] = [:]

    private init() {
        cache.countLimit = 300
    }

    private func cacheKey(_ track: Track) -> String {
        "\(track.id)|\(track.coverID ?? "")|\(track.artworkFile ?? "")|\(track.artworkURL ?? "")"
    }

    func cached(for track: Track?) -> UIImage? {
        guard let track = track else { return nil }
        return cache.object(forKey: cacheKey(track) as NSString)
    }

    func image(for track: Track, library: LibraryStore, servers: ServerStore) async -> UIImage? {
        let key = cacheKey(track)
        if let hit = cache.object(forKey: key as NSString) { return hit }
        if let existing = inFlight[key] { return await existing.value }
        let task = Task<UIImage?, Never> { [weak self] in
            guard let self = self else { return nil }
            let loaded = await self.load(track: track, library: library, servers: servers)
            if let loaded = loaded {
                self.cache.setObject(loaded, forKey: key as NSString)
            }
            self.inFlight[key] = nil
            return loaded
        }
        inFlight[key] = task
        return await task.value
    }

    private func load(track: Track, library: LibraryStore, servers: ServerStore) async -> UIImage? {
        // Local embedded cover.
        if let file = track.artworkFile {
            let url = library.artworkDir.appendingPathComponent(file)
            if let data = try? Data(contentsOf: url), let image = UIImage(data: data) { return image }
        }
        // Direct artwork address (YouTube thumbnails, Apple Music via Cider).
        if let urlString = track.artworkURL, let url = URL(string: urlString) {
            if let image = await download(url) { return image }
        }
        // Server cover.
        if let coverID = track.coverID, let config = servers.server(id: track.serverID) {
            switch track.source {
            case .subsonic:
                if config.kind == .navidrome,
                   let url = servers.navidromeClient(for: config).coverArtURL(coverID: coverID, size: 600),
                   let image = await download(url) {
                    return image
                }
            case .jellyfin:
                if let session = try? await servers.jellyfinSession(for: config),
                   let url = servers.jellyfinClient(for: config).coverURL(itemID: coverID, token: session.token),
                   let image = await download(url) {
                    return image
                }
            default:
                break
            }
        }
        return nil
    }

    private func download(_ url: URL) async -> UIImage? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let image = UIImage(data: data) else { return nil }
        return image
    }
}
