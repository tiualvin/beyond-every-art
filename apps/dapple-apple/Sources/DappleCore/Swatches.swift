import Foundation

enum PigmentContrast {
    static func luminance(_ color: UInt32) -> Double {
        func linear(_ bits: UInt32) -> Double {
            let s = Double(bits & 255) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color >> 16) + 0.7152 * linear(color >> 8) + 0.0722 * linear(color)
    }

    /// Pick the more legible checkmark independently of the current chrome.
    static func prefersBlack(on color: UInt32) -> Bool {
        let lightness = luminance(color) + 0.05
        return lightness / 0.05 >= 1.05 / lightness
    }
}

struct SwatchLayout {
    let columns: Int
    let cell: CGFloat

    init(width: CGFloat) {
        let available = max(0, width - 12)
        // On a short phone the eighth slot belongs to Mix, even with seven
        // colors. Never shrink the seven buttons to fit on a single row.
        columns = available >= 7 * 44 ? 7 : 4
        // Match the wider tablet tray without spreading compact palettes.
        let limit: CGFloat = width >= 500 ? 80 : 58
        cell = min(limit, max(44, floor(available / CGFloat(columns))))
    }
}

enum SwatchName {
    static let names = [
        ["Berry", "Coral", "Apricot", "Honey", "Sage", "Sky blue", "Lilac"],
        ["Plum", "Rose", "Blush", "Marigold", "Leaf green", "Eucalyptus", "Violet"],
        ["Midnight", "Indigo", "Periwinkle", "Moonlight", "Sea glass", "Amber", "Dusty rose"],
    ]

    static func hex(_ color: UInt32) -> String { String(format: "#%06X", color) }

    static func describe(_ color: UInt32) -> String {
        for (i, palette) in Palette.all.enumerated() {
            if let j = palette.colors.firstIndex(of: color) { return names[i][j] + ", " + hex(color) }
        }
        return hex(color)
    }
}

struct Mixer {
    var hue: Double
    var saturation: Double
    var brightness: Double

    init(_ rgb: UInt32) {
        let r = Double(rgb >> 16 & 255) / 255
        let g = Double(rgb >> 8 & 255) / 255
        let b = Double(rgb & 255) / 255
        let high = max(r, g, b), delta = high - min(r, g, b)
        brightness = high
        saturation = high == 0 ? 0 : delta / high
        if delta == 0 {
            hue = 0
        } else if high == r {
            hue = ((g - b) / delta + (g < b ? 6 : 0)) / 6
        } else if high == g {
            hue = ((b - r) / delta + 2) / 6
        } else {
            hue = ((r - g) / delta + 4) / 6
        }
    }

    /// Clockwise from three o'clock, matching the angular gradient. Remember
    /// the last hue at the neutral center, where direction is undefined.
    mutating func pick(offset: CGPoint, radius: CGFloat) {
        guard radius.isFinite, radius > 0, offset.x.isFinite, offset.y.isFinite else { return }
        let x = Double(offset.x), y = Double(offset.y)
        let length = hypot(x, y)
        saturation = min(1, length / Double(radius))
        guard length > 0 else { return }
        let angle = atan2(y, x) / (2 * Double.pi)
        hue = angle < 0 ? angle + 1 : angle
    }

    func offset(radius: CGFloat) -> CGPoint {
        let angle = 2 * Double.pi * hue
        return CGPoint(
            x: radius * CGFloat(cos(angle) * saturation),
            y: radius * CGFloat(sin(angle) * saturation))
    }

    var color: UInt32 {
        let t = 6 * (hue - floor(hue))
        let c = saturation * brightness
        let x = c * (1 - abs(t.truncatingRemainder(dividingBy: 2) - 1))
        let m = brightness - c
        let rgb: (Double, Double, Double)
        switch Int(t) {
        case 0: rgb = (c, x, 0)
        case 1: rgb = (x, c, 0)
        case 2: rgb = (0, c, x)
        case 3: rgb = (0, x, c)
        case 4: rgb = (x, 0, c)
        default: rgb = (c, 0, x)
        }
        func byte(_ value: Double) -> UInt32 { UInt32(min(255, max(0, ((value + m) * 255).rounded()))) }
        return byte(rgb.0) << 16 | byte(rgb.1) << 8 | byte(rgb.2)
    }
}
