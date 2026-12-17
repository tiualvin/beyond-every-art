import SwiftUI

struct GalleryHeader: View {
    @Bindable var shelf: Bookshelf
    let layout: GalleryLayout
    let page: Artwork?
    @FocusState private var focused: Bool
    @Environment(\.dappleTheme) private var theme
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        // The search field keeps its identity when typing removes the cover.
        let overlay = layout.overlaySearch && page != nil
        ZStack(alignment: .top) {
            if overlay, let page {
                FeaturedPage(shelf: shelf, page: page, height: layout.featureHeight)
            }
            let stack =
                type.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 6))
                : AnyLayout(HStackLayout(spacing: 8))
            stack {
                search
                if shelf.selection.tab == .library { levels } else { sort }
            }
            .padding(overlay ? 10 : 0)
        }
        .onChange(of: shelf.busy) { _, busy in
            if busy { focused = false }
        }
        if !overlay, let page {
            FeaturedPage(shelf: shelf, page: page, height: layout.featureHeight)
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
        .background(theme.panel.opacity(0.86), in: Capsule())
        .controlSurface(Capsule())
    }

    private var levels: some View {
        let active = shelf.selection.byLevel
        return Button {
            focused = false
            shelf.selection.filter = active ? .all : .allLevels
        } label: {
            Label("Levels", systemImage: "chart.bar")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 13)
                .frame(minHeight: 46)
                .foregroundStyle(active ? theme.background : theme.accent)
                .background(active ? theme.accent : theme.panel.opacity(0.9), in: Capsule())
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
                .background(theme.panel, in: Capsule())
        }
        .accessibilityLabel("Sort drawings")
        .accessibilityValue(shelf.selection.sort.rawValue)
        .accessibilityIdentifier("sort-pages")
    }
}

struct GalleryFilters: View {
    let shelf: Bookshelf
    @Environment(\.dappleTheme) private var theme

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { choices }
            ScrollView(.horizontal) {
                HStack(spacing: 14) { choices }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private var choices: some View {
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
                        if active { Capsule().fill(theme.accent).frame(height: 2.5) }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityIdentifier(
                "filter-" + filter.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))
        }
    }
}
