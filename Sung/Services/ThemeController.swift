import SwiftUI
import UIKit

/// Extracts an accent colour and a small palette from cover art. Upstream `sung-theme` gets
/// its accent from the cover in the same spirit ("Light and dark are neutral. Covers bring
/// the colour.").
enum ColorExtractor {
    struct Result {
        let accent: Color
        let colors: [Color]
    }

    static func palette(from image: UIImage) -> Result {
        let fallback = Result(accent: Color(hex: "#00629D") ?? .blue, colors: [])
        guard let cg = image.cgImage else { return fallback }
        let size = 24
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return fallback }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        struct Sample {
            let r: CGFloat
            let g: CGFloat
            let b: CGFloat
            let h: CGFloat
            let s: CGFloat
            let v: CGFloat
            let weight: CGFloat
        }
        var samples: [Sample] = []
        var i = 0
        while i + 3 < pixels.count {
            let r = CGFloat(pixels[i]) / 255.0
            let g = CGFloat(pixels[i + 1]) / 255.0
            let b = CGFloat(pixels[i + 2]) / 255.0
            let alpha = CGFloat(pixels[i + 3]) / 255.0
            i += 4
            if alpha < 0.5 { continue }
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            UIColor(red: r, green: g, blue: b, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            if v < 0.10 || v > 0.97 { continue }
            let weight = (0.2 + s) * (1.0 - abs(v - 0.55))
            samples.append(Sample(r: r, g: g, b: b, h: h, s: s, v: v, weight: weight))
        }
        guard !samples.isEmpty else { return fallback }

        // Group by hue into 12 buckets and take the strongest one.
        var buckets: [Int: [Sample]] = [:]
        for sample in samples {
            let bucket = min(11, max(0, Int(sample.h * 12.0)))
            buckets[bucket, default: []].append(sample)
        }
        let ranked = buckets.values.map { list -> (CGFloat, [Sample]) in
            let sum = list.reduce(CGFloat(0)) { $0 + $1.weight }
            return (sum, list)
        }.sorted { $0.0 > $1.0 }

        func average(_ list: [Sample]) -> Color {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, total: CGFloat = 0
            for s in list {
                r += s.r * s.weight
                g += s.g * s.weight
                b += s.b * s.weight
                total += s.weight
            }
            guard total > 0 else { return Color(hex: "#00629D") ?? .blue }
            var rr = r / total, gg = g / total, bb = b / total
            // Lift very deep colours so they stay readable as an accent.
            var h: CGFloat = 0, sat: CGFloat = 0, val: CGFloat = 0, al: CGFloat = 0
            UIColor(red: rr, green: gg, blue: bb, alpha: 1).getHue(&h, saturation: &sat, brightness: &val, alpha: &al)
            if val < 0.55 {
                let lift = 0.55 / max(val, 0.05)
                rr = min(1, rr * lift)
                gg = min(1, gg * lift)
                bb = min(1, bb * lift)
            }
            if sat < 0.35 {
                // A grey cover: tint softly towards blue so the accent is never dead grey.
                let boost = 0.35
                rr = min(1, rr * (1 - boost) + 0.1 * boost)
                gg = min(1, gg * (1 - boost) + 0.4 * boost)
                bb = min(1, bb * (1 - boost) + 0.75 * boost)
            }
            return Color(red: Double(rr), green: Double(gg), blue: Double(bb))
        }

        let accent = average(ranked[0].1)
        var colors: [Color] = [accent]
        if ranked.count > 1 {
            colors.append(average(ranked[1].1))
        }
        if ranked.count > 2 {
            colors.append(average(ranked[2].1))
        }
        return Result(accent: accent, colors: colors)
    }
}

/// Holds the current accent. Settings choose whether it is plain, from the cover, or the
/// person's own colour (upstream `Colour`).
@MainActor
final class ThemeController: ObservableObject {
    static let shared = ThemeController()

    @Published private(set) var accent: Color = Color(hex: "#00629D") ?? .blue
    @Published private(set) var coverPalette: [Color] = []
    @Published private(set) var hasCover: Bool = false

    private var coverAccent: Color?
    private weak var settings: AppSettings?

    func attach(settings: AppSettings) {
        self.settings = settings
        refresh()
    }

    func setArtwork(_ image: UIImage?) {
        guard let image = image else {
            coverAccent = nil
            coverPalette = []
            hasCover = false
            refresh()
            return
        }
        let result = ColorExtractor.palette(from: image)
        coverAccent = result.accent
        coverPalette = result.colors
        hasCover = true
        refresh()
    }

    func refresh() {
        let choice = settings?.data.colour ?? .cover
        switch choice {
        case .plain:
            accent = .primary
        case .cover:
            if let coverAccent = coverAccent {
                accent = coverAccent
            } else {
                accent = settings?.accentColor ?? Color(hex: "#00629D") ?? .blue
            }
        case .own:
            accent = settings?.accentColor ?? Color(hex: "#00629D") ?? .blue
        }
    }

    /// Colours for the drifting backdrop fields.
    var wash: [Color] {
        if coverPalette.isEmpty {
            return [accent, accent.opacity(0.6), accent.opacity(0.35)]
        }
        return coverPalette
    }
}
