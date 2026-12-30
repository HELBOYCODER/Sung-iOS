import Foundation
import SwiftUI

/// Appearance follows upstream `Appearance`.
enum AppearanceChoice: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Where the colour of buttons and bars comes from (upstream `Colour`).
enum ColourChoice: String, Codable, CaseIterable, Identifiable {
    case plain
    case cover
    case own

    var id: String { rawValue }
    var label: String {
        switch self {
        case .plain: return "Plain"
        case .cover: return "From cover"
        case .own: return "My colour"
        }
    }
}

/// The stages of the playing page. Mirrors `Scene` in upstream `sung-model::stage`.
enum StageScene: String, Codable, CaseIterable, Identifiable {
    case cover
    case records
    case words
    case horizon
    case wide

    var id: String { rawValue }
    var label: String {
        switch self {
        case .cover: return "Cover"
        case .records: return "Records"
        case .words: return "Words"
        case .horizon: return "Horizon"
        case .wide: return "Wide"
        }
    }
}

/// What lies behind the playing page (upstream `Backdrop`).
enum BackdropKind: String, Codable, CaseIterable, Identifiable {
    case quiet
    case drift
    case cover
    case black

    var id: String { rawValue }
    var label: String {
        switch self {
        case .quiet: return "Quiet"
        case .drift: return "Drift"
        case .cover: return "Blurred cover"
        case .black: return "Black"
        }
    }
}

/// A little weather in the window (upstream `Season`).
enum SeasonChoice: String, Codable, CaseIterable, Identifiable {
    case off
    case calendar
    case snow
    case petals
    case fireflies
    case leaves

    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return "Off"
        case .calendar: return "By season"
        case .snow: return "Snow"
        case .petals: return "Petals"
        case .fireflies: return "Fireflies"
        case .leaves: return "Leaves"
        }
    }

    static func inMonth(_ month: Int) -> SeasonChoice {
        switch ((month % 12) + 12) % 12 {
        case 0, 1, 2: return .snow
        case 3, 4, 5: return .petals
        case 6, 7, 8: return .fireflies
        default: return .leaves
        }
    }
}

/// The eight accents upstream `sung-theme/src/accents.rs` offers (hue wheel at tone 40).
struct AccentPreset: Identifiable {
    let id = UUID()
    let name: String
    let hex: String

    static let all: [AccentPreset] = [
        AccentPreset(name: "Red", hex: "#B12C25"),
        AccentPreset(name: "Orange", hex: "#934B00"),
        AccentPreset(name: "Yellow", hex: "#755B01"),
        AccentPreset(name: "Green", hex: "#1E6D01"),
        AccentPreset(name: "Teal", hex: "#016A64"),
        AccentPreset(name: "Blue", hex: "#00629D"),
        AccentPreset(name: "Purple", hex: "#633FDB"),
        AccentPreset(name: "Pink", hex: "#A72485")
    ]
}

/// Persistent settings, saved to `Documents/Sung/settings.json`. Field names follow upstream
/// `sung-model::settings` where they exist.
struct AppSettingsData: Codable {
    var appearance: AppearanceChoice = .system
    var colour: ColourChoice = .cover
    var accentHex: String = "#00629D"
    var glass: Double = 50             // 0 solid … 100 clearest
    var highContrast: Bool = false
    var reduceMotion: Bool = false
    var compact: Bool = false
    var autoplay: Bool = true
    var speedPercent: Int = 100        // 50…200 in steps of 5
    var keepPitch: Bool = true
    var volume: Double = 1.0
    var onlineLyrics: Bool = true
    var lyricsSize: Double = 25        // 20…32
    var lyricsHideSung: Bool = false
    var lyricsPoster: Bool = false
    var lyricsShiftMs: Int = 0
    var lyricsLatin: Bool = false
    var resumeLong: Bool = true
    var pauseOnDisconnect: Bool = false
    var serverReports: Bool = true
    var scene: StageScene = .cover
    var backdrop: BackdropKind = .quiet
    var backdropStrength: Double = 0.65  // 0 soft … 1 strong
    var backdropBlur: Double = 0.55      // 0 sharp … 1 very soft
    var season: SeasonChoice = .off
    var lyricsStage: Bool = false        // Cover <-> Words toggle on the playing page
    var visualiser: Bool = false         // kept for parity with settings file
}

@MainActor
final class AppSettings: ObservableObject {
    @Published var data: AppSettingsData {
        didSet { save() }
    }

    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sung", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("settings.json")
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppSettingsData.self, from: raw) {
            data = decoded
        } else {
            data = AppSettingsData()
        }
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let encoded = try? encoder.encode(data) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }

    // Convenience accessors

    var accentColor: Color {
        Color(hex: data.accentHex) ?? Color(hex: "#00629D")!
    }

    var speedRate: Float {
        Float(max(50, min(200, data.speedPercent))) / 100.0
    }

    var glassAmount: Double {
        max(0, min(100, data.glass)) / 100.0
    }

    var switchIdleTimer: Bool { true }
}

extension Color {
    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt64(text, radix: 16) else { return nil }
        let r = Double((value & 0xFF0000) >> 16) / 255.0
        let g = Double((value & 0x00FF00) >> 8) / 255.0
        let b = Double(value & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
