import Foundation

/// A word or syllable of a line that has a time of its own (upstream `Beat`).
/// `endChar` is the number of characters from the start of the line that are sung by then.
struct LyricBeat: Codable, Hashable {
    var start: Double
    var endChar: Int
}

/// One line. Lines are sorted by start; a line ends where the next begins at the latest.
struct LyricLine: Codable, Hashable, Identifiable {
    var index: Int
    var start: Double?
    var end: Double?
    var text: String
    var beats: [LyricBeat]
    /// Latin transliteration for Cyrillic/Greek lines, when the person asks for it.
    var latin: String?

    var id: Int { index }

    /// How many beats have been sung at `at`.
    func beatsAt(_ at: Double) -> Int {
        beats.filter { $0.start <= at }.count
    }

    /// The part of the line that `count` beats have.
    func sungCount(at at: Double) -> Int {
        let count = beatsAt(at)
        if count >= beats.count { return text.count }
        if count == 0 { return 0 }
        return min(beats[count - 1].endChar, text.count)
    }
}

/// Who the words come from (upstream `LyricsSource`).
enum LyricsSource: String, Codable {
    case none
    case chosen
    case file
    case server
    case youtube
    case lrclib

    var label: String {
        switch self {
        case .none: return "No lyrics"
        case .chosen: return "Chosen"
        case .file: return "LRC file"
        case .server: return "Music server"
        case .youtube: return "YouTube Music"
        case .lrclib: return "lrclib.net"
        }
    }
}

/// The words of one song. Either every line has a start or none has (upstream `Lyrics`).
struct Lyrics: Codable, Hashable {
    var lines: [LyricLine]
    var source: LyricsSource
    var shiftMs: Int

    var isTimed: Bool {
        lines.contains { $0.start != nil }
    }

    var plainText: String {
        lines.map { $0.text }.joined(separator: "\n")
    }

    /// The line being sung at `at`: the last one that has started.
    func lineIndex(at at: Double) -> Int? {
        var found: Int? = nil
        for (i, line) in lines.enumerated() {
            if let start = line.start, start <= at { found = i } else if line.start == nil { continue }
        }
        return found
    }

    /// Moves timed lines later by `ms`, or sooner when negative (upstream `shift`).
    func shifted(by ms: Int) -> Lyrics {
        var copy = self
        copy.shiftMs = ms
        let delta = Double(ms) / 1000.0
        copy.lines = lines.map { line in
            var l = line
            if let s = l.start { l.start = max(0, s + delta) }
            if let e = l.end { l.end = max(0, e + delta) }
            l.beats = l.beats.map { LyricBeat(start: max(0, $0.start + delta), endChar: $0.endChar) }
            return l
        }
        return copy
    }
}
