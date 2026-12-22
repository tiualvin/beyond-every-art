import SwiftUI

struct GalleryHeader: View {
    let tab: GalleryTab
    let count: Int
    let settings: () -> Void
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        HStack(spacing: 10) {
            Text(tab.rawValue)
                .font(.system(.largeTitle, design: .serif, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("gallery-heading")
            Spacer(minLength: 0)
            if count > 0 && tab != .library && type < .xxLarge {
                Text(count == 1 ? "1 drawing" : "\(count) drawings")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("drawing-count")
            }
            Button(action: settings) {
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
        }
        .frame(minHeight: 46)
    }
}

struct GallerySearchBar: View {
    @Binding var query: String
    let busy: Bool
    let close: () -> Void
    @FocusState private var focused: Bool
    @Environment(\.dappleTheme) private var theme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        HStack(spacing: 8) {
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
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(theme.panel, in: Capsule())
            .overlay {
                if contrast == .increased {
                    Capsule().strokeBorder(Color.primary.opacity(0.65), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            Button {
                focused = false
                close()
            } label: {
                Image(systemName: "xmark").font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(theme.panel, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(PressFeedback())
            .accessibilityLabel("Close search")
            .accessibilityIdentifier("close-search")
        }
        .onAppear { focused = true }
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
        VStack(alignment: .leading, spacing: 1) {
            if selection.tab == .library || searching {
                let header =
                    type.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(spacing: 8))
                header {
                    Text(searching ? "Results" : "Explore")
                        .font(.system(.title2, design: .serif, weight: .bold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    if selection.tab == .library { levels } else { sort }
                }
            }
            if selection.tab != .library && !searching {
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
            } else {
                row
            }
        }
    }

    private var row: some View {
        ViewThatFits(in: .horizontal) {
            FilterRow(selection: $selection, spacing: 4)
            ScrollView(.horizontal) {
                FilterRow(selection: $selection, spacing: 14)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        }
    }

    private var levels: some View {
        let active = selection.byLevel
        return Button {
            selection.filter = active ? .all : .allLevels
        } label: {
            Label("Levels", systemImage: active ? "checkmark" : "chart.bar")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
                .foregroundStyle(theme.accent)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedback())
        .accessibilityLabel(active ? "Show subjects" : "Show Easy, Medium and Hard levels")
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier("levels")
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
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier(
                    "filter-" + filter.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))
            }
        }
        .animation(reduceMotion ? nil : GleamMotion.selection, value: selection.filter)
    }
}
