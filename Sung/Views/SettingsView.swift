import SwiftUI
import Foundation

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: $settings.data.appearance) {
                    ForEach(AppearanceChoice.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                Picker("Colour", selection: $settings.data.colour) {
                    ForEach(ColourChoice.allCases) { item in
                        Text(item.label).tag(item)
                    }
                }
                if settings.data.colour != .plain {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Accent")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 38), spacing: 10)], spacing: 10) {
                            ForEach(AccentPreset.all) { preset in
                                Button {
                                    settings.data.accentHex = preset.hex
                                    if settings.data.colour == .plain {
                                        settings.data.colour = .own
                                    }
                                } label: {
                                    Circle()
                                        .fill(Color(hex: preset.hex) ?? .blue)
                                        .frame(width: 30, height: 30)
                                        .overlay(
                                            Circle().stroke(
                                                Color.primary,
                                                lineWidth: settings.data.accentHex.uppercased() == preset.hex.uppercased() ? 3 : 0
                                            )
                                        )
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(preset.name)
                            }
                        }
                        Text("From cover takes the accent from the current artwork. Plain uses black/white.")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Glass \(Int(settings.data.glass))%")
                        .font(.system(size: 13))
                    Slider(value: $settings.data.glass, in: 0...100, step: 5)
                    Text("0 is a solid surface, 100 the clearest there is.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Toggle("High contrast", isOn: $settings.data.highContrast)
                Toggle("Reduce motion", isOn: $settings.data.reduceMotion)
            } header: {
                Text("Appearance")
            } footer: {
                Text("Light and dark are neutral; covers bring the colour (sung-theme).")
            }

            Section("Playback") {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Speed")
                        Spacer()
                        Text("\(settings.data.speedPercent)% · ×\(String(format: "%.2f", Double(settings.data.speedPercent) / 100.0))")
                            .font(.system(size: 13).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(settings.data.speedPercent) },
                            set: { settings.data.speedPercent = Int($0) }
                        ),
                        in: 50...200,
                        step: 5
                    )
                    Text("Slowed and sped up songs: 50% to 200% in steps of 5 (upstream Settings::speed).")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Toggle("Keep pitch when speed is not 100", isOn: $settings.data.keepPitch)
                Toggle("Keep playing similar songs when the queue ends", isOn: $settings.data.autoplay)
                Toggle("Go on where a long recording was left (20 min or more)", isOn: $settings.data.resumeLong)
                Toggle("Pause when headphones disconnect", isOn: $settings.data.pauseOnDisconnect)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Volume \(Int(settings.data.volume * 100))%")
                        .font(.system(size: 13))
                    Slider(
                        value: Binding(
                            get: { settings.data.volume },
                            set: { newValue in
                                settings.data.volume = newValue
                                engine.setVolume(newValue)
                            }
                        ),
                        in: 0...1
                    )
                }
            }

            Section {
                Picker("Stage", selection: $settings.data.scene) {
                    ForEach(StageScene.allCases) { scene in
                        Text(scene.label).tag(scene)
                    }
                }
                Picker("Backdrop", selection: $settings.data.backdrop) {
                    ForEach(BackdropKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Backdrop strength \(Int(settings.data.backdropStrength * 100))%")
                        .font(.system(size: 13))
                    Slider(value: $settings.data.backdropStrength, in: 0...1)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Backdrop blur \(Int(settings.data.backdropBlur * 100))%")
                        .font(.system(size: 13))
                    Slider(value: $settings.data.backdropBlur, in: 0...1)
                }
                Picker("Falling season", selection: $settings.data.season) {
                    ForEach(SeasonChoice.allCases) { season in
                        Text(season.label).tag(season)
                    }
                }
            } header: {
                Text("Playing Page")
            } footer: {
                Text("Stages follow Scene / Backdrop / Season in sung-model::stage: Cover, Records, Words, Horizon, Wide; Quiet, Drift, blurred Cover or Black behind.")
            }

            Section {
                Toggle("Ask lrclib.net for lyrics the other sources do not have", isOn: $settings.data.onlineLyrics)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Lyrics size \(Int(settings.data.lyricsSize))")
                        .font(.system(size: 13))
                    Slider(value: $settings.data.lyricsSize, in: 20...32, step: 1)
                }
                Toggle("Dim lines that were sung", isOn: $settings.data.lyricsHideSung)
                Toggle("Show the sung line like a poster", isOn: $settings.data.lyricsPoster)
                Toggle("Latin letters under Cyrillic and Greek lines", isOn: $settings.data.lyricsLatin)
                HStack(spacing: 8) {
                    Text("Timing shift")
                    Spacer()
                    Button("−0.5s") {
                        settings.data.lyricsShiftMs = max(-10000, settings.data.lyricsShiftMs - 500)
                    }
                    .buttonStyle(.borderless)
                    Text(String(format: "%+.1fs", Double(settings.data.lyricsShiftMs) / 1000.0))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 52)
                    Button("+0.5s") {
                        settings.data.lyricsShiftMs = min(10000, settings.data.lyricsShiftMs + 500)
                    }
                    .buttonStyle(.borderless)
                    Button("Reset") {
                        settings.data.lyricsShiftMs = 0
                    }
                    .buttonStyle(.borderless)
                }
            } header: {
                Text("Lyrics")
            } footer: {
                Text("Word-timed enhanced LRC (<mm:ss.xx>word) is highlighted word by word; line-timed LRC line by line. lrclib.net results prefer timings matching the song length within 2 seconds.")
            }

            Section("Not ported to iOS") {
                Text("Crossfade and gapless blending, even loudness, room/singer/crossfeed effects and the audio visualiser need an audio graph that AVPlayer does not offer. They are listed in PARITY.md in the repository. Speed, pitch keeping, sleep timer, autoplay and long-track resume are ported.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Appearance & Playback")
        .navigationBarTitleDisplayMode(.inline)
    }
}
