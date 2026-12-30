import SwiftUI

struct QueueView: View {
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if engine.queue.isEmpty {
                    EmptyStateView(systemImage: "list.bullet", title: "The queue is empty", message: "Play a song, album or playlist and its songs line up here.")
                } else {
                    List {
                        if let current = engine.currentIndex, current < engine.queue.count {
                            Section("Now Playing") {
                                queueRow(index: current, track: engine.queue[current])
                            }
                        }
                        Section("Up Next") {
                            ForEach(upcomingIndices, id: \.self) { index in
                                queueRow(index: index, track: engine.queue[index])
                            }
                            .onDelete { offsets in
                                let indices = offsets.map { upcomingIndices[$0] }
                                engine.removeFromQueue(at: IndexSet(indices))
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if !engine.queue.isEmpty {
                        Text("\(engine.queue.count) songs")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var upcomingIndices: [Int] {
        guard !engine.queue.isEmpty else { return [] }
        let start = (engine.currentIndex ?? -1) + 1
        if start >= engine.queue.count { return [] }
        return Array(start..<engine.queue.count)
    }

    private func queueRow(index: Int, track: Track) -> some View {
        Button {
            engine.jump(to: index)
        } label: {
            HStack(spacing: 10) {
                ArtworkView(track: track, size: 40, corner: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title)
                        .font(.system(size: 14, weight: engine.currentIndex == index ? .bold : .semibold))
                        .foregroundStyle(engine.currentIndex == index ? theme.accent : Color.primary)
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if engine.currentIndex == index {
                    Image(systemName: engine.isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.accent)
                }
                Text(track.durationText)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                engine.playNext(track)
            } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button {
                library.toggleLike(track.id)
            } label: {
                Label(library.isLiked(track.id) ? "Unlike" : "Like", systemImage: library.isLiked(track.id) ? "heart.slash" : "heart")
            }
        }
    }
}

// MARK: - Floating mini player

struct MiniPlayerView: View {
    var onExpand: () -> Void

    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController

    private var progress: CGFloat {
        guard engine.duration > 0 else { return 0 }
        return CGFloat(max(0, min(1, engine.currentTime / engine.duration)))
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.10))
                    Rectangle().fill(theme.accent).frame(width: geo.size.width * progress)
                }
            }
            .frame(height: 2)

            HStack(spacing: 10) {
                ArtworkView(track: engine.currentTrack, size: 40, corner: 8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(engine.currentTrack?.title ?? "Nothing playing")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(engine.statusMessage ?? (engine.currentTrack?.artistLine ?? ""))
                        .font(.system(size: 12))
                        .foregroundStyle(engine.statusMessage == nil ? Color.secondary : Color.orange)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button {
                    engine.togglePlayPause()
                } label: {
                    if engine.isLoading {
                        ProgressView()
                            .frame(width: 34, height: 34)
                    } else {
                        Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(theme.accent)
                            .frame(width: 34, height: 34)
                    }
                }
                .buttonStyle(.plain)
                Button {
                    engine.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .contentShape(Rectangle())
        .onTapGesture { onExpand() }
    }
}
