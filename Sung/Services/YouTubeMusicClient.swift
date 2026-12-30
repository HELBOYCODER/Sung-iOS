import Foundation

/// YouTube Music without an account, through the InnerTube JSON API the site itself uses.
/// Mirrors upstream `sung-catalog` (WEB_REMIX search with the Song filter, player lookup with
/// an Apple client and a plain adaptive audio format). There is no yt-dlp/ytmusicapi helper
/// on iOS, so this works only while InnerTube answers the way the site does; when YouTube
/// asks for a po-token or a signed `n` parameter the app says so instead of pretending.
@MainActor
final class YouTubeMusicClient {
    static let shared = YouTubeMusicClient()

    private let session: URLSession
    private var visitorData: String?

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: config)
    }

    /// `1.YYYYMMDD.01.00`, the same shape upstream sends as the WEB_REMIX version.
    static func clientVersion() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return "1.\(formatter.string(from: Date())).01.00"
    }

    private func webRemixRequest(endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/\(endpoint)?alt=json&prettyPrint=false") else {
            throw SungError.message("Invalid YouTube Music address")
        }
        var payload = body
        payload["context"] = [
            "client": [
                "clientName": "WEB_REMIX",
                "clientVersion": YouTubeMusicClient.clientVersion(),
                "hl": "en"
            ],
            "user": [:]
        ]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("SOCS=CAI", forHTTPHeaderField: "Cookie")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        if let visitor = visitorData { request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SungError.message("YouTube Music did not answer")
        }
        if http.statusCode == 429 || http.statusCode == 403 {
            throw SungError.message("YouTube Music is busy or refused the request (HTTP \(http.statusCode)). Try again later.")
        }
        guard (200...299).contains(http.statusCode),
              let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SungError.message("YouTube Music gave an unexpected answer")
        }
        if visitorData == nil,
           let context = dict["responseContext"] as? [String: Any],
           let visitor = context["visitorData"] as? String, !visitor.isEmpty {
            visitorData = visitor
        }
        return dict
    }

    // MARK: - Search

    func searchSongs(query: String) async throws -> [Track] {
        let dict = try await webRemixRequest(
            endpoint: "search",
            body: ["query": query, "params": "EgWKAQIIAWoMEA4QChADEAQQCRAF"]
        )
        var tracks: [Track] = []
        if let contents = dict["contents"] as? [String: Any],
           let tabbed = contents["tabbedSearchResultsRenderer"] as? [String: Any],
           let tabs = tabbed["tabs"] as? [[String: Any]],
           let first = tabs.first,
           let tabRenderer = first["tabRenderer"] as? [String: Any],
           let content = tabRenderer["content"] as? [String: Any],
           let sectionList = content["sectionListRenderer"] as? [String: Any],
           let sections = sectionList["contents"] as? [[String: Any]] {
            for section in sections {
                if let shelf = section["musicShelfRenderer"] as? [String: Any],
                   let rows = shelf["contents"] as? [[String: Any]] {
                    for row in rows {
                        if let track = parseSongRow(row) { tracks.append(track) }
                    }
                }
            }
        }
        if tracks.isEmpty {
            var renderers: [[String: Any]] = []
            collectRenderers(dict, into: &renderers, depth: 0)
            tracks = renderers.compactMap { parseSongRow(["musicResponsiveListItemRenderer": $0]) }
        }
        var seen = Set<String>()
        return tracks.filter { seen.insert($0.id).inserted }
    }

    private func collectRenderers(_ any: Any, into out: inout [[String: Any]], depth: Int) {
        if depth > 12 || out.count > 80 { return }
        if let dict = any as? [String: Any] {
            if let renderer = dict["musicResponsiveListItemRenderer"] as? [String: Any] {
                out.append(renderer)
                return
            }
            for value in dict.values { collectRenderers(value, into: &out, depth: depth + 1) }
        } else if let array = any as? [Any] {
            for value in array { collectRenderers(value, into: &out, depth: depth + 1) }
        }
    }

    private func parseSongRow(_ row: [String: Any]) -> Track? {
        guard let renderer = row["musicResponsiveListItemRenderer"] as? [String: Any] else { return nil }
        guard let videoID = videoID(from: renderer) else { return nil }
        let flex = renderer["flexColumns"] as? [[String: Any]] ?? []
        let title = columnText(flex, index: 0) ?? "Untitled"
        let artist = firstRunText(flex, index: 1) ?? ""
        var duration: Double? = nil
        if flex.count > 0 {
            let lastIndex = flex.count - 1
            if let text = columnText(flex, index: lastIndex), let secs = parseDuration(text) {
                duration = secs
            }
            if duration == nil {
                for index in stride(from: flex.count - 1, through: 0, by: -1) {
                    if let runs = runsTexts(flex, index: index) {
                        for candidate in runs.reversed() {
                            if let secs = parseDuration(candidate) { duration = secs; break }
                        }
                    }
                    if duration != nil { break }
                }
            }
        }
        let thumb = thumbnailURL(from: renderer) ?? "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg"
        return Track(
            id: videoID,
            source: .youtube,
            remote: videoID,
            title: title,
            artists: artist.isEmpty ? [] : [ArtistRef(name: artist)],
            albumTitle: nil,
            duration: duration,
            artworkURL: thumb,
            explicit: false
        )
    }

    private func columnText(_ flex: [[String: Any]], index: Int) -> String? {
        guard let runs = runsTexts(flex, index: index), !runs.isEmpty else { return nil }
        return runs.joined()
    }

    private func firstRunText(_ flex: [[String: Any]], index: Int) -> String? {
        guard let runs = runsTexts(flex, index: index), let first = runs.first else { return nil }
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func runsTexts(_ flex: [[String: Any]], index: Int) -> [String]? {
        guard index >= 0, index < flex.count,
              let column = flex[index] as? [String: Any],
              let renderer = column["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any],
              let text = renderer["text"] as? [String: Any] else { return nil }
        if let runs = text["runs"] as? [[String: Any]] {
            return runs.compactMap { $0["text"] as? String }
        }
        if let simple = text["simpleText"] as? String { return [simple] }
        return nil
    }

    private func videoID(from renderer: [String: Any]) -> String? {
        if let data = renderer["playlistItemData"] as? [String: Any],
           let id = data["videoId"] as? String, !id.isEmpty {
            return id
        }
        if let nav = renderer["navigationEndpoint"] as? [String: Any],
           let watch = nav["watchEndpoint"] as? [String: Any],
           let id = watch["videoId"] as? String, !id.isEmpty {
            return id
        }
        return findVideoID(renderer, depth: 0)
    }

    private func findVideoID(_ any: Any, depth: Int) -> String? {
        if depth > 10 { return nil }
        if let dict = any as? [String: Any] {
            if let watch = dict["watchEndpoint"] as? [String: Any],
               let id = watch["videoId"] as? String, !id.isEmpty {
                return id
            }
            if let id = dict["videoId"] as? String, !id.isEmpty, id.count >= 6 {
                return id
            }
            for value in dict.values {
                if let found = findVideoID(value, depth: depth + 1) { return found }
            }
        } else if let array = any as? [Any] {
            for value in array {
                if let found = findVideoID(value, depth: depth + 1) { return found }
            }
        }
        return nil
    }

    private func thumbnailURL(from renderer: [String: Any]) -> String? {
        guard let thumb = renderer["thumbnail"] as? [String: Any],
              let musicThumb = thumb["musicThumbnailRenderer"] as? [String: Any],
              let nested = musicThumb["thumbnail"] as? [String: Any],
              let thumbs = nested["thumbnails"] as? [[String: Any]] else { return nil }
        let best = thumbs.max { a, b in
            (a["width"] as? Double ?? 0) < (b["width"] as? Double ?? 0)
        }
        return best?["url"] as? String
    }

    private func parseDuration(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2 || parts.count == 3 else { return nil }
        var total = 0
        for part in parts {
            guard let number = Int(part) else { return nil }
            total = total * 60 + number
        }
        guard total > 0 else { return nil }
        return Double(total)
    }

    // MARK: - Stream

    /// Asks InnerTube's player for a playable AAC (MP4) audio stream.
    func streamURL(videoID: String) async throws -> URL {
        let version = "19.45.4"
        let payload: [String: Any] = [
            "context": [
                "client": [
                    "clientName": "IOS",
                    "clientVersion": version,
                    "deviceMake": "Apple",
                    "deviceModel": "iPhone16,2",
                    "osName": "iPhone",
                    "osVersion": "18.1.0.22B83",
                    "hl": "en",
                    "timeZone": "UTC",
                    "utcOffsetMinutes": 0
                ]
            ],
            "videoId": videoID,
            "playbackContext": ["contentPlaybackContext": ["html5Preference": "HTML5_PREF_WANTS"]],
            "contentCheckOk": true,
            "racyCheckOk": true
        ]
        guard let url = URL(string: "https://music.youtube.com/youtubei/v1/player?prettyPrint=false") else {
            throw SungError.message("Invalid YouTube Music address")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("5", forHTTPHeaderField: "X-YouTube-Client-Name")
        request.setValue(version, forHTTPHeaderField: "X-YouTube-Client-Version")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1", forHTTPHeaderField: "User-Agent")
        if let visitor = visitorData { request.setValue(visitor, forHTTPHeaderField: "X-Goog-Visitor-Id") }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw SungError.message("YouTube Music did not return this song")
        }
        guard let dict = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SungError.message("YouTube Music gave an unexpected answer")
        }
        if let status = dict["playabilityStatus"] as? [String: Any],
           let state = status["status"] as? String, state != "OK" {
            let reason = status["reason"] as? String ?? state
            throw SungError.message("YouTube Music cannot play this song right now: \(reason)")
        }
        guard let streaming = dict["streamingData"] as? [String: Any],
              let formats = streaming["adaptiveFormats"] as? [[String: Any]] else {
            throw SungError.message("YouTube Music returned no audio stream for this song")
        }
        let audio = formats.filter { format in
            guard let mime = format["mimeType"] as? String, mime.hasPrefix("audio/") else { return false }
            return format["url"] is String
        }
        guard !audio.isEmpty else {
            throw SungError.message("YouTube Music returned only signed streams this build cannot open. Try again, or use a local file or server for this song.")
        }
        func isPlain(_ format: [String: Any]) -> Bool {
            guard let url = format["url"] as? String else { return false }
            return !url.contains("&n=") && !url.contains("?n=")
        }
        func isMP4(_ format: [String: Any]) -> Bool {
            ((format["mimeType"] as? String) ?? "").contains("audio/mp4")
        }
        func bitrate(_ format: [String: Any]) -> Double {
            (format["bitrate"] as? Double) ?? Double(format["bitrate"] as? Int ?? 0)
        }
        let mp4 = audio.filter(isMP4)
        let pool: [[String: Any]]
        if let best = mp4.filter(isPlain).sorted(by: { bitrate($0) > bitrate($1) }).first {
            pool = [best]
        } else if let best = mp4.sorted(by: { bitrate($0) > bitrate($1) }).first {
            pool = [best]
        } else if let best = audio.filter(isPlain).sorted(by: { bitrate($0) > bitrate($1) }).first {
            pool = [best]
        } else {
            pool = audio.sorted(by: { bitrate($0) > bitrate($1) })
        }
        guard let chosen = pool.first,
              let streamString = chosen["url"] as? String,
              let streamURL = URL(string: streamString) else {
            throw SungError.message("YouTube Music returned no playable audio address")
        }
        return streamURL
    }
}
