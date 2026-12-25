import SwiftUI

struct GalleryHeader: View {
    let selection: GallerySelection
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var vertical

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if selection.searching {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(Circle())
                }
                .buttonStyle(PressFeedback())
                .controlSurface(Circle(), interactive: true)
                .accessibilityLabel("Back")
                .accessibilityIdentifier("close-search")
                .frame(height: GalleryLayout.headerHeight)
            }
            title
            GalleryLink(value: GalleryDestination.settings) {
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
        return Text(selection.searching ? "Search" : selection.tab.rawValue)
            .font(.system(compact ? .title2 : .largeTitle, design: .serif, weight: .bold))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: GalleryLayout.headerHeight, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("gallery-heading")
    }
}

struct LibraryScopePicker: View {
    @Binding var selection: GallerySelection
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let layout =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            scope("Saved", projects: false, icon: "heart")
            scope("Projects", projects: true, icon: "paintbrush")
        }
        .padding(4)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Library sections")
    }

    private func scope(_ title: String, projects: Bool, icon: String) -> some View {
        let active = selection.projects == projects
        return Button {
            if !active { selection.selectProjects(projects) }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(active ? .bold : .regular))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(
                    active ? Color(uiColor: .systemBackground) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 16)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(projects ? "library-projects" : "library-saved")
    }
}

struct GalleryFilters: View {
    @Binding var selection: GallerySelection
    @Environment(\.dappleTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var filtering = false
    @FocusState private var focused: Bool

    var body: some View {
        if selection.searching {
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
        } else {
            VStack(spacing: 8) {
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
                if filtering || selection.hasQuery {
                    HStack(spacing: 6) {
                        TextField("Filter by title, artist or subject", text: $selection.query)
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                            .focused($focused).submitLabel(.done)
                            .onSubmit { focused = false }
                            .frame(minHeight: 44).padding(.leading, 12)
                            .accessibilityIdentifier("library-filter")
                        Button {
                            focused = false
                            selection.query = ""
                            filtering = false
                        } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Clear and close filter")
                    }
                    .background(theme.panel, in: RoundedRectangle(cornerRadius: 14))
                    .onAppear { focused = true }
                }
            }
            .onChange(of: enabled) { _, active in
                if !active { focused = false }
            }
            .onChange(of: selection.projects) { _, _ in
                filtering = false
                focused = false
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
            Button {
                filtering = true
                focused = true
            } label: {
                Label("Filter by text", systemImage: "line.3.horizontal.decrease.circle")
            }
            .accessibilityIdentifier("filter-by-text")
        } label: {
            Label(selection.sort.rawValue, systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .foregroundStyle(theme.accent)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort and filter drawings")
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
