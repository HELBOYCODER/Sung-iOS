import SwiftUI
import Foundation

struct PlaylistsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController

    @State private var showNewPlaylist = false
    @State private var newPlaylistName = ""
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var showSmartEditor = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header

                    if library.playlists.isEmpty && library.folders.isEmpty {
                        VStack(spacing: 12) {
                            EmptyStateView(
                                systemImage: "music.note.list",
                                title: "No playlists yet",
                                message: "Make a playlist, group them in folders, or let a smart playlist fill itself by stars, year, genre, plays and what you heard last."
                            )
                            HStack(spacing: 10) {
                                PillButton(title: "New Playlist", systemImage: "plus") { showNewPlaylist = true }
                                PillButton(title: "Smart Playlist", systemImage: "sparkles") { showSmartEditor = true }
                            }
                        }
                        .padding(16)
                        .glassCard()
                    } else {
                        if !library.folders.isEmpty {
                            foldersSection
                        }
                        let ungrouped = library.playlists(inFolder: nil)
                        if !ungrouped.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                SectionHeader(title: "Playlists", subtitle: "\(ungrouped.count)")
                                LazyVGrid(columns: columns, spacing: 14) {
                                    ForEach(ungrouped) { playlist in
                                        PlaylistCard(playlist: playlist)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 120)
            }
            .background(
                LinearGradient(colors: [theme.accent.opacity(0.14), Color.clear], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationBarHidden(true)
        }
        .alert("New Playlist", isPresented: $showNewPlaylist) {
            TextField("Playlist name", text: $newPlaylistName)
            Button("Create") {
                library.createPlaylist(title: newPlaylistName)
                newPlaylistName = ""
            }
            Button("Cancel", role: .cancel) { newPlaylistName = "" }
        }
        .alert("New Folder", isPresented: $showNewFolder) {
            TextField("Folder name", text: $newFolderName)
            Button("Create") {
                library.createFolder(name: newFolderName)
                newFolderName = ""
            }
            Button("Cancel", role: .cancel) { newFolderName = "" }
        }
        .sheet(isPresented: $showSmartEditor) { SmartPlaylistEditorView(playlistID: nil) }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Playlists")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                Text("\(library.playlists.count) playlists · \(library.folders.count) folders")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                headerButton("folder.badge.plus") { showNewFolder = true }
                headerButton("sparkles") { showSmartEditor = true }
                headerButton("plus") { showNewPlaylist = true }
            }
        }
    }

    private func headerButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.08), in: Circle())
                .foregroundStyle(theme.accent)
        }
        .buttonStyle(.plain)
    }

    private var foldersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Folders", subtitle: "One level deep, like upstream Sung")
            ForEach(library.folders) { folder in
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        library.setFolderOpen(folder.id, open: !folder.open)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: folder.open ? "folder.fill" : "folder")
                                .foregroundStyle(theme.accent)
                            Text(folder.name)
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.primary)
                            Text("\(library.playlists(inFolder: folder.id).count)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Image(systemName: folder.open ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            library.deleteFolder(folder.id)
                        } label: {
                            Label("Delete Folder", systemImage: "trash")
                        }
                        Text("Its playlists stay in the library.")
                    }
                    if folder.open {
                        let lists = library.playlists(inFolder: folder.id)
                        if lists.isEmpty {
                            Text("No playlists in this folder yet. Long-press a playlist and choose Move to Folder.")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        } else {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(lists) { playlist in
                                    PlaylistCard(playlist: playlist)
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

// MARK: - Playlist card

struct PlaylistCard: View {
    let playlist: Playlist
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        NavigationLink {
            PlaylistDetailView(playlistID: playlist.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [theme.accent.opacity(0.75), theme.accent.opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .aspectRatio(1, contentMode: .fit)
                    Image(systemName: playlist.isSmart ? "sparkles" : "music.note.list")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if library.isPinned(playlist.id) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10, weight: .bold))
                            .padding(6)
                            .background(.ultraThinMaterial, in: Circle())
                            .padding(6)
                    }
                }
                Text(playlist.title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("\(library.count(of: playlist)) songs\(playlist.isSmart ? " · smart" : "")")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                library.togglePin(playlist.id)
            } label: {
                Label(library.isPinned(playlist.id) ? "Unpin from Home" : "Pin to Home", systemImage: library.isPinned(playlist.id) ? "pin.slash" : "pin")
            }
            Menu {
                Button("None") { library.setFolder(playlist.id, folderID: nil) }
                ForEach(library.folders) { folder in
                    Button(folder.name) { library.setFolder(playlist.id, folderID: folder.id) }
                }
            } label: {
                Label("Move to Folder", systemImage: "folder")
            }
            Divider()
            Button(role: .destructive) {
                library.deletePlaylist(playlist.id)
            } label: {
                Label("Delete Playlist", systemImage: "trash")
            }
        }
    }
}

// MARK: - Playlist detail

struct PlaylistDetailView: View {
    let playlistID: String

    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    @State private var showRename = false
    @State private var renameText = ""
    @State private var showEditRules = false
    @State private var showDeleteConfirm = false

    private var playlist: Playlist? {
        library.playlist(id: playlistID)
    }

    private var tracks: [Track] {
        guard let playlist = playlist else { return [] }
        return library.tracks(in: playlist)
    }

    var body: some View {
        Group {
            if let playlist = playlist {
                content(playlist)
            } else {
                EmptyStateView(systemImage: "music.note.list", title: "Playlist gone", message: "This playlist was deleted.")
            }
        }
        .navigationTitle(playlist?.title ?? "Playlist")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                menu
            }
        }
        .sheet(isPresented: $showEditRules) {
            SmartPlaylistEditorView(playlistID: playlistID)
        }
        .alert("Rename Playlist", isPresented: $showRename) {
            TextField("Name", text: $renameText)
            Button("Save") { library.renamePlaylist(playlistID, title: renameText) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this playlist?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                library.deletePlaylist(playlistID)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The songs stay in your library.")
        }
    }

    private var menu: some View {
        Menu {
            Button {
                renameText = playlist?.title ?? ""
                showRename = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            if playlist?.isSmart == true {
                Button {
                    showEditRules = true
                } label: {
                    Label("Edit Rules", systemImage: "slider.horizontal.3")
                }
            }
            Button {
                library.togglePin(playlistID)
            } label: {
                Label(library.isPinned(playlistID) ? "Unpin from Home" : "Pin to Home", systemImage: library.isPinned(playlistID) ? "pin.slash" : "pin")
            }
            Divider()
            Button(role: .destructive) {
                showDeleteConfirm = true
            } label: {
                Label("Delete Playlist", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
    }

    @ViewBuilder
    private func content(_ playlist: Playlist) -> some View {
        let list = tracks
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(playlist, list: list)

                if list.isEmpty {
                    EmptyStateView(
                        systemImage: playlist.isSmart ? "sparkles" : "music.note",
                        title: playlist.isSmart ? "No songs match yet" : "This playlist is empty",
                        message: playlist.isSmart
                            ? "Change its rules with Edit Rules, or listen to more music to fill it."
                            : "Long-press any song in your library and choose Add to Playlist."
                    )
                } else {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(list.enumerated()), id: \.offset) { index, track in
                            HStack(spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.system(size: 11).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, alignment: .trailing)
                                TrackRow(
                                    track: track,
                                    queue: list,
                                    removeFromPlaylistID: playlist.isSmart ? nil : playlist.id
                                )
                            }
                            Divider().opacity(0.3)
                        }
                    }
                    if !playlist.isSmart {
                        Text("Long-press a song to remove it from this playlist.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(
            LinearGradient(colors: [theme.accent.opacity(0.18), Color.clear], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
        )
    }

    private func header(_ playlist: Playlist, list: [Track]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [theme.accent.opacity(0.8), theme.accent.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 96, height: 96)
                    Image(systemName: playlist.isSmart ? "sparkles" : "music.note.list")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(playlist.title)
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .lineLimit(2)
                    Text("\(list.count) songs · \(Format.longDuration(list.compactMap { $0.duration }.reduce(0, +)))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    if playlist.isSmart, let rules = playlist.rules {
                        Text(rules.summary)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
            }
            HStack(spacing: 8) {
                PillButton(title: "Play", systemImage: "play.fill") {
                    engine.playAll(list)
                }
                PillButton(title: "Shuffle", systemImage: "shuffle") {
                    engine.playAll(list, shuffled: true)
                }
                Button {
                    library.togglePin(playlist.id)
                } label: {
                    Image(systemName: library.isPinned(playlist.id) ? "pin.fill" : "pin")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Color.white.opacity(0.08), in: Circle())
                        .foregroundStyle(theme.accent)
                }
                .buttonStyle(.plain)
                if playlist.isSmart {
                    Button {
                        showEditRules = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.08), in: Circle())
                            .foregroundStyle(theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Smart rules summary

extension SmartRules {
    var summary: String {
        var parts: [String] = []
        if !title.isEmpty { parts.append("title has “\(title)”") }
        if !artist.isEmpty { parts.append("artist has “\(artist)”") }
        if !album.isEmpty { parts.append("album has “\(album)”") }
        if !genre.isEmpty { parts.append("genre has “\(genre)”") }
        if let source = source { parts.append(source.label) }
        if let fromYear = fromYear { parts.append("year ≥ \(fromYear)") }
        if let toYear = toYear, fromYear == nil || toYear >= (fromYear ?? toYear) { parts.append("year ≤ \(toYear)") }
        if let shortest = shortest { parts.append("at least \(shortest)s") }
        if let longest = longest, shortest == nil || longest >= (shortest ?? longest) { parts.append("at most \(longest)s") }
        if liked { parts.append("liked") }
        if neverHeard { parts.append("never heard") }
        if let days = unheardDays { parts.append("unheard for \(days) days") }
        if let addedDays = addedDays { parts.append("added in last \(addedDays) days") }
        if let least = playsLeast { parts.append("played ≥ \(least)×") }
        if let most = playsMost, playsLeast == nil || most >= (playsLeast ?? most) { parts.append("played ≤ \(most)×") }
        if let stars = stars { parts.append("≥ \(stars)★") }
        if parts.isEmpty { parts.append("every song") }
        let joiner = anyMatch ? " OR " : " AND "
        var text = parts.joined(separator: joiner)
        if let most = most { text += " · first \(most)" }
        text += " · " + order.label.lowercased()
        return text
    }
}

// MARK: - Smart playlist editor

struct SmartPlaylistEditorView: View {
    let playlistID: String?

    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var rules = SmartRules()
    @State private var didLoad = false
    @State private var previewTracks: [Track] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Playlist name", text: $title)
                }

                Section("Words") {
                    TextField("Title contains", text: $rules.title)
                    TextField("Artist contains", text: $rules.artist)
                    TextField("Album contains", text: $rules.album)
                    TextField("Genre contains", text: $rules.genre)
                }

                Section("Source") {
                    Picker("Source", selection: Binding(
                        get: { rules.source },
                        set: { rules.source = $0 }
                    )) {
                        Text("Any source").tag(TrackSource?.none)
                        ForEach(TrackSource.allCases) { source in
                            Text(source.label).tag(Optional(source))
                        }
                    }
                }

                Section("Release & length") {
                    numberField("From year", keyPath: \.fromYear)
                    numberField("To year", keyPath: \.toYear)
                    numberField("Shortest (seconds)", keyPath: \.shortest)
                    numberField("Longest (seconds)", keyPath: \.longest)
                }

                Section("Taste & history") {
                    Toggle("Liked only", isOn: $rules.liked)
                    Toggle("Never heard", isOn: $rules.neverHeard)
                    numberField("Not heard in the last N days", keyPath: \.unheardDays)
                    numberField("Added in the last N days", keyPath: \.addedDays)
                    numberField("Played at least N times", keyPath: \.playsLeast)
                    numberField("Played at most N times", keyPath: \.playsMost)
                    Picker("Stars", selection: Binding(
                        get: { rules.stars ?? 0 },
                        set: { rules.stars = $0 == 0 ? nil : $0 }
                    )) {
                        Text("Any").tag(0)
                        ForEach(1...5, id: \.self) { star in
                            Text(String(repeating: "★", count: star)).tag(star)
                        }
                    }
                }

                Section("Limit & order") {
                    numberField("At most N songs", keyPath: \.most)
                    Picker("Order", selection: $rules.order) {
                        ForEach(SmartOrder.allCases) { order in
                            Text(order.label).tag(order)
                        }
                    }
                    Toggle("Match any rule instead of all", isOn: $rules.anyMatch)
                }

                Section("Preview") {
                    Text("\(previewTracks.count) songs match")
                        .font(.system(size: 14, weight: .semibold))
                    ForEach(previewTracks.prefix(5)) { track in
                        Text("\(track.title) — \(track.artistLine)")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .navigationTitle(playlistID == nil ? "New Smart Playlist" : "Edit Smart Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") { save() }.fontWeight(.bold)
                }
            }
            .onAppear { loadIfNeeded() }
            .onChange(of: rules) { newRules in
                previewTracks = SmartPlaylistEngine.tracks(matching: newRules, library: library)
            }
        }
    }

    private func numberField(_ label: String, keyPath: WritableKeyPath<SmartRules, Int?>) -> some View {
        TextField(label, text: Binding(
            get: {
                if let value = rules[keyPath: keyPath] { return String(value) }
                return ""
            },
            set: { newValue in
                let digits = newValue.filter { $0.isNumber }
                rules[keyPath: keyPath] = digits.isEmpty ? nil : Int(digits)
            }
        ))
        .keyboardType(.numberPad)
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        didLoad = true
        if let id = playlistID, let existing = library.playlist(id: id) {
            title = existing.title
            rules = existing.rules ?? SmartRules()
        }
        previewTracks = SmartPlaylistEngine.tracks(matching: rules, library: library)
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = playlistID, library.playlist(id: id) != nil {
            library.updateSmartRules(id, rules: rules)
            if !name.isEmpty { library.renamePlaylist(id, title: name) }
        } else {
            library.createSmartPlaylist(title: name.isEmpty ? "Smart Playlist" : name, rules: rules)
        }
        dismiss()
    }
}
