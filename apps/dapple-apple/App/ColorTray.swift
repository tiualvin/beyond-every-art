import SwiftUI

enum ColorMode: Equatable { case palette, recent, mix, personal(UUID) }

struct PaletteMenu: View {
    let studio: Studio
    @Binding var mode: ColorMode
    let large: Bool

    private var title: String {
        switch mode {
        case .palette: return Palette.all[studio.kit.palette].name
        case .recent: return "Recent"
        case .mix: return "Mix color"
        case .personal(let id): return studio.personalPalettes.first { $0.id == id }?.title ?? "My palette"
        }
    }

    private func show(_ next: ColorMode) {
        studio.commitColorPreview()
        mode = next
    }

    var body: some View {
        let color = studio.displayedColor
        Menu {
            ForEach(Palette.all.indices, id: \.self) { index in
                Button {
                    show(.palette)
                    studio.editKit { $0.palette = index }
                } label: {
                    if mode == .palette && studio.kit.palette == index {
                        Label(Palette.all[index].name, systemImage: "checkmark")
                    } else {
                        Text(Palette.all[index].name)
                    }
                }
            }
            if !studio.personalPalettes.isEmpty {
                Section("My palettes") {
                    ForEach(studio.personalPalettes) { palette in
                        Button {
                            show(.personal(palette.id))
                        } label: {
                            if mode == .personal(palette.id) {
                                Label(palette.title, systemImage: "checkmark")
                            } else {
                                Text(palette.title)
                            }
                        }
                        .accessibilityIdentifier("palette-" + palette.id.uuidString)
                    }
                }
            }
            Divider()
            Button {
                show(.recent)
            } label: {
                Label("Recent", systemImage: "clock")
            }
            .disabled(studio.kit.recent.isEmpty)
            Button {
                show(.mix)
            } label: {
                Label("Mix color", systemImage: "paintpalette")
            }
            .accessibilityIdentifier("mix-mode")
        } label: {
            HStack(spacing: 5) {
                PigmentChip(color: color, diameter: large ? 26 : 20)
                if !large {
                    ViewThatFits(in: .horizontal) {
                        if mode == .mix {
                            Text(SwatchName.hex(color)).monospaced().fixedSize()
                        } else {
                            Text(title).fixedSize()
                        }
                        Text(mode == .recent || mode == .mix ? title : "Palette")
                    }
                    .font(.caption.weight(.semibold))
                }
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold))
            }
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Choose palette or mix color")
        .accessibilityValue(title + ", " + SwatchName.describe(color))
        .accessibilityIdentifier("palette-menu")
    }
}

struct ColorTray: View {
    let studio: Studio
    let layout: EditorLayout
    @Binding var mode: ColorMode
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var colors: [UInt32] {
        if case .personal(let id) = mode, let palette = studio.personalPalettes.first(where: { $0.id == id }) {
            return palette.colors
        }
        return mode == .recent ? studio.kit.recent : Palette.all[studio.kit.palette].colors
    }

    var body: some View {
        ZStack {
            if mode == .mix {
                MixerView(studio: studio, layout: layout)
                    .transition(.opacity)
            } else {
                swatches
                    .sensoryFeedback(.selection, trigger: studio.kit.color) { old, new in
                        old != new && studio.kit.haptics && mode != .mix
                    }
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : GleamMotion.page, value: mode)
    }

    private var swatches: some View {
        let grid = SwatchLayout(width: layout.tray.width)
        let shades = colors
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                buttons(shades.prefix(grid.columns), size: grid.cell)
            }
            if shades.count > grid.columns {
                HStack(spacing: 0) {
                    buttons(shades.dropFirst(grid.columns), size: grid.cell)
                    mixButton(compact: true).frame(width: grid.cell)
                }
            } else {
                HStack(spacing: 20) {
                    if !studio.kit.recent.isEmpty {
                        Button {
                            mode = mode == .recent ? .palette : .recent
                        } label: {
                            let recent = mode == .recent
                            shortcut(recent ? "Palette" : "Recent", icon: recent ? "swatchpalette" : "clock")
                        }
                        .accessibilityIdentifier("recent-palette")
                    }
                    mixButton(compact: layout.largeText)
                }
            }
        }
    }

    private func shortcut(_ name: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium))
            if !layout.largeText { Text(name).font(.subheadline.weight(.medium)) }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }

    private func mixButton(compact: Bool) -> some View {
        Button {
            mode = .mix
        } label: {
            if compact {
                Image(systemName: "paintpalette").font(.system(size: 21, weight: .medium))
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            } else {
                shortcut("Mix color", icon: "paintpalette")
            }
        }
        .accessibilityLabel("Mix color")
        .accessibilityIdentifier("mix")
    }

    private func buttons(_ shades: ArraySlice<UInt32>, size: CGFloat) -> some View {
        ForEach(shades, id: \.self) { color in
            let selected = studio.kit.color == color
            Button {
                if !selected { studio.editKit { $0.color = color } }
            } label: {
                let diameter = min(34, size - 10)
                Circle()
                    .fill(Color(rgb: color))
                    .overlay(Circle().strokeBorder(.black.opacity(0.18), lineWidth: 1))
                    .frame(width: diameter, height: diameter)
                    .overlay {
                        if selected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(
                                    PigmentContrast.prefersBlack(on: color) ? Color.black : Color.white
                                )
                                .transition(reduceMotion ? AnyTransition.identity : .scale.combined(with: .opacity))
                        }
                    }
                    .padding(3)
                    .overlay(Circle().stroke(selected ? Color.primary : Color.clear, lineWidth: 1.8))
                    .frame(width: size, height: 44)
                    .contentShape(Rectangle())
                    .animation(reduceMotion ? nil : GleamMotion.selection, value: selected)
            }
            .accessibilityLabel(SwatchName.describe(color))
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("swatch-" + String(SwatchName.hex(color).dropFirst()))
        }
    }
}

private struct MixerView: View {
    let studio: Studio
    let layout: EditorLayout
    @State private var mix: Mixer
    @GestureState private var scrubbing = false
    private static let spectrum = (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }

    init(studio: Studio, layout: EditorLayout) {
        self.studio = studio
        self.layout = layout
        _mix = State(initialValue: Mixer(studio.displayedColor))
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
                        level("Hue", \.hue, limit: 360, colors: Self.spectrum)
                        level(
                            "Brightness", \.brightness,
                            colors: [
                                .black, Color(hue: mix.hue, saturation: mix.saturation, brightness: 1),
                            ])
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .onChange(of: scrubbing) { _, active in
            if !active { studio.commitColorPreview() }
        }
        .onDisappear { studio.commitColorPreview() }
    }

    private func level(
        _ label: String, _ key: WritableKeyPath<Mixer, Double>, limit: Int = 100, colors: [Color]? = nil
    ) -> some View {
        LevelControl(
            name: label, range: 0...limit, suffix: limit == 360 ? "°" : "%",
            large: layout.largeText,
            value: Binding(
                get: { Int((mix[keyPath: key] * Double(limit)).rounded()) },
                set: {
                    mix[keyPath: key] = Double($0) / Double(limit)
                    updateColor()
                }
            ),
            trackColors: colors)
    }

    private func updateColor() {
        studio.previewColor(mix.color)
        studio.commitColorPreview()
    }

    private func pick(_ point: CGPoint, radius: CGFloat) {
        mix.pick(offset: CGPoint(x: point.x - radius, y: point.y - radius), radius: radius)
        studio.previewColor(mix.color)
    }

    private var wheel: some View {
        // Leave enough margin for the cursor at 100% saturation. Its center
        // uses the same coordinate system as DragGesture.
        let size = max(44, min(136, layout.contentHeight - 20)), radius = size / 2
        let offset = mix.offset(radius: radius)
        return Circle()
            .fill(AngularGradient(colors: Self.spectrum, center: .center))
            .overlay {
                Circle().fill(
                    RadialGradient(
                        colors: [.white, .white.opacity(0)],
                        center: .center, startRadius: 0, endRadius: radius))
            }
            .overlay(Circle().fill(.black.opacity(1 - mix.brightness)))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))
            .overlay {
                Circle().fill(Color(rgb: mix.color))
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
                    .overlay(Circle().stroke(.black.opacity(0.8), lineWidth: 1))
                    .frame(width: 18, height: 18)
                    .offset(x: offset.x, y: offset.y)
                    .allowsHitTesting(false)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($scrubbing) { _, state, _ in state = true }
                    .onChanged { value in pick(value.location, radius: radius) }
                    .onEnded { value in
                        pick(value.location, radius: radius)
                        studio.commitColorPreview()
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Saturation")
            .accessibilityIdentifier("color-wheel")
            .accessibilityValue("\(Int((mix.saturation * 100).rounded()))%")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: mix.saturation = min(1, mix.saturation + 0.05)
                case .decrement: mix.saturation = max(0, mix.saturation - 0.05)
                @unknown default: return
                }
                updateColor()
            }
    }
}
