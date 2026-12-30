import Foundation
import CryptoKit

/// Navidrome / Subsonic REST client, following upstream `sung-server/src/subsonic.rs`:
/// salted MD5 token auth (`u`, `t`, `s`, `v`, `c`, `f=json`), `/rest/<endpoint>.view`.
struct NavidromeClient {
    let address: String
    let username: String
    let password: String
    let serverID: UUID

    static let apiVersion = "1.16.1"
    static let clientName = "Sung"

    var session: URLSession { URLSession.shared }

    // MARK: - Auth

    static func md5(_ text: String) -> String {
        let digest = Insecure.MD5.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func makeSalt() -> String {
        let letters = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        var salt = ""
        for _ in 0..<12 {
            salt.append(letters.randomElement() ?? "a")
        }
        return salt
    }

    private var shortServerID: String {
        String(serverID.uuidString.prefix(8)).lowercased()
    }

    private func authQuery() -> [URLQueryItem] {
        let salt = NavidromeClient.makeSalt()
        let token = NavidromeClient.md5(password + salt)
        return [
            URLQueryItem(name: "u", value: username),
            URLQueryItem(name: "t", value: token),
            URLQueryItem(name: "s", value: salt),
            URLQueryItem(name: "v", value: NavidromeClient.apiVersion),
            URLQueryItem(name: "c", value: NavidromeClient.clientName),
            URLQueryItem(name: "f", value: "json")
        ]
    }

    // MARK: - Calls

    func call(_ endpoint: String, params: [URLQueryItem] = []) async throws -> [String: Any] {
        guard let base = URL(string: address + "/rest/\(endpoint).view") else {
            throw SungError.message("Invalid server address")
        }
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)
        comps?.queryItems = authQuery() + params
        guard let url = comps?.url else { throw SungError.message("Invalid server address") }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SungError.message("The server did not answer")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let root = json["subsonic-response"] as? [String: Any] else {
            throw SungError.message("This address does not answer as a Subsonic server")
        }
        if (root["status"] as? String) == "ok" { return root }
        let error = root["error"] as? [String: Any]
        let message = error?["message"] as? String ?? "The server refused the request"
        throw SungError.message(message)
    }

    /// Returns the software name, e.g. "Navidrome 0.58.0".
    func ping() async throws -> String {
        let root = try await call("ping")
        var name = "Navidrome"
        if let type = root["type"] as? String, !type.isEmpty {
            name = type.prefix(1).uppercased() + type.dropFirst()
        }
        if let version = root["serverVersion"] as? String, let first = version.split(separator: " ").first {
            name += " \(first)"
        }
        return name
    }

    func getAlbumList2(type: String = "newest", size: Int = 60, offset: Int = 0) async throws -> [AlbumSummary] {
        let root = try await call("getAlbumList2", params: [
            URLQueryItem(name: "type", value: type),
            URLQueryItem(name: "size", value: String(size)),
            URLQueryItem(name: "offset", value: String(offset))
        ])
        let list = (root["albumList2"] as? [String: Any])?["album"] as? [[String: Any]] ?? []
        return list.compactMap { albumSummary(from: $0) }
    }

    func getAlbum(id: String) async throws -> (summary: AlbumSummary, tracks: [Track]) {
        let root = try await call("getAlbum", params: [URLQueryItem(name: "id", value: id)])
        guard let album = root["album"] as? [String: Any] else {
            throw SungError.message("The album was not found on the server")
        }
        let songs = album["song"] as? [[String: Any]] ?? []
        let tracks = songs.compactMap { track(from: $0) }
        let summary = albumSummary(from: album) ?? AlbumSummary(
            id: id, serverID: serverID, source: .subsonic,
            title: album["name"] as? String ?? "Album", artist: album["artist"] as? String ?? "",
            year: intValue(album["year"]), coverID: album["coverArt"] as? String, artworkURL: nil, songCount: tracks.count
        )
        return (summary, tracks)
    }

    func search3(query: String) async throws -> (songs: [Track], albums: [AlbumSummary]) {
        let root = try await call("search3", params: [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "songCount", value: "40"),
            URLQueryItem(name: "songOffset", value: "0"),
            URLQueryItem(name: "albumCount", value: "12"),
            URLQueryItem(name: "albumOffset", value: "0"),
            URLQueryItem(name: "artistCount", value: "0")
        ])
        let result = root["searchResult3"] as? [String: Any] ?? [:]
        let songs = (result["song"] as? [[String: Any]] ?? []).compactMap { track(from: $0) }
        let albums = (result["album"] as? [[String: Any]] ?? []).compactMap { albumSummary(from: $0) }
        return (songs, albums)
    }

    func getRandomSongs(size: Int = 30) async throws -> [Track] {
        let root = try await call("getRandomSongs", params: [URLQueryItem(name: "size", value: String(size))])
        let songs = (root["randomSongs"] as? [String: Any])?["song"] as? [[String: Any]] ?? []
        return songs.compactMap { track(from: $0) }
    }

    // MARK: - URLs

    func streamURL(songID: String) -> URL? {
        var comps = URLComponents(string: address + "/rest/stream.view")
        comps?.queryItems = authQuery() + [
            URLQueryItem(name: "id", value: songID),
            URLQueryItem(name: "format", value: "raw")
        ]
        return comps?.url
    }

    func coverArtURL(coverID: String, size: Int = 600) -> URL? {
        var comps = URLComponents(string: address + "/rest/getCoverArt.view")
        comps?.queryItems = authQuery() + [
            URLQueryItem(name: "id", value: coverID),
            URLQueryItem(name: "size", value: String(size))
        ]
        return comps?.url
    }

    /// OpenSubsonic `getLyricsBySongId`, converted to LRC text (or plain text).
    func lyrics(songID: String) async -> String? {
        guard let root = try? await call("getLyricsBySongId", params: [URLQueryItem(name: "id", value: songID)]) else {
            return nil
        }
        let list = (root["lyricsList"] as? [String: Any])?["structuredLyrics"] as? [[String: Any]] ?? []
        guard !list.isEmpty else { return nil }
        let timed = list.first { ($0["synced"] as? Bool) == true } ?? list.first
        guard let chosen = timed else { return nil }
        let isTimed = (chosen["synced"] as? Bool) == true
        let offset = intValue(chosen["offset"]) ?? 0
        let lines = chosen["line"] as? [[String: Any]] ?? []
        if isTimed {
            var out: [String] = []
            for line in lines {
                let start = intValue(line["start"]) ?? 0
                let ms = max(0, start - offset)
                let text = line["value"] as? String ?? ""
                let minutes = ms / 60000
                let seconds = (ms % 60000) / 1000
                let centis = (ms % 1000) / 10
                out.append(String(format: "[%02d:%02d.%02d]%@", minutes, seconds, centis, text))
            }
            return out.joined(separator: "\n")
        } else {
            let texts = lines.compactMap { $0["value"] as? String }
            return texts.isEmpty ? nil : texts.joined(separator: "\n")
        }
    }

    // MARK: - Mapping

    private func albumSummary(from dict: [String: Any]) -> AlbumSummary? {
        guard let id = dict["id"] as? String else { return nil }
        return AlbumSummary(
            id: id,
            serverID: serverID,
            source: .subsonic,
            title: dict["name"] as? String ?? dict["title"] as? String ?? "Untitled",
            artist: dict["artist"] as? String ?? "",
            year: intValue(dict["year"]),
            coverID: dict["coverArt"] as? String,
            artworkURL: nil,
            songCount: intValue(dict["songCount"])
        )
    }

    func track(from song: [String: Any]) -> Track? {
        guard let remote = song["id"] as? String else { return nil }
        let title = song["title"] as? String ?? "Untitled"
        var artists: [ArtistRef] = []
        if let artist = song["artist"] as? String, !artist.isEmpty {
            artists.append(ArtistRef(name: artist))
        }
        let duration = doubleValue(song["duration"])
        let id = "sub_\(shortServerID)_\(remote)"
        return Track(
            id: id,
            source: .subsonic,
            remote: remote,
            title: title,
            artists: artists,
            albumTitle: song["album"] as? String,
            albumID: song["albumId"] as? String,
            duration: duration,
            coverID: song["coverArt"] as? String,
            year: intValue(song["year"]),
            genre: song["genre"] as? String,
            trackNumber: intValue(song["track"]),
            discNumber: intValue(song["discNumber"]),
            explicit: false,
            serverID: serverID
        )
    }

    private func intValue(_ any: Any?) -> Int? {
        if let value = any as? Int { return value }
        if let value = any as? Double { return Int(value) }
        if let value = any as? String { return Int(value) }
        return nil
    }

    private func doubleValue(_ any: Any?) -> Double? {
        if let value = any as? Double { return value }
        if let value = any as? Int { return Double(value) }
        if let value = any as? String { return Double(value) }
        return nil
    }
}
