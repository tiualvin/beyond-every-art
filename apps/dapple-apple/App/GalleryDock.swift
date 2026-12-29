import SwiftUI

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
        let labels = !type.isAccessibilitySize && layout.tabHeight >= 52 && layout.tabWidth >= labelWidth
        let highlighted = tracking ?? selected
        let index = tabs.firstIndex(of: highlighted) ?? 0
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let active = selected == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: GalleryLayout.captionGap) {
                        Image(systemName: tab.dockSymbol(selected: active))
                            .font(.system(size: GalleryLayout.dockSymbolSize, weight: .medium))
                            .frame(width: 28, height: GalleryLayout.symbolBox)
                        if labels {
                            Text(tab.rawValue)
                                .font(.system(size: min(12, labelSize), weight: active ? .semibold : .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(width: layout.tabWidth - 4, height: GalleryLayout.captionBox)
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

/// One set of surfaces stays in the same coordinate space through the change
/// from three tabs and a magnifier to a field and a separate close button.
struct GalleryDock: View {
    let layout: GalleryLayout
    let selected: GalleryTab
    let select: (GalleryTab) -> Void
    @Bindable var routes: GalleryRouter
    @FocusState.Binding var typing: Bool
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @Environment(\.isEnabled) private var enabled
    @State private var hasFocusedSearch = false

    private var phase: GalleryDockPhase { routes.dock }

    var body: some View {
        let size = GalleryDockLayout(layout, phase: phase)
        ZStack(alignment: .trailing) {
            sections(size)
                .frame(width: size.width, alignment: .leading)
            searchBubble(size)
                .padding(.trailing, size.trailingSpace)
            if phase == .search {
                closeButton(size.height)
                    .controlSurface(Circle(), interactive: true, floating: true)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else if phase == .opening {
                closeButton(size.height)
                    .transition(.opacity)
            }
        }
        .controlGlassGroup()
        .symbolRenderingMode(.monochrome)
        .tint(Color.primary)
        // Stay in the keyboard's safe area throughout the morph. The resting
        // dock sits a little lower than the field above the keyboard.
        .padding(.bottom, phase == .search ? 8 : layout.dockPadding)
        .animation(reduceMotion || voiceOver ? nil : .snappy(duration: 0.32, extraBounce: 0.02), value: phase)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .task(id: phase) {
            guard phase == .opening else { return }
            // On repeat visits the keyboard begins moving while the tab
            // pill is still contracting. The system owns the actual lift.
            if !reduceMotion && !voiceOver {
                do {
                    try await Task.sleep(for: .milliseconds(hasFocusedSearch ? 125 : 390))
                } catch { return }
            }
            guard !Task.isCancelled, phase == .opening else { return }
            routes.expandField()
            if enabled && scene == .active && routes.path.isEmpty { typing = true }
        }
        .onChange(of: typing) { _, focused in
            if focused {
                hasFocusedSearch = true
                routes.expandField()
            }
        }
        .onChange(of: scene) { _, phase in
            if phase != .active { routes.expandField() }
        }
    }

    private func sections(_ size: GalleryDockLayout) -> some View {
        ZStack {
            if phase == .tabs {
                GalleryTabs(selected: selected, select: select, layout: layout)
                    .transition(.opacity)
            } else if phase == .opening {
                Button(action: close) {
                    Image(systemName: selected.dockSymbol(selected: false))
                        .font(.system(size: GalleryLayout.dockSymbolSize, weight: .medium))
                        .frame(width: size.height, height: size.height)
                        .contentShape(Circle())
                }
                .buttonStyle(PressFeedback())
                .accessibilityLabel("Return to " + selected.rawValue)
            }
        }
        .frame(width: size.sections, height: size.height, alignment: .leading)
        .clipShape(Capsule())
        .controlSurface(Capsule(), floating: true)
        .opacity(phase == .search ? 0 : 1)
        .allowsHitTesting(phase != .search)
        .accessibilityHidden(phase == .search)
    }

    private func searchBubble(_ size: GalleryDockLayout) -> some View {
        ZStack(alignment: .leading) {
            if phase.searching {
                HStack(spacing: 0) {
                    TextField("Search drawings", text: $routes.search.query)
                        .focused($typing)
                        .submitLabel(.search)
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .onSubmit { typing = false }
                        .frame(height: size.height)
                        .accessibilityLabel("Search drawings")
                        .accessibilityHint("Search by subject, collection, title or artist.")
                        .accessibilityIdentifier("search-drawings")
                    if !routes.search.query.isEmpty {
                        Button {
                            routes.search.query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedback())
                        .accessibilityLabel("Clear search")
                        .accessibilityIdentifier("clear-search")
                    }
                }
                .padding(.leading, 44)
                .padding(.trailing, phase == .opening ? size.height : routes.search.query.isEmpty ? 16 : 4)
                .transition(.opacity)
            }
            // Keep the same magnifier on the moving leading edge. After the
            // field expands it also dismisses the keyboard without exiting.
            Button {
                if phase.searching {
                    routes.expandField()
                    typing.toggle()
                } else {
                    routes.openSearch(focus: true)
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: phase.searching ? 17 : 21, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(phase.searching ? 0.65 : 1))
                    .frame(width: phase.searching ? 44 : size.height, height: size.height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel(phase.searching ? (typing ? "Hide keyboard" : "Show keyboard") : "Search")
            .accessibilityIdentifier(
                phase.searching ? (typing ? "hide-search-keyboard" : "show-search-keyboard") : "open-search"
            )
            .accessibilityShowsLargeContentViewer { Label("Search", systemImage: "magnifyingglass") }
        }
        .frame(width: size.field, height: size.height, alignment: .leading)
        .clipShape(Capsule())
        .controlSurface(Capsule(), interactive: !phase.searching, floating: true)
    }

    private func closeButton(_ diameter: CGFloat) -> some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: diameter, height: diameter)
                .contentShape(Circle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel("Close search")
        .accessibilityHint("Return to " + selected.rawValue + ".")
        .accessibilityIdentifier("close-search")
        .keyboardShortcut(.cancelAction)
    }
}
