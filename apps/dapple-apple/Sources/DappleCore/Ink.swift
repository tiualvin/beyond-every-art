import Foundation

enum BakeryNap {
    static let id = "bakery-nap"
    static let title = "Bakery Nap"
    static let collection = "Little Companions"
    static let description = "A tabby sleeps in the window above a bakery counter."
    static let paper = CGRect(x: 0, y: 0, width: 360, height: 535)
    static let illustration = paper.insetBy(dx: 11, dy: 13)
    static let corner: CGFloat = 10
    static let scale = 3
    static let width = Int(paper.width) * scale
    static let height = Int(paper.height) * scale
    static let sourceGuideHash = "a50a1e0586207046ffcedd6c96d179640de323ae331c7515fc2fed8be5d6d1aa"
    static let guideVersion = sourceGuideHash + "/apple-1"
}

struct Palette: Equatable {
    let name: String
    let colors: [UInt32]
    static let all = [
        Palette(
            name: "Sunday Morning", colors: [0x7A243D, 0xED8178, 0xF4B35D, 0xFADA91, 0x9CAF86, 0x83B3C7, 0xBBA6CB]),
        Palette(
            name: "Flower Market", colors: [0x5D345D, 0xDA667B, 0xEE9CA9, 0xF6CC7F, 0x71A87B, 0x58847C, 0x9C86B5]),
        Palette(
            name: "After Hours", colors: [0x31244D, 0x605C9C, 0x899AE0, 0xBCCEE6, 0x83B7B5, 0xFDCB72, 0xCF808F]),
    ]
}

enum Brush: String, Codable, CaseIterable, Identifiable {
    case pencil = "Pencil", ink = "Ink", marker = "Marker", pastel = "Pastel", wash = "Wash"
    var id: String { rawValue }

    var initial: BrushSettings {
        switch self {
        case .pencil: return BrushSettings(size: 5, opacity: 86)
        case .ink: return BrushSettings(size: 12, opacity: 100)
        case .marker: return BrushSettings(size: 21, opacity: 72)
        case .pastel: return BrushSettings(size: 26, opacity: 85)
        case .wash: return BrushSettings(size: 34, opacity: 42)
        }
    }
}

struct BrushSettings: Codable, Equatable {
    var size: Int
    var opacity: Int
    var valid: Bool { (1...56).contains(size) && (5...100).contains(opacity) }
}

enum Appearance: String, Codable, CaseIterable {
    case system = "System", light = "Light", dark = "Dark"
}

struct BrushKit: Codable, Equatable {
    var appearance: Appearance = .system
    var haptics = true
    var brush: Brush = .ink
    var pressure = true
    var insideLines = false
    var palette = 0
    var color: UInt32 = Palette.all[0].colors[1]
    var recent: [UInt32] = []
    private var overrides: [String: BrushSettings] = [:]

    subscript(_ choice: Brush) -> BrushSettings {
        get { overrides[choice.rawValue] ?? choice.initial }
        set {
            guard newValue.valid else { return }
            overrides[choice.rawValue] = newValue
        }
    }

    var settings: BrushSettings {
        get { self[brush] }
        set { self[brush] = newValue }
    }

    mutating func remember(_ pigment: UInt32) {
        recent = [pigment] + recent.filter { $0 != pigment }.prefix(6)
    }

    var sanitized: BrushKit {
        var result = self
        result.overrides = overrides.filter { Brush(rawValue: $0.key) != nil && $0.value.valid }
        if !Palette.all.indices.contains(palette) { result.palette = 0 }
        if color > 0xFFFFFF { result.color = BrushKit().color }
        var unique = Set<UInt32>()
        result.recent = Array(recent.filter { $0 <= 0xFFFFFF && unique.insert($0).inserted }.prefix(7))
        return result
    }
}

struct Sample: Codable, Equatable {
    var x: Float
    var y: Float
    var pressure: Float

    init(_ x: Float, _ y: Float, pressure: Float = 0.5) {
        self.x = x
        self.y = y
        self.pressure = pressure
    }

    var valid: Bool {
        abs(x) <= 10_000 && abs(y) <= 10_000 && (0...1).contains(pressure)
    }

    func radius(size: Int) -> Float { Float(size) * (0.16 + 0.68 * pressure) }
}

struct StrokeStyle: Codable, Equatable {
    let brush: Brush
    let settings: BrushSettings
    let color: UInt32
    let erase: Bool
    // nil is freehand. A margin or printed ink miss must not become freehand.
    let region: UInt8?

    init(kit: BrushKit, erase: Bool, region: UInt8?) {
        brush = erase ? .ink : kit.brush
        settings = erase ? BrushSettings(size: 24, opacity: 100) : kit.settings
        color = kit.color
        self.erase = erase
        self.region = region
    }
}

struct Stroke: Codable, Equatable, Identifiable {
    let id: UUID
    let style: StrokeStyle
    private(set) var points: [Sample]

    init(style: StrokeStyle, start: Sample) {
        id = UUID()
        self.style = style
        points = [start]
    }

    func valid(in guide: RegionGuide) -> Bool {
        guard style.settings.valid, style.color <= 0xFFFFFF,
            let start = points.first, points.allSatisfy(\.valid),
            guide.onPaper(x: start.x, y: start.y)
        else { return false }
        if let region = style.region {
            return region != 0 && guide.region(x: start.x, y: start.y) == region
        }
        return true
    }

    // Grow only the dab. Changing the previous moving endpoint would also
    // widen the incoming segment, and a replay could lose its original edge.
    mutating func append(_ sample: Sample) -> Bool {
        guard sample.valid, let last = points.last else { return false }
        if hypotf(last.x - sample.x, last.y - sample.y) < 0.45 {
            guard sample.pressure > last.pressure + 0.01 else { return false }
            if points.count > 1 {
                let prior = points[points.count - 2]
                if prior.x != last.x || prior.y != last.y {
                    points.append(Sample(last.x, last.y, pressure: sample.pressure))
                    return true
                }
            }
            points[points.count - 1].pressure = sample.pressure
        } else {
            points.append(sample)
        }
        return true
    }
}

/// One filter per contact. Sample in screen units before transforming to paper
/// so a pinch never changes the response of a given physical finger motion.
struct PressureResponse {
    private var baseline: Float?
    private var previous: Float?

    mutating func sample(force: Float?, diameter: Float?, heldMS: Float, speed: Float) -> Float {
        var target: Float?
        if let force, force.isFinite, force > 0 {
            target = min(1, force)
        } else if let diameter, diameter.isFinite, diameter > 2 {
            if baseline == nil { baseline = diameter }
            let spread = diameter / (baseline ?? diameter) - 1
            if abs(spread) > 0.04 { target = 0.5 + spread * 1.15 }
        }
        let pause = min(0.48, max(0, heldMS - 120) / 900)
        let velocity = min(0.24, max(0, speed) * 0.18)
        let next = min(1, max(0.02, target ?? (0.5 + pause - velocity)))
        let filtered = previous.map { $0 + (next - $0) * 0.56 } ?? next
        previous = filtered
        return (filtered * 100).rounded() / 100
    }
}
