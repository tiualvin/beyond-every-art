import SwiftUI

struct LibraryView: View {
    @Bindable var shelf: Bookshelf
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { window in
            let layout = GalleryLayout(
                viewport: window.size, tab: shelf.selection.tab,
                accessibility: type.isAccessibilitySize, largeType: type >= .xxLarge)
            ScrollView {
                VStack(spacing: 14) {
                    if shelf.settingsIssue {
                        Button(action: shelf.saveSettings) {
                            Label("Settings weren’t saved. Retry", systemImage: "exclamationmark.circle")
                                .frame(minHeight: 48)
                        }
                        .accessibilityIdentifier("retry-settings")
                    }
                    if shelf.selection.tab == .settings {
                        SettingsView(shelf: shelf)
                            .frame(maxWidth: 620)
                    } else {
                        GalleryView(shelf: shelf, layout: layout)
                    }
                }
                .frame(width: layout.width)
                .padding(.top, 8).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("gallery-scroll")
            .id(shelf.selection.tab)
            .transition(.identity)
        }
        // Reset the scroll view immediately, even inside an animated parent.
        // The dock lives outside this transaction.
        .transaction(value: shelf.selection.tab) { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GalleryTabs(selected: shelf.selection.tab) { tab in
                guard shelf.selection.tab != tab else { return }
                shelf.selection.select(tab)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4).padding(.bottom, 2)
        }
    }
}

private struct GalleryTabs: View {
    let selected: GalleryTab
    let select: (GalleryTab) -> Void
    @Environment(\.dappleTheme) private var theme
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate

    var body: some View {
        let compact = vertical == .compact
        let icon: CGFloat = compact ? 22 : 28
        HStack(spacing: 0) {
            ForEach(GalleryTab.allCases) { tab in
                let active = selected == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: 1) {
                        Image(tab.rawValue.lowercased()).renderingMode(.original)
                            .resizable().scaledToFit().frame(width: icon, height: icon)
                        Text(tab.rawValue)
                            .font(.caption.weight(active ? .bold : .medium))
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                            .lineLimit(1).minimumScaleFactor(0.65)
                            .padding(.horizontal, 8)
                    }
                    .foregroundStyle(active ? theme.accent : Color.primary)
                    // Keep the caption clear of the curved edge in narrow windows.
                    .padding(.top, 1).padding(.bottom, 5)
                    .frame(minWidth: 44, maxWidth: .infinity, minHeight: compact ? 44 : 50)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(tab.rawValue)
                .accessibilityIdentifier("tab-" + tab.rawValue.lowercased())
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(tab.rawValue) }
            }
        }
        .buttonStyle(.plain)
        .background {
            GeometryReader { track in
                let tabs = GalleryTab.allCases
                let width = track.size.width / CGFloat(tabs.count)
                let index = tabs.firstIndex(of: selected) ?? 0
                Capsule()
                    .fill(theme.accent.opacity(0.12))
                    .overlay {
                        if contrast == .increased || differentiate {
                            Capsule().strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.5)
                        }
                    }
                    .frame(width: width, height: track.size.height)
                    .position(x: (CGFloat(index) + 0.5) * width, y: track.size.height / 2)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selected)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .padding(3)
        .frame(maxWidth: 440)
        .controlSurface(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }
}

private struct GalleryView: View {
    @Bindable var shelf: Bookshelf
    let layout: GalleryLayout

    var body: some View {
        let selection = shelf.selection
        let display = GalleryPresentation(
            selection, catalog: shelf.catalog, today: shelf.today, offersTestAds: shelf.offersTestAds)
        VStack(alignment: .leading, spacing: 12) {
            if selection.tab != .library {
                Text(selection.tab.rawValue).galleryTitle()
            }
            GalleryHeader(shelf: shelf, layout: layout, page: display.featured)
            GalleryFilters(shelf: shelf)
            if let daily = display.daily {
                SpecialPage(shelf: shelf, page: daily)
            }
            ForEach(display.sections) { section in
                if !section.id.isEmpty {
                    HStack(alignment: .firstTextBaseline) {
                        Text(section.id).font(.system(.title2, design: .serif, weight: .bold))
                        Spacer()
                        if selection.byLevel {
                            Text(section.pages.count == 1 ? "1 page" : "\(section.pages.count) pages")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 6)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                }
                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: GalleryLayout.gap, alignment: .top),
                        count: layout.columns),
                    alignment: .leading, spacing: 18
                ) {
                    ForEach(section.pages) { page in
                        GalleryCard(shelf: shelf, page: page, height: layout.tileHeight)
                    }
                }
                .padding(.bottom, 8)
            }
            if display.bonus {
                SpecialPage(shelf: shelf, page: .moonriseCove)
            }
            if display.count == 0 {
                ContentUnavailableView {
                    Label("No drawings here", systemImage: selection.tab == .favorites ? "heart" : "paintbrush")
                } description: {
                    Text(emptyMessage)
                } actions: {
                    if !selection.query.isEmpty || selection.filter != selection.choices.first {
                        SecondaryAction(title: "Reset filters") { shelf.selection.resetSearch() }
                    } else {
                        SecondaryAction(title: "Browse Library") { shelf.selection.select(.library) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if selection.tab == .studio && display.count > 0 && !shelf.settingsIssue {
                Label(shelf.savingSettings ? "Saving…" : "Saved on this device", systemImage: "iphone")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
        }
    }

    private var emptyMessage: String {
        if !shelf.selection.query.isEmpty { return "Try a different subject, collection or title." }
        if shelf.selection.tab == .favorites && shelf.kit.favorites.isEmpty {
            return "Use a drawing’s page menu to add it to Favorites."
        }
        switch shelf.selection.filter {
        case .finished: return "Choose Mark as finished in a drawing’s page menu."
        case .unstarted: return "You’ve started every favorite."
        case .inProgress: return "Open a drawing and add a little color to see it here."
        default: return "Try a different filter."
        }
    }
}

extension View {
    func galleryTitle() -> some View {
        font(.system(.largeTitle, design: .serif, weight: .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
