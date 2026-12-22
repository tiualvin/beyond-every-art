import SwiftUI
import UIKit

enum GalleryDestination: Hashable { case settings, search }

struct LibraryView: View {
    @Bindable var shelf: Bookshelf
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        NavigationStack {
            GeometryReader { window in
                let layout = GalleryLayout(
                    viewport: window.size, tab: shelf.selection.tab,
                    accessibility: type.isAccessibilitySize, largeType: type >= .xxLarge,
                    bottomSafeArea: window.safeAreaInsets.bottom)
                GalleryFeed(shelf: shelf, selection: $shelf.selection, layout: layout)
                    .id(shelf.selection.tab)
                    .transition(.identity)
                    .transaction(value: shelf.selection.tab) { transaction in
                        // Only the dock indicator moves when switching tabs.
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        GalleryDock(selected: shelf.selection.tab, layout: layout, select: select)
                    }
                    // The dock accounts for the home indicator once. Keep the
                    // keyboard and side cutouts under the system's control.
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .background(theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GalleryDestination.self) { destination in
                switch destination {
                case .search:
                    GallerySearch(shelf: shelf, selection: shelf.selection)
                case .settings:
                    settingsPage
                }
            }
        }
    }

    private var settingsPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                SettingsRetry(shelf: shelf)
                SettingsView(shelf: shelf)
            }
            .frame(maxWidth: 620).padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("settings-scroll")
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
    }

    private func select(_ tab: GalleryTab) {
        guard shelf.selection.tab != tab else { return }
        shelf.selection.select(tab)
    }
}

private struct SettingsRetry: View {
    let shelf: Bookshelf

    var body: some View {
        if shelf.settingsIssue {
            Button(action: shelf.saveSettings) {
                Label("Settings weren’t saved. Retry", systemImage: "exclamationmark.circle")
                    .frame(minHeight: 48)
            }
            .accessibilityIdentifier("retry-settings")
        }
    }
}

/// A separate route keeps the original scroll view and its filters intact.
/// Opening and closing an editor leaves this route and its query in place.
private struct GallerySearch: View {
    let shelf: Bookshelf
    @State private var selection: GallerySelection
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    init(shelf: Bookshelf, selection: GallerySelection) {
        self.shelf = shelf
        _selection = State(initialValue: selection)
    }

    var body: some View {
        GeometryReader { window in
            let layout = GalleryLayout(
                viewport: window.size, tab: selection.tab, accessibility: type.isAccessibilitySize,
                largeType: type >= .xxLarge)
            GalleryFeed(shelf: shelf, selection: $selection, layout: layout, searching: true)
        }
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct GalleryDock: View {
    let selected: GalleryTab
    let layout: GalleryLayout
    let select: (GalleryTab) -> Void
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        let side = layout.dockHeight
        let width = layout.tabBarWidth
        HStack(spacing: GalleryLayout.dockGap) {
            if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone {
                PhoneTabBar(selected: selected, select: select)
                    .frame(width: width, height: side)
            } else {
                GalleryTabs(selected: selected, select: select, width: width, height: side)
            }
            NavigationLink(value: GalleryDestination.search) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: side, height: side).contentShape(Circle())
            }
            .buttonStyle(PressFeedback())
            .controlSurface(Circle(), interactive: true)
            .accessibilityLabel("Search " + selected.rawValue)
            .accessibilityIdentifier("open-search")
            .accessibilityShowsLargeContentViewer { Label("Search", systemImage: "magnifyingglass") }
        }
        .symbolRenderingMode(.monochrome)
        .tint(Color.primary)
        .padding(.top, 12).padding(.bottom, layout.dockBottom)
        .frame(maxWidth: .infinity)
        .background {
            // Fade only the scrolling edge. Neither the cards nor the editor
            // have an overlay, and the inset leaves the final credit reachable.
            LinearGradient(
                stops: [
                    .init(color: theme.background.opacity(0), location: 0),
                    .init(color: theme.background, location: 0.66),
                ], startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
    }
}

extension GalleryTab {
    /// Both docks show selection by shape even when there isn't room for labels.
    func dockSymbol(selected: Bool) -> String {
        let symbol: String
        switch self {
        case .library: symbol = "square.grid.2x2"
        case .favorites: symbol = "heart"
        case .studio: symbol = "paintbrush.pointed"
        }
        return selected ? symbol + ".fill" : symbol
    }

    @MainActor
    func makeDockItem(tag: Int) -> UITabBarItem {
        let icon = UIImage(systemName: dockSymbol(selected: false))?.withRenderingMode(.alwaysTemplate)
        let filled = UIImage(systemName: dockSymbol(selected: true))?.withRenderingMode(.alwaysTemplate)
        let item = UITabBarItem(title: rawValue, image: icon, selectedImage: filled)
        item.tag = tag
        item.largeContentSizeImage = icon
        item.accessibilityIdentifier = "tab-" + rawValue.lowercased()
        return item
    }
}

/// UIKit owns touch tracking, selection feedback and Reduce Motion. A standalone
/// bar lets the gallery replace its content without a controller transition.
private struct PhoneTabBar: UIViewRepresentable {
    let selected: GalleryTab
    let select: (GalleryTab) -> Void

    @MainActor final class Coordinator: NSObject, UITabBarDelegate {
        var select: (GalleryTab) -> Void

        init(select: @escaping (GalleryTab) -> Void) { self.select = select }

        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            let tabs = GalleryTab.allCases
            guard tabs.indices.contains(item.tag) else { return }
            select(tabs[item.tag])
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(select: select) }

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar(frame: .zero)
        bar.tintColor = .label
        bar.unselectedItemTintColor = .label
        let items = GalleryTab.allCases.enumerated().map { index, tab in
            tab.makeDockItem(tag: index)
        }
        bar.setItems(items, animated: false)
        bar.delegate = context.coordinator
        return bar
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        context.coordinator.select = select
        bar.isUserInteractionEnabled = context.environment.isEnabled
        // Sync initial selection and routes such as Browse Library. Reassigning
        // the current item during a tap would interrupt the system indicator.
        guard let index = GalleryTab.allCases.firstIndex(of: selected),
            let item = bar.items?[index], bar.selectedItem !== item
        else { return }
        if context.environment.accessibilityReduceMotion {
            UIView.performWithoutAnimation { bar.selectedItem = item }
        } else {
            bar.selectedItem = item
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITabBar, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: 0))
        return CGSize(width: width, height: max(44, proposal.height ?? size.height))
    }
}

private struct GalleryTabs: View {
    let selected: GalleryTab
    let select: (GalleryTab) -> Void
    let width: CGFloat
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @ScaledMetric(relativeTo: .caption) private var slotWidth: CGFloat = 65

    var body: some View {
        let tabs = GalleryTab.allCases
        let slot = (width - 6) / CGFloat(tabs.count)
        let labels = slot >= slotWidth && height >= 56 && slotWidth < 85
        let index = tabs.firstIndex(of: selected) ?? 0
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let active = selected == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: tab.dockSymbol(selected: active))
                            .font(.system(size: 21, weight: .medium))
                            .frame(width: 26, height: 26)
                        if labels {
                            Text(tab.rawValue)
                                .font(.caption.weight(active ? .bold : .medium))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(.primary)
                    .frame(width: slot, height: height - 6)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(tab.rawValue)
                .accessibilityIdentifier("tab-" + tab.rawValue.lowercased())
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityShowsLargeContentViewer {
                    Label(tab.rawValue, systemImage: tab.dockSymbol(selected: active))
                }
            }
        }
        .buttonStyle(.plain)
        .background(alignment: .leading) {
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .overlay {
                    if contrast == .increased || differentiate {
                        Capsule().strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.5)
                    }
                }
                .frame(width: slot, height: height - 6)
                .padding(.leading, CGFloat(index) * slot)
                .animation(reduceMotion ? nil : GleamMotion.selection, value: selected)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(3)
        .controlSurface(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }
}

private struct GalleryFeed: View {
    let shelf: Bookshelf
    @Binding var selection: GallerySelection
    let layout: GalleryLayout
    var searching = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var vertical

    var body: some View {
        let display = GalleryPresentation(
            selection, catalog: shelf.catalog, today: shelf.today,
            offersTestAds: shelf.offersTestAds, searching: searching)
        // Keep one Settings link outside the scroll view. Neither the sticky
        // filters nor the transition between subjects and levels can move it.
        VStack(spacing: 0) {
            GalleryHeader(selection: $selection, count: display.count, searching: searching, busy: shelf.busy)
                .frame(width: layout.headerWidth)
                .padding(.top, GalleryLayout.headerTop)
            feed(display)
        }
    }

    private func feed(_ display: GalleryPresentation) -> some View {
        // In a short window or with very large text, let filters scroll away
        // so the controls never take permanent space from the art.
        let pin = vertical != .compact && !type.isAccessibilitySize
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: pin ? [.sectionHeaders] : []) {
                    if !searching {
                        SettingsRetry(shelf: shelf)
                        if selection.tab == .library {
                            picks(display, scroll: proxy)
                                .padding(.bottom, 16)
                        }
                    }
                    // A pinned header moves with the scroll view. Keep a stable
                    // target immediately before it for theme and filter jumps.
                    Color.clear.frame(height: 1).id("gallery-filters").accessibilityHidden(true)
                    Section {
                        drawings(display)
                    } header: {
                        GalleryFilters(selection: $selection, searching: searching)
                            .padding(.top, 8).padding(.bottom, 14)
                            .frame(maxWidth: .infinity)
                            .background(theme.background)
                    }
                }
                .frame(width: layout.width)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("gallery-scroll")
            .onChange(of: selection.query) { _, _ in
                if searching { proxy.scrollTo("gallery-filters", anchor: .top) }
            }
            .onChange(of: selection.filter) { _, _ in
                if selection.tab == .library { showGrid(proxy) }
            }
        }
    }

    private func showGrid(_ proxy: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : GleamMotion.disclosure) {
            proxy.scrollTo("gallery-filters", anchor: .top)
        }
    }

    private func picks(_ display: GalleryPresentation, scroll: ScrollViewProxy) -> some View {
        let full = display.featured != nil && display.daily != nil && display.bonus
        return LibraryPicks(shelf: shelf, display: display, layout: layout) { filter in
            if selection.filter == filter {
                showGrid(scroll)
            } else {
                selection.chooseSubject(filter)
            }
        }
        .frame(minHeight: full ? layout.landingHeight : nil, alignment: .top)
    }

    @ViewBuilder private func drawings(_ display: GalleryPresentation) -> some View {
        ForEach(display.sections) { section in
            if !section.id.isEmpty && (selection.filter == .allLevels || !selection.byLevel) {
                HStack(alignment: .firstTextBaseline) {
                    Text(section.id).font(.system(.title2, design: .serif, weight: .bold))
                    Spacer()
                    if selection.byLevel {
                        Text(section.pages.count == 1 ? "1 page" : "\(section.pages.count) pages")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.bottom, 12)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: GalleryLayout.gap, alignment: .top),
                    count: layout.columns),
                alignment: .leading, spacing: 20
            ) {
                ForEach(section.pages) { page in
                    GalleryCard(shelf: shelf, page: page, height: layout.tileHeight)
                }
            }
            .padding(.bottom, 12)
        }
        if display.count == 0 { emptyResults }
        if selection.tab == .studio && display.count > 0 && !shelf.settingsIssue {
            Label(shelf.savingSettings ? "Saving…" : "Saved on this device", systemImage: "iphone")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
        }
    }

    private var emptyResults: some View {
        ContentUnavailableView {
            VStack(spacing: 22) {
                if emptyShelf {
                    Image(decorative: selection.tab == .favorites ? "garden-anemones" : "tea-for-two")
                        .resizable().scaledToFit()
                        .frame(width: 88, height: 116)
                        .padding(8)
                        .background(Color(rgb: 0xFFFBF2), in: RoundedRectangle(cornerRadius: 8))
                        .shadow(color: .black.opacity(0.11), radius: 8, y: 5)
                        .accessibilityHidden(true)
                }
                Text(emptyTitle)
                    .font(.system(.title2, design: .serif, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("empty-title")
            }
        } description: {
            Text(emptyMessage)
        } actions: {
            if !selection.query.isEmpty || selection.filter != selection.choices.first {
                SecondaryAction(title: "Reset filters") { selection.resetSearch() }
                    .accessibilityIdentifier("reset-filters")
            } else if !searching {
                SecondaryAction(title: "Browse Library") { selection.select(.library) }
                    .accessibilityIdentifier("browse-library")
            }
        }
        .frame(maxWidth: 375)
        .frame(maxWidth: .infinity)
    }

    private var emptyShelf: Bool {
        selection.query.isEmpty && selection.filter == selection.choices.first
            && (selection.tab == .studio || selection.tab == .favorites)
    }

    private var emptyTitle: String {
        if !selection.query.isEmpty { return "No matching drawings" }
        if !emptyShelf { return "No drawings here" }
        return selection.tab == .favorites ? "No favorites yet" : "No drawings in progress"
    }

    private var emptyMessage: String {
        if !selection.query.isEmpty { return "Try another subject, artist or title." }
        if selection.tab == .favorites && shelf.kit.favorites.isEmpty {
            return "Choose Add to Favorites from a drawing’s page menu."
        }
        switch selection.filter {
        case .finished: return "Choose Mark as finished in a drawing’s page menu."
        case .unstarted: return "You’ve started every favorite."
        case .inProgress: return "Open a drawing and add a little color to see it here."
        case .collections: return "Your drawings will appear here by collection as you color."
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
