import SwiftUI

struct GalleryHeader: View {
    @Bindable var shelf: Bookshelf
    let layout: GalleryLayout
    let page: Artwork?
    let count: Int
    @FocusState private var focused: Bool
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        // The field keeps its identity as its results replace the cover.
        let header =
            layout.inlineHeader
            ? AnyLayout(HStackLayout(spacing: 24))
            : AnyLayout(VStackLayout(spacing: 12))
        let searchBar =
            type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        header {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(shelf.selection.tab.rawValue)
                    .font(.system(.largeTitle, design: .serif, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("gallery-heading")
                if !layout.inlineHeader { Spacer(minLength: 0) }
                if count > 0 && shelf.selection.tab != .library && type < .xxLarge {
                    Text(count == 1 ? "1 drawing" : "\(count) drawings")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize()
                        .accessibilityIdentifier("drawing-count")
                }
            }
            .layoutPriority(1)
            searchBar {
                search
                if shelf.selection.tab == .library { levels } else { sort }
            }
        }
        .onChange(of: shelf.busy) { _, busy in
            if busy { focused = false }
        }
        if let page {
            FeaturedPage(shelf: shelf, page: page, layout: layout)
        }
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.body.weight(.medium))
            TextField("Search drawings", text: $shelf.selection.query)
                .textFieldStyle(.plain)
                .frame(minHeight: 44)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .onSubmit { focused = false }
                .accessibilityIdentifier("search-drawings")
            if !shelf.selection.query.isEmpty {
                Button {
                    shelf.selection.query = ""
                    focused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("clear-search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, shelf.selection.query.isEmpty ? 12 : 0)
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(theme.panel, in: Capsule())
        .overlay {
            if contrast == .increased {
                Capsule().strokeBorder(Color.primary.opacity(0.65), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
    }

    private var levels: some View {
        let active = shelf.selection.byLevel
        return Button {
            focused = false
            shelf.selection.filter = active ? .all : .allLevels
        } label: {
            Label("Levels", systemImage: active ? "checkmark" : "chart.bar")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13)
                .frame(minHeight: 46)
                .foregroundStyle(theme.accent)
                .background(theme.accent.opacity(active ? 0.14 : 0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PressFeedback())
        .controlSurface(Capsule(), interactive: true)
        .accessibilityLabel(active ? "Show subjects" : "Show Easy, Medium and Hard levels")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("levels")
    }

    private var sort: some View {
        Menu {
            Picker("Sort by", selection: $shelf.selection.sort) {
                ForEach(GallerySort.allCases, id: \.self) { value in
                    Text(value.rawValue).tag(value)
                }
            }
        } label: {
            Label(shelf.selection.sort.rawValue, systemImage: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).frame(minHeight: 46)
                .foregroundStyle(theme.accent)
                .contentShape(Capsule())
        }
        .controlSurface(Capsule(), interactive: true)
        .accessibilityLabel("Sort drawings")
        .accessibilityValue(shelf.selection.sort.rawValue)
        .accessibilityIdentifier("sort-pages")
    }
}

struct GalleryFilters: View {
    let shelf: Bookshelf

    var body: some View {
        ViewThatFits(in: .horizontal) {
            FilterRow(shelf: shelf, spacing: 4)
            ScrollView(.horizontal) {
                FilterRow(shelf: shelf, spacing: 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }
}

private struct FilterRow: View {
    let shelf: Bookshelf
    let spacing: CGFloat
    @Environment(\.dappleTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(shelf.selection.choices, id: \.self) { filter in
                let active = shelf.selection.filter == filter
                Button {
                    shelf.selection.filter = filter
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
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(
                    "filter-" + filter.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))
            }
        }
        .animation(reduceMotion ? nil : GleamMotion.selection, value: shelf.selection.filter)
    }
}
