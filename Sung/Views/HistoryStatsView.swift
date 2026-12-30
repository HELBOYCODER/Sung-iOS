import SwiftUI

struct HistoryStatsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var theme: ThemeController
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirm = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    LazyVGrid(columns: columns, spacing: 10) {
                        StatCard(title: "Songs in library", value: "\(library.tracks.count)", systemImage: "music.note")
                        StatCard(title: "Plays recorded", value: "\(library.history.count)", systemImage: "play.circle.fill")
                        StatCard(title: "Time listened", value: Format.longDuration(library.totalListenedSeconds), systemImage: "clock.fill")
                        StatCard(title: "Liked songs", value: "\(library.likedIDs.count)", systemImage: "heart.fill")
                    }

                    if !library.topArtists.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "Top Artists", subtitle: "By plays in your history")
                            ForEach(Array(library.topArtists.prefix(8).enumerated()), id: \.offset) { index, item in
                                HStack(spacing: 10) {
                                    Text("\(index + 1)")
                                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                                        .foregroundStyle(theme.accent)
                                        .frame(width: 20, alignment: .trailing)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name)
                                            .font(.system(size: 14, weight: .semibold))
                                            .lineLimit(1)
                                        Text("\(item.plays) plays · \(Format.longDuration(item.seconds))")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .padding(14)
                        .glassCard()
                    }

                    if !library.topTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "Top Tracks", subtitle: "Tap to play")
                            ForEach(Array(library.topTracks.prefix(8).enumerated()), id: \.offset) { _, item in
                                Button {
                                    if let track = library.track(id: item.id) {
                                        engine.play(track: track)
                                    }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "music.note")
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(theme.accent)
                                            .frame(width: 20)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.title)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(item.artist)
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        Text("\(item.plays)×")
                                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .padding(.vertical, 3)
                            }
                        }
                        .padding(14)
                        .glassCard()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "History", subtitle: "\(library.history.count) plays, newest first")
                        if library.history.isEmpty {
                            EmptyStateView(systemImage: "clock", title: "No history yet", message: "Songs you play are recorded here with when they played and how much you heard.")
                        } else {
                            ForEach(Array(library.history.reversed().prefix(60))) { entry in
                                HStack(spacing: 10) {
                                    Image(systemName: entry.source.symbol)
                                        .font(.system(size: 11))
                                        .foregroundStyle(theme.accent)
                                        .frame(width: 20)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(entry.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .lineLimit(1)
                                        Text("\(entry.artist) · \(Format.day(entry.at))")
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if entry.listened > 0 {
                                        Text(Format.time(entry.listened))
                                            .font(.system(size: 10).monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                            Button(role: .destructive) {
                                showClearConfirm = true
                            } label: {
                                Label("Clear History", systemImage: "trash")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .padding(.top, 6)
                        }
                    }
                    .padding(14)
                    .glassCard()
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .background(
                LinearGradient(colors: [theme.accent.opacity(0.16), Color.clear], startPoint: .top, endPoint: .center)
                    .ignoresSafeArea()
            )
            .navigationTitle("History & Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Clear all play history?", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { library.clearHistory() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Play counts and smart playlist rules about plays start again from zero.")
            }
        }
    }
}
