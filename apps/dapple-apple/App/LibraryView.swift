import Observation
import SwiftUI

enum GalleryDestination: Hashable { case settings, journal, bookshelf, palettes, search(PageFilter) }

/// Search shares the outer stack with Settings, the Journal and Bookshelf.
/// The underlying library selection stays untouched throughout the visit.
@Observable final class GalleryRouter {
    var path = NavigationPath()

    func show(_ destination: GalleryDestination) {
        path.append(destination)
    }
}

/// The tab controller and the rest of the app use the same navigation stack,
/// even when the tapped button belongs to a child hosting controller.
struct GalleryLink<Label: View>: View {
    let value: GalleryDestination
    @ViewBuilder let label: () -> Label
    @Environment(GalleryRouter.self) private var routes

    var body: some View {
        Button {
            routes.show(value)
        } label: {
            label()
        }
    }
}

struct LibraryView: View {
    @Bindable var shelf: Bookshelf
    @State private var routes = GalleryRouter()
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        NavigationStack(path: $routes.path) {
            gallery
                .background(theme.background.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: GalleryDestination.self) { destination in
                    switch destination {
                    case .search(let subject):
                        GallerySearch(shelf: shelf, subject: subject)
                    case .journal:
                        ColorJournalView(shelf: shelf)
                    case .bookshelf:
                        MyBookshelfView(shelf: shelf)
                    case .palettes:
                        MyPalettesView(shelf: shelf)
                    case .settings:
                        settingsPage
                    }
                }
        }
        .environment(routes)
    }

    @ViewBuilder private var gallery: some View {
        #if compiler(>=6.2)
            if #available(iOS 26, *) {
                SystemGallery(shelf: shelf, routes: routes)
                    .ignoresSafeArea(.container)
                    .sensoryFeedback(.selection, trigger: shelf.selection.tab) { old, new in
                        old != new && shelf.kit.haptics
                    }
            } else {
                fallbackGallery
            }
        #else
            fallbackGallery
        #endif
    }

    private var fallbackGallery: some View {
        GeometryReader { window in
            let layout = GalleryLayout(
                viewport: window.size, tab: shelf.selection.tab,
                accessibility: type.isAccessibilitySize, largeType: type >= .xxLarge,
                bottomSafeArea: window.safeAreaInsets.bottom)
            // Let artwork move behind both panes. Reserve room to scroll
            // the last control above the dock, without clipping the feed.
            ZStack(alignment: .bottom) {
                GalleryFeed(
                    shelf: shelf, selection: $shelf.selection, layout: layout,
                    bottomClearance: layout.dockClearance
                )
                .id(shelf.selection.tab)
                .transition(.identity)
                .transaction(value: shelf.selection.tab) { transaction in
                    // Only the dock indicator moves when switching tabs.
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
                HStack(spacing: GalleryLayout.dockGap) {
                    GalleryTabs(selected: shelf.selection.tab, select: select, layout: layout)
                    Button {
                        routes.show(.search(.all))
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 23, weight: .medium))
                            .frame(width: layout.dockHeight, height: layout.dockHeight)
                            .contentShape(Circle())
                    }
                    .buttonStyle(PressFeedback())
                    .controlSurface(Circle(), interactive: true, floating: true)
                    .accessibilityLabel("Search")
                    .accessibilityIdentifier("open-search")
                    .accessibilityShowsLargeContentViewer { Label("Search", systemImage: "magnifyingglass") }
                }
                .symbolRenderingMode(.monochrome)
                .tint(Color.primary)
                .padding(.bottom, layout.dockBottom)
                .frame(maxWidth: .infinity)
                .sensoryFeedback(.selection, trigger: shelf.selection.tab) { old, new in
                    old != new && shelf.kit.haptics
                }
            }
            // Count the home indicator only once and respect side cutouts.
            .ignoresSafeArea(.container, edges: .bottom)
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

extension GalleryTab {
    /// Selection is visible by shape even when there isn't room for labels.
    func dockSymbol(selected: Bool) -> String {
        let symbol: String
        switch self {
        case .home: symbol = "house"
        case .library: symbol = "books.vertical"
        case .studio: symbol = "paintbrush.pointed"
        }
        return selected ? symbol + ".fill" : symbol
    }
}

private struct GalleryTabs: View {
    let selected: GalleryTab
    let select: (GalleryTab) -> Void
    let layout: GalleryLayout
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.layoutDirection) private var direction
    @ScaledMetric(relativeTo: .caption2) private var labelWidth: CGFloat = 51
    @ScaledMetric(relativeTo: .caption2) private var labelSize: CGFloat = GalleryLayout.dockLabelSize
    @GestureState private var tracking: GalleryTab?

    var body: some View {
        let tabs = GalleryTab.allCases
        let labels = !type.isAccessibilitySize && layout.tabHeight >= 56 && layout.tabWidth >= labelWidth
        let highlighted = tracking ?? selected
        let index = tabs.firstIndex(of: highlighted) ?? 0
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let active = selected == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.dockSymbol(selected: active))
                            .font(.system(size: GalleryLayout.dockSymbolSize, weight: .medium))
                            .frame(width: 30, height: 25)
                        if labels {
                            Text(tab.rawValue)
                                .font(.system(size: min(13, labelSize), weight: active ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.9)
                        }
                    }
                    .foregroundStyle(.primary)
                    .frame(width: layout.tabWidth, height: layout.tabHeight)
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
        .highPriorityGesture(slide)
        .background(alignment: .leading) {
            Capsule()
                .fill(Color.primary.opacity(0.12))
                .overlay {
                    if contrast == .increased || differentiate {
                        Capsule().strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.5)
                    }
                }
                .frame(width: layout.tabWidth, height: layout.tabHeight)
                .padding(.leading, CGFloat(index) * layout.tabWidth)
                .animation(reduceMotion ? nil : GleamMotion.selection, value: highlighted)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(GalleryLayout.dockInset)
        .controlSurface(Capsule(), floating: true)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityLabel("Sections")
    }

    /// A tap is a normal Button activation. Sliding previews the destination
    /// without changing the page until release. Leaving the pill cancels it.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 10)
            .updating($tracking) { value, state, _ in
                state = layout.tab(at: value.location, rightToLeft: direction == .rightToLeft)
            }
            .onEnded { value in
                if let tab = layout.tab(at: value.location, rightToLeft: direction == .rightToLeft) {
                    select(tab)
                }
            }
    }
}

/// A separate stack entry gives Search its own scroll position, query and
/// subject/level selection. Going to Settings or coloring retains all three.
private struct GallerySearch: View {
    let shelf: Bookshelf
    @State private var selection: GallerySelection
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    init(shelf: Bookshelf, subject: PageFilter) {
        self.shelf = shelf
        _selection = State(initialValue: .search(subject: subject))
    }

    var body: some View {
        GeometryReader { window in
            let layout = GalleryLayout(
                viewport: window.size, tab: .home, accessibility: type.isAccessibilitySize,
                largeType: type >= .xxLarge)
            GalleryFeed(shelf: shelf, selection: $selection, layout: layout)
        }
        .background(theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct GalleryFeed: View {
    let shelf: Bookshelf
    @Binding var selection: GallerySelection
    let layout: GalleryLayout
    var bottomClearance: CGFloat = 0
    @Environment(GalleryRouter.self) private var routes
    @FocusState private var typing: Bool
    @State private var preview: Artwork?
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var vertical

    var body: some View {
        let display = GalleryPresentation(
            selection, catalog: shelf.catalog, today: shelf.today,
            offersTestAds: shelf.offersTestAds)
        // Keep one Settings link outside the scroll view. Neither the sticky
        // filters nor the transition between subjects and levels can move it.
        VStack(spacing: 0) {
            if !selection.searching || !typing || vertical != .compact {
                GalleryHeader(selection: selection)
                    .frame(width: layout.headerWidth)
                    .padding(.top, layout.titleInset)
            }
            if selection.tab == .studio {
                StudioLanding(shelf: shelf, bottomClearance: bottomClearance)
            } else {
                GeometryReader { available in
                    feed(display, height: available.size.height)
                }
                if selection.searching {
                    // This row is outside the scroll view, in the keyboard's
                    // safe area. SwiftUI tracks interactive keyboard dismissal.
                    searchDock
                        .frame(width: layout.width)
                        .padding(.vertical, vertical == .compact ? 4 : 8)
                }
            }
        }
        .modifier(
            PremiumDrawingSheet(shelf: shelf, origin: selection.searching ? "Search" : "Home", preview: $preview))
    }

    private func feed(_ display: GalleryPresentation, height: CGFloat) -> some View {
        let pin = !selection.isHome && vertical != .compact && !type.isAccessibilitySize && height > 300
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: pin ? [.sectionHeaders] : []) {
                    SettingsRetry(shelf: shelf)
                    if selection.isHome {
                        LibraryPicks(shelf: shelf, display: display, layout: layout, preview: $preview)
                    } else {
                        if selection.searching {
                            Color.clear.frame(height: 1).id("search-start").accessibilityHidden(true)
                        } else {
                            LibraryScopePicker(selection: $selection).padding(.top, 12)
                        }
                        Section {
                            drawings(display)
                        } header: {
                            GalleryFilters(selection: $selection)
                                .padding(.top, 8).padding(.bottom, 14)
                                .frame(maxWidth: .infinity)
                                .background(theme.background)
                        }
                    }
                }
                .frame(width: layout.width)
                .padding(.bottom, bottomClearance + 24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("gallery-scroll")
            .onChange(of: selection.filter) { _, _ in
                guard selection.searching else { return }
                typing = false
                proxy.scrollTo("search-start", anchor: .top)
            }
            .onChange(of: selection.query) { _, _ in
                if selection.searching { proxy.scrollTo("search-start", anchor: .top) }
            }
            .onChange(of: shelf.busy) { _, busy in
                if busy { typing = false }
            }
            .onChange(of: routes.path.count) { _, _ in typing = false }
        }
    }

    // Keep the keyboard down until an explicit tap. Search is also the
    // browsing destination for people who only want to see the grid.
    private var searchDock: some View {
        HStack(spacing: 8) {
            searchField
                .controlSurface(Capsule(), floating: true)
            if typing {
                Button {
                    typing = false
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.body.weight(.medium))
                        .frame(width: 48, height: 48).contentShape(Circle())
                }
                .buttonStyle(PressFeedback())
                .controlSurface(Circle(), interactive: true, floating: true)
                .accessibilityLabel("Hide keyboard")
                .accessibilityIdentifier("hide-search-keyboard")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-dock")
    }

    private var searchField: some View {
        HStack(spacing: 0) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.medium)).foregroundStyle(.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
                .onTapGesture { typing = true }
                .accessibilityHidden(true)
            TextField("Search drawings", text: $selection.query)
                .focused($typing).submitLabel(.search)
                .textFieldStyle(.plain)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .onSubmit { typing = false }
                .frame(minHeight: 50)
                .accessibilityLabel("Search drawings")
                .accessibilityHint("Search by subject, collection, title or artist.")
                .accessibilityIdentifier("search-drawings")
            if !selection.query.isEmpty {
                Button {
                    selection.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("clear-search")
            }
        }
        .padding(.leading, 2).padding(.trailing, selection.query.isEmpty ? 16 : 4)
    }

    @ViewBuilder private func drawings(_ display: GalleryPresentation) -> some View {
        if let all = display.broaderCount {
            Button {
                selection.showAllMatches()
            } label: {
                HStack(spacing: 8) {
                    let scope = selection.filter.rawValue
                    Text(display.count == 0 ? "No matches in \(scope)" : "\(display.count) in \(scope)")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 2)
                    Text(all == 1 ? "Show 1 match" : "Show all \(all) matches")
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityIdentifier("search-all-matches")
            .padding(.bottom, 8)
        }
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
                    GalleryCard(
                        shelf: shelf, page: page, height: layout.tileHeight, discovery: selection.searching
                    ) { page in
                        typing = false
                        preview = page
                    }
                }
            }
            .padding(.bottom, 12)
        }
        if display.count == 0 && display.broaderCount == nil { emptyResults }
        if selection.projects && display.count > 0 && !shelf.settingsIssue {
            Label(shelf.savingSettings ? "Saving…" : "Saved on this device", systemImage: "iphone")
                .font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
        }
    }

    private var emptyResults: some View {
        ContentUnavailableView {
            VStack(spacing: 22) {
                if emptyShelf {
                    Image(decorative: selection.savedOnly ? "garden-anemones" : "tea-for-two")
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
            } else {
                SecondaryAction(title: "Browse drawings") { routes.show(.search(.all)) }
                    .accessibilityIdentifier("browse-drawings")
            }
        }
        .frame(maxWidth: 375)
        .frame(maxWidth: .infinity)
    }

    private var emptyShelf: Bool {
        selection.query.isEmpty && selection.filter == selection.choices.first
            && selection.tab == .library
    }

    private var emptyTitle: String {
        if !selection.query.isEmpty { return "No matching drawings" }
        if !emptyShelf { return "No drawings here" }
        return selection.savedOnly ? "No saved pages yet" : "No drawings in progress"
    }

    private var emptyMessage: String {
        if !selection.query.isEmpty { return "Try another subject, artist or title." }
        if selection.savedOnly && shelf.kit.favorites.isEmpty {
            return "Choose Save to Library from a drawing’s page menu."
        }
        switch selection.filter {
        case .finished: return "Choose Mark as finished in a drawing’s page menu."
        case .unstarted: return "You’ve started every saved page."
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
