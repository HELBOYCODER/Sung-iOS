import SwiftUI
import UniformTypeIdentifiers

enum LibrarySort: String, CaseIterable, Identifiable {
    case added
    case title
    case artist
    case year
    case duration

    var id: String { rawValue }

    var label: String {
        switch self {
        case .added: return "Recently added"
        case .title: return "Title"
        case .artist: return "Artist"
        case .year: return "Year"
        case .duration: return "Duration"
        }
    }
}

struct HomeView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var theme: ThemeController

    @State private var showAudioImporter = false
    @State private var showLRCImporter = false
    @State private var showHistory = false
    @State private var showSmartEditor = false
    @State private var showLiked = false
    @State private var importMessage: String? = nil
    @State private var showImportAlert = false
    @State private var searchText = ""
    @State private var sortMode: LibrarySort = .added

    private var lrcTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let lrc = UTType(filenameExtension: "lrc") { types.append(lrc) }
        return types
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    if library.tracks.isEmpty {
                        emptyCard
                    } else {
                        pinnedSection
                        quickSection
                        recentShelf
                        likedSection
                        librarySection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 120)
            }
            .background(
                LinearGradient(colors: [theme.accent.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationBarHidden(true)
        }
        .fileImporter(isPresented: $showAudioImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            handleAudioImport(result)
        }
        .fileImporter(isPresented: $showLRCImporter, allowedContentTypes: lrcTypes, allowsMultipleSelection: true) { result in
            handleLRCImport(result)
        }
        .sheet(isPresented: $showHistory) { HistoryStatsView() }
        .sheet(isPresented: $showSmartEditor) { SmartPlaylistEditorView(playlistID: nil) }
        .sheet(isPresented: $showLiked) { LikedSongsView() }
        .alert("Import", isPresented: $showImportAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Sung")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                Text("Version 1.1.0 · local files · servers · YouTube Music")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                iconButton("chart.bar.fill") { showHistory = true }
                iconButton("folder.badge.plus") { showAudioImporter = true }
                iconButton("text.badge.plus") { showLRCImporter = true }
                iconButton("sparkles") { showSmartEditor = true }
            }
        }
    }

    private func iconButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.08), in: Circle())
                .foregroundStyle(theme.accent)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty state

    private var emptyCard: some View {
        VStack(spacing: 12) {
            EmptyStateView(
                systemImage: "music.note.house.fill",
                title: "Your music, in one place",
                message: "Import audio files from Files (mp3, m4a, flac, wav, aac), connect a Navidrome / Jellyfin server in the Servers tab, or search YouTube Music with no account."
            )
            HStack(spacing: 10) {
                PillButton(title: "Import Audio", systemImage: "folder.badge.plus") { showAudioImporter = true }
                PillButton(title: "Import .lrc", systemImage: "text.badge.plus") { showLRCImporter = true }
            }
        }
        .padding(16)
        .glassCard()
    }

    // MARK: - Pinned (upstream "Pins on Home")

    @ViewBuilder private var pinnedSection: some View {
        let pinned = library.pins.compactMap { library.playlist(id: $0) }
        if !pinned.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Pinned", subtitle: "Kept at the top of Home")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(pinned) { playlist in
                            NavigationLink {
                                PlaylistDetailView(playlistID: playlist.id)
                            } label: {
                                PinnedCard(playlist: playlist)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Quick actions

    private var quickSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                PillButton(title: "Shuffle Library", systemImage: "shuffle") {
                    if !library.tracks.isEmpty {
                        let playable = library.tracks.filter { !library.isNotForMe($0) }
                        engine.playAll(playable.isEmpty ? library.tracks : playable, shuffled: true)
                    }
                }
                PillLink(title: "Liked Songs", systemImage: "heart.fill") { LikedSongsView() }
                PillLink(title: "Recent Plays", systemImage: "clock.arrow.circlepath") { HistoryStatsView() }
                PillButton(title: "Smart Playlist", systemImage: "sparkles") { showSmartEditor = true }
            }
        }
    }

    // MARK: - Recently added shelf

    private var recentTracks: [Track] {
        Array(library.tracks.sorted { $0.addedAt > $1.addedAt }.prefix(12))
    }

    @ViewBuilder private var recentShelf: some View {
        let recent = recentTracks
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Recently Added", subtitle: "The newest songs in your library", actionTitle: "Play") {
                    engine.playAll(recent)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(Array(recent.enumerated()), id: \.offset) { index, track in
                            Button {
                                engine.playAll(recent, startAt: index)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ArtworkView(track: track, size: 132, corner: 16)
                                        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                                    Text(track.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                        .frame(width: 132, alignment: .leading)
                                    Text(track.artistLine)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .frame(width: 132, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Liked songs

    private var likedTracks: [Track] {
        library.tracks.filter { library.likedIDs.contains($0.id) }
    }

    @ViewBuilder private var likedSection: some View {
        let liked = likedTracks
        if !liked.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Liked Songs", subtitle: "\(liked.count) songs", actionTitle: "See all") {
                    showLiked = true
                }
                ForEach(Array(liked.prefix(4).enumerated()), id: \.offset) { _, track in
                    TrackRow(track: track, queue: liked)
                }
            }
        }
    }

    // MARK: - Library

    private var filteredTracks: [Track] {
        let base: [Track]
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        if query.isEmpty {
            base = library.tracks
        } else {
            base = library.tracks.filter {
                $0.title.lowercased().contains(query)
                    || $0.artistLine.lowercased().contains(query)
                    || $0.albumLine.lowercased().contains(query)
            }
        }
        switch sortMode {
        case .added:
            return base.sorted { $0.addedAt > $1.addedAt }
        case .title:
            return base.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return base.sorted { $0.artistLine.localizedCaseInsensitiveCompare($1.artistLine) == .orderedAscending }
        case .year:
            return base.sorted { ($0.year ?? Int.min) > ($1.year ?? Int.min) }
        case .duration:
            return base.sorted { ($0.duration ?? 0) > ($1.duration ?? 0) }
        }
    }

    private var librarySection: some View {
        let list = filteredTracks
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Library", subtitle: "\(library.tracks.count) songs")
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Filter your library", text: $searchText)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Menu {
                    ForEach(LibrarySort.allCases) { mode in
                        Button {
                            sortMode = mode
                        } label: {
                            Label(mode.label, systemImage: sortMode == mode ? "checkmark" : "arrow.up.arrow.down")
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(theme.accent)
                }
            }
            if list.isEmpty {
                EmptyStateView(systemImage: "magnifyingglass", title: "Nothing found", message: "Try another word, or import music with the folder button above.")
            } else {
                LazyVStack(spacing: 6) {
                    ForEach(list) { track in
                        TrackRow(track: track, queue: list)
                        Divider().opacity(0.3)
                    }
                }
            }
        }
    }

    // MARK: - Import handlers

    private func handleAudioImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            Task {
                let messages = await library.importAudioFiles(urls)
                await MainActor.run {
                    importMessage = messages.isEmpty ? "Nothing imported" : messages.joined(separator: "\n")
                    showImportAlert = true
                }
            }
        case .failure(let error):
            importMessage = error.localizedDescription
            showImportAlert = true
        }
    }

    private func handleLRCImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            let messages = urls.map { library.importLRCFile($0) }
            importMessage = messages.isEmpty ? "Nothing imported" : messages.joined(separator: "\n")
            showImportAlert = true
        case .failure(let error):
            importMessage = error.localizedDescription
            showImportAlert = true
        }
    }
}

// MARK: - Pinned card

struct PinnedCard: View {
    let playlist: Playlist
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [theme.accent.opacity(0.75), theme.accent.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: playlist.isSmart ? "sparkles" : "music.note.list")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.title)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Text("\(library.count(of: playlist)) songs")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(width: 190)
        .padding(10)
        .glassCard(corner: 16)
    }
}

// MARK: - Liked songs

struct LikedSongsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    private var liked: [Track] {
        library.tracks.filter { library.likedIDs.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(LinearGradient(colors: [Color.pink.opacity(0.85), theme.accent.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: "heart.fill")
                                .font(.system(size: 34, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 92, height: 92)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Liked Songs").font(.system(size: 22, weight: .heavy, design: .rounded))
                            Text("\(liked.count) songs").font(.system(size: 12)).foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                PillButton(title: "Play", systemImage: "play.fill") {
                                    engine.playAll(liked)
                                }
                                PillButton(title: "Shuffle", systemImage: "shuffle") {
                                    engine.playAll(liked, shuffled: true)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)

                    if liked.isEmpty {
                        EmptyStateView(systemImage: "heart", title: "No liked songs yet", message: "Tap the heart in the player or long-press any track to like it.")
                    } else {
                        LazyVStack(spacing: 6) {
                            ForEach(liked) { track in
                                TrackRow(track: track, queue: liked)
                                Divider().opacity(0.3)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
            .navigationTitle("Liked Songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
