import SwiftUI
import UIKit

#if compiler(>=6.2)
    /// Give UIKit the whole window. Constraining a standalone UITabBar to the
    /// height of a pill used to put the title and icon on top of each other.
    /// The controller owns the safe area, Search separation, press, scrub and
    /// selection bubble. The editor is always outside the controller.
    @available(iOS 26.0, *)
    struct SystemGallery: UIViewControllerRepresentable {
        let shelf: Bookshelf
        let routes: GalleryRouter

        func makeCoordinator() -> Coordinator { Coordinator(shelf: shelf, routes: routes) }

        final class DockController: UITabBarController {
            override func viewDidLayoutSubviews() {
                super.viewDidLayoutSubviews()
                // UIKit may materialize new items after a trait change.
                (delegate as? Coordinator)?.styleItems(tabBar)
            }
        }

        func makeUIViewController(context: Context) -> DockController {
            makeDockController(coordinator: context.coordinator, phase: context.environment.scenePhase)
        }

        func makeDockController(coordinator: Coordinator, phase: ScenePhase) -> DockController {
            let controller = DockController()
            // Retain a bottom dock on iPad. Restore the actual window class on
            // its children so the Studio and sheet layouts remain adaptive.
            controller.traitOverrides.horizontalSizeClass = .compact
            controller.mode = .tabBar
            controller.delegate = coordinator
            let sections = GalleryTab.allCases.map { section in
                let root = TabLanding(shelf: shelf, routes: routes, section: section, phase: phase)
                let host = UIHostingController(rootView: root)
                coordinator.hosts.append(host)
                return UITab(
                    title: section.rawValue, image: Self.icon(section, selected: false),
                    identifier: section.id
                ) { _ in host }
            }
            // UIKit requires a controller for every root tab, even though the
            // delegate intercepts Search and pushes it on the existing stack.
            let search = UISearchTab { _ in UIViewController() }
            search.automaticallyActivatesSearch = true
            controller.tabs = sections + [search]
            controller.selectedTab = sections.first { $0.identifier == shelf.selection.tab.id }
            controller.tabBar.tintColor = .label
            controller.tabBar.unselectedItemTintColor = .label
            return controller
        }

        func updateUIViewController(_ controller: DockController, context: Context) {
            controller.view.isUserInteractionEnabled = context.environment.isEnabled
            controller.view.accessibilityElementsHidden = !context.environment.isEnabled
            let size: UIUserInterfaceSizeClass =
                context.environment.horizontalSizeClass == .regular ? .regular : .compact
            if context.coordinator.sizeClass != size {
                context.coordinator.sizeClass = size
                for host in context.coordinator.hosts { host.traitOverrides.horizontalSizeClass = size }
            }
            // Propagate the actual scene, including the Journal's inactive
            // privacy mask, across the hosting controller boundary.
            let phase = context.environment.scenePhase
            for host in context.coordinator.hosts where host.rootView.phase != phase {
                host.rootView.phase = phase
            }
            context.coordinator.styleItems(controller.tabBar)
            // Never reassign the current tab or rebuild the items here. That
            // would interrupt UIKit's in-flight selection when the model updates.
        }

        /// Tab bars substitute their own point size for symbol images. A small
        /// template preserves the requested visual size and system tinting.
        static func icon(_ tab: GalleryTab, selected: Bool) -> UIImage? {
            let config = UIImage.SymbolConfiguration(pointSize: GalleryLayout.dockSymbolSize, weight: .medium)
            guard let symbol = UIImage(systemName: tab.dockSymbol(selected: selected), withConfiguration: config)
            else { return nil }
            return UIGraphicsImageRenderer(size: symbol.size).image { _ in
                symbol.withTintColor(.black, renderingMode: .alwaysOriginal).draw(at: .zero)
            }.withRenderingMode(.alwaysTemplate)
        }

        @MainActor final class Coordinator: NSObject, UITabBarControllerDelegate {
            let shelf: Bookshelf
            let routes: GalleryRouter
            var sizeClass: UIUserInterfaceSizeClass?
            fileprivate var hosts: [UIHostingController<TabLanding>] = []
            private var styled: [ObjectIdentifier] = []
            private var category: UIContentSizeCategory?

            init(shelf: Bookshelf, routes: GalleryRouter) {
                self.shelf = shelf
                self.routes = routes
            }

            func styleItems(_ bar: UITabBar) {
                let tabs = GalleryTab.allCases
                guard let items = bar.items, items.count >= tabs.count else { return }
                let ids = items.map { ObjectIdentifier($0) }
                let current = bar.traitCollection.preferredContentSizeCategory
                guard styled != ids || category != current else { return }
                styled = ids
                category = current
                for (tab, item) in zip(tabs, items) {
                    item.accessibilityIdentifier = "tab-" + tab.rawValue.lowercased()
                    item.accessibilityLabel = tab.rawValue
                    item.largeContentSizeImage = UIImage(systemName: tab.dockSymbol(selected: false))
                    item.selectedImage = SystemGallery.icon(tab, selected: true)
                    for state: UIControl.State in [.normal, .selected] {
                        let font = UIFont.systemFont(
                            ofSize: GalleryLayout.dockLabelSize, weight: state == .selected ? .bold : .medium)
                        let scaled = UIFontMetrics(forTextStyle: .caption2)
                            .scaledFont(for: font, maximumPointSize: 12, compatibleWith: bar.traitCollection)
                        item.setTitleTextAttributes([.font: scaled], for: state)
                    }
                }
                if items.count == tabs.count + 1 { items.last?.accessibilityIdentifier = "open-search" }
            }

            func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
                guard shelf.studio == nil, !shelf.busy, routes.path.isEmpty else { return false }
                if tab is UISearchTab {
                    routes.show(.search(.all))
                    return false
                }
                return true
            }

            func tabBarController(
                _ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?
            ) {
                guard let tab = GalleryTab(rawValue: selectedTab.identifier), shelf.selection.tab != tab else {
                    return
                }
                shelf.selection.select(tab)
            }

            func tabBarController(
                _ tabBarController: UITabBarController,
                animationControllerForTransitionFrom fromVC: UIViewController,
                to toVC: UIViewController
            ) -> (any UIViewControllerAnimatedTransitioning)? {
                InstantPage()
            }
        }

        /// Override the default content dissolve only. No global animation
        /// flag is changed, including while Reduce Motion is enabled.
        @MainActor private final class InstantPage: NSObject, UIViewControllerAnimatedTransitioning {
            func transitionDuration(using context: (any UIViewControllerContextTransitioning)?) -> TimeInterval {
                0
            }

            func animateTransition(using context: any UIViewControllerContextTransitioning) {
                guard let destination = context.viewController(forKey: .to), let view = context.view(forKey: .to)
                else {
                    context.completeTransition(false)
                    return
                }
                view.frame = context.finalFrame(for: destination)
                context.containerView.addSubview(view)
                context.completeTransition(!context.transitionWasCancelled)
            }
        }

        fileprivate struct TabLanding: View {
            let shelf: Bookshelf
            let routes: GalleryRouter
            let section: GalleryTab
            var phase: ScenePhase
            @Environment(\.dynamicTypeSize) private var type

            // UIKit can prepare the next controller before didSelectTab.
            // Never show the old section's controls in the incoming window.
            private var selection: Binding<GallerySelection> {
                Binding {
                    if shelf.selection.tab == section { return shelf.selection }
                    var initial = GallerySelection()
                    initial.select(section)
                    return initial
                } set: { next in
                    if shelf.selection.tab == section { shelf.selection = next }
                }
            }

            var body: some View {
                let theme = shelf.kit.appearance
                GeometryReader { window in
                    let layout = GalleryLayout(
                        viewport: window.size, tab: section, accessibility: type.isAccessibilitySize,
                        largeType: type >= .xxLarge)
                    GalleryFeed(shelf: shelf, selection: selection, layout: layout)
                        .padding(.bottom, GalleryLayout.dockTop)
                        .disabled(shelf.busy || shelf.studio != nil)
                }
                .background(theme.background.ignoresSafeArea())
                .environment(routes)
                .environment(\.scenePhase, phase)
                .environment(\.dappleTheme, theme)
                .tint(theme.accent)
            }
        }
    }
#endif
