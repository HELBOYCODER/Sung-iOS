# Credits & Attribution

## Sung (upstream)

**Sung-iOS** is a native iOS port inspired by and built upon the design, data model and behaviour of **Sung**:

- Repository: <https://github.com/yappologistic/Sung>
- Author: **yappologistic**
- Version: **1.1.0** (workspace version in `Cargo.toml`; release tag `v1.1.0`, 28 December 2026, commit `013f17da4527961d9d29d23652321b18afda3e11`)
- License: **MIT License, Copyright (c) 2026 yappologistic** — the original licence text is kept verbatim in [`LICENSE`](LICENSE).

Upstream Sung is written in Rust on the Rune toolkit (Vulkan / Wayland, with Windows and macOS builds) and offers YouTube Music without an account, local files, Navidrome / Subsonic, Jellyfin, Apple Music through Cider and synchronized lyrics. Sung-iOS re-implements that work in SwiftUI + AVFoundation + MediaPlayer for iOS 16 and above.

### Parts ported from upstream (see [PARITY.md](PARITY.md) for the full table)

- Track identity rules (bare video id for YouTube, `local_`, `sub_`, `jf_`, `am_` prefixes) and the rule that an unknown length is `nil`, never zero — `crates/sung-model/src/track.rs`
- Playlist folders (one level deep, `FolderEdit` semantics) — `crates/sung-model/src/folders.rs`
- Smart playlist rules and orders, "not for me" taste model, 1–5 stars — `crates/sung-model/src/smart.rs`, `taste.rs`
- Lyrics model (`Lyrics`, `LyricLine`, `Beat`, `LyricsSource`, shift) and the LRC parser including enhanced word timings and `[offset:]` — `crates/sung-model/src/lyrics.rs`, `crates/sung-lyrics/src/lrc.rs`
- lrclib.net lookup (exact `/api/get` with ±2 s tolerance, then `/api/search` with bare title and main artist) — `crates/sung-lyrics/src/lrclib.rs`
- Latin transliteration by rule (Cyrillic, Greek) — `crates/sung-lyrics/src/latin.rs` (Japanese kana and Korean are not ported)
- Stage / backdrop / season choices names and defaults — `crates/sung-model/src/stage.rs`, `crates/sung-model/src/settings.rs`
- The eight accent colours and the "covers bring the colour" rule — `crates/sung-theme/src/accents.rs`, `theme.rs`
- Subsonic token authentication and endpoints — `crates/sung-server/src/subsonic.rs`
- Jellyfin authentication header and endpoints — `crates/sung-server/src/jellyfin.rs`
- Cider Connectivity API calls — `crates/sung-cider/src/connection.rs`, `remote.rs`
- YouTube Music InnerTube WEB_REMIX search filter and player lookup shape — `crates/sung-catalog/src/site.rs`, `answers.rs`, `player.rs`
- App icon: a new 1024 px render inspired by the upstream play-cookie icon (`packaging/io.github.yappologistic.sung-next.svg`, MIT).

## Third-party services (no affiliation)

- **lrclib.net** — free lyrics collection, <https://lrclib.net> — used only when the user enables online lyrics.
- **YouTube Music** — InnerTube JSON API, used without an account; YouTube is a trademark of Google LLC.
- **Jellyfin** — open-source media server; Jellyfin is a registered trademark of the Jellyfin project.
- **Navidrome / Subsonic** — open-source music servers.
- **Cider** — Apple Music client; Apple Music is a trademark of Apple Inc. Cider playback happens in Cider on another computer.

## Apple frameworks

SwiftUI, AVFoundation, MediaPlayer, UIKit, CryptoKit, Security. No third-party Swift packages are used.
