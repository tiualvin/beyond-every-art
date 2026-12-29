import SwiftUI

struct LibraryPicks: View {
    let shelf: Bookshelf
    let display: GalleryPresentation
    let layout: GalleryLayout
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(GalleryRouter.self) private var routes
    @Binding var preview: Artwork?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let page = display.featured {
                ContinueCard(shelf: shelf, page: page, layout: layout)
            }
            VStack(spacing: 10) {
                header
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: GalleryLayout.gap) {
                        ForEach(display.picks) { pick in
                            HomeCard(shelf: shelf, pick: pick, layout: layout) {
                                preview = pick.page
                            }
                            .frame(width: layout.cardWidth)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("home-carousel")
                .id(shelf.today.id)
            }
            if shelf.access.premium {
                Label("Gleam Premium is active for this session", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("home-premium-active")
            } else {
                PremiumInvitation(shelf: shelf)
            }
            ForEach(HomeFeature.allCases, id: \.self) { feature in
                FeatureCard(shelf: shelf, feature: feature, width: layout.width)
            }
        }
        .padding(.top, display.featured == nil ? 6 : 16)
    }

    private var header: some View {
        let row =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))
        return row {
            Text("Today & themes")
                .font(.system(.title2, design: .serif, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Menu {
                ForEach(GalleryTab.home.filters, id: \.self) { filter in
                    Button {
                        routes.show(.search(filter))
                    } label: {
                        Text(filter.rawValue)
                    }
                    .accessibilityIdentifier("theme-filter-" + filter.rawValue.lowercased())
                }
            } label: {
                HStack(spacing: 5) {
                    Text("Browse")
                    Image(systemName: "chevron.down").font(.caption.bold())
                }
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: true, vertical: false)
                .frame(minHeight: 44)
            }
            .accessibilityLabel("Browse themes")
            .accessibilityIdentifier("browse-themes")
        }
    }
}

/// Share the same authorization flow between a carousel tap and a locked
/// search result. Dismiss the sheet before opening the editor.
struct PremiumDrawingSheet: ViewModifier {
    let shelf: Bookshelf
    let origin: String
    @Binding var preview: Artwork?
    @State private var pending: Artwork?
    @Environment(\.dappleTheme) private var theme

    func body(content: Content) -> some View {
        content.sheet(item: $preview, onDismiss: openSelection) { page in
            NavigationStack {
                ScrollView {
                    VStack(spacing: 18) {
                        GalleryPaper(shelf: shelf, page: page)
                            .frame(width: 184, height: 224)
                            .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                        Text(page.title).font(.system(.title2, design: .serif, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        PremiumInvitation(shelf: shelf, fromDrawing: true) {
                            pending = page
                            preview = nil
                        }
                    }
                    .frame(maxWidth: 500).padding(18).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("premium-scroll")
                .background(theme.background)
                .navigationTitle("Premium drawing")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { preview = nil }.accessibilityIdentifier("close-premium")
                    }
                }
            }
        }
    }

    private func openSelection() {
        guard let page = pending else { return }
        pending = nil
        shelf.open(page, from: origin)
    }
}

private struct HomeCard: View {
    let shelf: Bookshelf
    let pick: HomePick
    let layout: GalleryLayout
    let showPremium: () -> Void
    @Environment(\.dappleTheme) private var theme
    private var page: Artwork { pick.page }

    private var badge: (title: String, symbol: String) {
        switch pick.action {
        case .unlock: return ("Today · Free with test ad", "play.circle.fill")
        case .premium: return ("Premium", "lock.fill")
        case .color:
            switch page.access {
            case .free: return (page == shelf.today ? "Today · Free" : "Featured · Free", "paintbrush")
            case .rewarded: return ("Today · Unlocked", "lock.open")
            case .premium: return ("Premium", "sparkles")
            }
        }
    }

    @ViewBuilder var body: some View {
        switch pick.action {
        case .color:
            PageButton(shelf: shelf, page: page, prefix: badge.title + ". ", placement: "home-pick-") {
                label
            }
        case .unlock(let reward):
            Button {
                shelf.reward = reward
            } label: {
                label
            }
            .buttonStyle(PressFeedback(pressedScale: 0.985))
            .accessibilityLabel("Today, free with a simulated ad, " + page.title)
            .accessibilityHint("Watch a simulated ad to unlock this drawing.")
            .accessibilityIdentifier("offer-" + page.id)
        case .premium:
            Button(action: showPremium) { label }
                .buttonStyle(PressFeedback(pressedScale: 0.985))
                .accessibilityLabel(page.title + ", Premium drawing")
                .accessibilityHint("View Gleam Premium.")
                .accessibilityIdentifier("premium-" + page.id)
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 6) {
            GalleryPaper(shelf: shelf, page: page, radius: 14, inset: 3)
                .frame(height: layout.railHeight)
            Label(badge.title, systemImage: badge.symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.accent)
                .padding(.top, 3)
            Text(page.title).font(.system(.headline, design: .serif, weight: .bold))
            if shelf.catalog.permits(page) && shelf.catalog[page].needsReview {
                Label("Review save", systemImage: "exclamationmark.circle").font(.caption)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
    }
}

private struct PremiumInvitation: View {
    let shelf: Bookshelf
    var fromDrawing = false
    var activated: () -> Void = {}
    private let plum = Color(rgb: 0x482043)

    var body: some View {
        VStack(spacing: 10) {
            Text("Gleam Premium")
                .font(.system(.title, design: .serif, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text("Color exclusive drawings, create more palettes and design your own book covers.")
                .font(.subheadline)
            #if DEBUG
                Text("Free for this session. No charge or renewal.")
                    .font(.footnote.weight(.semibold))
                Button {
                    shelf.previewPremium = true
                    activated()
                } label: {
                    Text("Start free trial")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(plum, in: RoundedRectangle(cornerRadius: 25))
                }
                .buttonStyle(PressFeedback())
                .accessibilityHint("Try Premium for this session only. No charge or renewal.")
                .accessibilityIdentifier(fromDrawing ? "start-drawing-trial" : "start-home-trial")
                Text("We’ll save your work. You’ll need Premium to reopen these drawings.")
                    .font(.footnote)
            #else
                Text("Trials and purchases aren’t available in this build.")
                    .font(.footnote.weight(.semibold))
            #endif
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.center)
        .foregroundStyle(plum)
        .frame(maxWidth: 390)
        .padding(.horizontal, 30).padding(.vertical, 24)
        .frame(maxWidth: .infinity)
        .background {
            // Curved bands of pigment frame the text like the painted Gleam mark.
            Canvas { context, size in
                let w = size.width, h = size.height
                // The wash reaches farther into the empty margins on iPad.
                let inset = max(30, (w - 390) / 2)
                for _ in 0..<2 {
                    for (index, ink) in [0xF6BE68, 0xEA7787, 0xA765A1].enumerated() {
                        let reach = inset * (1 - CGFloat(index) * 0.32)
                        var stroke = Path()
                        stroke.move(to: CGPoint(x: 0, y: h * 0.84))
                        stroke.addCurve(
                            to: CGPoint(x: reach * 2.8, y: 0),
                            control1: CGPoint(x: reach * 1.6, y: h * 0.48),
                            control2: CGPoint(x: -reach, y: 12))
                        stroke.addLine(to: .zero)
                        stroke.closeSubpath()
                        context.fill(stroke, with: .color(Color(rgb: UInt32(ink))))
                    }
                    context.translateBy(x: w, y: h)
                    context.rotate(by: .degrees(180))
                }
            }
        }
        .background(
            LinearGradient(
                colors: [Color(rgb: 0xFFEFCC), Color(rgb: 0xFBE1F4)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

private enum HomeFeature: String, CaseIterable {
    case cozy, journal, palettes

    var destination: GalleryDestination {
        switch self {
        case .cozy: return .search(.cozy)
        case .journal: return .journal
        case .palettes: return .palettes
        }
    }

    var content: (section: String, title: String, description: String, action: String, tint: UInt32) {
        switch self {
        case .cozy:
            return (
                "In the spotlight", "Slow mornings",
                "From the bakery window to a pot of tea, find a quiet scene to color.", "Browse Cozy", 0xDE8062
            )
        case .journal:
            return (
                "Color your mood", "Today’s Color Journal",
                "Choose a shade for today, jot down a thought or start a drawing.", "Open journal", 0x9080CB
            )
        case .palettes:
            return (
                "Palette workshop", "Mix your own colors",
                "Gather up to seven shades in a palette to use across your drawings.", "My palettes", 0x519B91
            )
        }
    }
}

private struct FeatureCard: View {
    let shelf: Bookshelf
    let feature: HomeFeature
    let width: CGFloat
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let copy = feature.content
        VStack(alignment: .leading, spacing: 10) {
            Text(copy.section.uppercased())
                .font(.caption.weight(.semibold)).tracking(1.6)
                .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            GalleryLink(value: feature.destination) {
                VStack(spacing: 8) {
                    illustration
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .background(
                            LinearGradient(
                                colors: [Color(rgb: copy.tint), theme.panel],
                                startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .clipped()
                        .accessibilityHidden(true)
                    Text(copy.title).font(.system(.title2, design: .serif, weight: .bold))
                        .padding(.horizontal, 16)
                    Text(copy.description).font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: 390).padding(.horizontal, 20)
                    HStack(spacing: 5) {
                        Text(copy.action)
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                    .font(.subheadline.weight(.bold)).foregroundStyle(theme.accent)
                    .frame(minHeight: 44).padding(.bottom, 8)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .background(theme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback(pressedScale: 0.985))
            .accessibilityLabel(copy.title + ". " + copy.action)
            .accessibilityHint(copy.description)
            .accessibilityIdentifier("home-" + feature.rawValue)
        }
    }

    private var sheet: CGFloat { min(154, width * 0.35) }

    @ViewBuilder private var illustration: some View {
        switch feature {
        case .cozy:
            ZStack {
                printCard(.windowSeat).rotationEffect(.degrees(-12)).offset(x: -sheet * 0.72)
                printCard(.teaForTwo).rotationEffect(.degrees(12)).offset(x: sheet * 0.72)
                printCard(.breadDay).rotationEffect(.degrees(-4))
            }
        case .journal:
            PaletteStudy(colors: Palette.all[2].colors)
                .frame(width: sheet, height: sheet * 1.25)
                .overlay { Image(systemName: "moon.stars.fill").font(.largeTitle).foregroundStyle(.white) }
                .overlay(alignment: .leading) {
                    Rectangle().fill(.black.opacity(0.18)).frame(width: 6).padding(.leading, 10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .shadow(color: .black.opacity(0.25), radius: 9, y: 7)
                .rotationEffect(.degrees(-9))
        case .palettes:
            PaletteStudy(colors: Palette.all[shelf.kit.palette].colors)
                .frame(width: sheet * 1.72, height: sheet)
                .padding(7).background(Color.white, in: RoundedRectangle(cornerRadius: 26))
                .shadow(color: .black.opacity(0.2), radius: 9, y: 7)
                .rotationEffect(.degrees(6))
        }
    }

    private func printCard(_ page: Artwork) -> some View {
        GalleryPaper(shelf: shelf, page: page, radius: 9, inset: 2)
            .frame(width: sheet, height: sheet * 1.2)
            .shadow(color: .black.opacity(0.23), radius: 7, y: 4)
    }
}
