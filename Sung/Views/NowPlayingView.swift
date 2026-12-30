import SwiftUI
import Foundation
import UniformTypeIdentifiers

struct NowPlayingView: View {
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    @State private var dragTime: Double? = nil
    @State private var showQueue = false

    var body: some View {
        ZStack {
            NowPlayingBackdrop()
            SeasonOverlay()
            VStack(spacing: 0) {
                topBar
                if let track = engine.currentTrack {
                    stageContent(track)
                    controls(track)
                } else {
                    Spacer()
                    EmptyStateView(systemImage: "music.note", title: "Nothing playing", message: "Pick a song from Home, Search or a Playlist.")
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .sheet(isPresented: $showQueue) { QueueView() }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close player")

            Spacer()

            VStack(spacing: 2) {
                Text(engine.isCiderMode ? "PLAYING VIA CIDER" : "NOW PLAYING")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)
                if let track = engine.currentTrack {
                    Text(track.albumLine.isEmpty ? track.source.label : track.albumLine)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Menu {
                Section("Stage") {
                    ForEach(StageScene.allCases) { scene in
                        Button {
                            settings.data.scene = scene
                        } label: {
                            Label(scene.label, systemImage: settings.data.scene == scene ? "checkmark" : "rectangle.on.rectangle")
                        }
                    }
                }
                Section("Backdrop") {
                    ForEach(BackdropKind.allCases) { kind in
                        Button {
                            settings.data.backdrop = kind
                        } label: {
                            Label(kind.label, systemImage: settings.data.backdrop == kind ? "checkmark" : "photo")
                        }
                    }
                }
                Section("Season") {
                    ForEach(SeasonChoice.allCases) { season in
                        Button {
                            settings.data.season = season
                        } label: {
                            Label(season.label, systemImage: settings.data.season == season ? "checkmark" : "cloud.snow")
                        }
                    }
                }
            } label: {
                Image(systemName: "rectangle.stack.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(0.08), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stage, backdrop and season")
        }
        .padding(.top, 4)
    }

    // MARK: - Stages

    @ViewBuilder
    private func stageContent(_ track: Track) -> some View {
        switch settings.data.scene {
        case .cover:
            coverStage(track)
        case .wide:
            wideStage(track)
        case .records:
            recordsStage(track)
        case .horizon:
            horizonStage(track)
        case .words:
            wordsStage(track)
        }
    }

    private func coverStage(_ track: Track) -> some View {
        GeometryReader { geo in
            let side = max(140, min(geo.size.width - 24, geo.size.height - 190, 360))
            VStack(spacing: 14) {
                Spacer(minLength: 0)
                ArtworkView(track: track, size: side, corner: 26)
                    .shadow(color: .black.opacity(0.45), radius: 28, y: 14)
                VStack(spacing: 4) {
                    Text(track.title)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(track.artistLine)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                likeAndStars(track)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func wideStage(_ track: Track) -> some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            if let image = engine.artwork {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
            } else {
                ArtworkView(track: track, size: 290, corner: 12)
            }
            VStack(spacing: 4) {
                Text(track.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                Text(track.artistLine)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            likeAndStars(track)
            Spacer(minLength: 0)
        }
    }

    private func recordsStage(_ track: Track) -> some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            ZStack {
                SpinningDisc(isPlaying: engine.isPlaying, reduceMotion: settings.data.reduceMotion, accent: theme.accent)
                    .frame(width: 270, height: 270)
                ArtworkView(track: track, size: 172, corner: 12)
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                    .offset(x: -42)
            }
            .frame(height: 276)
            VStack(spacing: 4) {
                Text(track.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(track.artistLine)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            likeAndStars(track)
            Spacer(minLength: 0)
        }
    }

    private func horizonStage(_ track: Track) -> some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            ZStack {
                Circle()
                    .fill((theme.wash.first ?? theme.accent).opacity(0.55))
                    .frame(width: 240, height: 240)
                    .blur(radius: 55)
                    .offset(y: 46)
                Circle()
                    .fill((theme.wash.last ?? theme.accent).opacity(0.4))
                    .frame(width: 170, height: 170)
                    .blur(radius: 45)
                    .offset(x: 60, y: 80)
                ArtworkView(track: track, size: 186, corner: 22)
                    .shadow(color: .black.opacity(0.45), radius: 20, y: 10)
            }
            .frame(height: 270)
            VStack(spacing: 4) {
                Text(track.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(track.artistLine)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            likeAndStars(track)
            Spacer(minLength: 0)
        }
    }

    private func wordsStage(_ track: Track) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                ArtworkView(track: track, size: 44, corner: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                likeAndStars(track, compact: true)
            }
            .padding(.top, 6)
            LyricsStageView(track: track, onSeek: { position in
                engine.seek(to: position)
            })
        }
    }

    private func likeAndStars(_ track: Track, compact: Bool = false) -> some View {
        HStack(spacing: 14) {
            Button {
                library.toggleLike(track.id)
            } label: {
                Image(systemName: library.isLiked(track.id) ? "heart.fill" : "heart")
                    .font(.system(size: compact ? 17 : 21, weight: .semibold))
                    .foregroundStyle(library.isLiked(track.id) ? Color.pink : Color.primary)
            }
            .buttonStyle(.plain)

            StarRatingView(trackID: track.id, size: compact ? 12 : 18)

            Menu {
                if library.notForMeSongs.contains(track.id) {
                    Button {
                        library.removeNotForMeSong(track.id)
                    } label: {
                        Label("Allow for autoplay", systemImage: "checkmark.circle")
                    }
                } else {
                    Button {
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
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: compact ? 17 : 20))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Controls

    private func controls(_ track: Track) -> some View {
        let displayed = dragTime ?? engine.currentTime
        let range = max(engine.duration, 1)
        return VStack(spacing: 8) {
            if let message = engine.statusMessage {
                Text(message)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            VStack(spacing: 0) {
                Slider(
                    value: Binding(
                        get: { min(max(displayed, 0), range) },
                        set: { dragTime = $0 }
                    ),
                    in: 0...range,
                    onEditingChanged: { editing in
                        if !editing {
                            if let target = dragTime { engine.seek(to: target) }
                            dragTime = nil
                        }
                    }
                )
                .tint(theme.accent)
                .disabled(engine.duration <= 0)

                HStack {
                    Text(Format.time(displayed))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if engine.isCiderMode {
                        Text("Cider remote")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(engine.duration > 0 ? Format.time(engine.duration) : "--:--")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 26) {
                Button {
                    engine.toggleShuffle()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(engine.shuffleEnabled ? theme.accent : Color.secondary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)

                Button {
                    engine.previous()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)

                Button {
                    engine.togglePlayPause()
                } label: {
                    ZStack {
                        Circle()
                            .fill(theme.accent)
                            .frame(width: 64, height: 64)
                            .shadow(color: theme.accent.opacity(0.5), radius: 12, y: 4)
                        if engine.isLoading {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 25, weight: .bold))
                                .foregroundStyle(.white)
                                .offset(x: engine.isPlaying ? 0 : 2)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button {
                    engine.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)

                Button {
                    engine.toggleRepeat()
                } label: {
                    Image(systemName: engine.repeatMode.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(engine.repeatMode == .off ? Color.secondary : theme.accent)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 18) {
                Button {
                    settings.data.scene = settings.data.scene == .words ? .cover : .words
                } label: {
                    Image(systemName: settings.data.scene == .words ? "photo.fill" : "quote.bubble.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(settings.data.scene == .words ? theme.accent : Color.secondary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.data.scene == .words ? "Cover stage" : "Lyrics stage")

                speedMenu

                sleepMenu

                Button {
                    showQueue = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .overlay(
                            Text("\(engine.queue.count)")
                                .font(.system(size: 8, weight: .bold).monospacedDigit())
                                .padding(3)
                                .background(theme.accent.opacity(0.85), in: Circle())
                                .foregroundStyle(.white)
                                .offset(x: 11, y: -10),
                            alignment: .center
                        )
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { engine.volume },
                            set: { engine.setVolume($0) }
                        ),
                        in: 0...1
                    )
                    .tint(theme.accent)
                    .frame(width: 84)
                }
            }
        }
        .padding(.top, 4)
    }

    private var speedMenu: some View {
        Menu {
            Button("Slower −5%") {
                settings.data.speedPercent = max(50, settings.data.speedPercent - 5)
            }
            Button("Normal (100%)") {
                settings.data.speedPercent = 100
            }
            Button("Faster +5%") {
                settings.data.speedPercent = min(200, settings.data.speedPercent + 5)
            }
            Divider()
            ForEach([65, 75, 85, 90, 110, 115, 125, 150], id: \.self) { percent in
                Button("\(percent)% (×\(String(format: "%.2f", Double(percent) / 100.0)))") {
                    settings.data.speedPercent = percent
                }
            }
        } label: {
            Text("×\(String(format: "%.2f", Double(settings.data.speedPercent) / 100.0))")
                .font(.system(size: 12, weight: .bold).monospacedDigit())
                .foregroundStyle(settings.data.speedPercent == 100 ? Color.secondary : theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
    }

    private var sleepMenu: some View {
        Menu {
            Button("Off") {
                engine.setSleepTimer(minutes: nil)
            }
            Button("15 minutes") {
                engine.setSleepTimer(minutes: 15)
            }
            Button("30 minutes") {
                engine.setSleepTimer(minutes: 30)
            }
            Button("60 minutes") {
                engine.setSleepTimer(minutes: 60)
            }
            Divider()
            Button("End of this song") {
                engine.setSleepAtSongEnd(true)
            }
        } label: {
            Image(systemName: (engine.sleepDeadline != nil || engine.sleepAtSongEnd) ? "moon.fill" : "moon")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle((engine.sleepDeadline != nil || engine.sleepAtSongEnd) ? theme.accent : Color.secondary)
                .frame(width: 34, height: 34)
        }
    }
}

// MARK: - Spinning record disc

struct SpinningDisc: View {
    let isPlaying: Bool
    let reduceMotion: Bool
    let accent: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying || reduceMotion)) { timeline in
            let angle = timeline.date.timeIntervalSinceReferenceDate * 40
            disc(angle: angle)
        }
    }

    private func disc(angle: Double) -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.black, Color(white: 0.14), Color.black],
                        center: .center,
                        startRadius: 12,
                        endRadius: 170
                    )
                )
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: 14)
                .padding(36)
            Circle()
                .stroke(Color.white.opacity(0.05), lineWidth: 14)
                .padding(62)
            // A small mark so the spin is visible.
            Capsule()
                .fill(accent.opacity(0.85))
                .frame(width: 46, height: 8)
                .offset(y: -104)
            Circle()
                .fill(accent.opacity(0.9))
                .frame(width: 52, height: 52)
            Circle()
                .fill(Color.black.opacity(0.85))
                .frame(width: 10, height: 10)
        }
        .rotationEffect(.degrees(angle))
    }
}

// MARK: - Backdrop

struct NowPlayingBackdrop: View {
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        let strength = settings.data.backdropStrength
        let blurAmount = settings.data.backdropBlur
        ZStack {
            Color(uiColor: .systemBackground)
            switch settings.data.backdrop {
            case .black:
                Color.black
            case .quiet:
                LinearGradient(
                    colors: [theme.accent.opacity(0.25 + 0.35 * strength), Color.clear],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if let image = engine.artwork {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 90)
                        .opacity(0.15 + 0.3 * strength)
                }
            case .cover:
                if let image = engine.artwork {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 20 + 70 * blurAmount)
                        .scaleEffect(1.25)
                        .opacity(0.4 + 0.55 * strength)
                        .overlay(Color.black.opacity(0.3))
                } else {
                    LinearGradient(
                        colors: theme.wash.map { $0.opacity(0.35 + 0.4 * strength) },
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            case .drift:
                DriftBackdrop(
                    colors: theme.wash,
                    strength: strength,
                    blurAmount: blurAmount,
                    reduceMotion: settings.data.reduceMotion
                )
            }
        }
        .ignoresSafeArea()
    }
}

struct DriftBackdrop: View {
    let colors: [Color]
    let strength: Double
    let blurAmount: Double
    let reduceMotion: Bool

    @State private var animate = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(Array(colors.prefix(3).enumerated()), id: \.offset) { index, color in
                    Circle()
                        .fill(color)
                        .frame(width: geo.size.width * 0.95, height: geo.size.width * 0.95)
                        .blur(radius: 55 + blurAmount * 90)
                        .opacity(0.30 + 0.55 * strength)
                        .offset(
                            x: animate
                                ? (index == 0 ? -geo.size.width * 0.35 : geo.size.width * 0.32)
                                : geo.size.width * 0.22,
                            y: animate
                                ? (index == 1 ? geo.size.height * 0.32 : -geo.size.height * 0.28)
                                : -geo.size.height * 0.12
                        )
                        .animation(
                            reduceMotion ? nil : .easeInOut(duration: 14 + Double(index) * 3).repeatForever(autoreverses: true),
                            value: animate
                        )
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .onAppear { animate = true }
        }
    }
}

// MARK: - Season particles (Canvas + TimelineView)

struct SeasonOverlay: View {
    @EnvironmentObject var settings: AppSettings

    private var effective: SeasonChoice {
        if settings.data.season == .calendar {
            let month = Calendar.current.component(.month, from: Date()) - 1
            return SeasonChoice.inMonth(month)
        }
        return settings.data.season
    }

    var body: some View {
        if effective == .off {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 18.0, paused: settings.data.reduceMotion)) { timeline in
                Canvas { context, size in
                    draw(context: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
            .allowsHitTesting(false)
            .opacity(0.6)
            .ignoresSafeArea()
        }
    }

    private func draw(context: inout GraphicsContext, size: CGSize, time: Double) {
        let season = effective
        let count = season == .fireflies ? 24 : 42
        for i in 0..<count {
            let fi = Double(i)
            let rnd1 = abs((sin(fi * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1.0))
            let rnd2 = abs((sin(fi * 78.233) * 12543.123).truncatingRemainder(dividingBy: 1.0))
            let speed = 0.015 + rnd1 * 0.035
            let yNorm = (rnd2 + time * speed).truncatingRemainder(dividingBy: 1.0)
            let sway = sin(time * 0.6 + fi) * 18.0 + (rnd1 - 0.5) * 30.0
            let x = rnd1 * Double(size.width) + sway
            let y = yNorm * Double(size.height)

            switch season {
            case .snow:
                let radius = 1.2 + rnd1 * 2.2
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(0.75)))
            case .petals:
                let w = 7.0 + rnd1 * 6.0
                let rect = CGRect(x: x - w / 2, y: y - w / 4, width: w, height: w / 2)
                context.fill(Path(ellipseIn: rect), with: .color(Color.pink.opacity(0.65)))
            case .leaves:
                let w = 9.0 + rnd1 * 6.0
                let rect = CGRect(x: x - w / 2, y: y - w / 3, width: w, height: w / 1.5)
                context.fill(Path(ellipseIn: rect), with: .color(Color.orange.opacity(0.65)))
            case .fireflies:
                let pulse = 0.5 + 0.5 * sin(time * 2 + fi)
                let yy = (0.5 + 0.35 * sin(time * 0.3 * (0.5 + rnd1) + fi)) * Double(size.height)
                let radius = 1.6 + rnd1 * 1.8
                let glow = CGRect(x: x - radius * 3, y: yy - radius * 3, width: radius * 6, height: radius * 6)
                context.fill(Path(ellipseIn: glow), with: .color(Color.yellow.opacity(0.12 * pulse)))
                let core = CGRect(x: x - radius, y: yy - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: core), with: .color(Color.yellow.opacity(0.85 * pulse)))
            default:
                break
            }
        }
    }
}

// MARK: - Lyrics stage

struct LyricsStageView: View {
    let track: Track
    var onSeek: (Double) -> Void

    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var theme: ThemeController

    @State private var showLRCImporter = false
    @State private var importMessage: String? = nil
    @State private var showImportAlert = false
    @State private var autoScroll = true

    private var lrcTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let lrc = UTType(filenameExtension: "lrc") { types.append(lrc) }
        return types
    }

    private var shiftedLyrics: Lyrics? {
        guard let base = engine.lyrics else { return nil }
        let shift = settings.data.lyricsShiftMs
        return shift == 0 ? base : base.shifted(by: shift)
    }

    private var activeIndex: Int? {
        guard let lyrics = shiftedLyrics, lyrics.isTimed else { return nil }
        return lyrics.lineIndex(at: engine.currentTime)
    }

    var body: some View {
        VStack(spacing: 6) {
            if engine.lyricsLoading {
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Looking for lyrics…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let lyrics = shiftedLyrics, !lyrics.lines.isEmpty {
                lyricsScroll(lyrics)
                footerBar(lyrics)
            } else {
                emptyLyrics
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $showLRCImporter, allowedContentTypes: lrcTypes, allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first {
                    let message = library.importLRCFile(url)
                    importMessage = message
                    showImportAlert = true
                    if message.hasPrefix("Lyrics attached") {
                        engine.refreshLyrics()
                    }
                }
            case .failure(let error):
                importMessage = error.localizedDescription
                showImportAlert = true
            }
        }
        .alert("Lyrics", isPresented: $showImportAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage ?? "")
        }
    }

    private var emptyLyrics: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "quote.bubble")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
            Text("No lyrics for this song yet")
                .font(.system(size: 16, weight: .bold, design: .rounded))
            Text("Sung looks in an .lrc file beside the music, then the music server, then lrclib.net.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            HStack(spacing: 10) {
                PillButton(title: "Search again", systemImage: "arrow.clockwise") {
                    engine.refreshLyrics()
                }
                PillButton(title: "Import .lrc", systemImage: "text.badge.plus") {
                    showLRCImporter = true
                }
            }
            Spacer()
        }
    }

    private func lyricsScroll(_ lyrics: Lyrics) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: settings.data.lyricsPoster ? 18 : 8) {
                    Color.clear.frame(height: 80)
                    ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                        Group {
                            if settings.data.lyricsPoster {
                                if index == activeIndex {
                                    LyricLineView(
                                        line: line,
                                        isActive: true,
                                        currentTime: engine.currentTime,
                                        fontSize: settings.data.lyricsSize + 8,
                                        accent: theme.accent,
                                        showLatin: settings.data.lyricsLatin,
                                        showBeats: true
                                    )
                                } else if index == (activeIndex ?? 0) + 1 {
                                    LyricLineView(
                                        line: line,
                                        isActive: false,
                                        currentTime: engine.currentTime,
                                        fontSize: settings.data.lyricsSize,
                                        accent: theme.accent,
                                        showLatin: settings.data.lyricsLatin,
                                        showBeats: false
                                    )
                                    .opacity(0.55)
                                } else {
                                    EmptyView()
                                }
                            } else {
                                LyricLineView(
                                    line: line,
                                    isActive: index == activeIndex,
                                    currentTime: engine.currentTime,
                                    fontSize: settings.data.lyricsSize,
                                    accent: theme.accent,
                                    showLatin: settings.data.lyricsLatin,
                                    showBeats: index == activeIndex
                                )
                                .opacity(settings.data.lyricsHideSung && (activeIndex ?? -1) > index ? 0.22 : 1)
                            }
                        }
                        .id(index)
                        .onTapGesture {
                            if let start = line.start {
                                onSeek(start)
                                autoScroll = true
                            }
                        }
                    }
                    Color.clear.frame(height: 140)
                }
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: activeIndex) { newValue in
                guard autoScroll, let index = newValue, lyrics.isTimed else { return }
                withAnimation(settings.data.reduceMotion ? nil : .easeInOut(duration: 0.35)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
    }

    private func footerBar(_ lyrics: Lyrics) -> some View {
        let hasBeats = lyrics.lines.contains { !$0.beats.isEmpty }
        return HStack(spacing: 10) {
            Label(lyrics.source.label, systemImage: "text.quote")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            if hasBeats {
                Text("word-timed")
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(theme.accent.opacity(0.22), in: Capsule())
                    .foregroundStyle(theme.accent)
            }
            Spacer()
            Button("−0.5s") {
                settings.data.lyricsShiftMs = max(-10000, settings.data.lyricsShiftMs - 500)
            }
            Text(settings.data.lyricsShiftMs == 0 ? "in time" : String(format: "%+.1fs", Double(settings.data.lyricsShiftMs) / 1000.0))
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
            Button("+0.5s") {
                settings.data.lyricsShiftMs = min(10000, settings.data.lyricsShiftMs + 500)
            }
            Button {
                engine.refreshLyrics()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
    }
}
