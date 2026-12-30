import Foundation
import AVFoundation
import MediaPlayer
import UIKit

enum RepeatMode: String, CaseIterable {
    case off
    case all
    case one

    var next: RepeatMode {
        switch self {
        case .off: return .all
        case .all: return .one
        case .one: return .off
        }
    }

    var symbol: String {
        switch self {
        case .off: return "repeat"
        case .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var label: String {
        switch self {
        case .off: return "Repeat off"
        case .all: return "Repeat all"
        case .one: return "Repeat one"
        }
    }
}

/// Playback: AVPlayer for local files, Navidrome, Jellyfin and YouTube Music; Cider remote
/// for Apple Music. Background audio, lock screen controls, playback speed, sleep timer,
/// history recording and saved long-track positions.
@MainActor
final class AudioEngine: NSObject, ObservableObject {
    @Published var queue: [Track] = []
    @Published var currentIndex: Int? = nil
    @Published var currentTrack: Track? = nil
    @Published var isPlaying: Bool = false
    @Published var isLoading: Bool = false
    @Published var statusMessage: String? = nil
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var repeatMode: RepeatMode = .off
    @Published var shuffleEnabled: Bool = false
    @Published var artwork: UIImage? = nil
    @Published var lyrics: Lyrics? = nil
    @Published var lyricsLoading: Bool = false
    @Published var sleepDeadline: Date? = nil
    @Published var sleepAtSongEnd: Bool = false
    @Published var volume: Double = 1.0
    @Published var isCiderMode: Bool = false

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var timeControlObservation: NSKeyValueObservation?
    private var artworkTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var loadTask: Task<Void, Never>?
    private var sleepTimer: Timer?
    private var ciderPollTimer: Timer?
    private var loadGeneration = 0
    private var pendingListened: Double = 0
    private var wasPlayingBeforeInterruption = false
    private var commandsConfigured = false

    private weak var library: LibraryStore?
    private weak var servers: ServerStore?
    private weak var settings: AppSettings?

    override init() {
        super.init()
        configureAudioSession()
        setupRemoteCommands()
        registerNotifications()
    }

    func configure(library: LibraryStore, servers: ServerStore, settings: AppSettings) {
        if self.library == nil { self.library = library }
        if self.servers == nil { self.servers = servers }
        if self.settings == nil {
            self.settings = settings
            self.volume = settings.data.volume
            self.player?.volume = Float(self.volume)
        }
        setupRemoteCommands()
    }

    // MARK: - Session & remote commands

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // The session will be retried on the next play.
        }
    }

    private func setupRemoteCommands() {
        guard !commandsConfigured else { return }
        commandsConfigured = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            let position = positionEvent.positionTime
            Task { @MainActor [weak self] in self?.seek(to: position) }
            return .success
        }
    }

    private func registerNotifications() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor [weak self] in self?.handleInterruption(note) }
        }
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor [weak self] in self?.handleRouteChange(note) }
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            wasPlayingBeforeInterruption = isPlaying
            if !isCiderMode { player?.pause() }
        } else if type == .ended {
            try? AVAudioSession.sharedInstance().setActive(true)
            if wasPlayingBeforeInterruption {
                let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
                if options.contains(.shouldResume) { resume() }
            }
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable, settings?.data.pauseOnDisconnect == true, !isCiderMode {
            pause()
        }
    }

    // MARK: - Queue control

    func play(track: Track, in list: [Track]? = nil) {
        configureAudioSession()
        library?.ensureTrack(track)
        if let list = list, !list.isEmpty {
            queue = list
            currentIndex = list.firstIndex(where: { $0.id == track.id }) ?? 0
        } else if let existing = queue.firstIndex(where: { $0.id == track.id }) {
            currentIndex = existing
        } else {
            queue.append(track)
            currentIndex = queue.count - 1
        }
        loadCurrent(autoplay: true, record: true)
    }

    func playAll(_ tracks: [Track], startAt index: Int = 0, shuffled: Bool = false) {
        guard !tracks.isEmpty else { return }
        configureAudioSession()
        library?.ensureTracks(tracks)
        let startTrack = tracks[max(0, min(index, tracks.count - 1))]
        var list = tracks
        if shuffled {
            list.shuffle()
            currentIndex = list.firstIndex(where: { $0.id == startTrack.id }) ?? 0
        } else {
            currentIndex = max(0, min(index, list.count - 1))
        }
        queue = list
        loadCurrent(autoplay: true, record: true)
    }

    func jump(to index: Int) {
        guard index >= 0, index < queue.count else { return }
        configureAudioSession()
        currentIndex = index
        loadCurrent(autoplay: true, record: true)
    }

    func enqueue(_ tracks: [Track]) {
        queue.append(contentsOf: tracks)
    }

    func addToQueue(_ track: Track) {
        library?.ensureTrack(track)
        if queue.isEmpty {
            queue = [track]
            currentIndex = 0
        } else {
            queue.append(track)
        }
    }

    func playNext(_ track: Track) {
        library?.ensureTrack(track)
        if queue.isEmpty {
            queue = [track]
            currentIndex = 0
            return
        }
        let insertAt = min(queue.count, (currentIndex ?? -1) + 1)
        queue.insert(track, at: insertAt)
    }

    func removeFromQueue(at offsets: IndexSet) {
        let playingID = currentTrack?.id
        let removedIDs = offsets.compactMap { offset -> String? in
            offset < queue.count ? queue[offset].id : nil
        }
        for offset in offsets.sorted(by: >) where offset < queue.count {
            queue.remove(at: offset)
        }
        if let playingID = playingID, removedIDs.contains(playingID) {
            if queue.isEmpty {
                stop()
            } else {
                currentIndex = min(offsets.min() ?? 0, queue.count - 1)
                loadCurrent(autoplay: isPlaying, record: true)
            }
        } else if let playingID = playingID, let index = queue.firstIndex(where: { $0.id == playingID }) {
            currentIndex = index
        }
    }

    func toggleShuffle() {
        shuffleEnabled.toggle()
        if shuffleEnabled, let current = currentIndex, current < queue.count, queue.count > 2 {
            let playing = queue[current]
            var others = queue.enumerated().filter { $0.offset != current }.map { $0.element }
            others.shuffle()
            queue = [playing] + others
            currentIndex = 0
        }
    }

    func toggleRepeat() {
        repeatMode = repeatMode.next
    }

    func togglePlayPause() {
        if currentTrack == nil {
            if !queue.isEmpty {
                currentIndex = currentIndex ?? 0
                loadCurrent(autoplay: true, record: true)
            }
            return
        }
        if isCiderMode {
            ciderToggle()
            return
        }
        if isPlaying {
            pause()
        } else {
            resume()
        }
    }

    func resume() {
        configureAudioSession()
        if currentTrack == nil {
            if !queue.isEmpty {
                currentIndex = currentIndex ?? 0
                loadCurrent(autoplay: true, record: true)
            }
            return
        }
        if isCiderMode {
            ciderCommand(.play)
            return
        }
        if player?.currentItem == nil {
            loadCurrent(autoplay: true, record: false)
        } else {
            player?.play()
            applyPlaybackRate()
        }
    }

    func pause() {
        if isCiderMode {
            ciderCommand(.pause)
            return
        }
        player?.pause()
        isPlaying = false
        flushListened()
        updateNowPlaying()
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        if auto, repeatMode == .one, let player = player {
            if let track = currentTrack { library?.recordPlay(track) }
            player.seek(to: .zero)
            player.play()
            applyPlaybackRate()
            return
        }
        var nextIndex: Int?
        if shuffleEnabled && queue.count > 1 {
            var candidate = Int.random(in: 0..<queue.count)
            if candidate == (currentIndex ?? 0) { candidate = (candidate + 1) % queue.count }
            nextIndex = candidate
        } else if let current = currentIndex {
            if current + 1 < queue.count { nextIndex = current + 1 }
        } else {
            nextIndex = 0
        }
        if nextIndex == nil {
            if repeatMode == .all {
                nextIndex = 0
            } else if auto, settings?.data.autoplay ?? true {
                if autoplayMore() {
                    nextIndex = min(queue.count - 1, (currentIndex ?? -1) + 1)
                }
            }
        }
        if let index = nextIndex, index >= 0, index < queue.count {
            currentIndex = index
            loadCurrent(autoplay: true, record: true)
        } else {
            finishQueue()
        }
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        guard let current = currentIndex else { return }
        if current > 0 {
            currentIndex = current - 1
            loadCurrent(autoplay: true, record: true)
        } else if repeatMode == .all {
            currentIndex = queue.count - 1
            loadCurrent(autoplay: true, record: true)
        } else {
            seek(to: 0)
        }
    }

    func seek(to seconds: Double) {
        let upper = max(duration, 0)
        let bounded = max(0, min(seconds, upper))
        currentTime = bounded
        if isCiderMode {
            if let client = ciderClient() {
                Task { try? await client.seek(bounded) }
            }
            updateNowPlaying()
            return
        }
        guard let player = player else { return }
        player.seek(to: CMTime(seconds: bounded, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        updateNowPlaying()
    }

    func setVolume(_ value: Double) {
        let clamped = max(0, min(1, value))
        volume = clamped
        player?.volume = Float(clamped)
        settings?.data.volume = clamped
        if isCiderMode, let client = ciderClient() {
            Task { try? await client.setVolume(clamped) }
        }
    }

    func stop() {
        saveProgressBeforeLeaving()
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        teardownPlayerObservers()
        loadGeneration += 1
        loadTask?.cancel()
        lyricsTask?.cancel()
        artworkTask?.cancel()
        ciderPollTimer?.invalidate()
        ciderPollTimer = nil
        if let observer = endObserver { NotificationCenter.default.removeObserver(observer) }
        endObserver = nil
        currentTrack = nil
        currentIndex = nil
        isPlaying = false
        isLoading = false
        isCiderMode = false
        currentTime = 0
        duration = 0
        lyrics = nil
        lyricsLoading = false
        artwork = nil
        statusMessage = nil
        ThemeController.shared.setArtwork(nil)
        updateNowPlaying()
    }

    /// Called when settings speed or pitch-keeping changes.
    func applyPlaybackRate() {
        let rate = settings?.speedRate ?? 1.0
        let keepPitch = settings?.data.keepPitch ?? true
        if let item = player?.currentItem {
            item.audioTimePitchAlgorithm = keepPitch ? .spectral : .varispeed
        }
        if isPlaying, let player = player {
            player.rate = rate
        }
        updateNowPlaying()
    }

    // MARK: - Sleep timer

    func setSleepTimer(minutes: Int?) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepDeadline = nil
        sleepAtSongEnd = false
        guard let minutes = minutes, minutes > 0 else { return }
        sleepDeadline = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause()
                self?.sleepDeadline = nil
                self?.sleepTimer = nil
            }
        }
    }

    func setSleepAtSongEnd(_ on: Bool) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepDeadline = nil
        sleepAtSongEnd = on
    }

    // MARK: - Loading the current track

    private func loadCurrent(autoplay: Bool, record: Bool) {
        guard let index = currentIndex, index >= 0, index < queue.count else {
            stop()
            return
        }
        saveProgressBeforeLeaving()
        loadGeneration += 1
        let generation = loadGeneration
        loadTask?.cancel()
        lyricsTask?.cancel()
        artworkTask?.cancel()
        teardownPlayerObservers()
        player?.pause()
        ciderPollTimer?.invalidate()
        ciderPollTimer = nil

        let track = queue[index]
        currentTrack = track
        library?.ensureTrack(track)
        statusMessage = nil
        isLoading = true
        currentTime = 0
        duration = track.duration ?? 0
        artwork = nil
        lyrics = nil
        lyricsLoading = false
        pendingListened = 0
        isCiderMode = track.source == .appleMusic

        loadArtwork(for: track, generation: generation)
        loadLyrics(for: track, generation: generation)

        if track.source == .appleMusic {
            isLoading = false
            loadCider(track, record: record)
            return
        }

        loadTask = Task { [weak self] in
            guard let self = self else { return }
            do {
                let url = try await self.resolvePlaybackURL(for: track)
                guard !Task.isCancelled, generation == self.loadGeneration else { return }
                self.attachPlayer(track: track, url: url, autoplay: autoplay, record: record, generation: generation)
            } catch is CancellationError {
                return
            } catch {
                guard generation == self.loadGeneration else { return }
                self.isLoading = false
                self.isPlaying = false
                self.statusMessage = error.localizedDescription
                self.updateNowPlaying()
            }
        }
    }

    private func resolvePlaybackURL(for track: Track) async throws -> URL {
        switch track.source {
        case .local:
            guard let url = library?.audioURL(for: track),
                  FileManager.default.fileExists(atPath: url.path) else {
                throw SungError.message("The audio file is missing from the library folder")
            }
            return url
        case .subsonic:
            guard let servers = servers, let config = servers.server(id: track.serverID) else {
                throw SungError.message("The Navidrome server for this song is no longer connected")
            }
            let client = servers.navidromeClient(for: config)
            guard let url = client.streamURL(songID: track.remote) else {
                throw SungError.message("The server address is not valid")
            }
            return url
        case .jellyfin:
            guard let servers = servers, let config = servers.server(id: track.serverID) else {
                throw SungError.message("The Jellyfin server for this song is no longer connected")
            }
            let session = try await servers.jellyfinSession(for: config)
            guard let url = servers.jellyfinClient(for: config).soundURL(itemID: track.remote, token: session.token, userID: session.userID) else {
                throw SungError.message("The Jellyfin server address is not valid")
            }
            return url
        case .youtube:
            return try await YouTubeMusicClient.shared.streamURL(videoID: track.remote)
        case .appleMusic:
            throw SungError.message("Apple Music is played by Cider, not the phone")
        }
    }

    private func attachPlayer(track: Track, url: URL, autoplay: Bool, record: Bool, generation: Int) {
        let activePlayer: AVPlayer
        if let existing = player {
            activePlayer = existing
        } else {
            let created = AVPlayer()
            created.automaticallyWaitsToMinimizeStalling = true
            player = created
            activePlayer = created
        }
        activePlayer.volume = Float(volume)
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = (settings?.data.keepPitch ?? true) ? .spectral : .varispeed
        activePlayer.replaceCurrentItem(with: item)

        statusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            let status = item.status
            let errorText = item.error?.localizedDescription
            let itemDuration = item.duration.seconds
            Task { @MainActor [weak self] in
                guard let self = self, generation == self.loadGeneration else { return }
                if status == .failed {
                    self.isLoading = false
                    self.isPlaying = false
                    self.statusMessage = errorText ?? "Playback failed"
                    self.updateNowPlaying()
                } else if status == .readyToPlay {
                    self.isLoading = false
                    if itemDuration.isFinite, itemDuration > 0, self.duration <= 0 {
                        self.duration = itemDuration
                    }
                    self.updateNowPlaying()
                }
            }
        }
        timeControlObservation = activePlayer.observe(\.timeControlStatus, options: [.new]) { [weak self] observed, _ in
            let playing = observed.timeControlStatus == .playing
            Task { @MainActor [weak self] in
                guard let self = self, generation == self.loadGeneration else { return }
                self.isPlaying = playing
                self.updateNowPlaying()
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleTrackEnded(generation: generation) }
        }
        timeObserver = activePlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor [weak self] in
                guard let self = self, generation == self.loadGeneration, !self.isCiderMode else { return }
                if seconds.isFinite { self.currentTime = max(0, seconds) }
                if let itemDuration = self.player?.currentItem?.duration.seconds, itemDuration.isFinite, itemDuration > 0 {
                    self.duration = itemDuration
                }
                if self.isPlaying {
                    self.pendingListened += 0.25
                    if self.pendingListened >= 15.0 { self.flushListened() }
                }
            }
        }

        if autoplay {
            let resumeEligible = (settings?.data.resumeLong ?? true) && (track.duration ?? 0) >= 1200
            let resume = resumeEligible ? (library?.resumePosition(for: track.id) ?? 0) : 0
            let limit = (track.duration ?? duration)
            if resume > 3, limit <= 0 || resume < limit - 5 {
                activePlayer.seek(to: CMTime(seconds: resume, preferredTimescale: 600))
            }
            activePlayer.play()
            let rate = settings?.speedRate ?? 1.0
            if rate != 1.0 { activePlayer.rate = rate }
            if record { library?.recordPlay(track) }
        }
        updateNowPlaying()
    }

    private func teardownPlayerObservers() {
        if let observer = timeObserver, let player = player {
            player.removeTimeObserver(observer)
        }
        timeObserver = nil
        if let observer = endObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        endObserver = nil
        statusObservation?.invalidate()
        statusObservation = nil
        timeControlObservation?.invalidate()
        timeControlObservation = nil
    }

    private func handleTrackEnded(generation: Int) {
        guard generation == loadGeneration else { return }
        flushListened()
        if sleepAtSongEnd {
            sleepAtSongEnd = false
            player?.pause()
            isPlaying = false
            currentTime = duration
            updateNowPlaying()
            return
        }
        if let track = currentTrack, (track.duration ?? 0) >= 1200 {
            library?.setResumePosition(0, for: track.id)
        }
        next(auto: true)
    }

    private func finishQueue() {
        flushListened()
        player?.pause()
        isPlaying = false
        currentTime = duration
        updateNowPlaying()
    }

    private func autoplayMore() -> Bool {
        guard let library = library, let track = currentTrack else { return false }
        let queued = Set(queue.map { $0.id })
        let more = library.similarTracks(to: track, excluding: queued, limit: 8)
        guard !more.isEmpty else { return false }
        queue.append(contentsOf: more)
        return true
    }

    private func saveProgressBeforeLeaving() {
        guard let track = currentTrack, !isCiderMode else { return }
        flushListened()
        if (track.duration ?? 0) >= 1200, settings?.data.resumeLong == true {
            if currentTime > 5, currentTime < duration - 10 {
                library?.setResumePosition(currentTime, for: track.id)
            } else {
                library?.setResumePosition(0, for: track.id)
            }
        }
    }

    private func flushListened() {
        guard pendingListened >= 1.0, let track = currentTrack else {
            pendingListened = 0
            return
        }
        library?.addListened(pendingListened, to: track.id)
        pendingListened = 0
    }

    // MARK: - Artwork, lyrics & Now Playing

    private func loadArtwork(for track: Track, generation: Int) {
        if let cachedImage = ArtworkLoader.shared.cached(for: track) {
            artwork = cachedImage
            ThemeController.shared.setArtwork(cachedImage)
            updateNowPlaying()
            return
        }
        artworkTask = Task { [weak self] in
            guard let self = self, let library = self.library, let servers = self.servers else { return }
            let image = await ArtworkLoader.shared.image(for: track, library: library, servers: servers)
            guard !Task.isCancelled, generation == self.loadGeneration else { return }
            self.artwork = image
            ThemeController.shared.setArtwork(image)
            self.updateNowPlaying()
        }
    }

    private func loadLyrics(for track: Track, generation: Int, force: Bool = false) {
        if !force, let hit = LyricsService.shared.cached(for: track) {
            lyrics = hit
            lyricsLoading = false
            return
        }
        lyricsLoading = true
        lyricsTask = Task { [weak self] in
            guard let self = self, let library = self.library, let servers = self.servers, let settings = self.settings else { return }
            let result = await LyricsService.shared.load(for: track, library: library, servers: servers, settings: settings, force: force)
            guard !Task.isCancelled, generation == self.loadGeneration else { return }
            self.lyrics = result
            self.lyricsLoading = false
        }
    }

    func refreshLyrics() {
        guard let track = currentTrack else { return }
        loadLyrics(for: track, generation: loadGeneration, force: true)
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        let rate = isPlaying ? Double(settings?.speedRate ?? 1.0) : 0.0
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artistLine,
            MPMediaItemPropertyAlbumTitle: track.albumLine,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: rate
        ]
        if let image = artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    // MARK: - Cider (Apple Music on a computer)

    private func ciderClient() -> CiderClient? {
        guard let servers = servers, let config = servers.firstCider() else { return nil }
        return servers.ciderClient(for: config)
    }

    private enum CiderCommand {
        case play
        case pause
    }

    private func ciderCommand(_ command: CiderCommand) {
        guard let client = ciderClient() else {
            statusMessage = "Add a Cider server under Servers to control Apple Music"
            return
        }
        let wantPlay = command == .play
        Task { [weak self] in
            guard let self = self else { return }
            do {
                if wantPlay { try await client.play() } else { try await client.pause() }
                self.isPlaying = wantPlay
                self.updateNowPlaying()
            } catch {
                self.statusMessage = error.localizedDescription
            }
        }
    }

    private func ciderToggle() {
        if isPlaying {
            ciderCommand(.pause)
        } else {
            ciderCommand(.play)
        }
    }

    private func loadCider(_ track: Track, record: Bool) {
        guard let client = ciderClient() else {
            statusMessage = "Add a Cider server under Servers to play Apple Music tracks"
            isPlaying = false
            updateNowPlaying()
            return
        }
        if record { library?.recordPlay(track) }
        Task { [weak self] in
            guard let self = self else { return }
            do {
                try await client.playItem(id: track.remote)
                self.isPlaying = true
                self.updateNowPlaying()
            } catch {
                self.statusMessage = error.localizedDescription
                self.isPlaying = false
            }
        }
        ciderPollTimer?.invalidate()
        ciderPollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in await self?.pollCider() }
        }
    }

    private func pollCider() async {
        guard isCiderMode, let client = ciderClient(), currentTrack != nil else { return }
        guard let now = try? await client.nowPlaying() else { return }
        isPlaying = now.isPlaying
        if let position = now.position, position.isFinite { currentTime = max(0, position) }
        if let length = now.duration, length.isFinite, length > 0 { duration = length }
        updateNowPlaying()
    }
}
