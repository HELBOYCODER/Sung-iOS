import SwiftUI

enum SearchScope: Hashable {
    case local
    case youtube
    case server(UUID)
}

struct SearchView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var servers: ServerStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    @State private var query = ""
    @State private var scope: SearchScope = .local
    @State private var songs: [Track] = []
    @State private var albums: [AlbumSummary] = []
    @State private var isSearching = false
    @State private var errorText: String? = nil
    @State private var hasSearched = false

    private var scopes: [SearchScope] {
        var list: [SearchScope] = [.local, .youtube]
        for server in servers.servers {
            list.append(.server(server.id))
        }
        return list
    }

    private var scopeKey: String {
        switch scope {
        case .local: return "local"
        case .youtube: return "youtube"
        case .server(let id): return "server:" + id.uuidString
        }
    }

    private var taskKey: String {
        "\(scopeKey)|\(query)"
    }

    private func scopeTitle(_ item: SearchScope) -> String {
        switch item {
        case .local:
            return "Library"
        case .youtube:
            return "YouTube Music"
        case .server(let id):
            return servers.server(id: id)?.name ?? "Server"
        }
    }

    private func scopeSymbol(_ item: SearchScope) -> String {
        switch item {
        case .local:
            return "internaldrive.fill"
        case .youtube:
            return "music.note.tv.fill"
        case .server(let id):
            return servers.server(id: id)?.kind.symbol ?? "server.rack"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(scopes, id: \.self) { item in
                            Button {
                                scope = item
                            } label: {
                                Label(scopeTitle(item), systemImage: scopeSymbol(item))
                                    .font(.system(size: 12, weight: .semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(scope == item ? theme.accent.opacity(0.25) : Color.white.opacity(0.07), in: Capsule())
                                    .foregroundStyle(scope == item ? theme.accent : Color.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Songs, artists, albums…", text: $query)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if isSearching {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Searching \(scopeTitle(scope))…")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 12)
                        }

                        if let errorText = errorText {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Search failed", systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.orange)
                                Text(errorText)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                Button("Try again") {
                                    Task { await runSearch() }
                                }
                                .font(.system(size: 13, weight: .semibold))
                            }
                            .padding(14)
                            .glassCard()
                        }

                        if !albums.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionHeader(title: "Albums", subtitle: "\(albums.count) found")
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(alignment: .top, spacing: 14) {
                                        ForEach(albums) { album in
                                            NavigationLink {
                                                ServerAlbumView(serverID: album.serverID, album: album)
                                            } label: {
                                                VStack(alignment: .leading, spacing: 6) {
                                                    ArtworkView(album: album, size: 124, corner: 14)
                                                    Text(album.title)
                                                        .font(.system(size: 13, weight: .semibold))
                                                        .lineLimit(1)
                                                        .frame(width: 124, alignment: .leading)
                                                    Text(album.artist.isEmpty ? "Album" : album.artist)
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(.secondary)
                                                        .lineLimit(1)
                                                        .frame(width: 124, alignment: .leading)
                                                }
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }

                        if !songs.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                SectionHeader(title: "Songs", subtitle: "\(songs.count) found", actionTitle: "Play all") {
                                    playResults()
                                }
                                LazyVStack(spacing: 6) {
                                    ForEach(songs) { track in
                                        TrackRow(track: track, queue: songs)
                                        Divider().opacity(0.3)
                                    }
                                }
                            }
                        }

                        if hasSearched && !isSearching && songs.isEmpty && albums.isEmpty && errorText == nil {
                            EmptyStateView(
                                systemImage: "magnifyingglass",
                                title: "Nothing found",
                                message: "No results for “\(query)” in \(scopeTitle(scope))."
                            )
                        }

                        if !hasSearched {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Search everything", systemImage: "sparkle.magnifyingglass")
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                Text("• Library searches every song saved on this phone, local files and tracks pulled from servers.\n• YouTube Music searches without an account through the InnerTube API (upstream Sung's online catalogue).\n• Navidrome / Jellyfin / Cider search the server you choose above.")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .lineSpacing(3)
                            }
                            .padding(14)
                            .glassCard()
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 110)
                }
            }
            .background(
                LinearGradient(colors: [theme.accent.opacity(0.14), Color.clear], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationBarHidden(true)
            .task(id: taskKey) {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if Task.isCancelled { return }
                await runSearch()
            }
        }
    }

    private func playResults() {
        if !songs.isEmpty { engine.playAll(songs) }
    }

    @MainActor
    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            songs = []
            albums = []
            errorText = nil
            hasSearched = false
            isSearching = false
            return
        }
        isSearching = true
        errorText = nil
        hasSearched = true
        do {
            switch scope {
            case .local:
                let q = trimmed.lowercased()
                songs = library.tracks.filter {
                    $0.title.lowercased().contains(q)
                        || $0.artistLine.lowercased().contains(q)
                        || $0.albumLine.lowercased().contains(q)
                        || ($0.genre ?? "").lowercased().contains(q)
                }
                albums = []
            case .youtube:
                let found = try await YouTubeMusicClient.shared.searchSongs(query: trimmed)
                if Task.isCancelled { return }
                songs = found
                albums = []
                library.upsert(found)
            case .server(let id):
                guard let config = servers.server(id: id) else {
                    throw SungError.message("That server is no longer connected")
                }
                switch config.kind {
                case .navidrome:
                    let result = try await servers.navidromeClient(for: config).search3(query: trimmed)
                    if Task.isCancelled { return }
                    songs = result.songs
                    albums = result.albums
                    library.upsert(result.songs)
                case .jellyfin:
                    let session = try await servers.jellyfinSession(for: config)
                    let result = try await servers.jellyfinClient(for: config).search(query: trimmed, token: session.token, userID: session.userID)
                    if Task.isCancelled { return }
                    songs = result.songs
                    albums = result.albums
                    library.upsert(result.songs)
                case .cider:
                    let client = servers.ciderClient(for: config)
                    let storefront = await client.storefront()
                    let found = try await client.searchSongs(term: trimmed, storefront: storefront)
                    if Task.isCancelled { return }
                    songs = found
                    albums = []
                    library.upsert(found)
                }
            }
        } catch is CancellationError {
            return
        } catch {
            if !Task.isCancelled {
                errorText = error.localizedDescription
                songs = []
                albums = []
            }
        }
        isSearching = false
    }
}

