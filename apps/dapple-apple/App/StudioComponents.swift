import SwiftUI

extension View {
    func studioHeading() -> some View {
        font(.system(.title2, design: .serif, weight: .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    func creativePage(_ title: String, theme: Appearance) -> some View {
        background(theme.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }

    func journalPrivacy() -> some View { modifier(JournalPrivacy()) }

    @ViewBuilder
    func jacketSource(_ id: UUID, in space: Namespace.ID, reduced: Bool) -> some View {
        #if compiler(>=6.0)
            if #available(iOS 18, *), !reduced {
                matchedTransitionSource(id: id, in: space)
            } else {
                self
            }
        #else
            self
        #endif
    }

    @ViewBuilder
    func jacketTransition(_ id: UUID, in space: Namespace.ID, reduced: Bool) -> some View {
        #if compiler(>=6.0)
            if #available(iOS 18, *), !reduced {
                navigationTransition(.zoom(sourceID: id, in: space))
            } else {
                self
            }
        #else
            self
        #endif
    }
}

private struct JournalPrivacy: ViewModifier {
    @Environment(\.scenePhase) private var scene
    @Environment(\.dappleTheme) private var theme

    func body(content: Content) -> some View {
        content
            .privacySensitive()
            .accessibilityHidden(scene != .active)
            .overlay {
                if scene != .active {
                    theme.background.ignoresSafeArea()
                        .overlay { GleamMark() }
                        .transition(.identity)
                        .transaction { $0.animation = nil }
                }
            }
    }
}

struct StoreStatus<Value: Codable & Sendable & Equatable>: View {
    let store: PersonalStore<Value>
    var body: some View {
        if let message = store.message {
            VStack(alignment: .leading, spacing: 6) {
                Label(message, systemImage: "exclamationmark.circle")
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if store.unavailable {
                    Button("Try again") { Task { await store.load() } }
                        .frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if !store.loaded {
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
        }
    }
}

struct FeaturePreview: View {
    let shelf: Bookshelf
    let feature: CreativeAccess.Extra
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(feature.rawValue + " · Premium preview")
                .font(.subheadline.weight(.semibold))
            #if DEBUG
                Text("Try these options until you close Gleam. There’s no charge.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button {
                    shelf.previewPremium = true
                } label: {
                    Text("Try Premium for this session")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
                .accessibilityIdentifier("try-premium")
            #else
                Text("You can explore this design here. Premium purchases aren’t available in this build.")
                    .font(.footnote).foregroundStyle(.secondary)
            #endif
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("premium-preview")
    }
}

struct ColorDisc: View {
    let color: UInt32
    var selected = false
    var diameter: CGFloat = 34
    var body: some View {
        Circle()
            .fill(Color(rgb: color))
            .overlay(Circle().strokeBorder(.primary.opacity(0.18)))
            .frame(width: diameter, height: diameter)
            .overlay {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: diameter * 0.45, weight: .bold))
                        .foregroundStyle(PigmentContrast.prefersBlack(on: color) ? Color.black : Color.white)
                }
            }
            .accessibilityLabel(SwatchName.describe(color))
    }
}

struct PaintDots: View {
    let colors: [UInt32]
    var diameter: CGFloat = 24
    var body: some View {
        HStack(spacing: -diameter / 8) {
            ForEach(colors.indices, id: \.self) { index in
                ColorDisc(color: colors[index], diameter: diameter)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(colors.map(SwatchName.describe).joined(separator: ", "))
    }
}

struct StudioAction: View {
    let title: String
    let symbol: String
    var primary = false
    let perform: () -> Void
    var body: some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 48)
                .padding(.horizontal, 4)
                .foregroundStyle(primary ? Color(uiColor: .systemBackground) : .primary)
                .background(primary ? Color.primary : Color.primary.opacity(0.075), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressFeedback())
    }
}

/// A linked print is either the exact user drawing or an explicit unavailable
/// page. Don't replace missing artwork with a different drawing.
struct LinkedPrint: View {
    let shelf: Bookshelf
    let id: String
    var radius: CGFloat = 6
    @Environment(\.printProofs) private var proofs
    var body: some View {
        if let image = proofs[id] {
            Image(decorative: image, scale: 1).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(rgb: 0xFFFBF2))
        } else if let page = Artwork.page(id: id), shelf.catalog.permits(page) {
            GalleryPaper(shelf: shelf, page: page, radius: radius, inset: 1)
        } else {
            Image(systemName: "photo.badge.exclamationmark")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: radius))
                .accessibilityLabel("Page unavailable")
        }
    }
}
