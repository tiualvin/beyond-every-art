import Foundation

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
