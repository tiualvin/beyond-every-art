import SwiftUI

@MainActor extension Appearance {
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light, .pastel, .dawn: return .light
        case .dark, .dusk: return .dark
        }
    }

    var background: Color {
        switch self {
        case .pastel: return Color(rgb: 0xFFF3F5)
        case .dawn: return Color(rgb: 0xFFF7ED)
        case .dusk: return Color(rgb: 0x27213E)
        case .system, .light, .dark: return Color(uiColor: .systemBackground)
        }
    }

    var accent: Color {
        switch self {
        case .pastel: return Color(rgb: 0x8B2855)
        case .dawn: return Color(rgb: 0xA6402D)
        case .dusk: return Color(rgb: 0xDBC6FF)
        case .system, .light, .dark: return .primary
        }
    }

    var panel: Color {
        switch self {
        case .pastel: return Color(rgb: 0xFFFBFC)
        case .dawn: return Color(rgb: 0xFFFCF7)
        case .dusk: return Color(rgb: 0x352D50)
        case .system, .light, .dark: return Color(uiColor: .secondarySystemBackground)
        }
    }
}

private struct DappleThemeKey: EnvironmentKey {
    static let defaultValue = Appearance.system
}

extension EnvironmentValues {
    var dappleTheme: Appearance {
        get { self[DappleThemeKey.self] }
        set { self[DappleThemeKey.self] = newValue }
    }
}
