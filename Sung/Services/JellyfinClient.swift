import Foundation

/// Jellyfin REST client following upstream `sung-server/src/jellyfin.rs`:
/// `Users/AuthenticateByName`, `Items`, `Audio/{id}/universal`, `Items/{id}/Images/Primary`,
/// `Audio/{id}/Lyrics`, with the `MediaBrowser` authorization header.
struct JellyfinClient {
    let address: String
    let username: String
    let password: String
    let deviceID: String
    let serverID: UUID

    static let appVersion = "1.1.0"

    var session: URLSession { URLSession.shared }

    private var shortServerID: String {
        String(serverID.uuidString.prefix(8)).lowercased()
    }

    func authHeader(token: String?) -> String {
        var header = "MediaBrowser Client=\"Sung\", Device=\"iPhone\", DeviceId=\"\(deviceID)\", Version=\"\(JellyfinClient.appVersion)\""
        if let token = token, !token.isEmpty {
            header += ", Token=\"\(token)\""
        }
        return header
    }

    // MARK: - Transport

    private func perform(
        path: String,
        query: [URLQueryItem] = [],
        method: String = "GET",
        token: String? = nil,
        body: [String: Any]? = nil
    ) async throws -> Any {
        guard let base = URL(string: address + "/" + path) else {
            throw SungError.message("Invalid server address")
        }
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)
        if !query.isEmpty { comps?.queryItems = query }
        guard let url = comps?.url else { throw SungError.message("Invalid server address") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue(authHeader(token: token), forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SungError.message("Jellyfin did not answer")
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw SungError.message("Jellyfin sign-in needed")
        }
        guard (200...299).contains(http.statusCode) else {
            throw SungError.message("Jellyfin answered HTTP \(http.statusCode)")
        }
        if data.isEmpty { return [:] }
        return (try? JSONSerialization.jsonObject(with: data)) ?? [:]
    }

    // MARK: - Auth

    /// `System/Info/Public` → "Jellyfin 10.9.0" when reachable.
    func publicInfo() async -> String? {
        guard let any = try? await perform(path: "System/Info/Public"),
              let dict = any as? [String: Any] else { return nil }
        if let version = dict["Version"] as? String { return "Jellyfin \(version)" }
        return "Jellyfin"
    }

    func authenticate() async throws -> (token: String, userID: String, name: String?) {
        let any = try await perform(
            path: "Users/AuthenticateByName",
            method: "POST",
            token: nil,
            body: ["Username": username, "Pw": password]
        )
        guard let dict = any as? [String: Any],
              let token = dict["AccessToken"] as? String, !token.isEmpty else {
            throw SungError.message("Jellyfin did not accept the sign-in")
        }
        var userID = ""
        var name: String? = nil
        if let user = dict["User"] as? [String: Any] {
            userID = user["Id"] as? String ?? ""
            name = user["Name"] as? String
        }
        if userID.isEmpty {
            let me = try await perform(path: "Users/Me", token: token)
            if let meDict = me as? [String: Any], let id = meDict["Id"] as? String { userID = id }
        }
        guard !userID.isEmpty else {
            throw SungError.message("Jellyfin did not say which user signed in")
        }
        return (token, userID, name)
    }

    // MARK: - Library

    func albums(token: String, userID: String, limit: Int = 60, startIndex: Int = 0) async throws -> [AlbumSummary] {
        let query = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "MusicAlbum"),
            URLQueryItem(name: "SortBy", value: "DateCreated,SortName"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "StartIndex", value: String(startIndex)),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: "ChildCount")
        ]
        let any = try await perform(path: "Items", query: query, token: token)
        let dict = any as? [String: Any] ?? [:]
        let items = dict["Items"] as? [[String: Any]] ?? []
        return items.compactMap { albumSummary(from: $0) }
    }

    func albumTracks(albumID: String, token: String, userID: String) async throws -> [Track] {
        let query = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
            URLQueryItem(name: "AlbumIds", value: albumID),
            URLQueryItem(name: "SortBy", value: "ParentIndexNumber,IndexNumber,SortName"),
            URLQueryItem(name: "Limit", value: "500"),
            URLQueryItem(name: "Fields", value: "ChildCount,CanDelete")
        ]
        let any = try await perform(path: "Items", query: query, token: token)
        let dict = any as? [String: Any] ?? [:]
        let items = dict["Items"] as? [[String: Any]] ?? []
        return items.compactMap { track(from: $0) }
    }

    func search(query: String, token: String, userID: String) async throws -> (songs: [Track], albums: [AlbumSummary]) {
        let itemsQuery = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "SearchTerm", value: query),
            URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
            URLQueryItem(name: "Limit", value: "40"),
            URLQueryItem(name: "Fields", value: "ChildCount")
        ]
        let any = try await perform(path: "Items", query: itemsQuery, token: token)
        let dict = any as? [String: Any] ?? [:]
        let songItems = dict["Items"] as? [[String: Any]] ?? []
        let songs = songItems.compactMap { track(from: $0) }

        let albumQuery = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "SearchTerm", value: query),
            URLQueryItem(name: "IncludeItemTypes", value: "MusicAlbum"),
            URLQueryItem(name: "Limit", value: "12"),
            URLQueryItem(name: "Fields", value: "ChildCount")
        ]
        let albumAny = try await perform(path: "Items", query: albumQuery, token: token)
        let albumDict = albumAny as? [String: Any] ?? [:]
        let albumItems = albumDict["Items"] as? [[String: Any]] ?? []
        let albums = albumItems.compactMap { albumSummary(from: $0) }
        return (songs, albums)
    }

    func recentAudio(token: String, userID: String, limit: Int = 60) async throws -> [Track] {
        let query = [
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Audio"),
            URLQueryItem(name: "SortBy", value: "DateCreated,SortName"),
            URLQueryItem(name: "SortOrder", value: "Descending"),
            URLQueryItem(name: "Limit", value: String(limit)),
            URLQueryItem(name: "Fields", value: "ChildCount")
        ]
        let any = try await perform(path: "Items", query: query, token: token)
        let dict = any as? [String: Any] ?? [:]
        let items = dict["Items"] as? [[String: Any]] ?? []
        return items.compactMap { track(from: $0) }
    }

    // MARK: - URLs

    private func escapedPath(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? text
    }

    /// `Audio/{id}/universal` — direct play when the phone can decode it, progressive MP3
    /// otherwise.
    func soundURL(itemID: String, token: String, userID: String) -> URL? {
        var comps = URLComponents(string: address + "/Audio/\(escapedPath(itemID))/universal")
        comps?.queryItems = [
            URLQueryItem(name: "api_key", value: token),
            URLQueryItem(name: "UserId", value: userID),
            URLQueryItem(name: "DeviceId", value: deviceID),
            URLQueryItem(name: "MaxStreamingBitrate", value: "320000"),
            URLQueryItem(name: "Container", value: "mp3,aac,m4a,flac"),
            URLQueryItem(name: "AudioCodec", value: "mp3,aac"),
            URLQueryItem(name: "TranscodingContainer", value: "mp3"),
            URLQueryItem(name: "TranscodingProtocol", value: "http"),
            URLQueryItem(name: "EnableRedirection", value: "true")
        ]
        return comps?.url
    }

    func coverURL(itemID: String, token: String, maxWidth: Int = 600) -> URL? {
        var comps = URLComponents(string: address + "/Items/\(escapedPath(itemID))/Images/Primary")
        comps?.queryItems = [
            URLQueryItem(name: "maxWidth", value: String(maxWidth)),
            URLQueryItem(name: "quality", value: "90"),
            URLQueryItem(name: "api_key", value: token)
        ]
        return comps?.url
    }

    /// `Audio/{id}/Lyrics`, converted to LRC text (or plain text).
    func lyrics(itemID: String, token: String) async -> String? {
        guard let any = try? await perform(path: "Audio/\(escapedPath(itemID))/Lyrics", token: token),
              let dict = any as? [String: Any] else { return nil }
        let lines = dict["Lyrics"] as? [[String: Any]] ?? []
        guard !lines.isEmpty else { return nil }
        let metadata = dict["Metadata"] as? [String: Any] ?? [:]
        let offset = doubleValue(metadata["Offset"]) ?? 0
        let hasTiming = lines.contains { $0["Start"] != nil }
        if hasTiming {
            var out: [String] = []
            for line in lines {
                let text = line["Text"] as? String ?? ""
                if let startTicks = doubleValue(line["Start"]) {
                    let ms = max(0, (startTicks - offset) / 10_000.0)
                    let minutes = Int(ms) / 60000
                    let seconds = (Int(ms) % 60000) / 1000
                    let centis = (Int(ms) % 1000) / 10
                    out.append(String(format: "[%02d:%02d.%02d]%@", minutes, seconds, centis, text))
                } else {
                    out.append(text)
                }
            }
            return out.joined(separator: "\n")
        }
        let texts = lines.compactMap { $0["Text"] as? String }
        return texts.isEmpty ? nil : texts.joined(separator: "\n")
    }

    // MARK: - Mapping

    private func albumSummary(from item: [String: Any]) -> AlbumSummary? {
        guard let id = item["Id"] as? String else { return nil }
        let name = item["Name"] as? String ?? "Untitled"
        let artist = item["AlbumArtist"] as? String ?? ""
        return AlbumSummary(
            id: id,
            serverID: serverID,
            source: .jellyfin,
            title: name,
            artist: artist,
            year: intValue(item["ProductionYear"]),
            coverID: id,
            artworkURL: nil,
            songCount: intValue(item["ChildCount"])
        )
    }

    func track(from item: [String: Any]) -> Track? {
        guard let remote = item["Id"] as? String else { return nil }
        let title = item["Name"] as? String ?? "Untitled"
        var artists: [ArtistRef] = []
        if let names = item["Artists"] as? [String] {
            artists = names.map { ArtistRef(name: $0) }
        }
        if artists.isEmpty, let albumArtist = item["AlbumArtist"] as? String, !albumArtist.isEmpty {
            artists = [ArtistRef(name: albumArtist)]
        }
        let ticks = doubleValue(item["RunTimeTicks"])
        let duration: Double? = ticks.map { $0 / 10_000_000.0 }
        var coverID: String? = nil
        if let tags = item["ImageTags"] as? [String: Any], tags["Primary"] != nil {
            coverID = remote
        } else if let albumID = item["AlbumId"] as? String, item["AlbumPrimaryImageTag"] != nil {
            coverID = albumID
        }
        let genre = (item["Genres"] as? [String])?.first
        let id = "jf_\(shortServerID)_\(remote)"
        return Track(
            id: id,
            source: .jellyfin,
            remote: remote,
            title: title,
            artists: artists,
            albumTitle: item["Album"] as? String,
            albumID: item["AlbumId"] as? String,
            duration: duration,
            coverID: coverID,
            year: intValue(item["ProductionYear"]),
            genre: genre,
            trackNumber: intValue(item["IndexNumber"]),
            discNumber: intValue(item["ParentIndexNumber"]),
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
