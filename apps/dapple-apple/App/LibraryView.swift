import Observation
import SwiftUI

enum GalleryDestination: Hashable { case settings, journal, bookshelf, palettes }

/// Keep Search in the same window as the dock, with its own selection. Other
/// destinations can still push above it without losing a query or scroll position.
@Observable final class GalleryRouter {
    var path = NavigationPath()
    var search = GallerySelection.search()
    private(set) var dock = GalleryDockPhase.tabs

    func show(_ destination: GalleryDestination) {
        expandField()
        path.append(destination)
    }

    func openSearch(subject: PageFilter = .all, focus: Bool = false) {
        guard path.isEmpty, !dock.searching else { return }
        search = .search(subject: subject)
        dock = focus ? .opening : .search
    }

    func expandField() {
        if dock == .opening { dock = .search }
    }

    func closeSearch() {
        dock = .tabs
    }
}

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
    @FocusState private var typing: Bool
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        NavigationStack(path: $routes.path) {
            gallery
                .background(theme.background.ignoresSafeArea())
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: GalleryDestination.self) { destination in
                    switch destination {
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

    private var gallery: some View {
        GeometryReader { window in
            let searching = routes.dock.searching
            let layout = GalleryLayout(
                viewport: window.size, tab: searching ? .home : shelf.selection.tab,
                accessibility: type.isAccessibilitySize, largeType: type >= .xxLarge,
                bottomSafeArea: window.safeAreaInsets.bottom)
            ZStack(alignment: .bottom) {
                // Leave the original scroll view mounted at its resting height.
                // The Search keyboard must never scroll the tab underneath.
                tabFeed
                    .ignoresSafeArea(searching ? .keyboard : [], edges: .bottom)
                    .opacity(searching ? 0 : 1)
                    .disabled(searching)
                    .allowsHitTesting(!searching)
                    .accessibilityHidden(searching)
                if searching {
                    GalleryFeed(
                        shelf: shelf, selection: $routes.search, layout: layout,
                        bottomClearance: layout.searchHeight + 8, stopTyping: stopTyping
                    )
                    .transition(.identity)
                    .accessibilityAction(.escape) { closeSearch() }
                }
                GalleryDock(
                    layout: layout, selected: shelf.selection.tab, select: select,
                    routes: routes, typing: $typing, close: closeSearch
                )
                .sensoryFeedback(.selection, trigger: shelf.selection.tab) { old, new in
                    old != new && shelf.kit.haptics
                }
            }
        }
        .onChange(of: routes.path.count) { _, _ in stopTyping() }
        .onChange(of: shelf.busy) { _, busy in if busy { stopTyping() } }
        .onChange(of: shelf.details) { _, page in if page != nil { stopTyping() } }
    }

    private var tabFeed: some View {
        GeometryReader { window in
            let layout = GalleryLayout(
                viewport: window.size, tab: shelf.selection.tab,
                accessibility: type.isAccessibilitySize, largeType: type >= .xxLarge,
                bottomSafeArea: window.safeAreaInsets.bottom)
            GalleryFeed(
                shelf: shelf, selection: $shelf.selection, layout: layout,
                bottomClearance: layout.dockClearance
            )
            .id(shelf.selection.tab)
            .transition(.identity)
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private func stopTyping() {
        routes.expandField()
        typing = false
    }

    private func closeSearch() {
        typing = false
        routes.closeSearch()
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
        guard routes.dock == .tabs, routes.path.isEmpty, shelf.selection.tab != tab else { return }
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

struct GalleryFeed: View {
    let shelf: Bookshelf
    @Binding var selection: GallerySelection
    let layout: GalleryLayout
    let bottomClearance: CGFloat
    var stopTyping: () -> Void = {}
    @Environment(GalleryRouter.self) private var routes
    @State private var preview: Artwork?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var vertical

    var body: some View {
        GeometryReader { window in
            let available = max(0, window.size.height - layout.titleInset - GalleryLayout.headerHeight)
            ScrollViewReader { proxy in
                ScrollView {
                    if selection.tab == .studio {
                        let viewport = CGSize(
                            width: window.size.width, height: max(0, available - bottomClearance))
                        StudioLanding(
                            shelf: shelf,
                            layout: StudioLayout(viewport: viewport, accessibility: type.isAccessibilitySize)
                        )
                        .padding(.bottom, bottomClearance)
                    } else {
                        feed(height: available)
                    }
                }
                // A ScrollView inset reserves the resting position of the first
                // row while the actual viewport continues behind the glass.
                .safeAreaInset(edge: .top, spacing: 0) {
                    GalleryHeader(selection: selection)
                        .frame(width: layout.headerWidth)
                        .padding(.top, layout.titleInset)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier(selection.tab == .studio ? "studio-scroll" : "gallery-scroll")
                .onChange(of: selection.filter) { _, _ in
                    guard selection.searching else { return }
                    stopTyping()
                    proxy.scrollTo("search-start", anchor: .top)
                }
                .onChange(of: selection.query) { _, _ in
                    if selection.searching { proxy.scrollTo("search-start", anchor: .top) }
                }
            }
        }
        .modifier(
            PremiumDrawingSheet(shelf: shelf, origin: selection.searching ? "Search" : "Home", preview: $preview))
    }

    private func feed(height: CGFloat) -> some View {
        let display = GalleryPresentation(
            selection, catalog: shelf.catalog, today: shelf.today,
            offersTestAds: shelf.offersTestAds)
        let pin = !selection.isHome && vertical != .compact && !type.isAccessibilitySize && height > 300
        return LazyVStack(alignment: .leading, spacing: 0, pinnedViews: pin ? [.sectionHeaders] : []) {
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
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .frame(maxWidth: .infinity)
                        .controlSurface(RoundedRectangle(cornerRadius: 22, style: .continuous), floating: true)
                        .padding(.top, 8).padding(.bottom, 12)
                }
            }
        }
        .frame(width: layout.width)
        .padding(.bottom, bottomClearance + 24)
        .frame(maxWidth: .infinity)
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
                        stopTyping()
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
                SecondaryAction(title: "Browse drawings") { routes.openSearch() }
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
