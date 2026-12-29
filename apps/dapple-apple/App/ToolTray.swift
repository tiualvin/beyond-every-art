import SwiftUI
import UIKit

/// Keep one glass capsule under the quick tools and every contextual footer.
/// Only the panel above it changes size. History is a separate editor sibling.
struct ToolTray<QuickTools: View>: View {
    let studio: Studio
    let layout: EditorLayout
    let tray: Tray?
    let focus: EditorFocusBinding
    @ViewBuilder let quickTools: () -> QuickTools
    @State private var colorMode = ColorMode.palette
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .caption) private var itemWidth: CGFloat = 62

    private var kit: BrushKit { studio.kit }
    private var namesFit: Bool { !layout.largeText && layout.quickTools.width >= 195 }
    private var swap: AnyTransition { reduceMotion ? .identity : .opacity }

    var body: some View {
        let row = layout.quickTools
        ZStack(alignment: .topLeading) {
            if let tray {
                let rect = layout.panel(for: tray)
                let shape = RoundedRectangle(cornerRadius: layout.showsBrushList ? 28 : 24, style: .continuous)
                ZStack {
                    panel(tray, rect: rect)
                        .id(tray)
                        .transition(swap)
                }
                .frame(width: rect.width, height: rect.height)
                .clipShape(shape)
                .controlSurface(shape)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .position(x: rect.midX, y: rect.midY)
                .transition(reduceMotion ? AnyTransition.identity : .opacity.combined(with: .offset(x: 0, y: 7)))
            }
            ZStack {
                if let tray {
                    footer(tray).id(tray).transition(swap)
                } else {
                    quickTools().transition(swap)
                }
            }
            .frame(width: row.width, height: row.height)
            .controlSurface(Capsule())
            .position(x: row.midX, y: row.midY)
        }
        .frame(width: layout.frame.width, height: layout.frame.height)
        .animation(reduceMotion ? nil : GleamMotion.disclosure, value: tray)
        .onChange(of: tray) { _, next in
            if case .personal = colorMode { return }
            if next != .color { colorMode = .palette }
        }
    }

    @ViewBuilder
    private func panel(_ tray: Tray, rect: CGRect) -> some View {
        switch tray {
        case .brushes:
            brushChoices(rect)
                .animation(reduceMotion ? nil : GleamMotion.selection, value: kit.brush)
                .sensoryFeedback(.selection, trigger: kit.brush) { old, new in
                    old != new && kit.haptics
                }
        case .move:
            movement(rect)
        case .adjust:
            AdjustTray(studio: studio, layout: layout, focus: focus)
        case .color:
            ColorTray(studio: studio, layout: layout, mode: $colorMode)
        }
    }

    @ViewBuilder
    private func strip<Content: View>(_ rect: CGRect, @ViewBuilder content: (CGFloat) -> Content) -> some View {
        let cell = max(44, (rect.width - 12) / 5)
        if layout.largeText || rect.width < 5 * 44 + 12 {
            ScrollView(.horizontal) {
                HStack(spacing: 0) { content(max(itemWidth, cell)) }
                    .padding(.horizontal, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            HStack(spacing: 0) { content(cell) }.padding(.horizontal, 6)
        }
    }

    @ViewBuilder
    private func brushChoices(_ rect: CGRect) -> some View {
        if layout.showsBrushList {
            VStack(spacing: 0) {
                ForEach(Brush.allCases) { brush in
                    brushButton(brush, width: rect.width - 24, height: 60, expanded: true)
                }
            }
            .padding(12)
        } else {
            strip(rect) { cell in
                ForEach(Brush.allCases) { brush in
                    brushButton(brush, width: cell, height: rect.height, expanded: false)
                }
            }
        }
    }

    private func brushButton(_ brush: Brush, width: CGFloat, height: CGFloat, expanded: Bool) -> some View {
        let selected = kit.brush == brush
        let size = kit[brush].size
        return Button {
            guard !selected else { return }
            studio.editKit { $0.brush = brush }
            if UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .announcement, argument: brush.rawValue)
            }
        } label: {
            Group {
                if expanded {
                    HStack(spacing: 12) {
                        StrokeSample(kit: kit, brush: brush, samples: studio.brushSamples)
                            .frame(width: 80, height: 41)
                        Text(brush.rawValue).font(.body.weight(selected ? .bold : .medium))
                        Spacer(minLength: 0)
                        Text("\(size) pt").monospacedDigit().font(.subheadline).foregroundStyle(.secondary)
                        Image(systemName: "checkmark").font(.body.bold()).opacity(selected ? 1 : 0)
                    }
                    .padding(.horizontal, 14)
                } else {
                    VStack(spacing: 2) {
                        StrokeSample(kit: kit, brush: brush, samples: studio.brushSamples)
                            .frame(width: min(width - 8, 68), height: min(height * 0.43, 39))
                        Text(brush.rawValue)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .lineLimit(1).minimumScaleFactor(0.86)
                        if layout.spacious && !layout.largeText {
                            Text("\(size) pt")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(width: width, height: height)
            .background {
                if selected {
                    let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
                    shape.fill(Color.primary.opacity(0.09))
                        .overlay(shape.strokeBorder(Color.primary, lineWidth: 1.5))
                        .matchedGeometryEffect(id: "brush", in: selection)
                        .padding(.horizontal, 2).padding(.vertical, expanded ? 1 : 6)
                        .transition(.identity)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(brush.rawValue)
        .accessibilityValue("\(size) points, \(kit[brush].opacity)% opacity")
        .accessibilityIdentifier("brush-" + brush.rawValue.lowercased())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityFocused(focus, equals: .preview(brush))
    }

    private func movement(_ rect: CGRect) -> some View {
        strip(rect) { cell in
            moveButton(.straighten, "scope", "Center", "Center and straighten", cell, rect.height)
                .accessibilityFocused(focus, equals: .center)
            moveButton(.rotateLeft, "rotate.left", "Left", "Rotate left", cell, rect.height)
            moveButton(.rotateRight, "rotate.right", "Right", "Rotate right", cell, rect.height)
            moveButton(.zoomOut, "minus.magnifyingglass", "Out", "Zoom out", cell, rect.height)
            moveButton(.zoomIn, "plus.magnifyingglass", "In", "Zoom in", cell, rect.height)
        }
    }

    private func moveButton(
        _ command: PaperCommand, _ icon: String, _ name: String,
        _ label: String, _ width: CGFloat, _ height: CGFloat
    ) -> some View {
        Button {
            studio.paper(command)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 23, weight: .medium))
                Text(name).font(.caption.weight(.medium))
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(label.lowercased().replacingOccurrences(of: " ", with: "-"))
    }

    private func footer(_ tray: Tray) -> some View {
        HStack(spacing: 0) {
            switch tray {
            case .brushes:
                Button(action: studio.showColors) {
                    PigmentChip(color: kit.color)
                        .frame(width: 48, height: 48)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Color")
                .accessibilityValue(SwatchName.describe(kit.color))
                .accessibilityIdentifier("brush-color")
                Divider().frame(height: 23)
                footerAction("Adjust", icon: "slider.horizontal.3", action: studio.showAdjust)
                    .accessibilityValue(
                        "\(kit.brush.rawValue), \(kit.settings.size) points, \(kit.settings.opacity)%")
            case .adjust:
                footerAction("Brushes", icon: "paintbrush", action: studio.showBrushes)
                footerAction("Reset", icon: "arrow.counterclockwise") {
                    studio.editKit { $0.settings = $0.brush.initial }
                }
                .accessibilityLabel("Reset " + kit.brush.rawValue)
            case .move:
                Text("Move paper").font(.footnote.weight(.medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            case .color:
                Button(action: studio.showBrushes) {
                    Image(systemName: "paintbrush").font(.system(size: 21, weight: .medium))
                        .frame(width: 44, height: 48)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Brushes")
                .accessibilityIdentifier("brushes")
                Divider().frame(height: 23)
                PaletteMenu(
                    studio: studio, mode: $colorMode, large: layout.largeText || layout.quickTools.width < 220
                )
                .accessibilityFocused(focus, equals: .palette)
            }
            collapse(tray)
        }
        .padding(.horizontal, 5)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func collapse(_ tray: Tray) -> some View {
        Button(action: studio.dismissTray) {
            Image(systemName: "chevron.down")
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(.primary.opacity(contrast == .increased ? 0.18 : 0.09), in: Circle())
                .frame(width: layout.collapseWidth, height: layout.quickTools.height)
                .contentShape(Rectangle())
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .global)
                .onEnded { value in
                    guard studio.tools.tray == tray, Tray.isDownwardPull(value.translation) else { return }
                    studio.dismissTray()
                }
        )
        .keyboardShortcut(.escape, modifiers: [])
        .accessibilityLabel(tray.collapseLabel)
        .accessibilityHint("Tap or pull down to return to the tools.")
        .accessibilityIdentifier("close-tray")
    }

    private func footerAction(_ name: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if namesFit {
                    HStack(spacing: 5) {
                        if name == "Adjust" {
                            Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                        }
                        Text(name).font(.footnote.weight(.semibold))
                    }
                } else {
                    Image(systemName: icon).font(.system(size: 21, weight: .medium))
                }
            }
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(name)
        .accessibilityIdentifier(name.lowercased())
    }
}

struct PigmentChip: View {
    let color: UInt32
    var diameter: CGFloat = 26

    var body: some View {
        Circle().fill(Color(rgb: color))
            .frame(width: diameter, height: diameter)
            .padding(2)
            .overlay(Circle().stroke(Color.primary, lineWidth: 1.4))
    }
}

private struct StrokeSample: View {
    let kit: BrushKit
    let brush: Brush
    let samples: BrushPreview.Samples
    @State private var image: CGImage?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFit()
            } else {
                Color.clear
            }
        }
        .background(
            Color(white: BrushPreview.darkBackground(color: kit.color, darkChrome: scheme == .dark) ? 0.19 : 0.98),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .accessibilityHidden(true)
        .task(id: BrushPreview.Key(brush: brush, kit: kit)) {
            if let data = try? await samples.pixels(brush: brush, kit: kit), !Task.isCancelled {
                image = ArtResources.image(
                    data, width: BrushPreview.width * BrushPreview.scale,
                    height: BrushPreview.height * BrushPreview.scale)
            }
        }
    }
}
