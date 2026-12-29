import SwiftUI

struct AdjustTray: View {
    let studio: Studio
    let layout: EditorLayout
    let focus: EditorFocusBinding
    private var settings: BrushSettings { studio.kit.settings }

    var body: some View {
        if layout.largeText {
            ScrollView {
                VStack(spacing: 12) {
                    sizeControl
                    opacity
                    pressure
                    lines
                }
                .padding(.horizontal, 18).padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    sizeControl
                    opacity
                }
                .frame(maxHeight: .infinity)
                Divider()
                HStack(spacing: 12) {
                    pressure; lines
                }
                .frame(maxHeight: .infinity)
                .padding(.horizontal, 6)
            }
            .padding(.horizontal, 8)
        }
    }

    private var sizeControl: some View {
        HStack(spacing: 0) {
            Button {
                step(-1)
            } label: {
                stepIcon("minus")
            }
            .disabled(settings.size == 1)
            .accessibilityIdentifier("smaller")
            .accessibilityLabel("Decrease brush size")
            .accessibilityValue("\(settings.size) points")
            VStack(spacing: 0) {
                Text("Size").font(layout.largeText ? .callout : .caption)
                Text("\(settings.size) pt").font(layout.largeText ? .headline : .subheadline.weight(.semibold))
                    .monospacedDigit()
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("size-value")
            .accessibilityFocused(focus, equals: .size)
            Button {
                step(1)
            } label: {
                stepIcon("plus")
            }
            .disabled(settings.size == 56)
            .accessibilityIdentifier("larger")
            .accessibilityLabel("Increase brush size")
            .accessibilityValue("\(settings.size) points")
        }
        .frame(maxWidth: .infinity)
    }

    private func stepIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .medium))
            .frame(width: 34, height: 34)
            .background(Color.primary.opacity(0.075), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private func step(_ delta: Int) {
        studio.editKit { $0.settings.size = min(56, max(1, $0.settings.size + delta)) }
    }

    private var opacity: some View {
        LevelControl(
            name: "Opacity", range: 5...100, suffix: "%", large: layout.largeText,
            value: Binding(
                get: { settings.opacity },
                set: { value in
                    studio.editKit { $0.settings.opacity = value }
                }))
    }

    private var pressure: some View {
        Toggle(
            "Pressure",
            isOn: Binding(
                get: { studio.kit.pressure },
                set: { on in
                    studio.editKit { $0.pressure = on }
                })
        )
        .font(layout.largeText ? .body : .footnote.weight(.medium))
        .toggleStyle(TraySwitch())
        .accessibilityIdentifier("pressure")
    }

    private var lines: some View {
        Toggle(
            isOn: Binding(
                get: { studio.kit.insideLines },
                set: { on in
                    studio.editKit { $0.insideLines = on }
                })
        ) {
            Text("Stay inside the lines")
                .font(layout.largeText ? .body : .caption.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(TraySwitch())
        .accessibilityLabel("Stay inside the lines")
        .accessibilityIdentifier("stay-inside")
    }
}

/// The entire labeled row is one control, including the space around the
/// thumb. The track and thumb swap contrast in Dark Mode.
private struct TraySwitch: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                configuration.label
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Capsule()
                    .fill(Color.primary.opacity(configuration.isOn ? 1 : 0.12))
                    .overlay(Capsule().stroke(Color.primary.opacity(0.45), lineWidth: 1))
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(configuration.isOn ? Color.desk(scheme) : Color.primary)
                            .frame(width: 20, height: 20).padding(3)
                    }
                    .frame(width: 44, height: 26)
                    .animation(reduceMotion ? nil : GleamMotion.selection, value: configuration.isOn)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// A native slider inside vertical scrollers leaves the label free to scroll.
/// The fixed, compact tray has room for one 44 pt combined control.
struct LevelControl: View {
    let name: String
    let range: ClosedRange<Int>
    let suffix: String
    let large: Bool
    @Binding var value: Int
    var trackColors: [Color]? = nil
    @Environment(\.layoutDirection) private var direction

    private var fraction: CGFloat {
        CGFloat(value - range.lowerBound) / CGFloat(range.upperBound - range.lowerBound)
    }

    private var caption: some View {
        HStack(spacing: 4) {
            Text(name)
            Spacer(minLength: 0)
            Text("\(value)\(suffix)").monospacedDigit().fontWeight(.semibold)
        }
        .font(large ? .callout : .caption)
        .padding(.horizontal, 8)
    }

    var body: some View {
        if large {
            VStack(spacing: 0) {
                caption.accessibilityHidden(true)
                Slider(
                    value: Binding(
                        get: { Double(value) },
                        set: { value = Int($0.rounded()) }),
                    in: Double(range.lowerBound)...Double(range.upperBound), step: 1
                )
                .frame(minHeight: 44)
                .accessibilityLabel(name)
                .accessibilityIdentifier(name.lowercased())
                .accessibilityValue("\(value)\(suffix)")
            }
        } else {
            compact
        }
    }

    private var compact: some View {
        VStack(spacing: 1) {
            caption
            GeometryReader { proxy in
                let length = max(1, proxy.size.width - 24)
                ZStack(alignment: .leading) {
                    if let trackColors {
                        Capsule()
                            .fill(LinearGradient(colors: trackColors, startPoint: .leading, endPoint: .trailing))
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.23), lineWidth: 1))
                            .frame(width: length, height: 7)
                            .offset(x: 12)
                    } else {
                        Capsule().fill(Color.primary.opacity(0.48))
                            .frame(width: length, height: 5)
                            .offset(x: 12)
                        Capsule().fill(Color.primary)
                            .frame(width: fraction * length, height: 5)
                            .offset(x: 12)
                    }
                    Circle().fill(trackColors == nil ? Color.primary : Color.white)
                        .overlay(Circle().strokeBorder(.black.opacity(trackColors == nil ? 0 : 0.48), lineWidth: 1))
                        .frame(width: 20, height: 20)
                        .offset(x: 2 + fraction * length)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .frame(height: 23)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .overlay {
            GeometryReader { proxy in
                Color.clear.contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0).onChanged { drag in
                            let relative = min(1, max(0, (drag.location.x - 12) / max(1, proxy.size.width - 24)))
                            let u = direction == .rightToLeft ? 1 - relative : relative
                            let next =
                                range.lowerBound + Int((CGFloat(range.upperBound - range.lowerBound) * u).rounded())
                            if next != value { value = next }
                        })
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityIdentifier(name.lowercased())
        .accessibilityValue("\(value)\(suffix)")
        .focusable()
        .onKeyPress(.leftArrow) {
            value = max(range.lowerBound, value - 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            value = min(range.upperBound, value + 1)
            return .handled
        }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(range.upperBound, value + 5)
            case .decrement: value = max(range.lowerBound, value - 5)
            @unknown default: break
            }
        }
    }
}
