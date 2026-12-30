import Foundation

/// Finds lyrics for a song: a local `.lrc` file, the music server, then lrclib.net
/// (upstream `sung-lyrics`: `lrc.rs` + `lrclib.rs`). Results are cached in
/// `Documents/Sung/LyricsCache`.
@MainActor
final class LyricsService {
    static let shared = LyricsService()

    private var memory: [String: Lyrics] = [:]
    private let cacheDir: URL

    private init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        cacheDir = documents
            .appendingPathComponent("Sung", isDirectory: true)
            .appendingPathComponent("LyricsCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    private func cacheURL(for trackID: String) -> URL {
        let safe = trackID.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")
        return cacheDir.appendingPathComponent(safe + ".json")
    }

    func cached(for track: Track) -> Lyrics? {
        if let hit = memory[track.id] { return hit }
        let url = cacheURL(for: track.id)
        if let data = try? Data(contentsOf: url),
           let lyrics = try? JSONDecoder().decode(Lyrics.self, from: data) {
            memory[track.id] = lyrics
            return lyrics
        }
        return nil
    }

    func store(_ lyrics: Lyrics, for track: Track) {
        memory[track.id] = lyrics
        if let data = try? JSONEncoder().encode(lyrics) {
            try? data.write(to: cacheURL(for: track.id), options: .atomic)
        }
    }

    /// Returns cached lyrics or looks them up. `force` skips the cache.
    func load(for track: Track, library: LibraryStore, servers: ServerStore, settings: AppSettings, force: Bool = false) async -> Lyrics? {
        if !force, let hit = cached(for: track) { return hit }

        // 1. Local .lrc beside the music or attached to the track.
        if let text = localLRCText(for: track, library: library) {
            let lines = LRC.parse(text, length: track.duration)
            if !lines.isEmpty {
                let lyrics = Lyrics(lines: lines, source: .file, shiftMs: 0)
                store(lyrics, for: track)
                return lyrics
            }
        }

        // 2. The music server's own lyrics (OpenSubsonic getLyricsBySongId / Jellyfin Audio/Lyrics).
        if let config = servers.server(id: track.serverID) {
            var text: String? = nil
            switch track.source {
            case .subsonic:
                if config.kind == .navidrome {
                    text = await servers.navidromeClient(for: config).lyrics(songID: track.remote)
                }
            case .jellyfin:
                if let session = try? await servers.jellyfinSession(for: config) {
                    text = await servers.jellyfinClient(for: config).lyrics(itemID: track.remote, token: session.token)
                }
            default:
                break
            }
            if let text = text, !text.isEmpty {
                let lines = LRC.parse(text, length: track.duration)
                if !lines.isEmpty {
                    let lyrics = Lyrics(lines: lines, source: .server, shiftMs: 0)
                    store(lyrics, for: track)
                    return lyrics
                }
            }
        }

        // 3. lrclib.net.
        if settings.data.onlineLyrics, let lyrics = await fetchLRCLIB(for: track) {
            store(lyrics, for: track)
            return lyrics
        }
        return nil
    }

    private func localLRCText(for track: Track, library: LibraryStore) -> String? {
        if let name = track.lyricsFile {
            let url = library.lyricsDir.appendingPathComponent(name)
            if let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty { return text }
        }
        if track.source == .local {
            let base = ((track.fileName ?? track.remote) as NSString).deletingPathExtension
            let candidate = library.lyricsDir.appendingPathComponent(base + ".lrc")
            if let text = try? String(contentsOf: candidate, encoding: .utf8), !text.isEmpty { return text }
            let sibling = library.audioDir.appendingPathComponent(base + ".lrc")
            if let text = try? String(contentsOf: sibling, encoding: .utf8), !text.isEmpty { return text }
            let byID = library.lyricsDir.appendingPathComponent(track.id + ".lrc")
            if let text = try? String(contentsOf: byID, encoding: .utf8), !text.isEmpty { return text }
        }
        return nil
    }

    // MARK: - lrclib.net

    private struct Entry: Decodable {
        let trackName: String?
        let artistName: String?
        let albumName: String?
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    private func fetchLRCLIB(for track: Track) async -> Lyrics? {
        guard let artist = track.artists.first?.name, let duration = track.duration, duration > 0 else { return nil }
        struct Request {
            let session: URLSession
            func get(_ base: String, query: [URLQueryItem]) async -> (Int, Data?) {
                var comps = URLComponents(string: base)
                comps?.queryItems = query
                guard let url = comps?.url else { return (0, nil) }
                var request = URLRequest(url: url)
                request.timeoutInterval = 10
                request.setValue("Sung-iOS/1.1.0 (https://github.com/HELBOYCODER/Sung-iOS)", forHTTPHeaderField: "User-Agent")
                guard let (data, response) = try? await session.data(for: request),
                      let http = response as? HTTPURLResponse else { return (0, nil) }
                return (http.statusCode, data)
            }
        }
        let client = Request(session: .shared)
        let rounded = Int(duration.rounded())

        // 1. Exact lookup with album name when known.
        var exactQuery: [URLQueryItem] = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "duration", value: String(rounded))
        ]
        if let album = track.albumTitle, !album.isEmpty {
            exactQuery.append(URLQueryItem(name: "album_name", value: album))
        }
        let (code, data) = await client.get("https://lrclib.net/api/get", query: exactQuery)
        if code == 200,
           let data = data,
           let entry = try? JSONDecoder().decode(Entry.self, from: data),
           fits(entry, duration: duration),
           let lyrics = makeLyrics(entry, length: duration) {
            return lyrics
        }

        // 2. Search with bare names (stores write "Song (feat. B)" by "A, B").
        let searchQuery = [
            URLQueryItem(name: "track_name", value: bareTitle(track.title)),
            URLQueryItem(name: "artist_name", value: mainArtist(artist))
        ]
        let (sCode, sData) = await client.get("https://lrclib.net/api/search", query: searchQuery)
        guard sCode == 200, let sData = sData,
              let entries = try? JSONDecoder().decode([Entry].self, from: sData) else { return nil }
        let fitting = entries.filter { fits($0, duration: duration) }
        // Timed words first, then the closest length.
        let sorted = fitting.sorted { a, b in
            let aSynced = a.syncedLyrics != nil
            let bSynced = b.syncedLyrics != nil
            if aSynced != bSynced { return aSynced }
            return abs((a.duration ?? 0) - duration) < abs((b.duration ?? 0) - duration)
        }
        for entry in sorted {
            if let lyrics = makeLyrics(entry, length: duration) { return lyrics }
        }
        return nil
    }

    private func fits(_ entry: Entry, duration: Double) -> Bool {
        guard let entryDuration = entry.duration else { return false }
        return abs(entryDuration - duration) <= 2.0
    }

    private func makeLyrics(_ entry: Entry, length: Double) -> Lyrics? {
        if entry.instrumental == true, (entry.syncedLyrics ?? entry.plainLyrics) == nil {
            return nil
        }
        guard let text = entry.syncedLyrics ?? entry.plainLyrics, !text.isEmpty else { return nil }
        let lines = LRC.parse(text, length: length)
        guard !lines.isEmpty else { return nil }
        return Lyrics(lines: lines, source: .lrclib, shiftMs: 0)
    }

    /// Removes "(feat. …)" and "[…]" from a title for the search fallback.
    private func bareTitle(_ title: String) -> String {
        var out = ""
        var depthRound = 0
        var depthSquare = 0
        for ch in title {
            if ch == "(" { depthRound += 1; continue }
            if ch == ")" { depthRound = max(0, depthRound - 1); continue }
            if ch == "[" { depthSquare += 1; continue }
            if ch == "]" { depthSquare = max(0, depthSquare - 1); continue }
            if depthRound == 0 && depthSquare == 0 { out.append(ch) }
        }
        let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? title : trimmed
    }

    /// "A, B feat. C" → "A".
    private func mainArtist(_ artist: String) -> String {
        var text = artist
        for separator in [" feat.", " feat ", " ft.", " ft ", " & ", ",", " x "] {
            if let range = text.range(of: separator, options: .caseInsensitive) {
                text = String(text[..<range.lowerBound])
            }
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? artist : trimmed
    }
}
