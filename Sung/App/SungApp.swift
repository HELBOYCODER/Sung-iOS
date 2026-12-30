import SwiftUI

@main
@MainActor
struct SungApp: App {
    @StateObject private var library = LibraryStore()
    @StateObject private var servers = ServerStore()
    @StateObject private var settings = AppSettings()
    @StateObject private var engine = AudioEngine()
    @StateObject private var theme = ThemeController.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(servers)
                .environmentObject(settings)
                .environmentObject(engine)
                .environmentObject(theme)
        }
    }
}
