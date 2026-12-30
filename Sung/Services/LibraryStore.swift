import Foundation
import AVFoundation
import UIKit

/// The library: local files, every remote track that was referenced, playlists, folders,
/// likes, stars, "not for me", play history, pins and saved positions.
/// Stored as JSON in `Documents/Sung/library.json`.
@MainActor
final class LibraryStore: ObservableObject {
    @Published var tracks: [Track] = []
    @Published var playlists: [Playlist] = []
    @Published var folders: [PlaylistFolder] = []
    @Published var likedIDs: Set<String> = []
    @Published var stars: [String: Int] = [:]
    @Published var notForMeSongs: Set<String> = []
    @Published var notForMeArtists: Set<String> = []
    @Published var history: [PlayEntry] = []
    @Published var pins: [String] = []
    @Published var resumePositions: [String: Double] = [:]
    @Published var importMessage: String? = nil

    let rootDir: URL
    let audioDir: URL
    let artworkDir: URL
    let lyricsDir: URL
    private let libraryURL: URL

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        rootDir = documents.appendingPathComponent("Sung", isDirectory: true)
        audioDir = rootDir.appendingPathComponent("Audio", isDirectory: true)
        artworkDir = rootDir.appendingPathComponent("Artwork", isDirectory: true)
        lyricsDir = rootDir.appendingPathComponent("Lyrics", isDirectory: true)
        libraryURL = rootDir.appendingPathComponent("library.json")
        let fm = FileManager.default
        for dir in [rootDir, audioDir, artworkDir, lyricsDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        load()
    }

    // MARK: - Persistence

    private func load() {
        guard let raw = try? Data(contentsOf: libraryURL),
              let decoded = try? JSONDecoder().decode(LibraryData.self, from: raw) else { return }
        tracks = decoded.tracks
        playlists = decoded.playlists
        folders = decoded.folders
        likedIDs = Set(decoded.likedIDs)
        stars = decoded.stars
        notForMeSongs = Set(decoded.notForMeSongs)
        notForMeArtists = Set(decoded.notForMeArtists)
        history = decoded.history
        pins = decoded.pins
        resumePositions = decoded.resumePositions
    }

    func save() {
        let data = LibraryData(
            tracks: tracks,
            playlists: playlists,
            folders: folders,
            likedIDs: Array(likedIDs),
            stars: stars,
            notForMeSongs: Array(notForMeSongs),
            notForMeArtists: Array(notForMeArtists),
            history: history,
            pins: pins,
            resumePositions: resumePositions
        )
        let encoder = JSONEncoder()
        if let encoded = try? encoder.encode(data) {
            try? encoded.write(to: libraryURL, options: .atomic)
        }
    }

    // MARK: - Tracks

    func track(id: String) -> Track? {
        tracks.first { $0.id == id }
    }

    func upsert(_ newTracks: [Track]) {
        guard !newTracks.isEmpty else { return }
        var indexByID: [String: Int] = [:]
        for (index, track) in tracks.enumerated() { indexByID[track.id] = index }
        for new in newTracks {
            if let index = indexByID[new.id] {
                var merged = new
                merged.addedAt = tracks[index].addedAt
                tracks[index] = merged
            } else {
                tracks.append(new)
                indexByID[new.id] = tracks.count - 1
            }
        }
        save()
    }

    /// Adds a remote track to the library only if it is not there yet (used when a song from
    /// a server or YouTube is played, liked, rated or put in a playlist).
    func ensureTrack(_ track: Track) {
        if self.track(id: track.id) == nil {
            tracks.append(track)
            save()
        }
    }

    func ensureTracks(_ list: [Track]) {
        let existing = Set(tracks.map { $0.id })
        var changed = false
        for item in list where !existing.contains(item.id) {
            tracks.append(item)
            changed = true
        }
        if changed { save() }
    }

    func deleteTrack(_ track: Track) {
        if track.source == .local {
            if let file = track.fileName {
                try? FileManager.default.removeItem(at: audioDir.appendingPathComponent(file))
                let base = (file as NSString).deletingPathExtension
                try? FileManager.default.removeItem(at: audioDir.appendingPathComponent(base + ".lrc"))
            }
            if let art = track.artworkFile {
                try? FileManager.default.removeItem(at: artworkDir.appendingPathComponent(art))
            }
            if let lrc = track.lyricsFile {
                try? FileManager.default.removeItem(at: lyricsDir.appendingPathComponent(lrc))
            }
        }
        tracks.removeAll { $0.id == track.id }
        likedIDs.remove(track.id)
        stars.removeValue(forKey: track.id)
        notForMeSongs.remove(track.id)
        resumePositions.removeValue(forKey: track.id)
        pins.removeAll { $0 == track.id }
        for i in playlists.indices {
            playlists[i].trackIDs.removeAll { $0 == track.id }
        }
        save()
    }

    func audioURL(for track: Track) -> URL? {
        if let fileName = track.fileName {
            return audioDir.appendingPathComponent(fileName)
        }
        if track.source == .local, !track.remote.isEmpty {
            return audioDir.appendingPathComponent(track.remote)
        }
        return nil
    }

    // MARK: - Import

    static let supportedAudioExtensions: Set<String> = ["mp3", "m4a", "flac", "wav", "aac", "aiff", "aif", "caf", "mp4"]

    /// Copies audio files into `Documents/Sung/Audio`, reads their metadata (title, artist,
    /// album, genre, year, duration, embedded cover art) with AVAsset, and adds them to the
    /// library. Returns one human-readable line per file.
    func importAudioFiles(_ urls: [URL]) async -> [String] {
        var messages: [String] = []
        let fm = FileManager.default
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let ext = url.pathExtension.lowercased()
            guard LibraryStore.supportedAudioExtensions.contains(ext) else {
                if ext == "lrc" {
                    messages.append(importLRCFile(url))
                } else {
                    messages.append("\(url.lastPathComponent): not a supported audio type")
                }
                continue
            }
            let uid = UUID().uuidString
            let storedName = uid + "." + ext
            let dest = audioDir.appendingPathComponent(storedName)
            do {
                if fm.fileExists(atPath: dest.path) {
                    try fm.removeItem(at: dest)
                }
                try fm.copyItem(at: url, to: dest)
            } catch {
                messages.append("\(url.lastPathComponent): \(error.localizedDescription)")
                continue
            }
            let asset = AVURLAsset(url: dest)
            let meta = await extractMetadata(asset: asset)
            var artworkFile: String? = nil
            if let artData = meta.artwork, let image = UIImage(data: artData) {
                let name = uid + ".jpg"
                if let jpeg = image.jpegData(compressionQuality: 0.85) {
                    try? jpeg.write(to: artworkDir.appendingPathComponent(name), options: .atomic)
                    artworkFile = name
                }
            }
            var track = Track(
                id: "local_" + uid,
                source: .local,
                remote: storedName,
                title: meta.title.isEmpty ? url.deletingPathExtension().lastPathComponent : meta.title,
                artists: meta.artist.isEmpty ? [] : [ArtistRef(name: meta.artist)],
                albumTitle: meta.album,
                duration: meta.duration,
                artworkFile: artworkFile,
                fileName: storedName,
                year: meta.year,
                genre: meta.genre,
                trackNumber: meta.trackNumber,
                discNumber: meta.discNumber
            )
            // A .lrc beside the source file, when the file provider lets us read it.
            let sibling = url.deletingPathExtension().appendingPathExtension("lrc")
            let siblingAccess = sibling.startAccessingSecurityScopedResource()
            if let text = try? String(contentsOf: sibling, encoding: .utf8), !text.isEmpty {
                let lrcName = track.id + ".lrc"
                try? text.write(to: lyricsDir.appendingPathComponent(lrcName), atomically: true, encoding: .utf8)
                track.lyricsFile = lrcName
            }
            if siblingAccess { sibling.stopAccessingSecurityScopedResource() }
            upsert([track])
            messages.append("Imported \(track.title)")
        }
        importMessage = messages.last
        return messages
    }

    private func extractMetadata(asset: AVURLAsset) async -> (title: String, artist: String, album: String?, genre: String?, year: Int?, duration: Double?, trackNumber: Int?, discNumber: Int?, artwork: Data?) {
        var title = ""
        var artist = ""
        var album: String? = nil
        var genre: String? = nil
        var year: Int? = nil
        var artwork: Data? = nil
        var trackNumber: Int? = nil
        var discNumber: Int? = nil

        let duration: Double? = {
            guard let cm = try? await asset.load(.duration) else { return nil }
            let seconds = CMTimeGetSeconds(cm)
            guard seconds.isFinite, seconds > 0 else { return nil }
            return seconds
        }()
        if let metadata = try? await asset.load(.commonMetadata) {
            for item in metadata {
                guard let key = item.commonKey else { continue }
                switch key {
                case .commonKeyTitle:
                    if let value = item.stringValue, !value.isEmpty { title = value }
                case .commonKeyArtist:
                    if let value = item.stringValue, !value.isEmpty { artist = value }
                case .commonKeyAlbumName:
                    if let value = item.stringValue, !value.isEmpty { album = value }
                case .commonKeyArtwork:
                    if let data = item.dataValue { artwork = data }
                    else if let data = item.value as? Data { artwork = data }
                case .commonKeyCreationDate:
                    if let value = item.stringValue { year = Int(value.prefix(4)) }
                default:
                    break
                }
            }
        }
        // Genre lives in ID3 / iTunes tags, not in the common keys. Match by identifier
        // raw value (id3/TCON, iTunes/gnre, …) so no tag-specific constant is needed.
        if genre == nil, let all = try? await asset.load(.metadata) {
            for item in all {
                let raw = (item.identifier?.rawValue ?? "").lowercased()
                if raw.contains("genre") || raw.contains("tcon") || raw.contains("gnre") {
                    if let value = item.stringValue, !value.isEmpty {
                        genre = value
                        break
                    }
                }
            }
        }
        return (title, artist, album, genre, year, duration, trackNumber, discNumber, artwork)
    }

    /// Imports a `.lrc` file and attaches it to the matching local track (same base name), or
    /// to the first local track whose title matches the file name.
    @discardableResult
    func importLRCFile(_ url: URL) -> String {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let text = try? String(contentsOf: url, encoding: .utf8), !text.isEmpty else {
            return "\(url.lastPathComponent): could not be read"
        }
        let base = url.deletingPathExtension().lastPathComponent.lowercased()
        if let track = tracks.first(where: { track in
            guard track.source == .local else { return false }
            let fileBase = ((track.fileName ?? track.remote) as NSString).deletingPathExtension.lowercased()
            return fileBase == base || track.title.lowercased() == base
        }) {
            let lrcName = track.id + ".lrc"
            try? text.write(to: lyricsDir.appendingPathComponent(lrcName), atomically: true, encoding: .utf8)
            if let index = tracks.firstIndex(where: { $0.id == track.id }) {
                tracks[index].lyricsFile = lrcName
                save()
            }
            return "Lyrics attached to \(track.title)"
        }
        return "\(url.lastPathComponent): no local track named \(base) to attach it to"
    }

    func attachLyrics(text: String, to track: Track) {
        let lrcName = track.id + ".lrc"
        try? text.write(to: lyricsDir.appendingPathComponent(lrcName), atomically: true, encoding: .utf8)
        if let index = tracks.firstIndex(where: { $0.id == track.id }) {
            tracks[index].lyricsFile = lrcName
            save()
        }
    }

    // MARK: - Likes, stars, not for me

    func isLiked(_ id: String) -> Bool {
        likedIDs.contains(id)
    }

    func toggleLike(_ id: String) {
        if likedIDs.contains(id) {
            likedIDs.remove(id)
        } else {
            likedIDs.insert(id)
        }
        save()
    }

    func starsValue(_ id: String) -> Int {
        stars[id] ?? 0
    }

    /// Sets 1…5 stars. Passing 0 or the same value clears it.
    func setStars(_ id: String, _ value: Int?) {
        let clamped = max(0, min(5, value ?? 0))
        if clamped == 0 || stars[id] == clamped {
            stars.removeValue(forKey: id)
        } else {
            stars[id] = clamped
        }
        save()
    }

    func addNotForMeSong(_ id: String) {
        notForMeSongs.insert(id)
        save()
    }

    func removeNotForMeSong(_ id: String) {
        notForMeSongs.remove(id)
        save()
    }

    func addNotForMeArtist(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        notForMeArtists.insert(trimmed.lowercased())
        save()
    }

    func removeNotForMeArtist(_ name: String) {
        notForMeArtists.remove(name.lowercased())
        save()
    }

    /// Whether a song is not to play by itself, for its own sake or for one of its artists'
    /// (upstream `NotForMe::leaves_out`).
    func isNotForMe(_ track: Track) -> Bool {
        if notForMeSongs.contains(track.id) { return true }
        if notForMeArtists.isEmpty { return false }
        return track.artists.contains { notForMeArtists.contains($0.name.lowercased()) }
    }

    // MARK: - Plays & history

    func playCount(for id: String) -> Int {
        history.reduce(0) { $0 + ($1.trackID == id ? 1 : 0) }
    }

    func lastPlayed(for id: String) -> Date? {
        history.last(where: { $0.trackID == id })?.at
    }

    func recordPlay(_ track: Track) {
        let entry = PlayEntry(
            trackID: track.id,
            at: Date(),
            title: track.title,
            artist: track.artistLine,
            listened: 0,
            source: track.source
        )
        history.append(entry)
        if history.count > 5000 {
            history.removeFirst(history.count - 5000)
        }
        save()
    }

    /// Adds the seconds actually heard to the latest play of this track.
    func addListened(_ seconds: Double, to trackID: String) {
        guard seconds > 0, let index = history.lastIndex(where: { $0.trackID == trackID }) else { return }
        if Date().timeIntervalSince(history[index].at) < 6 * 3600 {
            history[index].listened += seconds
            save()
        }
    }

    func clearHistory() {
        history.removeAll()
        save()
    }

    var totalListenedSeconds: Double {
        history.reduce(0) { $0 + $1.listened }
    }

    /// (artist, plays, listened seconds), most played first.
    var topArtists: [(name: String, plays: Int, seconds: Double)] {
        var counts: [String: (Int, Double)] = [:]
        for entry in history {
            var current = counts[entry.artist] ?? (0, 0)
            current.0 += 1
            current.1 += entry.listened
            counts[entry.artist] = current
        }
        return counts.map { (name: $0.key, plays: $0.value.0, seconds: $0.value.1) }
            .sorted { $0.plays > $1.plays }
    }

    /// (track id, title, artist, plays), most played first.
    var topTracks: [(id: String, title: String, artist: String, plays: Int)] {
        var counts: [String: (String, String, Int)] = [:]
        for entry in history {
            var current = counts[entry.trackID] ?? (entry.title, entry.artist, 0)
            current.2 += 1
            counts[entry.trackID] = current
        }
        return counts.map { (id: $0.key, title: $0.value.0, artist: $0.value.1, plays: $0.value.2) }
            .sorted { $0.plays > $1.plays }
    }

    // MARK: - Playlists

    @discardableResult
    func createPlaylist(title: String) -> Playlist {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = Playlist.new(title: trimmed.isEmpty ? "New Playlist" : trimmed)
        playlists.append(playlist)
        save()
        return playlist
    }

    @discardableResult
    func createSmartPlaylist(title: String, rules: SmartRules) -> Playlist {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = Playlist.newSmart(title: trimmed.isEmpty ? "Smart Playlist" : trimmed, rules: rules)
        playlists.append(playlist)
        save()
        return playlist
    }

    func deletePlaylist(_ id: String) {
        playlists.removeAll { $0.id == id }
        pins.removeAll { $0 == id }
        for i in folders.indices {
            folders[i].listIDs.removeAll { $0 == id }
        }
        save()
    }

    func renamePlaylist(_ id: String, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].title = trimmed
        playlists[index].updatedAt = Date()
        save()
    }

    func updateSmartRules(_ id: String, rules: SmartRules) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].rules = rules
        playlists[index].updatedAt = Date()
        save()
    }

    @discardableResult
    func addTrack(_ trackID: String, toPlaylist playlistID: String) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }), !playlists[index].isSmart else { return false }
        playlists[index].trackIDs.append(trackID)
        playlists[index].updatedAt = Date()
        save()
        return true
    }

    func removeTrackFromPlaylist(_ playlistID: String, at offsets: IndexSet) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }), !playlists[index].isSmart else { return }
        let ids = playlists[index].trackIDs
        for offset in offsets.sorted(by: >) where offset < ids.count {
            playlists[index].trackIDs.remove(at: offset)
        }
        playlists[index].updatedAt = Date()
        save()
    }

    func removeTrackFromPlaylist(_ playlistID: String, trackID: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }), !playlists[index].isSmart else { return }
        if let position = playlists[index].trackIDs.firstIndex(of: trackID) {
            playlists[index].trackIDs.remove(at: position)
            playlists[index].updatedAt = Date()
            save()
        }
    }

    func playlist(id: String) -> Playlist? {
        playlists.first { $0.id == id }
    }

    /// The songs of a playlist in order. Smart playlists are evaluated live.
    func tracks(in playlist: Playlist) -> [Track] {
        if playlist.isSmart, let rules = playlist.rules {
            return SmartPlaylistEngine.tracks(matching: rules, library: self)
        }
        return playlist.trackIDs.compactMap { track(id: $0) }
    }

    func count(of playlist: Playlist) -> Int {
        if playlist.isSmart, let rules = playlist.rules {
            return SmartPlaylistEngine.tracks(matching: rules, library: self).count
        }
        return playlist.trackIDs.count
    }

    // MARK: - Folders (one level deep, upstream `folders.rs`)

    @discardableResult
    func createFolder(name: String, playlistID: String? = nil) -> PlaylistFolder? {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !trimmed.isEmpty, folders.count < 100 else { return nil }
        let nextID = (folders.map { $0.id }.max() ?? 0) + 1
        let folder = PlaylistFolder(id: nextID, name: trimmed, open: true, listIDs: [])
        folders.append(folder)
        if let playlistID = playlistID {
            setFolder(playlistID, folderID: nextID)
        }
        save()
        return folder
    }

    func renameFolder(_ id: Int, name: String) {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !trimmed.isEmpty, let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].name = trimmed
        save()
    }

    func deleteFolder(_ id: Int) {
        folders.removeAll { $0.id == id }
        save()
    }

    func setFolderOpen(_ id: Int, open: Bool) {
        guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[index].open = open
        save()
    }

    /// Puts a playlist in a folder, or in none. It is in one at most.
    func setFolder(_ playlistID: String, folderID: Int?) {
        for i in folders.indices {
            folders[i].listIDs.removeAll { $0 == playlistID }
        }
        if let folderID = folderID, let index = folders.firstIndex(where: { $0.id == folderID }) {
            folders[index].listIDs.append(playlistID)
        }
        save()
    }

    func folderID(forPlaylist playlistID: String) -> Int? {
        folders.first { $0.listIDs.contains(playlistID) }?.id
    }

    func playlists(inFolder folderID: Int?) -> [Playlist] {
        if let folderID = folderID {
            guard let folder = folders.first(where: { $0.id == folderID }) else { return [] }
            return folder.listIDs.compactMap { id in playlists.first { $0.id == id } }
        }
        let grouped = Set(folders.flatMap { $0.listIDs })
        return playlists.filter { !grouped.contains($0.id) }
    }

    // MARK: - Pins

    func isPinned(_ id: String) -> Bool {
        pins.contains(id)
    }

    func togglePin(_ id: String) {
        if let index = pins.firstIndex(of: id) {
            pins.remove(at: index)
        } else {
            pins.append(id)
        }
        save()
    }

    // MARK: - Saved positions

    func resumePosition(for id: String) -> Double {
        resumePositions[id] ?? 0
    }

    func setResumePosition(_ seconds: Double, for id: String) {
        if seconds > 5 {
            resumePositions[id] = seconds
        } else {
            resumePositions.removeValue(forKey: id)
        }
        save()
    }

    // MARK: - Autoplay helper

    /// Songs similar to `track` that are allowed to play by themselves: not "not for me",
    /// not already queued, same genre or artist first, then anything else.
    func similarTracks(to track: Track, excluding: Set<String>, limit: Int = 10) -> [Track] {
        let pool = tracks.filter { candidate in
            candidate.id != track.id && !excluding.contains(candidate.id) && !isNotForMe(candidate)
        }
        guard !pool.isEmpty else { return [] }
        var scored: [(Track, Int)] = []
        for candidate in pool {
            var score = 0
            if let genre = track.genre, !genre.isEmpty, candidate.genre?.caseInsensitiveCompare(genre) == .orderedSame {
                score += 3
            }
            if candidate.artists.contains(where: { artist in track.artists.contains(where: { $0.name.caseInsensitiveCompare(artist.name) == .orderedSame }) }) {
                score += 2
            }
            if let album = track.albumTitle, !album.isEmpty, candidate.albumTitle?.caseInsensitiveCompare(album) == .orderedSame {
                score += 1
            }
            scored.append((candidate, score))
        }
        let preferred = scored.filter { $0.1 > 0 }.shuffled().sorted { $0.1 > $1.1 }.map { $0.0 }
        let rest = scored.filter { $0.1 == 0 }.map { $0.0 }.shuffled()
        return Array((preferred + rest).prefix(limit))
    }
}
