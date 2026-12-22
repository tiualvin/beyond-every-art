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

    /// Keep two sets of five pixel buffers (660 KiB) per open editor.
    /// Switching between Brushes, Adjust and Color can reuse unchanged nib
    /// renders. The actor has no reference to the canvas or its paint surface.
    actor Samples {
        private var entries: [(key: Key, data: Data)] = []

        func pixels(brush: Brush, kit: BrushKit) throws -> Data {
            try Task.checkCancellation()
            let key = Key(brush: brush, kit: kit)
            if let index = entries.firstIndex(where: { $0.key == key }) {
                let item = entries.remove(at: index)
                entries.append(item)
                return item.data
            }
            let data = try BrushPreview.image(brush: brush, kit: kit)
            if entries.count == 2 * Brush.allCases.count { entries.removeFirst() }
            entries.append((key, data))
            return data
        }
    }

    /// Contrast the sample against a neutral surface while retaining the
    /// exact selected pigment and opacity. In particular, white stays visible.
    static func darkBackground(color: UInt32, darkChrome: Bool) -> Bool {
        func linear(_ bits: UInt32) -> Double {
            let s = Double(bits & 255) / 255
            return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        let luma = 0.2126 * linear(color >> 16) + 0.7152 * linear(color >> 8) + 0.0722 * linear(color)
        return luma > (darkChrome ? 0.19 : 0.48)
    }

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
            case .marker: profile = t * 1.22 - 0.61
            case .pastel: profile = 0.62 * cos(2 * a) + 0.13 * sin(6 * a)
            case .wash: profile = -0.62 * sin(2 * a)
            }
            let pulse = sin(2 * a)
            let pressure: Float
            switch brush {
            case .ink: pressure = 0.03 + 0.68 * pulse * pulse
            case .marker: pressure = 0.45 + 0.12 * sin(a)
            default: pressure = 0.12 + 0.6 * sin(a)
            }
            let p = Sample(
                margin + t * (Float(width) - 2 * margin), Float(height) / 2 + amplitude * profile,
                pressure: kit.pressure ? pressure : 0.5)
            surface.sweep(prev ?? p, p)
            prev = p
        }
        return surface.copyPixels()
    }
}
