import Foundation

/// LRC parser, ported from upstream `sung-lyrics/src/lrc.rs`.
///
/// Handles:
/// - `[mm:ss]`, `[mm:ss.x]`, `[mm:ss.xx]`, `[mm:ss.xxx]`, also `[mm:ss:xx]`
/// - several time stamps on one line (a chorus written once)
/// - `[offset:+250]` (a positive offset makes the words come sooner)
/// - word-timed "enhanced" LRC: `<00:12.34>word`
/// - plain text with no time stamps and tags such as `[ar:Name]`
enum LRC {
    static let mostLines = 4000
    static let mostBytes = 256 * 1024
    static let mostText = 4 * mostBytes
    static let longestStamp = 16
    static let lastLine = 5.0

    private struct Timed {
        var start: Int
        var words: String
        var beats: [(Int, Int)] // (ms, end character count)
    }

    /// Reads lyrics. Text with time stamps gives timed lines, sorted, and leaves out lines
    /// without one. Text without any gives plain lines. Empty when there are no words at all.
    static func parse(_ text: String, length: Double?) -> [LyricLine] {
        if text.utf8.count > mostBytes { return [] }
        var body = text
        if body.hasPrefix("\u{FEFF}") { body.removeFirst() }
        let rawLines = body.components(separatedBy: .newlines)
        let offset = rawLines.compactMap { offsetValue($0) }.first ?? 0
        var timed: [Timed] = []
        var size = 0
        for raw in rawLines {
            let (starts, words) = stamps(raw)
            let first = starts.first ?? 0
            let (clean, beats) = wordStamps(words, start: first)
            size += starts.count * clean.count
            if timed.count + starts.count > mostLines || size > mostText { return [] }
            for start in starts {
                let shiftedStart = max(start - offset, 0)
                let shiftedBeats: [(Int, Int)] = beats.map { beat in
                    (max(beat.0 + (start - first) - offset, 0), beat.1)
                }
                timed.append(Timed(start: shiftedStart, words: clean, beats: shiftedBeats))
            }
        }
        if timed.isEmpty { return plain(rawLines) }
        if timed.allSatisfy({ $0.words.isEmpty }) { return [] }
        timed.sort { $0.start < $1.start }
        // Two texts at one time are one line, such as the words and their translation.
        var merged: [Timed] = []
        for line in timed {
            if let last = merged.last, last.start == line.start {
                if !line.words.isEmpty {
                    if !merged[merged.count - 1].words.isEmpty {
                        merged[merged.count - 1].words += "\n" + line.words
                    } else {
                        merged[merged.count - 1] = line
                    }
                }
            } else {
                merged.append(line)
            }
        }
        let startsSec: [Double] = merged.map { Double($0.start) / 1000.0 }
        var result: [LyricLine] = []
        for (i, line) in merged.enumerated() {
            let start = startsSec[i]
            let end: Double
            if i + 1 < startsSec.count {
                end = startsSec[i + 1]
            } else {
                let least = start + lastLine
                end = max(length ?? least, least)
            }
            let beats = line.beats.map { LyricBeat(start: Double($0.0) / 1000.0, endChar: $0.1) }
            result.append(LyricLine(index: i, start: start, end: end, text: line.words, beats: beats, latin: nil))
        }
        return result
    }

    // MARK: - Plain

    private static func plain(_ rawLines: [String]) -> [LyricLine] {
        var lines: [String] = rawLines.map { $0.trimmingCharacters(in: .whitespaces) }
        lines = lines.filter { !isTag($0) }
        while let first = lines.first, first.isEmpty { lines.removeFirst() }
        if lines.count > mostLines { lines = Array(lines.prefix(mostLines)) }
        while let last = lines.last, last.isEmpty { lines.removeLast() }
        return lines.enumerated().map { i, text in
            LyricLine(index: i, start: nil, end: nil, text: text, beats: [], latin: nil)
        }
    }

    /// `[key:value]` with a short lower-case key. `[Chorus]` is words.
    private static func isTag(_ line: String) -> Bool {
        guard line.hasPrefix("["), line.hasSuffix("]") else { return false }
        let inside = String(line.dropFirst().dropLast())
        guard let colon = inside.firstIndex(of: ":") else { return false }
        let key = String(inside[..<colon])
        if key.isEmpty || key.count > 6 { return false }
        return key.allSatisfy { ($0.isASCII && $0.isLowercase) || $0 == "#" }
    }

    /// The value of an `[offset:+250]` line in milliseconds.
    private static func offsetValue(_ line: String) -> Int? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return nil }
        let inside = String(trimmed.dropFirst().dropLast())
        guard let colon = inside.firstIndex(of: ":") else { return nil }
        let key = inside[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        guard key == "offset" else { return nil }
        let value = inside[inside.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return Int(value)
    }

    // MARK: - Time stamps

    /// The time stamps a line begins with, in milliseconds, and the words after them.
    private static func stamps(_ line: String) -> ([Int], String) {
        var rest = line.trimmingCharacters(in: .whitespaces)
        var starts: [Int] = []
        while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
            let inside = String(rest[rest.index(after: rest.startIndex)..<close])
            guard let value = stamp(inside) else { break }
            starts.append(value)
            rest = String(rest[rest.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }
        return (starts, rest)
    }

    /// `mm:ss`, `mm:ss.x`, `mm:ss.xx` or `mm:ss.xxx`, also with a colon before the fraction.
    static func stamp(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let colon = trimmed.firstIndex(of: ":") else { return nil }
        let minutesPart = String(trimmed[..<colon])
        let rest = String(trimmed[trimmed.index(after: colon)...])
        var secondsPart = rest
        var fractionPart = ""
        if let sep = rest.firstIndex(where: { $0 == "." || $0 == ":" }) {
            secondsPart = String(rest[..<sep])
            fractionPart = String(rest[rest.index(after: sep)...])
        }
        guard let seconds = digits(secondsPart, most: 2), seconds < 60 else { return nil }
        let fraction: Int
        switch fractionPart.count {
        case 0:
            fraction = 0
        case 1:
            guard let f = digits(fractionPart, most: 1) else { return nil }
            fraction = f * 100
        case 2:
            guard let f = digits(fractionPart, most: 2) else { return nil }
            fraction = f * 10
        case 3:
            guard let f = digits(fractionPart, most: 3) else { return nil }
            fraction = f
        default:
            return nil
        }
        guard let minutes = digits(minutesPart, most: 3) else { return nil }
        return (minutes * 60 + seconds) * 1000 + fraction
    }

    private static func digits(_ text: String, most: Int) -> Int? {
        guard !text.isEmpty, text.count <= most else { return nil }
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(text)
    }

    // MARK: - Word-timed ("enhanced") LRC

    /// Reads `<00:12.34>word` stamps. Returns the line without the stamps, and for each
    /// word when it is sung and how many characters of the line it ends at.
    private static func wordStamps(_ words: String, start: Int) -> (String, [(Int, Int)]) {
        var kept: [Character] = []
        var beats: [(Int, Int)] = []
        var rest = words
        var at = start
        var isTimed = false
        while let open = rest.firstIndex(of: "<") {
            let before = String(rest[rest.startIndex..<open])
            let after = String(rest[rest.index(after: open)...])
            push(&kept, before)
            if let close = after.firstIndex(of: ">"),
               after.distance(from: after.startIndex, to: close) <= longestStamp {
                let inside = String(after[after.startIndex..<close])
                if let next = stamp(inside) {
                    let remaining = String(after[after.index(after: close)...])
                    endBeat(&beats, at: at, kept: kept)
                    rest = remaining
                    at = next
                    isTimed = true
                    continue
                }
            }
            push(&kept, "<")
            rest = after
        }
        push(&kept, rest)
        endBeat(&beats, at: at, kept: kept)
        while let last = kept.last, last.isWhitespace { kept.removeLast() }
        if !beats.isEmpty { beats[beats.count - 1].1 = kept.count }
        let times = beats.map { $0.0 }
        let forward = times == times.sorted()
        if !isTimed || !forward || beats.count < 2 { beats = [] }
        return (String(kept), beats)
    }

    /// Adds words with one space where there were several.
    private static func push(_ kept: inout [Character], _ words: String) {
        for letter in words {
            if !letter.isWhitespace {
                kept.append(letter)
            } else if !kept.isEmpty && kept.last != " " {
                kept.append(" ")
            }
        }
    }

    /// Notes what was added since the last beat as one, if that is anything.
    private static func endBeat(_ beats: inout [(Int, Int)], at: Int, kept: [Character]) {
        let from = beats.last?.1 ?? 0
        guard from <= kept.count else { return }
        let segment = String(kept[from...])
        if !segment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            beats.append((at, kept.count))
        }
    }
}
