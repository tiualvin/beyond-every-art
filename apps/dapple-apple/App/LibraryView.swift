import SwiftUI
import UIKit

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
            if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .phone {
                PhoneTabBar(selected: shelf.selection.tab, select: select)
                    .frame(maxWidth: .infinity)
            } else {
                GalleryTabs(selected: shelf.selection.tab, select: select)
                    .padding(.horizontal, 16)
                    .padding(.top, 4).padding(.bottom, 2)
            }
        }
    }

    private func select(_ tab: GalleryTab) {
        guard shelf.selection.tab != tab else { return }
        shelf.selection.select(tab)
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
        let items = GalleryTab.allCases.enumerated().map { index, tab in
            let name = tab.rawValue.lowercased()
            let art = UIImage(named: name)
            let icon = art?.cgImage.map { bitmap in
                UIImage(cgImage: bitmap, scale: CGFloat(bitmap.width) / 26, orientation: .up)
                    .withRenderingMode(.alwaysOriginal)
            }
            let item = UITabBarItem(title: tab.rawValue, image: icon, tag: index)
            item.largeContentSizeImage = art?.withRenderingMode(.alwaysOriginal)
            item.accessibilityIdentifier = "tab-" + name
            return item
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
        return CGSize(width: width, height: max(44, size.height))
    }
}

private struct GalleryTabs: View {
    // At accessibility sizes one row can wrap while the other stays on one
    // line. Align the indicator to the selected button's actual bounds.
    private struct SelectedBounds: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            if let next = nextValue() { value = next }
        }
    }

    let selected: GalleryTab
    let select: (GalleryTab) -> Void
    @Environment(\.dappleTheme) private var theme
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @ScaledMetric(relativeTo: .caption) private var slotWidth: CGFloat = 68

    var body: some View {
        // Keep a bottom dock in iPad Split View and on iOS 17–18. Reflow
        // before a larger caption can collide with its neighbor.
        ViewThatFits(in: .horizontal) {
            grid(columns: 4)
                .frame(minWidth: 4 * slotWidth + 6)
                .controlSurface(Capsule())
            grid(columns: 2)
                .controlSurface(RoundedRectangle(cornerRadius: 26))
        }
        .frame(maxWidth: 440)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sections")
    }

    private func grid(columns: Int) -> some View {
        let compact = vertical == .compact
        let icon: CGFloat = compact ? 22 : 28
        let column = GridItem(.flexible(minimum: 44), spacing: 0)
        return LazyVGrid(columns: Array(repeating: column, count: columns), spacing: 0) {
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
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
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
                .anchorPreference(key: SelectedBounds.self, value: .bounds) { active ? $0 : nil }
            }
        }
        .buttonStyle(.plain)
        .backgroundPreferenceValue(SelectedBounds.self) { selection in
            if let selection {
                GeometryReader { track in
                    let bounds = track[selection]
                    Capsule()
                        .fill(theme.accent.opacity(0.12))
                        .overlay {
                            if contrast == .increased || differentiate {
                                Capsule().strokeBorder(Color.primary.opacity(0.75), lineWidth: 1.5)
                            }
                        }
                        .frame(width: bounds.width, height: bounds.height)
                        .position(x: bounds.midX, y: bounds.midY)
                        .animation(reduceMotion ? nil : GleamMotion.selection, value: selected)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .padding(3)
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
            GalleryHeader(shelf: shelf, layout: layout, page: display.featured, count: display.count)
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
                    VStack(spacing: 22) {
                        if emptyShelf {
                            Image(decorative: selection.tab == .favorites ? "garden-anemones" : "tea-for-two")
                                .resizable().scaledToFit()
                                .frame(width: 88, height: 116)
                                .padding(8)
                                .background(Color(rgb: 0xFFFBF2), in: RoundedRectangle(cornerRadius: 8))
                                .rotationEffect(.degrees(-6))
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
                        SecondaryAction(title: "Reset filters") { shelf.selection.resetSearch() }
                            .accessibilityIdentifier("reset-filters")
                    } else {
                        SecondaryAction(title: "Browse Library") { shelf.selection.select(.library) }
                            .accessibilityIdentifier("browse-library")
                    }
                }
                .frame(maxWidth: 375)
                .frame(maxWidth: .infinity)
            }
            if selection.tab == .studio && display.count > 0 && !shelf.settingsIssue {
                Label(shelf.savingSettings ? "Saving…" : "Saved on this device", systemImage: "iphone")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
            }
        }
    }

    private var emptyShelf: Bool {
        let selection = shelf.selection
        return selection.query.isEmpty && selection.filter == selection.choices.first
            && (selection.tab == .studio || selection.tab == .favorites)
    }

    private var emptyTitle: String {
        if !shelf.selection.query.isEmpty { return "No matching drawings" }
        if !emptyShelf { return "No drawings here" }
        return shelf.selection.tab == .favorites ? "No favorites yet" : "No drawings in progress"
    }

    private var emptyMessage: String {
        if !shelf.selection.query.isEmpty { return "Try a different subject, collection or title." }
        if shelf.selection.tab == .favorites && shelf.kit.favorites.isEmpty {
            return "Choose Add to Favorites from a drawing’s page menu."
        }
        switch shelf.selection.filter {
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
