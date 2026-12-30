import Foundation

/// Order of a smart playlist. Mirrors `SmartOrder` in upstream `sung-model::smart`.
enum SmartOrder: String, Codable, CaseIterable, Identifiable {
    case title
    case added
    case mostPlayed
    case lastHeard
    case longestUnheard
    case stars
    case newest
    case chance

    var id: String { rawValue }

    var label: String {
        switch self {
        case .title: return "By title"
        case .added: return "Recently added"
        case .mostPlayed: return "Most played"
        case .lastHeard: return "Recently played"
        case .longestUnheard: return "Longest unheard"
        case .stars: return "Most stars"
        case .newest: return "Newest release"
        case .chance: return "Shuffled daily"
        }
    }
}

/// Rules of a playlist that fills itself. Mirrors `Rules` in upstream `sung-model::smart`:
/// words, source, year, length, liked, unheard, genre, added, plays, stars, limit and order.
struct SmartRules: Codable, Hashable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var source: TrackSource? = nil
    var fromYear: Int? = nil
    var toYear: Int? = nil
    var shortest: Int? = nil
    var longest: Int? = nil
    var liked: Bool = false
    var unheardDays: Int? = nil
    var neverHeard: Bool = false
    var genre: String = ""
    var addedDays: Int? = nil
    var playsLeast: Int? = nil
    var playsMost: Int? = nil
    var stars: Int? = nil
    var most: Int? = nil
    /// "One of these is enough, and not all of them."
    var anyMatch: Bool = false
    var order: SmartOrder = .title

    init() {}

    enum CodingKeys: String, CodingKey {
        case title, artist, album, source, fromYear, toYear, shortest, longest, liked
        case unheardDays, neverHeard, genre, addedDays, playsLeast, playsMost, stars, most
        case anyMatch, order
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        album = try c.decodeIfPresent(String.self, forKey: .album) ?? ""
        source = try c.decodeIfPresent(TrackSource.self, forKey: .source)
        fromYear = try c.decodeIfPresent(Int.self, forKey: .fromYear)
        toYear = try c.decodeIfPresent(Int.self, forKey: .toYear)
        shortest = try c.decodeIfPresent(Int.self, forKey: .shortest)
        longest = try c.decodeIfPresent(Int.self, forKey: .longest)
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        unheardDays = try c.decodeIfPresent(Int.self, forKey: .unheardDays)
        neverHeard = try c.decodeIfPresent(Bool.self, forKey: .neverHeard) ?? false
        genre = try c.decodeIfPresent(String.self, forKey: .genre) ?? ""
        addedDays = try c.decodeIfPresent(Int.self, forKey: .addedDays)
        playsLeast = try c.decodeIfPresent(Int.self, forKey: .playsLeast)
        playsMost = try c.decodeIfPresent(Int.self, forKey: .playsMost)
        stars = try c.decodeIfPresent(Int.self, forKey: .stars)
        most = try c.decodeIfPresent(Int.self, forKey: .most)
        anyMatch = try c.decodeIfPresent(Bool.self, forKey: .anyMatch) ?? false
        order = try c.decodeIfPresent(SmartOrder.self, forKey: .order) ?? .title
    }

    /// Whether nothing was chosen, so every song would do.
    var isEmpty: Bool {
        self == SmartRules()
    }
}
