import Foundation

// MARK: - Source

/// Where a song's sound comes from. Mirrors `Source` in `sung-model` (upstream Sung).
enum TrackSource: String, Codable, CaseIterable, Identifiable {
    case local
    case subsonic
    case jellyfin
    case youtube
    case appleMusic

    var id: String { rawValue }

    var label: String {
        switch self {
        case .local: return "Local Files"
        case .subsonic: return "Navidrome / Subsonic"
        case .jellyfin: return "Jellyfin"
        case .youtube: return "YouTube Music"
        case .appleMusic: return "Apple Music (Cider)"
        }
    }

    var shortLabel: String {
        switch self {
        case .local: return "Files"
        case .subsonic: return "Navidrome"
        case .jellyfin: return "Jellyfin"
        case .youtube: return "YouTube"
        case .appleMusic: return "Cider"
        }
    }

    var symbol: String {
        switch self {
        case .local: return "folder.fill"
        case .subsonic: return "externaldrive.connected.to.line.below.fill"
        case .jellyfin: return "play.tv.fill"
        case .youtube: return "music.note.tv.fill"
        case .appleMusic: return "apple.logo"
        }
    }
}

// MARK: - Artist

struct ArtistRef: Codable, Hashable {
    var name: String
    var id: String?

    init(name: String, id: String? = nil) {
        self.name = name
        self.id = id
    }
}

// MARK: - Track

/// One song. The fields follow `Track` in upstream `sung-model` (id, source, remote,
/// title, artists, album, duration, art, explicit) with the extra bookkeeping iOS needs
/// to resolve local files and server items.
struct Track: Codable, Hashable, Identifiable {
    /// Identity: bare video id for YouTube, `local_…`, `sub_…`, `jf_…`, `am_…` otherwise
    /// (same prefixes as upstream `sung-model::track`).
    var id: String
    var source: TrackSource
    /// What the source calls it: video id, stored file name or server item id.
    var remote: String
    var title: String
    var artists: [ArtistRef]
    var albumTitle: String?
    var albumID: String?
    /// Length in seconds. `nil` is "unknown" and is never shown as 0 (upstream rule).
    var duration: Double?
    /// Server cover id (Subsonic `coverArt`, Jellyfin item id) or local artwork file name.
    var coverID: String?
    var artworkFile: String?
    /// Direct artwork address (YouTube thumbnails, Apple Music artwork via Cider).
    var artworkURL: String?
    /// Local file name inside `Documents/Sung/Audio`.
    var fileName: String?
    /// Local `.lrc` file name inside `Documents/Sung/Lyrics`.
    var lyricsFile: String?
    var year: Int?
    var genre: String?
    var trackNumber: Int?
    var discNumber: Int?
    var explicit: Bool
    var serverID: UUID?
    var addedAt: Date

    init(
        id: String,
        source: TrackSource,
        remote: String,
        title: String,
        artists: [ArtistRef] = [],
        albumTitle: String? = nil,
        albumID: String? = nil,
        duration: Double? = nil,
        coverID: String? = nil,
        artworkFile: String? = nil,
        artworkURL: String? = nil,
        fileName: String? = nil,
        lyricsFile: String? = nil,
        year: Int? = nil,
        genre: String? = nil,
        trackNumber: Int? = nil,
        discNumber: Int? = nil,
        explicit: Bool = false,
        serverID: UUID? = nil,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.source = source
        self.remote = remote
        self.title = title
        self.artists = artists
        self.albumTitle = albumTitle
        self.albumID = albumID
        self.duration = Track.sanitize(duration)
        self.coverID = coverID
        self.artworkFile = artworkFile
        self.artworkURL = artworkURL
        self.fileName = fileName
        self.lyricsFile = lyricsFile
        self.year = year
        self.genre = genre
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.explicit = explicit
        self.serverID = serverID
        self.addedAt = addedAt
    }

    /// A length is either a real one or unknown — never zero or absurd (upstream rule).
    static func sanitize(_ seconds: Double?) -> Double? {
        guard let seconds = seconds, seconds.isFinite, seconds > 0, seconds <= 7 * 24 * 3600 else { return nil }
        return seconds
    }

    var artistLine: String {
        artists.isEmpty ? "Unknown Artist" : artists.map { $0.name }.joined(separator: ", ")
    }

    var mainArtist: String {
        artists.first?.name ?? "Unknown Artist"
    }

    var albumLine: String {
        albumTitle ?? ""
    }

    var durationText: String {
        guard let duration = duration else { return "--:--" }
        return Format.time(duration)
    }
}

// MARK: - Playlist

struct Playlist: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var trackIDs: [String]
    var isSmart: Bool
    var rules: SmartRules?
    var createdAt: Date
    var updatedAt: Date

    static func new(title: String) -> Playlist {
        Playlist(
            id: UUID().uuidString,
            title: title,
            trackIDs: [],
            isSmart: false,
            rules: nil,
            createdAt: Date(),
            updatedAt: Date()
        )
    }

    static func newSmart(title: String, rules: SmartRules) -> Playlist {
        Playlist(
            id: "smart:" + UUID().uuidString,
            title: title,
            trackIDs: [],
            isSmart: true,
            rules: rules,
            createdAt: Date(),
            updatedAt: Date()
        )
    }
}

/// Folders for playlists. One level deep, as in upstream `sung-model::folders`.
struct PlaylistFolder: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var open: Bool
    var listIDs: [String]
}

// MARK: - History

struct PlayEntry: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var trackID: String
    var at: Date
    var title: String
    var artist: String
    var listened: Double
    var source: TrackSource
}

// MARK: - Server config

enum ServerKind: String, Codable, CaseIterable, Identifiable {
    case navidrome
    case jellyfin
    case cider

    var id: String { rawValue }

    var label: String {
        switch self {
        case .navidrome: return "Navidrome / Subsonic"
        case .jellyfin: return "Jellyfin"
        case .cider: return "Cider (Apple Music)"
        }
    }

    var symbol: String {
        switch self {
        case .navidrome: return "externaldrive.connected.to.line.below.fill"
        case .jellyfin: return "play.tv.fill"
        case .cider: return "apple.logo"
        }
    }

    var defaultAddress: String {
        switch self {
        case .navidrome: return "http://192.168.1.10:4533"
        case .jellyfin: return "http://192.168.1.10:8096"
        case .cider: return "http://192.168.1.10:10767"
        }
    }

    var note: String {
        switch self {
        case .navidrome: return "Subsonic API with salted MD5 token auth (u, t, s, v, c, f=json)."
        case .jellyfin: return "Jellyfin API: Users/AuthenticateByName, Items, Audio/{id}/universal."
        case .cider: return "Cider's API under Settings → Connectivity. Cider plays Apple Music on the computer it runs on."
        }
    }
}

struct ServerConfig: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var kind: ServerKind
    var name: String
    var address: String
    var username: String = ""
    var deviceID: String = UUID().uuidString
    var storefront: String = "us"
    var enabled: Bool = true
    var software: String = ""
}

// MARK: - Album summary (server browsers)

struct AlbumSummary: Codable, Hashable, Identifiable {
    var id: String
    var serverID: UUID
    var source: TrackSource
    var title: String
    var artist: String
    var year: Int?
    var coverID: String?
    var artworkURL: String?
    var songCount: Int?
}

// MARK: - Library persistence snapshot

struct LibraryData: Codable {
    var tracks: [Track]
    var playlists: [Playlist]
    var folders: [PlaylistFolder]
    var likedIDs: [String]
    var stars: [String: Int]
    var notForMeSongs: [String]
    var notForMeArtists: [String]
    var history: [PlayEntry]
    var pins: [String]
    var resumePositions: [String: Double]
}

// MARK: - Formatting helpers

enum Format {
    static func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    static func longDuration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0m" }
        let total = Int(seconds)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    static func seconds(_ value: Double) -> String {
        String(format: "%.2f", value)
    }
}

// MARK: - Errors

enum SungError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}
