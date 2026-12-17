import SwiftUI
import UIKit

/// A continuous upper tray with a cutout for the separate history capsule.
private struct TrayOutline: Shape {
    let toolsWidth: CGFloat
    let contentHeight: CGFloat
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, r: CGFloat = 22
        if w - toolsWidth < r * 2 {
            return Path(roundedRect: rect, cornerRadius: r)
        }
        let cut = contentHeight, x = toolsWidth
        var p = Path()
        p.move(to: CGPoint(x: r, y: 0))
        p.addLine(to: CGPoint(x: w - r, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w, y: 0))
        p.addLine(to: CGPoint(x: w, y: cut - r))
        p.addQuadCurve(to: CGPoint(x: w - r, y: cut), control: CGPoint(x: w, y: cut))
        p.addLine(to: CGPoint(x: x + r, y: cut))
        p.addQuadCurve(to: CGPoint(x: x, y: cut + r), control: CGPoint(x: x, y: cut))
        p.addLine(to: CGPoint(x: x, y: h - r))
        p.addQuadCurve(to: CGPoint(x: x - r, y: h), control: CGPoint(x: x, y: h))
        p.addLine(to: CGPoint(x: r, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - r), control: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: r))
        p.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        p.closeSubpath()
        return p
    }
}

struct ToolTray: View {
    let studio: Studio
    let layout: EditorLayout
    let tray: Tray
    let focus: EditorFocusBinding
    @State private var colorMode = ColorMode.palette
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .caption) private var itemWidth: CGFloat = 62

    private var width: CGFloat { layout.tray.width }
    private var height: CGFloat { layout.contentHeight }
    private var kit: BrushKit { studio.kit }
    private var namesFit: Bool { !layout.largeText && layout.quickTools.width >= 195 }

    var body: some View {
        let outline = TrayOutline(toolsWidth: layout.quickTools.width, contentHeight: height)
        VStack(alignment: .leading, spacing: 0) {
            Group {
                switch tray {
                case .brushes: choices
                case .move: movement
                case .adjust: AdjustTray(studio: studio, layout: layout, focus: focus)
                case .color: ColorTray(studio: studio, layout: layout, mode: $colorMode)
                }
            }
            .frame(width: width, height: height)
            .clipped()
            Spacer(minLength: 0)
            footer
                .frame(width: layout.quickTools.width, height: layout.quickTools.height)
                .overlay(alignment: .top) {
                    Divider().padding(.horizontal, 13)
                }
        }
        .frame(width: width, height: layout.tray.height, alignment: .topLeading)
        .controlSurface(outline)
        .contentShape(outline)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { studio.dismissTray() }
    }

    @ViewBuilder
    private func row<Content: View>(@ViewBuilder content: (CGFloat) -> Content) -> some View {
        if layout.largeText {
            ScrollView(.horizontal) {
                HStack(spacing: 0) { content(max(itemWidth, (width - 12) / 5)) }
                    .padding(.horizontal, 6)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            HStack(spacing: 0) { content((width - 12) / 5) }.padding(.horizontal, 6)
        }
    }

    private var choices: some View {
        row { cell in
            ForEach(Brush.allCases) { brush in
                let selected = kit.brush == brush
                Button {
                    studio.editKit { $0.brush = brush }
                    if UIAccessibility.isVoiceOverRunning {
                        UIAccessibility.post(notification: .announcement, argument: brush.rawValue)
                    }
                } label: {
                    VStack(spacing: 4) {
                        StrokeSample(kit: kit, brush: brush)
                            .frame(width: min(cell - 8, 68), height: min(height * 0.42, 39))
                        Text(brush.rawValue)
                            .font(.caption.weight(selected ? .bold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.86)
                    }
                    .frame(width: cell - 4, height: height - 14)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .stroke(Color.primary, lineWidth: 1.4))
                        }
                    }
                    .frame(width: cell, height: height)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(brush.rawValue)
                .accessibilityIdentifier("brush-" + brush.rawValue.lowercased())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityFocused(focus, equals: .preview(brush))
            }
        }
    }

    private var movement: some View {
        row { cell in
            moveButton(.straighten, "scope", "Center", "Center and straighten", cell)
                .accessibilityFocused(focus, equals: .center)
            moveButton(.rotateLeft, "rotate.left", "Left", "Rotate left", cell)
            moveButton(.rotateRight, "rotate.right", "Right", "Rotate right", cell)
            moveButton(.zoomOut, "minus.magnifyingglass", "Out", "Zoom out", cell)
            moveButton(.zoomIn, "plus.magnifyingglass", "In", "Zoom in", cell)
        }
    }

    private func moveButton(
        _ command: PaperCommand, _ icon: String, _ name: String,
        _ label: String, _ width: CGFloat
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

    private var footer: some View {
        HStack(spacing: 0) {
            switch tray {
            case .brushes:
                if namesFit {
                    VStack(spacing: 0) {
                        Text("\(kit.settings.size) pt")
                        Text("\(kit.settings.opacity)%")
                    }
                    .font(.caption.weight(.medium)).monospacedDigit()
                    .frame(maxWidth: .infinity)
                }
                footerAction("Adjust", icon: "slider.horizontal.3", action: studio.showAdjust)
                    .accessibilityValue(kit.brush.rawValue)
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
                PaletteMenu(studio: studio, mode: $colorMode, large: layout.largeText)
                    .accessibilityFocused(focus, equals: .palette)
            }
            Button(action: studio.dismissTray) {
                Group {
                    if namesFit {
                        Text("Close").font(.footnote.weight(.semibold))
                    } else {
                        Image(systemName: "xmark").font(.system(size: 19, weight: .semibold))
                    }
                }
                .foregroundStyle(Color.desk(scheme))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Capsule().fill(Color.primary).padding(.vertical, 2))
                .frame(width: namesFit ? 63 : 48)
                .padding(.trailing, 6)
                .contentShape(Rectangle())
            }
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel("Close")
            .accessibilityIdentifier("close-tray")
        }
        .padding(.leading, 6)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func footerAction(_ name: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if namesFit {
                    Text(name).font(.footnote.weight(.semibold))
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

private struct StrokeSample: View {
    let kit: BrushKit
    let brush: Brush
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
            let brush = brush, kit = kit
            if let data = try? await Task.detached(
                priority: .userInitiated,
                operation: {
                    try BrushPreview.image(brush: brush, kit: kit)
                }
            ).value, !Task.isCancelled {
                image = ArtResources.image(
                    data, width: BrushPreview.width * BrushPreview.scale,
                    height: BrushPreview.height * BrushPreview.scale)
            }
        }
    }
}
