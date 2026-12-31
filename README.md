# Sung-iOS

**A native iPhone port of [Sung](https://github.com/yappologistic/Sung) — music from your files, your servers and YouTube Music, with synchronized lyrics, star ratings, smart playlists and stages.**

> **Unofficial.** Sung-iOS is an independent, unofficial port, not affiliated with or endorsed by the original Sung project. Questions, issues and requests about this app belong in this repository — not in the upstream project.

| | |
|---|---|
| **App version** | **1.1.0** (build 1) — aligned with upstream Sung `v1.1.0` (workspace `Cargo.toml` version `1.1.0`, tag `v1.1.0`, 28 December 2026, commit `013f17da`) |
| **Minimum iOS** | 16.0 (iPhone) |
| **Language** | Swift 5 · SwiftUI · AVFoundation · MediaPlayer · CryptoKit |
| **License** | MIT — Copyright (c) 2026 yappologistic (upstream), port © 2026 HELBOYCODER |
| **Build** | GitHub Actions `macos-latest` → `Sung-iOS-unsigned.ipa` (Release `v1.1.0`) |

> **Credit.** Sung is written in Rust on the Rune toolkit by [yappologistic](https://github.com/yappologistic/Sung) and licensed under the MIT License. `Sung-iOS` is an independent SwiftUI re-implementation that carries Sung's model, sources, lyrics engine, smart playlists, stages and look to iOS. The original `LICENSE` is kept verbatim; see [CREDITS.md](CREDITS.md) and the detailed [PARITY.md](PARITY.md) table.

---

## Features (what is really in the app)

### Support
- **Local files** — import `.mp3`, `.m4a`, `.flac`, `.wav`, `.aac` (also aiff, caf) with the Files picker; metadata (title, artist, album, genre, year, duration, cover art) is read with `AVAsset` and copied into `Documents/Sung/Audio`. Files are visible in the Files app.
- **Navidrome / Subsonic** — real REST client with salted MD5 token auth (`u`, `t`, `s`, `v=1.16.1`, `c=Sung`, `f=json`): `ping`, `getAlbumList2`, `getAlbum`, `search3`, `getRandomSongs`, `stream`, `getCoverArt`, `getLyricsBySongId`.
- **Jellyfin** — `Users/AuthenticateByName`, `Items` (albums and songs), `Audio/{id}/universal`, `Items/{id}/Images/Primary`, `Audio/{id}/Lyrics`, with the `MediaBrowser` header and an AccessToken kept in the Keychain.
- **YouTube Music (no account)** — the site's own InnerTube API: WEB_REMIX `search` with the Song filter, `player` lookup returning a plain `audio/mp4` adaptive stream for `AVPlayer`. No helper binary; when YouTube wants a po-token or signed `n` parameter the app says so honestly.
- **Cider (Apple Music on your computer)** — Cider's Connectivity API (`/api/v1/playback/active`, `now-playing`, `is-playing`, `play-item`, `play`, `pause`, `seek`, `volume`, `/api/v1/amapi/run-v3` for storefront, search and library songs). Cider plays the music on its own machine; the iPhone is the remote and catalogue.

### Listening
- `AVPlayer` playback with `AVAudioSession.playback` category, background audio (`UIBackgroundModes: audio`), lock-screen controls and Now Playing info via `MPRemoteCommandCenter` / `MPNowPlayingInfoCenter`.
- Play / pause, seek, next / previous, queue view with jump and remove, shuffle, repeat off / all / one.
- **Speed 50%–200% in steps of 5** with *keep pitch* (`.spectral` vs `.varispeed`) — Sung's slowed and sped-up songs.
- Sleep timer (15 / 30 / 60 minutes or end of this song), volume, **autoplay similar songs** when the queue ends (skips "not for me"), **resume long recordings** (20 min+) at the saved position.

### Library
- **1–5 stars** on every song, **liked songs**, **"not for me"** for a song or an artist (left out of autoplay).
- **Smart playlists** evaluated live with the upstream rule set: words in title / artist / album / genre, source, year range, length range, liked only, never heard, unheard for N days, added in last N days, plays ≥ / ≤, stars, limit, match all or any, eight orders (title, added, most played, recently played, longest unheard, stars, newest, shuffled daily).
- **Manual playlists**, **folders** (one level deep, like upstream), **pins** on Home.
- **History & stats**: plays recorded with time and seconds listened, top artists, top tracks, summary cards, clear history.
- **Search** across the saved library, YouTube Music and every connected server (Navidrome, Jellyfin, Cider).

### Lyrics
- **LRC parser** ported from `sung-lyrics/src/lrc.rs`: `[mm:ss]`, `[mm:ss.x]`, `[mm:ss.xx]`, `[mm:ss.xxx]`, `[mm:ss:xx]`, repeated stamps, `[offset:±ms]`, plain text and tags.
- **Word-timed enhanced LRC** (`<00:12.34>word`) highlighted word by word, line-timed lyrics highlighted line by line, tap a line to seek.
- Sources: local `.lrc` (beside the music or imported), OpenSubsonic `getLyricsBySongId`, Jellyfin `Audio/{id}/Lyrics`, then **lrclib.net** `/api/get` with a ±2 s length check and `/api/search` fallback (timed results first, closest length next).
- Lyrics shift ±10 s, size, dim sung lines, poster mode, Latin transliteration under Cyrillic and Greek lines.

### Look
- **Stages** of the playing page: **Cover**, **Records** (spinning disc), **Words** (lyrics), **Horizon**, **Wide**.
- **Backdrops**: Quiet, Drift (wandering cover-coloured fields), blurred Cover, Black — with adjustable strength and blur.
- **Falling season**: snow, petals, fireflies, leaves, or by the calendar.
- **Accent from the cover** (colour extracted from the artwork), plain, or one of the eight accents from `sung-theme/src/accents.rs`; light / dark / system; glass amount 0–100.
- Floating mini-player capsule above the tab bar, tabs: **Home**, **Search**, **Playlists**, **Servers**.

---

## Install the unsigned IPA

The GitHub Actions workflow builds `Sung-iOS-unsigned.ipa` and attaches it to Release **`v1.1.0`**.

1. Download `Sung-iOS-unsigned.ipa` from the latest Release.
2. Install it with a sideloading tool (AltStore, Sideloadly, Feather, or TrollStore on supported iOS versions). The `.ipa` is not signed with an Apple certificate.
3. On first launch, import audio from Files or add a server under **Servers**.

> The app uses `NSAllowsArbitraryLoads` so self-hosted servers over HTTP on a local network work. Keep your servers on trusted networks.

## Build locally

Requirements: macOS with Xcode 16+, [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen
xcodegen generate
xcodebuild \
  -project Sung.xcodeproj -scheme Sung -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" build
```

The workflow in `.github/workflows/build-ipa.yml` does exactly this on `macos-latest`, packages `Payload/Sung.app` into `Sung-iOS-unsigned.ipa`, uploads the artifact and creates/updates Release `v1.1.0`.

## Project layout

```
Sung-iOS/
├── project.yml                  XcodeGen definition (target Sung, iOS 16, MARKETING_VERSION 1.1.0)
├── Sung/
│   ├── App/SungApp.swift
│   ├── Models/                  Track, Playlist, Folder, SmartRules, Lyrics, ServerConfig, persistence
│   ├── Services/                AudioEngine, LibraryStore, ServerStore, AppSettings, ThemeController,
│   │                            LRC, LyricsService, Transliterate, SmartPlaylistEngine,
│   │                            NavidromeClient, JellyfinClient, YouTubeMusicClient, CiderClient,
│   │                            ArtworkLoader, KeychainStore
│   ├── Views/                   RootView, HomeView, SearchView, PlaylistsView, ServersView,
│   │                            NowPlayingView (stages, backdrop, season, lyrics), QueueView, MiniPlayerView,
│   │                            HistoryStatsView, SettingsView, AboutView, Components
│   └── Resources/Assets.xcassets (AppIcon 1024, AccentColor)
├── LICENSE                      MIT — original Sung licence, verbatim
├── CREDITS.md                   attribution
├── PARITY.md                    upstream crate ↔ Sung-iOS feature table
└── .github/workflows/build-ipa.yml
```

## Where the app keeps its files

| What | Where |
|---|---|
| Library, playlists, folders, likes, stars, history, pins | `Documents/Sung/library.json` |
| Settings | `Documents/Sung/settings.json` |
| Servers (non-secret fields) | `Documents/Sung/servers.json` |
| Server passwords, tokens, user ids | iOS Keychain (`ir.helboycoder.sung.credentials`) |
| Imported audio / cover art / LRC files | `Documents/Sung/Audio`, `.../Artwork`, `.../Lyrics` |
| Lyrics cache | `Documents/Sung/LyricsCache` |

## License

MIT. The upstream licence is kept unchanged in [LICENSE](LICENSE) (Copyright (c) 2026 yappologistic). See [CREDITS.md](CREDITS.md).
