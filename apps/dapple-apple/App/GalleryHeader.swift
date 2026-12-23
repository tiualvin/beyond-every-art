import SwiftUI

struct GalleryHeader: View {
    @Binding var selection: GallerySelection
    let count: Int
    let searching: Bool
    let busy: Bool
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if searching {
                GallerySearchBar(query: $selection.query, busy: busy) { dismiss() }
            } else {
                title
            }
            NavigationLink(value: GalleryDestination.settings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 21, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(PressFeedback())
            .controlSurface(Circle(), interactive: true)
            .accessibilityLabel("Settings")
            .accessibilityIdentifier("open-settings")
            .accessibilityShowsLargeContentViewer { Label("Settings", systemImage: "gearshape") }
            .frame(height: GalleryLayout.headerHeight)
        }
    }

    private var title: some View {
        let compact = vertical == .compact || type.isAccessibilitySize
        return HStack(spacing: 10) {
            Text(selection.tab.rawValue)
                .font(.system(compact ? .title2 : .largeTitle, design: .serif, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("gallery-heading")
            Spacer(minLength: 0)
            if count > 0 && selection.tab != .library && type < .xxLarge {
                Text(count == 1 ? "1 drawing" : "\(count) drawings")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("drawing-count")
            }
        }
        .frame(minHeight: GalleryLayout.headerHeight)
    }
}

private struct GallerySearchBar: View {
    @Binding var query: String
    let busy: Bool
    let close: () -> Void
    @FocusState private var focused: Bool
    @State private var hasFocused = false
    @Environment(\.dappleTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 8) {
            Button {
                focused = false
                close()
            } label: {
                Image(systemName: "chevron.backward").font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(theme.panel, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel("Close search")
            .accessibilityIdentifier("close-search")
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium))
                TextField("Search drawings", text: $query)
                    .textFieldStyle(.plain)
                    .frame(minHeight: 44)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($focused)
                    .onSubmit { focused = false }
                    .accessibilityIdentifier("search-drawings")
                if !query.isEmpty {
                    Button {
                        query = ""
                        focused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                    .accessibilityIdentifier("clear-search")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, query.isEmpty ? 12 : 0)
            .frame(maxWidth: .infinity, minHeight: GalleryLayout.headerHeight)
            .background(theme.panel, in: Capsule())
            .overlay {
                if contrast == .increased {
                    Capsule().strokeBorder(Color.primary.opacity(0.65), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }

        }
        .onAppear {
            guard !hasFocused else { return }
            hasFocused = true
            focused = true
        }
        .onDisappear { focused = false }
        .onChange(of: busy) { _, working in
            if working { focused = false }
        }
    }
}

struct GalleryFilters: View {
    @Binding var selection: GallerySelection
    let searching: Bool
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if selection.tab == .library {
            // The mode switch stays reachable even when the subject names
            // need to scroll. Remove the decorative symbol before any text.
            ViewThatFits(in: .horizontal) {
                libraryRow(symbol: true)
                libraryRow(symbol: false)
                HStack(spacing: 8) {
                    scrollingChoices
                    modeSwitch(symbol: false)
                }
            }
        } else if searching {
            VStack(alignment: .leading, spacing: 1) {
                let header =
                    type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(spacing: 8))
                header {
                    Text("Results")
                        .font(.system(.title2, design: .serif, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    sort
                }
                row
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    FilterRow(selection: $selection, spacing: 4)
                    sort.fixedSize()
                }
                VStack(alignment: .trailing, spacing: 0) {
                    sort
                    row
                }
            }
        }
    }

    private func libraryRow(symbol: Bool) -> some View {
        HStack(spacing: 8) {
            FilterRow(selection: $selection, spacing: 4)
            modeSwitch(symbol: symbol)
        }
    }

    private var row: some View {
        ViewThatFits(in: .horizontal) {
            FilterRow(selection: $selection, spacing: 4)
            scrollingChoices
        }
    }

    private var scrollingChoices: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                FilterRow(selection: $selection, spacing: 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onChange(of: selection.filter, initial: true) { _, filter in
                proxy.scrollTo(filter, anchor: .center)
            }
        }
    }

    private func modeSwitch(symbol: Bool) -> some View {
        let levels = selection.byLevel
        return HStack(spacing: 8) {
            Divider().frame(height: 18).accessibilityHidden(true)
            Button {
                selection.toggleLevels()
            } label: {
                HStack(spacing: 5) {
                    if symbol {
                        Image(systemName: levels ? "square.grid.2x2" : "chart.bar.fill")
                    }
                    Text(levels ? "Themes" : "Levels")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.accent)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel(levels ? "Show themes" : "Show levels")
            .accessibilityHint(levels ? "Browse by subject." : "Browse by Easy, Medium or Hard difficulty.")
            .accessibilityIdentifier("levels")
        }
        .fixedSize()
    }

    private var sort: some View {
        Menu {
            Picker("Sort by", selection: $selection.sort) {
                ForEach(GallerySort.allCases, id: \.self) { value in
                    Text(value.rawValue).tag(value)
                }
            }
        } label: {
            Label(selection.sort.rawValue, systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .foregroundStyle(theme.accent)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort drawings")
        .accessibilityValue(selection.sort.rawValue)
        .accessibilityIdentifier("sort-pages")
    }
}

private struct FilterRow: View {
    @Binding var selection: GallerySelection
    let spacing: CGFloat
    @Environment(\.dappleTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(selection.choices, id: \.self) { filter in
                let active = selection.filter == filter
                Button {
                    selection.filter = filter
                } label: {
                    Text(filter.rawValue)
                        .font(.subheadline.weight(active ? .bold : .medium))
                        .foregroundStyle(active ? theme.accent : Color.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if active {
                                Capsule().fill(theme.accent)
                                    .matchedGeometryEffect(id: "filter", in: highlight)
                                    .frame(height: 3).padding(.horizontal, 8).padding(.bottom, 2)
                                    .transition(.identity)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedback())
                .id(filter)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(
                    "filter-" + filter.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))
            }
        }
        .animation(reduceMotion ? nil : GleamMotion.selection, value: selection.filter)
    }
}
