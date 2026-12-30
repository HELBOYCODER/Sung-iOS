# Sung-iOS v1.1.0 — native iOS port of Sung (unsigned IPA)

Aligned with upstream **Sung v1.1.0** (`yappologistic/Sung`, 28 December 2026), MIT License.

## Highlights

- **Native SwiftUI + AVFoundation + MediaPlayer** iPhone app (iOS 16+), built unsigned by GitHub Actions on `macos-latest` and attached here as `Sung-iOS-unsigned.ipa`.
- **Sources**
  - Local files (mp3, m4a, flac, wav, aac) with metadata and embedded cover art, copied into `Documents/Sung/Audio`.
  - Navidrome / Subsonic REST client with salted MD5 token auth: ping, getAlbumList2, getAlbum, search3, getRandomSongs, stream, getCoverArt, getLyricsBySongId.
  - Jellyfin: Users/AuthenticateByName, Items, Audio/{id}/universal, Items/{id}/Images/Primary, Audio/{id}/Lyrics.
  - YouTube Music without an account through the InnerTube API (WEB_REMIX search, player audio/mp4 stream).
  - Cider Connectivity API (remote play/pause/seek/volume, search and library songs).
- **Library**: 1–5 stars, liked songs, "not for me" for songs and artists, smart playlists with the full upstream rule set (words, source, year, length, liked, unheard, added, plays, stars, limit, any/all, eight orders), manual playlists, one-level folders, pins on Home, history & stats.
- **Lyrics**: LRC parser (all time-stamp formats, repeated stamps, `[offset]`, enhanced `<mm:ss.xx>word` word timings), `.lrc` files beside the music, server lyrics, lrclib.net exact + search fallback (±2 s length check), line-by-line and word-by-word highlight, tap-to-seek, shift ±10 s, poster mode, Cyrillic/Greek Latin transliteration.
- **Playback**: background audio, lock screen controls, queue, shuffle, repeat, speed 50%–200% in steps of 5 with keep-pitch, sleep timer, autoplay similar songs, resume recordings of 20 min or more.
- **Stages & look**: Cover, Records (spinning disc), Words, Horizon, Wide stages; Quiet, Drift, blurred Cover and Black backdrops with strength and blur sliders; falling snow / petals / fireflies / leaves / by calendar; accent from the cover, plain, or the eight upstream accents; light / dark / system; glass amount.
- **Storage**: JSON library/settings/servers in Documents, passwords and tokens in the iOS Keychain, no third-party packages.

## Not ported (honest list — see PARITY.md)

Crossfade/gapless blending, even loudness, sound effects (room, singer, crossfeed), audio visualiser, animated covers and song video, Discover/charts/moods/podcasts of YouTube Music, server playlist edits and scrobble reporting, Cider queue sync, Japanese/Korean transliteration, desktop tray/CLI, import from the old C++ Sung 0.12 library.

## Install

Download `Sung-iOS-unsigned.ipa` and sideload it with AltStore, Sideloadly, Feather or TrollStore. It is unsigned and needs your own sideloading method.
