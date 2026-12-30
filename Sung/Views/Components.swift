import SwiftUI
import UIKit

// MARK: - Glass surface

/// A translucent surface whose opacity follows the "glass" setting (0 solid … 100 clearest),
/// as in upstream `Settings::glass`.
struct GlassBackground: ViewModifier {
    var corner: CGFloat = 18
    @EnvironmentObject var settings: AppSettings

    func body(content: Content) -> some View {
        let amount = settings.glassAmount
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .opacity(0.30 + amount * 0.70)
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(Color.white.opacity(settings.data.highContrast ? 0.25 : 0.08), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

extension View {
    func glassCard(corner: CGFloat = 18) -> some View {
        modifier(GlassBackground(corner: corner))
    }
}

// MARK: - Artwork

/// Cover art for a track or a server album. Loads from the local artwork folder, a direct
/// URL (YouTube / Cider), or the music server (Subsonic getCoverArt / Jellyfin Images/Primary).
struct ArtworkView: View {
    let track: Track
    var size: CGFloat = 52
    var corner: CGFloat = 10

    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var servers: ServerStore
    @State private var image: UIImage? = nil

    private static let placeholder = Track(id: "artwork_placeholder", source: .local, remote: "", title: "")

    init(track: Track?, size: CGFloat = 52, corner: CGFloat = 10) {
        self.track = track ?? ArtworkView.placeholder
        self.size = size
        self.corner = corner
        _library = EnvironmentObject()
        _servers = EnvironmentObject()
    }

    init(album: AlbumSummary, size: CGFloat = 52, corner: CGFloat = 10) {
        self.track = Track(
            id: "album_\(album.id)",
            source: album.source,
            remote: album.id,
            title: album.title,
            coverID: album.coverID,
            artworkURL: album.artworkURL,
            serverID: album.serverID
        )
        self.size = size
        self.corner = corner
        _library = EnvironmentObject()
        _servers = EnvironmentObject()
    }

    private var loadKey: String {
        "\(track.id)|\(track.coverID ?? "")|\(track.artworkFile ?? "")|\(track.artworkURL ?? "")"
    }

    var body: some View {
        ZStack {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: max(10, size * 0.34), weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .task(id: loadKey) {
            if track.id == ArtworkView.placeholder.id {
                image = nil
                return
            }
            if let cached = ArtworkLoader.shared.cached(for: track) {
                image = cached
                return
            }
            image = nil
            let loaded = await ArtworkLoader.shared.image(for: track, library: library, servers: servers)
            if !Task.isCancelled { image = loaded }
        }
    }
}

// MARK: - Star rating (1…5, upstream "stars")

struct StarRatingView: View {
    let trackID: String
    var size: CGFloat = 16
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { index in
                Button {
                    library.setStars(trackID, index)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    Image(systemName: index <= library.starsValue(trackID) ? "star.fill" : "star")
                        .font(.system(size: size))
                        .foregroundStyle(index <= library.starsValue(trackID) ? theme.accent : Color.secondary.opacity(0.5))
                        .frame(width: size + 4, height: size + 6)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Track row

struct TrackRow: View {
    let track: Track
    var queue: [Track]? = nil
    var showAlbum: Bool = true
    var removeFromPlaylistID: String? = nil

    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    private var isCurrent: Bool {
        engine.currentTrack?.id == track.id
    }

    private var subtitle: String {
        var text = track.artistLine
        if showAlbum, !track.albumLine.isEmpty {
            text += " • " + track.albumLine
        }
        return text
    }

    var body: some View {
        Button {
            engine.play(track: track, in: queue)
        } label: {
            HStack(spacing: 12) {
                ArtworkView(track: track, size: 48, corner: 8)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(track.title)
                            .font(.system(size: 15, weight: isCurrent ? .bold : .semibold))
                            .foregroundStyle(isCurrent ? theme.accent : Color.primary)
                            .lineLimit(1)
                        if track.explicit {
                            Text("E")
                                .font(.system(size: 9, weight: .bold))
                                .padding(.horizontal, 3)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.25))
                                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                        }
                        if library.isNotForMe(track) {
                            Image(systemName: "nosign")
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                        }
                    }
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if library.starsValue(track.id) > 0 {
                    HStack(spacing: 1) {
                        Image(systemName: "star.fill").font(.system(size: 9))
                        Text("\(library.starsValue(track.id))").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(theme.accent.opacity(0.9))
                }
                if library.isLiked(track.id) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.pink)
                }
                Text(track.durationText)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { contextMenu }
    }

    @ViewBuilder private var contextMenu: some View {
        Button {
            engine.play(track: track, in: queue)
        } label: {
            Label("Play", systemImage: "play.fill")
        }
        Button {
            engine.playNext(track)
        } label: {
            Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button {
            engine.addToQueue(track)
        } label: {
            Label("Add to Queue", systemImage: "text.badge.plus")
        }
        Button {
            library.ensureTrack(track)
            library.toggleLike(track.id)
        } label: {
            Label(library.isLiked(track.id) ? "Unlike" : "Like", systemImage: library.isLiked(track.id) ? "heart.slash" : "heart")
        }
        Menu {
            ForEach(1...5, id: \.self) { star in
                Button(String(repeating: "★", count: star) + String(repeating: "☆", count: 5 - star)) {
                    library.ensureTrack(track)
                    library.setStars(track.id, star)
                }
            }
            if library.starsValue(track.id) > 0 {
                Button("Clear stars") { library.setStars(track.id, nil) }
            }
        } label: {
            Label("Stars", systemImage: "star")
        }
        Menu {
            let manual = library.playlists.filter { !$0.isSmart }
            if manual.isEmpty {
                Text("No playlists yet")
            } else {
                ForEach(manual) { playlist in
                    Button(playlist.title) {
                        library.ensureTrack(track)
                        library.addTrack(track.id, toPlaylist: playlist.id)
                    }
                }
            }
        } label: {
            Label("Add to Playlist", systemImage: "music.note.list")
        }
        Divider()
        if library.notForMeSongs.contains(track.id) {
            Button {
                library.removeNotForMeSong(track.id)
            } label: {
                Label("Allow for autoplay", systemImage: "checkmark.circle")
            }
        } else {
            Button {
                library.ensureTrack(track)
                library.addNotForMeSong(track.id)
            } label: {
                Label("Not for me (skip in autoplay)", systemImage: "nosign")
            }
        }
        Button {
            library.addNotForMeArtist(track.mainArtist)
        } label: {
            Label("Never autoplay \(track.mainArtist)", systemImage: "person.crop.circle.badge.xmark")
        }
        if let listID = removeFromPlaylistID {
            Divider()
            Button(role: .destructive) {
                library.removeTrackFromPlaylist(listID, trackID: track.id)
            } label: {
                Label("Remove from Playlist", systemImage: "minus.circle")
            }
        }
        if track.source == .local {
            Divider()
            Button(role: .destructive) {
                library.deleteTrack(track)
            } label: {
                Label("Delete from Library", systemImage: "trash")
            }
        }
    }
}

// MARK: - Headers & small parts

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .font(.system(size: 13, weight: .semibold))
            }
        }
    }
}

struct PillButton: View {
    let title: String
    let systemImage: String
    var action: () -> Void
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(theme.accent.opacity(0.18), in: Capsule())
                .foregroundStyle(theme.accent)
        }
        .buttonStyle(.plain)
    }
}

/// A navigation link drawn as a pill, like `PillButton`.
struct PillLink<Destination: View>: View {
    let title: String
    let systemImage: String
    let destination: Destination
    @EnvironmentObject var theme: ThemeController

    init(title: String, systemImage: String, @ViewBuilder destination: () -> Destination) {
        self.title = title
        self.systemImage = systemImage
        self.destination = destination()
    }

    var body: some View {
        NavigationLink(destination: destination) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(theme.accent.opacity(0.18), in: Capsule())
                .foregroundStyle(theme.accent)
        }
        .buttonStyle(.plain)
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let systemImage: String
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(theme.accent)
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
    }
}

struct SourceChip: View {
    let source: TrackSource

    var body: some View {
        Label(source.shortLabel, systemImage: source.symbol)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08), in: Capsule())
            .foregroundStyle(.secondary)
    }
}

/// One line of lyrics with word-level highlighting when the source has word times.
struct LyricLineView: View {
    let line: LyricLine
    let isActive: Bool
    let currentTime: Double
    let fontSize: CGFloat
    let accent: Color
    let showLatin: Bool
    let showBeats: Bool

    private var latinText: String? {
        guard showLatin else { return nil }
        if let stored = line.latin, !stored.isEmpty { return stored }
        return Transliterate.latin(line.text)
    }

    private var wordTimedText: Text {
        let chars = Array(line.text)
        let total = chars.count
        let sungCount = showBeats ? min(total, max(0, line.sungCount(at: currentTime))) : total
        let sung = String(chars.prefix(sungCount))
        let rest = String(chars.dropFirst(sungCount))
        return Text(sung).foregroundColor(accent).bold() + Text(rest).foregroundColor(.primary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Group {
                if isActive && !line.beats.isEmpty && showBeats {
                    wordTimedText
                } else {
                    Text(line.text.isEmpty ? " " : line.text)
                        .foregroundColor(isActive ? accent : Color.primary)
                }
            }
            .font(.system(size: isActive ? fontSize + 3 : fontSize, weight: isActive ? .bold : .medium, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.easeInOut(duration: 0.18), value: sungCountKey)

            if let latin = latinText, !latin.isEmpty, latin != line.text {
                Text(latin)
                    .font(.system(size: max(11, fontSize * 0.62), weight: .regular, design: .rounded))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.vertical, 6)
        .opacity(isActive ? 1.0 : 0.78)
    }

    private var sungCountKey: Int {
        isActive && !line.beats.isEmpty ? line.sungCount(at: currentTime) : -1
    }
}
