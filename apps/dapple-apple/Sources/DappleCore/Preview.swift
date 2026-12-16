import Foundation

/// Replay a short, recognizable gesture with the current media settings. The
/// swatches and canvas use identical nib, pressure, coverage and grain code.
enum BrushPreview {
    /// Switching the selected brush does not invalidate the other four images.
    struct Key: Equatable {
        let brush: Brush
        let settings: BrushSettings
        let pressure: Bool
        let color: UInt32

        init(brush: Brush, kit: BrushKit) {
            self.brush = brush
            settings = kit[brush]
            pressure = kit.pressure
            color = kit.color
        }
    }

    static let width = 88
    static let height = 48
    static let scale = 2

    static func image(brush: Brush, kit: BrushKit) throws -> Data {
        var adjusted = kit
        adjusted.brush = brush
        adjusted.insideLines = false
        let size = max(1, Int((Float(adjusted.settings.size) * 0.58).rounded()))
        adjusted.settings.size = size
        let guide = RegionGuide(previewWidth: width, height: height, scale: scale)
        let surface = try PaintSurface(guide: guide)
        let style = StrokeStyle(kit: adjusted, erase: false, region: nil)
        let margin = min(23, 4 + Float(size) * 0.65)
        let amplitude = max(3, min(13, (Float(height) - Float(size) * 1.35) / 2.4))
        surface.begin(style)
        var prev: Sample?
        for i in 0...80 {
            let t = Float(i) / 80, a = t * .pi
            let profile: Float
            switch brush {
            case .pencil: profile = 0.65 * sin(5 * a) + 0.22 * sin(13 * a) - 0.16
            case .ink: profile = cos(3 * a) * (0.7 + 0.3 * sin(a))
            case .marker: profile = 0.7 - t * 1.4
            case .pastel: profile = 0.62 * cos(2 * a) + 0.13 * sin(6 * a)
            case .wash: profile = -0.62 * sin(2 * a)
            }
            let pulse = sin(2 * a)
            let pressure = brush == .ink ? 0.03 + 0.68 * pulse * pulse : 0.12 + 0.6 * sin(a)
            let p = Sample(margin + t * (Float(width) - 2 * margin), Float(height) / 2 + amplitude * profile,
                           pressure: kit.pressure ? pressure : 0.5)
            surface.sweep(prev ?? p, p)
            prev = p
        }
        return surface.copyPixels()
    }
}
