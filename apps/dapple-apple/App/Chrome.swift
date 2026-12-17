import SwiftUI

extension Color {
    static func desk(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.067, green: 0.067, blue: 0.074) : .white
    }

    init(rgb: UInt32) {
        self.init(
            .sRGB, red: Double((rgb >> 16) & 255) / 255,
            green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

/// One material per floating surface. A group of controls shares its glass
/// so a color swatch, a selected tool, or Undo never samples a second pane.
private struct ControlSurface<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dappleTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var solid

    @ViewBuilder
    func body(content: Content) -> some View {
        // Xcode 16 still builds the iOS 17 path without importing iOS 26 symbols.
        #if compiler(>=6.2)
            if #available(iOS 26.0, *), !solid, contrast != .increased {
                let glass = interactive && !reduceMotion ? Glass.regular.interactive() : Glass.regular
                if theme.deskColor != nil {
                    content.glassEffect(glass.tint(theme.accent.opacity(0.09)), in: shape)
                } else {
                    content.glassEffect(glass, in: shape)
                }
            } else {
                fallback(content)
            }
        #else
            fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    if !solid && contrast != .increased { shape.fill(.regularMaterial) }
                    shape.fill(
                        (theme.deskColor != nil
                            ? theme.panel : (scheme == .dark ? Color(white: 0.14) : Color.white))
                            .opacity(solid || contrast == .increased ? 1 : 0.63))
                    shape.stroke(Color.primary.opacity(contrast == .increased ? 0.48 : 0.14), lineWidth: 0.8)
                }
                .shadow(color: .black.opacity(scheme == .dark ? 0.26 : 0.11), radius: 9, x: 0, y: 3)
                .allowsHitTesting(false)
            }
    }
}

struct PressFeedback: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.67 : 1) : 0.36)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension View {
    func controlSurface<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(ControlSurface(shape: shape, interactive: interactive))
    }

    /// Keep the controls in one glass pass, without joining the two bottom
    /// capsules. The drawing surface itself lives outside this container.
    @ViewBuilder
    func controlGlassGroup() -> some View {
        #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 0) { self }
            } else {
                self
            }
        #else
            self
        #endif
    }

    func primaryAction() -> some View {
        font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(Color(uiColor: .systemBackground))
            .background(Color.primary, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
            .contentShape(Rectangle())
    }

    func placed(in rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
    }
}

/// Put the minimum size and hit shape on the label itself so the button
/// receives taps anywhere in its visible row, including the padding.
struct SecondaryAction: View {
    let title: String
    let action: () -> Void
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(minWidth: 48, maxWidth: .infinity, minHeight: 48)
                .background(theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 22))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
    }
}
