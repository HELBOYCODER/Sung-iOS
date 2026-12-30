import SwiftUI

struct RootView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var servers: ServerStore
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    @State private var tab = 0
    @State private var showNowPlaying = false

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $tab) {
                HomeView()
                    .tabItem {
                        Label("Home", systemImage: "house.fill")
                    }
                    .tag(0)
                SearchView()
                    .tabItem {
                        Label("Search", systemImage: "magnifyingglass")
                    }
                    .tag(1)
                PlaylistsView()
                    .tabItem {
                        Label("Playlists", systemImage: "music.note.list")
                    }
                    .tag(2)
                ServersView()
                    .tabItem {
                        Label("Servers", systemImage: "server.rack")
                    }
                    .tag(3)
            }
            .tint(theme.accent)

            if engine.currentTrack != nil {
                MiniPlayerView(onExpand: { showNowPlaying = true })
                    .padding(.horizontal, 12)
                    .padding(.bottom, 54)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(settings.data.reduceMotion ? nil : .easeInOut(duration: 0.25), value: engine.currentTrack?.id)
        .fullScreenCover(isPresented: $showNowPlaying) {
            NowPlayingView()
        }
        .onAppear {
            engine.configure(library: library, servers: servers, settings: settings)
            theme.attach(settings: settings)
        }
        .onChange(of: settings.data.speedPercent) { _ in
            engine.applyPlaybackRate()
        }
        .onChange(of: settings.data.keepPitch) { _ in
            engine.applyPlaybackRate()
        }
        .onChange(of: settings.data.colour) { _ in
            theme.refresh()
        }
        .onChange(of: settings.data.accentHex) { _ in
            theme.refresh()
        }
        .preferredColorScheme(settings.data.appearance.colorScheme)
    }
}
