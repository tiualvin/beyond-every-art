import Foundation

enum PaletteWorkshop {
    /// Work on a tiny sRGB sample, leaving the print and the saved pigment
    /// layer untouched. Near-white paper and dark outlines are poor swatches.
    static func extract(_ pixels: [UInt32]) -> [UInt32] {
        var bins: [UInt32: (n: Int, r: Int, g: Int, b: Int)] = [:]
        for pixel in pixels {
            let r = Int(pixel >> 16 & 255), g = Int(pixel >> 8 & 255), b = Int(pixel & 255)
            guard min(r, g, b) < 226, max(r, g, b) > 55 else { continue }
            let key = pixel & 0xE0E0E0
            let (n, red, green, blue) = bins[key] ?? (0, 0, 0, 0)
            bins[key] = (n + 1, red + r, green + g, blue + b)
        }
        let ordered = bins.keys.sorted { a, b in
            let left = bins[a]?.n ?? 0, right = bins[b]?.n ?? 0
            return left == right ? a < b : left > right
        }
        var palette: [UInt32] = []
        for key in ordered {
            guard let (n, r, g, b) = bins[key] else { continue }
            let value = UInt32(r / n) << 16 | UInt32(g / n) << 8 | UInt32(b / n)
            if palette.allSatisfy({ distance($0, value) >= 43 * 43 }) { palette.append(value) }
            if palette.count == PersonalPalette.maximum { break }
        }
        return palette
    }

    private static func distance(_ a: UInt32, _ b: UInt32) -> Int {
        let dr = Int(a >> 16 & 255) - Int(b >> 16 & 255)
        let dg = Int(a >> 8 & 255) - Int(b >> 8 & 255)
        let db = Int(a & 255) - Int(b & 255)
        return dr * dr + dg * dg + db * db
    }

    static func harmony(from base: UInt32, complementary: Bool) -> [UInt32] {
        let offsets: [Double] = complementary ? [0, 0.06, 0.44, 0.5, 0.56] : [0, 0.04, 0.08, 0.12, 0.16]
        var seen = Set<UInt32>()
        return offsets.enumerated().map { index, offset in
            if index == 0 { return base }
            var paint = Mixer(base)
            paint.hue += offset
            paint.saturation = max(0.32, paint.saturation * (index % 2 == 0 ? 0.72 : 1))
            paint.brightness = max(0.45, paint.brightness * (index % 2 == 0 ? 1 : 0.88))
            return paint.color
        }.filter { seen.insert($0).inserted }
    }
}
