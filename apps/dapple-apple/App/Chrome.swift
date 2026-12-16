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

private struct FrostedSurface<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var solid

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    if !solid && contrast != .increased { shape.fill(.regularMaterial) }
                    shape.fill(
                        (scheme == .dark ? Color(white: 0.14) : Color.white)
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
    func frosted<S: Shape>(_ shape: S) -> some View {
        modifier(FrostedSurface(shape: shape))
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
