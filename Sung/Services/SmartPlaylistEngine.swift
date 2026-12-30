import Foundation

/// Evaluates a smart playlist the way upstream `sung-state` evaluates `Rules`.
@MainActor
enum SmartPlaylistEngine {
    static func tracks(matching rules: SmartRules, library: LibraryStore) -> [Track] {
        let now = Date()
        let all = library.tracks
        let filtered = all.filter { track in
            matches(rules, track: track, library: library, now: now)
        }
        let sorted = sort(filtered, rules: rules, library: library)
        if let most = rules.most, most > 0, sorted.count > most {
            return Array(sorted.prefix(most))
        }
        return sorted
    }

    // MARK: - Matching

    private static func containsWords(_ haystack: String, _ needle: String) -> Bool {
        let words = needle.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return true }
        let lowered = haystack.lowercased()
        return words.allSatisfy { lowered.contains($0) }
    }

    static func matches(_ rules: SmartRules, track: Track, library: LibraryStore, now: Date) -> Bool {
        let plays = library.playCount(for: track.id)
        let last = library.lastPlayed(for: track.id)
        let starCount = library.stars[track.id] ?? 0

        var checks: [Bool] = []
        var active = 0

        if !rules.title.isEmpty {
            active += 1
            checks.append(containsWords(track.title, rules.title))
        }
        if !rules.artist.isEmpty {
            active += 1
            checks.append(containsWords(track.artists.map { $0.name }.joined(separator: " "), rules.artist))
        }
        if !rules.album.isEmpty {
            active += 1
            checks.append(containsWords(track.albumTitle ?? "", rules.album))
        }
        if let source = rules.source {
            active += 1
            checks.append(track.source == source)
        }
        if let fromYear = rules.fromYear {
            active += 1
            checks.append(track.year != nil && track.year! >= fromYear)
        }
        if let toYear = rules.toYear {
            if rules.fromYear == nil || toYear >= (rules.fromYear ?? toYear) {
                active += 1
                checks.append(track.year != nil && track.year! <= toYear)
            }
        }
        if let shortest = rules.shortest {
            active += 1
            checks.append(track.duration != nil && track.duration! >= Double(shortest))
        }
        if let longest = rules.longest {
            if rules.shortest == nil || longest >= (rules.shortest ?? longest) {
                active += 1
                checks.append(track.duration != nil && track.duration! <= Double(longest))
            }
        }
        if rules.liked {
            active += 1
            checks.append(library.likedIDs.contains(track.id))
        }
        if rules.neverHeard {
            active += 1
            checks.append(last == nil)
        }
        if let days = rules.unheardDays {
            active += 1
            if let last = last {
                let elapsed = now.timeIntervalSince(last) / 86400.0
                checks.append(elapsed >= Double(days))
            } else {
                checks.append(true)
            }
        }
        if !rules.genre.isEmpty {
            active += 1
            checks.append(containsWords(track.genre ?? "", rules.genre))
        }
        if let addedDays = rules.addedDays {
            active += 1
            let elapsed = now.timeIntervalSince(track.addedAt) / 86400.0
            checks.append(elapsed <= Double(addedDays))
        }
        if let least = rules.playsLeast {
            active += 1
            checks.append(plays >= least)
        }
        if let most = rules.playsMost {
            if rules.playsLeast == nil || most >= (rules.playsLeast ?? most) {
                active += 1
                checks.append(plays <= most)
            }
        }
        if let stars = rules.stars {
            active += 1
            checks.append(starCount >= stars)
        }

        if active == 0 { return true }
        if rules.anyMatch {
            return checks.contains(true)
        }
        return checks.allSatisfy { $0 }
    }

    // MARK: - Ordering

    private static func sort(_ tracks: [Track], rules: SmartRules, library: LibraryStore) -> [Track] {
        switch rules.order {
        case .title:
            return tracks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .added:
            return tracks.sorted { $0.addedAt > $1.addedAt }
        case .mostPlayed:
            return tracks.sorted {
                let a = library.playCount(for: $0.id)
                let b = library.playCount(for: $1.id)
                if a != b { return a > b }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .lastHeard:
            return tracks.sorted {
                let a = library.lastPlayed(for: $0.id) ?? .distantPast
                let b = library.lastPlayed(for: $1.id) ?? .distantPast
                if a != b { return a > b }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .longestUnheard:
            return tracks.sorted {
                let a = library.lastPlayed(for: $0.id) ?? .distantPast
                let b = library.lastPlayed(for: $1.id) ?? .distantPast
                if a != b { return a < b }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .stars:
            return tracks.sorted {
                let a = library.stars[$0.id] ?? 0
                let b = library.stars[$1.id] ?? 0
                if a != b { return a > b }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .newest:
            return tracks.sorted {
                let a = $0.year ?? Int.min
                let b = $1.year ?? Int.min
                if a != b { return a > b }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        case .chance:
            let day = Int(Date().timeIntervalSince1970 / 86400)
            return seededShuffle(tracks, seed: UInt64(bitPattern: Int64(day)))
        }
    }

    /// A shuffle that is the same all day and another way the next day (upstream "Mixed,
    /// and another way each day").
    private static func seededShuffle(_ items: [Track], seed: UInt64) -> [Track] {
        var state = seed &* 6364136223846793005 &+ 1442695040888963407
        func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
        var result = items
        if result.count < 2 { return result }
        var i = result.count - 1
        while i > 0 {
            let j = Int(next() % UInt64(i + 1))
            result.swapAt(i, j)
            i -= 1
        }
        return result
    }
}
