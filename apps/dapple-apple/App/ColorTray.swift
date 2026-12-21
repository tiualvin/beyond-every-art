import SwiftUI

enum ColorMode { case palette, recent, mix }

struct PaletteMenu: View {
    let studio: Studio
    @Binding var mode: ColorMode
    let large: Bool

    private var title: String {
        switch mode {
        case .palette: return Palette.all[studio.kit.palette].name
        case .recent: return "Recent"
        case .mix: return "Mix color"
        }
    }

    var body: some View {
        Menu {
            ForEach(Palette.all.indices, id: \.self) { index in
                Button {
                    studio.editKit { $0.palette = index }
                    mode = .palette
                } label: {
                    if mode == .palette && studio.kit.palette == index {
                        Label(Palette.all[index].name, systemImage: "checkmark")
                    } else {
                        Text(Palette.all[index].name)
                    }
                }
            }
            Divider()
            Button {
                mode = .recent
            } label: {
                Label("Recent", systemImage: "clock")
            }
            .disabled(studio.kit.recent.isEmpty)
            Button {
                mode = .mix
            } label: {
                Label("Mix color", systemImage: "paintpalette")
            }
            .accessibilityIdentifier("mix-mode")
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(rgb: studio.kit.color))
                    .frame(width: large ? 26 : 18, height: large ? 26 : 18)
                    .padding(2)
                    .overlay(Circle().stroke(Color.primary, lineWidth: 1.4))
                if !large { Text(title).font(.caption.weight(.semibold)) }
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Choose palette or mix color")
        .accessibilityValue(title + ", " + SwatchName.describe(studio.kit.color))
        .accessibilityIdentifier("palette-menu")
    }
}

struct ColorTray: View {
    let studio: Studio
    let layout: EditorLayout
    @Binding var mode: ColorMode

    private var colors: [UInt32] {
        mode == .recent ? studio.kit.recent : Palette.all[studio.kit.palette].colors
    }

    var body: some View {
        if mode == .mix {
            MixerView(studio: studio, layout: layout)
        } else {
            let width = layout.tray.width - 12
            let columns = width >= 308 ? 7 : 4
            let side = min(58, floor(width / CGFloat(columns)))
            VStack(spacing: 0) {
                swatchRow(colors.prefix(columns), size: side)
                if colors.count > columns {
                    swatchRow(colors.dropFirst(columns), size: side)
                } else {
                    Button {
                        mode = .mix
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "paintpalette")
                            Text("Mix color").font(.subheadline.weight(.medium))
                        }
                        .frame(minWidth: 110, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("mix")
                }
            }
        }
    }

    private func swatchRow(_ shades: ArraySlice<UInt32>, size: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(shades, id: \.self) { color in
                let selected = studio.kit.color == color
                Button {
                    studio.editKit { $0.color = color }
                } label: {
                    Circle()
                        .fill(Color(rgb: color))
                        .overlay(Circle().stroke(.black.opacity(0.18), lineWidth: 1))
                        .frame(width: min(36, size - 9), height: min(36, size - 9))
                        .padding(3)
                        .overlay(Circle().stroke(selected ? Color.primary : Color.clear, lineWidth: 1.8))
                        .frame(width: size, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(SwatchName.describe(color))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("swatch-" + String(SwatchName.hex(color).dropFirst()))
            }
        }
    }
}

private struct MixerView: View {
    let studio: Studio
    let layout: EditorLayout
    @State private var mix: Mixer

    init(studio: Studio, layout: EditorLayout) {
        self.studio = studio
        self.layout = layout
        _mix = State(initialValue: Mixer(studio.kit.color))
    }

    var body: some View {
        Group {
            if layout.largeText {
                ScrollView {
                    VStack(spacing: 8) {
                        level("Hue", \.hue, limit: 360)
                        level("Saturation", \.saturation)
                        level("Brightness", \.brightness)
                    }
                    .padding(.vertical, 8)
                }
            } else {
                HStack(spacing: 16) {
                    wheel
                    VStack(spacing: 0) {
                        level("Hue", \.hue, limit: 360)
                        level("Brightness", \.brightness)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .onChange(of: mix.color) { _, color in studio.editKit { $0.color = color } }
    }

    private func level(_ label: String, _ key: WritableKeyPath<Mixer, Double>, limit: Int = 100) -> some View {
        LevelControl(
            name: label, range: 0...limit, suffix: limit == 360 ? "°" : "%",
            large: layout.largeText,
            value: Binding(
                get: { Int((mix[keyPath: key] * Double(limit)).rounded()) },
                set: { mix[keyPath: key] = Double($0) / Double(limit) }
            ))
    }

    private var wheel: some View {
        let size = max(1, min(136, layout.contentHeight - 10)), radius = size / 2
        let angle = 2 * Double.pi * mix.hue
        let hues = (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }
        return Circle()
            .fill(AngularGradient(colors: hues, center: .center))
            .overlay(
                Circle().fill(
                    RadialGradient(
                        colors: [.white, .white.opacity(0)],
                        center: .center, startRadius: 0, endRadius: radius))
            )
            .overlay(Circle().fill(.black.opacity(1 - mix.brightness)))
            .overlay {
                Circle().stroke(.white, lineWidth: 2)
                    .frame(width: 13, height: 13).shadow(radius: 1)
                    .offset(
                        x: radius * CGFloat(cos(angle) * mix.saturation),
                        y: radius * CGFloat(sin(angle) * mix.saturation))
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { v in
                    let x = Double(v.location.x - radius), y = Double(v.location.y - radius)
                    let angle = atan2(y, x) / (2 * Double.pi)
                    mix.hue = angle < 0 ? angle + 1 : angle
                    mix.saturation = min(1, hypot(x, y) / Double(radius))
                }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Saturation")
            .accessibilityValue("\(Int((mix.saturation * 100).rounded()))%")
            .accessibilityAdjustableAction { direction in
                if direction == .increment {
                    mix.saturation = min(1, mix.saturation + 0.05)
                } else {
                    mix.saturation = max(0, mix.saturation - 0.05)
                }
            }
    }
}
