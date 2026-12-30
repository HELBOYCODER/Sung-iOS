import SwiftUI
import UniformTypeIdentifiers

struct ServersView: View {
    @EnvironmentObject var servers: ServerStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var theme: ThemeController

    @State private var showAddServer = false
    @State private var editingServer: ServerConfig? = nil
    @State private var showAudioImporter = false
    @State private var showLRCImporter = false
    @State private var importMessage: String? = nil
    @State private var showImportAlert = false

    private var lrcTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let lrc = UTType(filenameExtension: "lrc") { types.append(lrc) }
        return types
    }

    private var localCount: Int {
        library.tracks.filter { $0.source == .local }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(servers.servers) { server in
                        NavigationLink {
                            ServerBrowserView(serverID: server.id)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: server.kind.symbol)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(theme.accent)
                                    .frame(width: 34, height: 34)
                                    .background(theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(server.name)
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("\(server.kind.label) · \(server.address)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                servers.remove(server)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button {
                                editingServer = server
                            } label: {
                                Label("Edit", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                    }
                    if servers.servers.isEmpty {
                        Text("No servers yet. Add Navidrome / Subsonic, Jellyfin or Cider below.")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        showAddServer = true
                    } label: {
                        Label("Add Server", systemImage: "plus.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                    }
                } header: {
                    Text("Music Servers")
                } footer: {
                    Text("Passwords and tokens are kept in the iOS Keychain. Navidrome uses salted MD5 token auth (u, t, s, v, c, f=json); Jellyfin uses Users/AuthenticateByName and an AccessToken; Cider uses its Connectivity API.")
                }

                Section {
                    HStack {
                        Label("YouTube Music", systemImage: "music.note.tv.fill")
                            .foregroundStyle(theme.accent)
                        Spacer()
                        Text("No account · InnerTube")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        showAudioImporter = true
                    } label: {
                        Label("Import Audio Files", systemImage: "folder.badge.plus")
                    }
                    Button {
                        showLRCImporter = true
                    } label: {
                        Label("Import .lrc Lyrics", systemImage: "text.badge.plus")
                    }
                    HStack {
                        Label("Local Library", systemImage: "internaldrive.fill")
                            .foregroundStyle(theme.accent)
                        Spacer()
                        Text("\(localCount) files")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Online & Local")
                } footer: {
                    Text("YouTube Music is searched through the same InnerTube API upstream Sung uses, without a helper program on iOS. Files are copied into Documents/Sung/Audio; it is also visible in the Files app.")
                }
                .tint(theme.accent)

                Section("App") {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Appearance & Playback", systemImage: "slider.horizontal.3")
                    }
                    NavigationLink {
                        AboutView()
                    } label: {
                        Label("About & Credits", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("Servers")
            .sheet(isPresented: $showAddServer) {
                ServerFormView(editing: nil)
            }
            .sheet(item: $editingServer) { server in
                ServerFormView(editing: server)
            }
        }
        .fileImporter(isPresented: $showAudioImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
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
        .fileImporter(isPresented: $showLRCImporter, allowedContentTypes: lrcTypes, allowsMultipleSelection: true) { result in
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
        .alert("Import", isPresented: $showImportAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
    }
}

// MARK: - Add / edit server

struct ServerFormView: View {
    let editing: ServerConfig?

    @EnvironmentObject var servers: ServerStore
    @Environment(\.dismiss) private var dismiss

    @State private var kind: ServerKind = .navidrome
    @State private var name = ""
    @State private var address = ""
    @State private var username = ""
    @State private var password = ""
    @State private var testing = false
    @State private var testResult: String? = nil
    @State private var testOK = false
    @State private var errorText: String? = nil
    @State private var didLoad = false

    static func normalizeAddress(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return nil }
        if !text.contains("://") { text = "http://" + text }
        while text.hasSuffix("/") { text.removeLast() }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return text
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Kind") {
                    Picker("Kind", selection: $kind) {
                        ForEach(ServerKind.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    .disabled(editing != nil)
                    Text(kind.note)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                Section("Connection") {
                    TextField("Name", text: $name)
                    TextField("Address (http://host:port)", text: $address)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    if kind != .cider {
                        TextField("Username", text: $username)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        SecureField(editing == nil ? "Password" : "Password (leave blank to keep)", text: $password)
                    } else {
                        SecureField(editing == nil ? "API token (if Cider asks for one)" : "API token (leave blank to keep)", text: $password)
                    }
                }

                if let result = testResult {
                    Section("Test") {
                        Label(result, systemImage: testOK ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(testOK ? .green : .orange)
                            .font(.system(size: 13))
                    }
                }

                if let errorText = errorText {
                    Section {
                        Text(errorText)
                            .foregroundStyle(.orange)
                            .font(.system(size: 13))
                    }
                }

                Section {
                    Button {
                        testConnection()
                    } label: {
                        if testing {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Testing…")
                            }
                        } else {
                            Label("Test Connection", systemImage: "antenna.radiowaves.left.and.right")
                        }
                    }
                    .disabled(testing)
                }
            }
            .navigationTitle(editing == nil ? "Add Server" : "Edit Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") { save() }
                        .fontWeight(.bold)
                }
            }
            .onAppear(perform: loadIfNeeded)
        }
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        if let editing = editing {
            kind = editing.kind
            name = editing.name
            address = editing.address
            username = editing.username
        }
    }

    private func effectivePassword() -> String {
        if !password.isEmpty { return password }
        if let editing = editing { return servers.password(for: editing.id) ?? "" }
        return ""
    }

    private func testConnection() {
        errorText = nil
        testResult = nil
        guard let normalized = ServerFormView.normalizeAddress(address) else {
            errorText = "Enter a valid http:// or https:// address."
            return
        }
        testing = true
        let currentKind = kind
        let currentUser = username
        let currentPassword = effectivePassword()
        let currentDevice = editing?.deviceID ?? UUID().uuidString
        let currentID = editing?.id ?? UUID()
        Task {
            do {
                var summary = ""
                switch currentKind {
                case .navidrome:
                    let client = NavidromeClient(
                        address: normalized,
                        username: currentUser,
                        password: currentPassword,
                        serverID: currentID
                    )
                    summary = try await client.ping()
                case .jellyfin:
                    let client = JellyfinClient(
                        address: normalized,
                        username: currentUser,
                        password: currentPassword,
                        deviceID: currentDevice,
                        serverID: currentID
                    )
                    let info = await client.publicInfo() ?? "Jellyfin"
                    if currentUser.isEmpty {
                        summary = info + " · reachable"
                    } else {
                        let session = try await client.authenticate()
                        summary = info + " · signed in as " + (session.name ?? currentUser)
                    }
                case .cider:
                    let client = CiderClient(address: normalized, token: currentPassword.isEmpty ? nil : currentPassword)
                    try await client.active()
                    let storefront = await client.storefront()
                    summary = "Cider reachable · storefront \(storefront)"
                }
                await MainActor.run {
                    testing = false
                    testOK = true
                    testResult = summary
                }
            } catch {
                await MainActor.run {
                    testing = false
                    testOK = false
                    testResult = error.localizedDescription
                }
            }
        }
    }

    private func save() {
        guard let normalized = ServerFormView.normalizeAddress(address) else {
            errorText = "Enter a valid http:// or https:// address."
            return
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? kind.label : trimmedName
        if var existing = editing {
            existing.kind = kind
            existing.name = finalName
            existing.address = normalized
            existing.username = username
            servers.update(existing)
            if !password.isEmpty {
                servers.setPassword(password, for: existing.id)
                servers.setToken(nil, for: existing.id)
                servers.setUserID(nil, for: existing.id)
            }
        } else {
            let config = ServerConfig(kind: kind, name: finalName, address: normalized, username: username)
            servers.add(config, password: password.isEmpty ? nil : password)
        }
        dismiss()
    }
}

// MARK: - Server browser

struct ServerBrowserView: View {
    let serverID: UUID

    @EnvironmentObject var servers: ServerStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    @State private var albums: [AlbumSummary] = []
    @State private var songs: [Track] = []
    @State private var isSearching = false
    @State private var searchResults: [Track] = []
    @State private var isLoading = false
    @State private var errorText: String? = nil
    @State private var query = ""
    @State private var statusText = ""

    private var config: ServerConfig? {
        servers.server(id: serverID)
    }

    private let columns = [GridItem(.adaptive(minimum: 138), spacing: 14)]

    var body: some View {
        Group {
            if let config = config {
                content(config)
            } else {
                EmptyStateView(systemImage: "server.rack", title: "Server not found", message: "It may have been removed.")
            }
        }
        .navigationTitle(config?.name ?? "Server")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        .task { await load() }
    }

    @ViewBuilder
    private func content(_ config: ServerConfig) -> some View {
        let isCider = config.kind == .cider
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: config.kind.symbol)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(theme.accent)
                        .frame(width: 42, height: 42)
                        .background(theme.accent.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(config.kind.label)
                            .font(.system(size: 14, weight: .bold))
                        Text(config.address)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                if !statusText.isEmpty {
                    Text(statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                if isCider {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Search Apple Music through Cider…", text: $query)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .submitLabel(.search)
                                .onSubmit { Task { await ciderSearch(config) } }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Button {
                            Task { await ciderSearch(config) }
                        } label: {
                            if isSearching {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.system(size: 22))
                                    .foregroundStyle(theme.accent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if !searchResults.isEmpty {
                        SectionHeader(title: "Search Results", subtitle: "\(searchResults.count) songs", actionTitle: "Play all") {
                            engine.playAll(searchResults)
                        }
                        LazyVStack(spacing: 6) {
                            ForEach(searchResults) { track in
                                TrackRow(track: track, queue: searchResults)
                                Divider().opacity(0.3)
                            }
                        }
                    }
                }

                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading from \(config.name)…")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }

                if let errorText = errorText {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Could not load", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.orange)
                        Text(errorText)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Button("Try again") {
                            Task { await load() }
                        }
                        .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(14)
                    .glassCard()
                }

                if !albums.isEmpty {
                    SectionHeader(title: isCider ? "Albums" : "Newest Albums", subtitle: "\(albums.count) albums")
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(albums) { album in
                            NavigationLink {
                                ServerAlbumView(serverID: serverID, album: album)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ArtworkView(album: album, size: 138, corner: 14)
                                        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                                    Text(album.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .lineLimit(1)
                                        .frame(width: 138, alignment: .leading)
                                    Text(album.artist.isEmpty ? "Album" : album.artist)
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .frame(width: 138, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !songs.isEmpty {
                    SectionHeader(title: config.kind == .jellyfin ? "Recently Added Songs" : "Songs", subtitle: "\(songs.count) songs", actionTitle: "Play all") {
                        engine.playAll(songs)
                    }
                    LazyVStack(spacing: 6) {
                        ForEach(songs) { track in
                            TrackRow(track: track, queue: songs)
                            Divider().opacity(0.3)
                        }
                    }
                }

                if !isLoading, errorText == nil, albums.isEmpty, songs.isEmpty, searchResults.isEmpty {
                    EmptyStateView(
                        systemImage: "tray",
                        title: "Nothing here yet",
                        message: "This server has no albums or songs this account can see."
                    )
                }
            }
            .padding(16)
            .padding(.bottom, 120)
        }
        .background(
            LinearGradient(colors: [theme.accent.opacity(0.14), Color.clear], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
    }

    @MainActor
    private func load() async {
        guard let config = servers.server(id: serverID) else { return }
        isLoading = true
        errorText = nil
        do {
            switch config.kind {
            case .navidrome:
                let client = servers.navidromeClient(for: config)
                statusText = "Connected as \(config.username)"
                albums = try await client.getAlbumList2(type: "newest", size: 60)
                songs = try await client.getRandomSongs(size: 20)
                library.upsert(songs)
            case .jellyfin:
                let session = try await servers.jellyfinSession(for: config)
                let client = servers.jellyfinClient(for: config)
                statusText = "Signed in · user \(session.userID.prefix(8))"
                albums = try await client.albums(token: session.token, userID: session.userID)
                songs = try await client.recentAudio(token: session.token, userID: session.userID)
                library.upsert(songs)
            case .cider:
                let client = servers.ciderClient(for: config)
                try await client.active()
                let storefront = await client.storefront()
                statusText = "Cider reachable · storefront \(storefront) · Apple Music plays on the Cider computer"
                songs = try await client.librarySongs()
                library.upsert(songs)
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    private func ciderSearch(_ config: ServerConfig) async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        isSearching = true
        errorText = nil
        do {
            let client = servers.ciderClient(for: config)
            let storefront = await client.storefront()
            let found = try await client.searchSongs(term: term, storefront: storefront)
            searchResults = found
            library.upsert(found)
        } catch {
            errorText = error.localizedDescription
        }
        isSearching = false
    }
}

// MARK: - Album detail (server)

struct ServerAlbumView: View {
    let serverID: UUID
    let album: AlbumSummary

    @EnvironmentObject var servers: ServerStore
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    @State private var tracks: [Track] = []
    @State private var isLoading = true
    @State private var errorText: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom, spacing: 14) {
                    ArtworkView(album: album, size: 130, corner: 16)
                        .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(album.title)
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .lineLimit(2)
                        Text(album.artist.isEmpty ? "Unknown Artist" : album.artist)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        if let year = album.year {
                            Text(String(year))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        if !tracks.isEmpty {
                            PillButton(title: "Play Album", systemImage: "play.fill") {
                                engine.playAll(tracks)
                            }
                            .padding(.top, 4)
                        }
                    }
                    Spacer(minLength: 0)
                }

                if isLoading {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading songs…")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }

                if let errorText = errorText {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Could not load the album", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.orange)
                        Text(errorText)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Button("Try again") { Task { await load() } }
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .padding(14)
                    .glassCard()
                }

                if !tracks.isEmpty {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                            HStack(spacing: 8) {
                                Text(numberLabel(track, fallback: index + 1))
                                    .font(.system(size: 11).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 30, alignment: .trailing)
                                TrackRow(track: track, queue: tracks)
                            }
                            Divider().opacity(0.3)
                        }
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 120)
        }
        .background(
            LinearGradient(colors: [theme.accent.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
        .navigationTitle(album.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func numberLabel(_ track: Track, fallback: Int) -> String {
        if let disc = track.discNumber, disc > 1 {
            return "\(disc)·\(track.trackNumber ?? fallback)"
        }
        return "\(track.trackNumber ?? fallback)"
    }

    @MainActor
    private func load() async {
        guard let config = servers.server(id: serverID) else {
            errorText = "The server is no longer connected"
            isLoading = false
            return
        }
        isLoading = true
        errorText = nil
        do {
            switch config.kind {
            case .navidrome:
                let result = try await servers.navidromeClient(for: config).getAlbum(id: album.id)
                tracks = result.tracks
                library.upsert(result.tracks)
            case .jellyfin:
                let session = try await servers.jellyfinSession(for: config)
                let list = try await servers.jellyfinClient(for: config).albumTracks(albumID: album.id, token: session.token, userID: session.userID)
                tracks = list
                library.upsert(list)
            default:
                break
            }
        } catch {
            errorText = error.localizedDescription
        }
        isLoading = false
    }
}
