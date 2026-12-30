import Foundation

/// Cider remote client following upstream `sung-cider`: the Cider API under Settings →
/// Connectivity (`/api/v1/playback/...`, `/api/v1/amapi/run-v3`, `apptoken` header).
/// Cider plays Apple Music on the computer it runs on; on iOS this is a remote control and
/// catalogue, not a local audio source.
struct CiderClient {
    let address: String
    let token: String?

    var session: URLSession { URLSession.shared }

    private func request(path: String, method: String = "GET", body: [String: Any]? = nil, timeout: TimeInterval = 8) async throws -> Data {
        guard let url = URL(string: address + path) else {
            throw SungError.message("Invalid Cider address")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token = token, !token.isEmpty {
            request.setValue(token, forHTTPHeaderField: "apptoken")
        }
        if let body = body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SungError.message("Cider did not answer")
        }
        switch http.statusCode {
        case 200...299:
            return data
        case 401, 403:
            throw SungError.message("Cider did not accept the token. Check Settings → Connectivity in Cider.")
        case 404:
            throw SungError.message("Cider has no such item")
        default:
            throw SungError.message("Cider answered HTTP \(http.statusCode)")
        }
    }

    // MARK: - Playback control

    /// `GET /api/v1/playback/active` proves the address is Cider.
    func active() async throws {
        _ = try await request(path: "/api/v1/playback/active")
    }

    func isPlaying() async throws -> Bool {
        let data = try await request(path: "/api/v1/playback/is-playing")
        let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return dict?["is_playing"] as? Bool ?? false
    }

    struct NowPlaying {
        var isPlaying: Bool
        var position: Double?
        var duration: Double?
        var title: String?
    }

    func nowPlaying() async throws -> NowPlaying {
        var position: Double? = nil
        var duration: Double? = nil
        var title: String? = nil
        if let data = try? await request(path: "/api/v1/playback/now-playing"),
           let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let info = dict["info"] as? [String: Any] {
            position = doubleValue(info["currentPlaybackTime"])
            if let ms = doubleValue(info["durationInMillis"]) { duration = ms / 1000.0 }
            title = info["name"] as? String
        }
        let playing = (try? await isPlaying()) ?? false
        return NowPlaying(isPlaying: playing, position: position, duration: duration, title: title)
    }

    func playItem(id: String) async throws {
        _ = try await request(path: "/api/v1/playback/play-item", method: "POST", body: ["type": "songs", "id": id])
    }

    func play() async throws {
        _ = try await request(path: "/api/v1/playback/play", method: "POST", body: [:])
    }

    func pause() async throws {
        _ = try await request(path: "/api/v1/playback/pause", method: "POST", body: [:])
    }

    func seek(_ position: Double) async throws {
        _ = try await request(path: "/api/v1/playback/seek", method: "POST", body: ["position": position])
    }

    func setVolume(_ volume: Double) async throws {
        _ = try await request(path: "/api/v1/playback/volume", method: "POST", body: ["volume": max(0, min(1, volume))])
    }

    // MARK: - Apple Music through Cider

    /// `POST /api/v1/amapi/run-v3` with an Apple API path. Returns the `data` field.
    func apple(path: String, timeout: TimeInterval = 20) async throws -> Any? {
        let data = try await request(path: "/api/v1/amapi/run-v3", method: "POST", body: ["path": path], timeout: timeout)
        guard let dict = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return dict["data"]
    }

    func storefront() async -> String {
        if let any = try? await apple(path: "/v1/me/storefront"),
           let array = any as? [[String: Any]],
           let first = array.first,
           let id = first["id"] as? String, !id.isEmpty {
            return id
        }
        return "us"
    }

    func searchSongs(term: String, storefront: String = "us") async throws -> [Track] {
        let escaped = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? term
        let any = try await apple(path: "/v1/catalog/\(storefront)/search?term=\(escaped)&types=songs&limit=25")
        guard let data = any as? [String: Any] else { return [] }
        let results = data["results"] as? [String: Any]
        let songs = results?["songs"] as? [String: Any]
        let rows = songs?["data"] as? [[String: Any]] ?? []
        return rows.compactMap { track(from: $0) }
    }

    func librarySongs() async throws -> [Track] {
        let any = try await apple(path: "/v1/me/library/songs?limit=100")
        guard let data = any as? [String: Any] else { return [] }
        let rows = data["data"] as? [[String: Any]] ?? []
        return rows.compactMap { track(from: $0) }
    }

    func track(from row: [String: Any]) -> Track? {
        guard let rowID = row["id"] as? String,
              let attributes = row["attributes"] as? [String: Any] else { return nil }
        let playParams = attributes["playParams"] as? [String: Any]
        let remote = (playParams?["catalogId"] as? String) ?? rowID
        let title = attributes["name"] as? String ?? "Untitled"
        let artist = attributes["artistName"] as? String ?? ""
        let album = attributes["albumName"] as? String
        let duration: Double? = doubleValue(attributes["durationInMillis"]).map { $0 / 1000.0 }
        var artURL: String? = nil
        if let art = attributes["artwork"] as? [String: Any], let url = art["url"] as? String {
            artURL = url
                .replacingOccurrences(of: "{w}", with: "600")
                .replacingOccurrences(of: "{h}", with: "600")
                .replacingOccurrences(of: "{c}", with: "bb")
                .replacingOccurrences(of: "{f}", with: "jpg")
        }
        let year: Int? = (attributes["releaseDate"] as? String).flatMap { Int($0.prefix(4)) }
        let explicit = (attributes["contentRating"] as? String) == "explicit"
        let id = "am_" + remote
        return Track(
            id: id,
            source: .appleMusic,
            remote: remote,
            title: title,
            artists: artist.isEmpty ? [] : [ArtistRef(name: artist)],
            albumTitle: album,
            duration: duration,
            artworkURL: artURL,
            year: year,
            discNumber: intValue(attributes["discNumber"]),
            explicit: explicit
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
