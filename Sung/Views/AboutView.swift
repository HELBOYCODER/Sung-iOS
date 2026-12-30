import SwiftUI

struct AboutView: View {
    @EnvironmentObject var theme: ThemeController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(LinearGradient(colors: [Color(hex: "#26252d") ?? .black, Color(hex: "#101014") ?? .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 84, height: 84)
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 46, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Sung-iOS")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                        Text("Version 1.1.0 (1)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("A native SwiftUI port of Sung")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 8)

                Text("Sung-iOS is a native iPhone port of Sung (yappologistic/Sung), the music player written in Rust on the Rune toolkit. It keeps Sung's library, sources, lyrics, stages and look in SwiftUI + AVFoundation + MediaPlayer: local files, Navidrome / Subsonic, Jellyfin, YouTube Music without an account, Apple Music through Cider, synchronized lyrics from .lrc files, music servers and lrclib.net, star ratings, \"not for me\", smart playlists, playlist folders, pins, history and stats.")
                    .font(.system(size: 14))
                    .lineSpacing(3)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Credits")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("Sung — © 2026 yappologistic. Licensed under the MIT License. Upstream repository, release v1.1.0 (28 December 2026):")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                    Link(destination: URL(string: "https://github.com/yappologistic/Sung")!) {
                        Label("github.com/yappologistic/Sung", systemImage: "link")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    Text("This port: github.com/HELBOYCODER/Sung-iOS — MIT License. A full feature table lives in PARITY.md in the repository.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(14)
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("MIT License")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("""
                    Copyright (c) 2026 yappologistic

                    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

                    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

                    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
                    """)
                    .font(.system(size: 11).monospaced())
                    .foregroundStyle(.secondary)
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
        .navigationTitle("About & Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}
