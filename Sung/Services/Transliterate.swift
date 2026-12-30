import Foundation

/// Latin transliteration for other alphabets (upstream `sung-lyrics/src/latin.rs`).
/// The iOS port covers Cyrillic and Greek by rule; kana and Hangul are not ported.
enum Transliterate {
    private static let map: [Character: String] = {
        var m: [Character: String] = [:]
        let cyrillic: [(String, String)] = [
            ("а", "a"), ("б", "b"), ("в", "v"), ("г", "g"), ("д", "d"), ("е", "e"), ("ё", "yo"),
            ("ж", "zh"), ("з", "z"), ("и", "i"), ("й", "y"), ("к", "k"), ("л", "l"), ("м", "m"),
            ("н", "n"), ("о", "o"), ("п", "p"), ("р", "r"), ("с", "s"), ("т", "t"), ("у", "u"),
            ("ф", "f"), ("х", "kh"), ("ц", "ts"), ("ч", "ch"), ("ш", "sh"), ("щ", "shch"),
            ("ъ", ""), ("ы", "y"), ("ь", ""), ("э", "e"), ("ю", "yu"), ("я", "ya"),
            ("і", "i"), ("ї", "yi"), ("є", "ye"), ("ґ", "g"),
            ("А", "A"), ("Б", "B"), ("В", "V"), ("Г", "G"), ("Д", "D"), ("Е", "E"), ("Ё", "Yo"),
            ("Ж", "Zh"), ("З", "Z"), ("И", "I"), ("Й", "Y"), ("К", "K"), ("Л", "L"), ("М", "M"),
            ("Н", "N"), ("О", "O"), ("П", "P"), ("Р", "R"), ("С", "S"), ("Т", "T"), ("У", "U"),
            ("Ф", "F"), ("Х", "Kh"), ("Ц", "Ts"), ("Ч", "Ch"), ("Ш", "Sh"), ("Щ", "Shch"),
            ("Ъ", ""), ("Ы", "Y"), ("Ь", ""), ("Э", "E"), ("Ю", "Yu"), ("Я", "Ya"),
            ("І", "I"), ("Ї", "Yi"), ("Є", "Ye"), ("Ґ", "G")
        ]
        let greek: [(String, String)] = [
            ("α", "a"), ("β", "v"), ("γ", "g"), ("δ", "d"), ("ε", "e"), ("ζ", "z"), ("η", "i"),
            ("θ", "th"), ("ι", "i"), ("κ", "k"), ("λ", "l"), ("μ", "m"), ("ν", "n"), ("ξ", "x"),
            ("ο", "o"), ("π", "p"), ("ρ", "r"), ("σ", "s"), ("ς", "s"), ("τ", "t"), ("υ", "y"),
            ("φ", "f"), ("χ", "ch"), ("ψ", "ps"), ("ω", "o"),
            ("Α", "A"), ("Β", "V"), ("Γ", "G"), ("Δ", "D"), ("Ε", "E"), ("Ζ", "Z"), ("Η", "I"),
            ("Θ", "Th"), ("Ι", "I"), ("Κ", "K"), ("Λ", "L"), ("Μ", "M"), ("Ν", "N"), ("Ξ", "X"),
            ("Ο", "O"), ("Π", "P"), ("Ρ", "R"), ("Σ", "S"), ("Τ", "T"), ("Υ", "Y"), ("Φ", "F"),
            ("Χ", "Ch"), ("Ψ", "Ps"), ("Ω", "O")
        ]
        for (from, to) in cyrillic + greek {
            if let ch = from.first { m[ch] = to }
        }
        return m
    }()

    /// Returns the line in Latin letters, or `nil` if the line has no letters this port can
    /// transliterate (so the caller keeps the original).
    static func latin(_ text: String) -> String? {
        var changed = false
        var out = ""
        for ch in text {
            if let mapped = map[ch] {
                out += mapped
                changed = true
            } else {
                out.append(ch)
            }
        }
        return changed ? out : nil
    }
}
