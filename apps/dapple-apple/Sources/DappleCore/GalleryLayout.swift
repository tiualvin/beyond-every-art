import Foundation

/// Layout in points, measured in the current window (including iPad Split View).
/// The window height excludes the bottom safe area, which is passed separately.
struct GalleryLayout {
    static let headerTop: CGFloat = 8
    static let headerHeight: CGFloat = 46
    static let gap: CGFloat = 12
    static let dockGap: CGFloat = 10
    let headerWidth: CGFloat
    let width: CGFloat
    let columns: Int
    let tileHeight: CGFloat
    let railHeight: CGFloat
    let resumeWidth: CGFloat
    let landingHeight: CGFloat
    let dockWidth: CGFloat
    let dockHeight: CGFloat
    var tabBarWidth: CGFloat { dockWidth - dockHeight - Self.dockGap }
    let dockBottom: CGFloat

    init(
        viewport: CGSize, tab: GalleryTab, accessibility: Bool, largeType: Bool,
        bottomSafeArea: CGFloat = 0
    ) {
        let margin: CGFloat = viewport.width >= 700 ? 30 : 16
        let library = tab == .library
        // Align Settings to the safe window edge even when the grid is
        // narrower on iPad or changes width as the user switches tabs.
        headerWidth = max(1, viewport.width - margin * 2)
        width = min(library ? 700 : 900, headerWidth)
        if accessibility {
            columns = width < 540 ? 1 : 2
        } else if (largeType && width < 365) || width < 260 {
            columns = 1
        } else {
            columns = library ? 2 : width >= 700 ? 4 : width >= 540 ? 3 : 2
        }
        let tile = (width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
        let ratio: CGFloat = library ? 1.25 : tab == .favorites ? 1.22 : 1.17
        tileHeight = max(112, min(440, tile * ratio))
        resumeWidth = min(125, floor(width * 0.33))
        let shallow = viewport.height < 420
        railHeight = min(shallow ? 180 : 266, max(112, tile * 1.25))

        // Use one inset for both controls. Do not add a second home-indicator
        // inset to a floating bar already laid out from the bottom edge.
        dockHeight = shallow ? 50 : 56
        let minimum = CGFloat(GalleryTab.allCases.count) * 44 + 6 + Self.dockGap + dockHeight
        // Rotation can transiently propose zero width. Keep every slot finite
        // and positive, even before the window has its final bounds.
        dockWidth = min(380, max(minimum, viewport.width - 32))
        dockBottom = bottomSafeArea > 0 ? max(16, bottomSafeArea - 12) : 8

        // On a returning phone, avoid a half-visible row of filters directly
        // under the dock. Never reserve space for a missing Continue or bonus.
        let available = viewport.height + bottomSafeArea - dockBottom - dockHeight - Self.headerTop
        landingHeight = max(0, min(730, available) - Self.headerHeight)
    }
}

/// Curated items stay above the filters while browsing. An explicit subject,
/// level or search must include *all* matching pages, even today's drawing.
/// The default Library gives each available drawing exactly one place.
struct GalleryPresentation {
    let featured: Artwork?
    let daily: Artwork?
    let bonus: Bool
    let sections: [GallerySection]
    let count: Int

    init(
        _ selection: GallerySelection, catalog: GalleryCatalog, today: Artwork, offersTestAds: Bool,
        searching: Bool = false
    ) {
        let pages = selection.pages(from: catalog)
        count = pages.count
        let landing = selection.tab == .library && !searching && !selection.hasQuery
        let cover = landing ? catalog.feature : nil
        let currentDay = landing && today != cover ? today : nil
        let offersBonus = landing && cover != .moonriseCove && (offersTestAds || catalog.permits(.moonriseCove))
        featured = cover
        daily = currentDay
        bonus = offersBonus
        let omitCurated = landing && selection.isHome
        sections = selection.sections(
            pages.filter {
                !omitCurated || ($0 != cover && $0 != currentDay && !(offersBonus && $0.isBonus))
            })
    }
}
