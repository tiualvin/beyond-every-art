import Foundation

/// Layout in points, measured in the current window (including iPad Split View).
/// The window height excludes the bottom safe area, which is passed separately.
struct GalleryLayout {
    static let headerTop: CGFloat = 8
    static let headerHeight: CGFloat = 46
    static let gap: CGFloat = 12
    static let dockInset: CGFloat = 4
    static let dockTop: CGFloat = 12
    let headerWidth: CGFloat
    let width: CGFloat
    let columns: Int
    let tileHeight: CGFloat
    let railHeight: CGFloat
    let resumeWidth: CGFloat
    private let canFitPicks: Bool
    let dockWidth: CGFloat
    let dockHeight: CGFloat
    var tabBarWidth: CGFloat { dockWidth }
    var tabWidth: CGFloat { (tabBarWidth - 2 * Self.dockInset) / CGFloat(GalleryTab.allCases.count) }
    var tabHeight: CGFloat { dockHeight - 2 * Self.dockInset }
    let dockBottom: CGFloat

    init(
        viewport: CGSize, tab: GalleryTab, accessibility: Bool, largeType: Bool,
        bottomSafeArea: CGFloat = 0
    ) {
        let margin: CGFloat = viewport.width >= 700 ? 30 : 16
        let home = tab == .home
        // Align Settings to the safe window edge even when the grid is
        // narrower on iPad or changes width as the user switches tabs.
        headerWidth = max(1, viewport.width - margin * 2)
        width = min(home ? 700 : 900, headerWidth)
        if accessibility {
            columns = width < 540 ? 1 : 2
        } else if (largeType && width < 365) || width < 260 {
            columns = 1
        } else {
            columns = home ? 2 : width >= 700 ? 4 : width >= 540 ? 3 : 2
        }
        let tile = (width - CGFloat(columns - 1) * Self.gap) / CGFloat(columns)
        let ratio: CGFloat = home ? 1.25 : tab == .home ? 1.22 : 1.17
        tileHeight = max(112, min(440, tile * ratio))
        resumeWidth = min(130, floor(width / 3))
        let shallow = viewport.height < 420
        railHeight = min(shallow ? 180 : 266, max(112, tile * 1.25))
        canFitPicks = home && !shallow && !largeType && !accessibility && columns == 2

        // Use one inset for the tab pill. Do not add a second home-indicator
        // inset to a floating bar already laid out from the bottom edge.
        dockHeight = shallow ? 52 : 64
        let minimum = CGFloat(GalleryTab.allCases.count) * 44 + 2 * Self.dockInset
        // Rotation can transiently propose zero width. Keep every slot finite
        // and positive, even before the window has its final bounds.
        dockWidth = min(424, max(minimum, viewport.width - 32))
        dockBottom = bottomSafeArea > 0 ? max(16, bottomSafeArea - 12) : 8
    }

    func tab(at point: CGPoint, rightToLeft: Bool) -> GalleryTab? {
        let tabs = GalleryTab.allCases
        guard point.y >= 0, point.y <= tabHeight, point.x >= 0, point.x < tabWidth * CGFloat(tabs.count)
        else { return nil }
        let i = min(tabs.count - 1, Int(point.x / tabWidth))
        return tabs[rightToLeft ? tabs.count - 1 - i : i]
    }

    /// Spend surplus height on the two previews. Never stretch a partial
    /// selection or reserve an empty landing screen ahead of the filters.
    func picks(availableHeight: CGFloat, complete: Bool) -> GalleryPickSizes {
        let natural = GalleryPickSizes(resumeWidth: resumeWidth, railHeight: railHeight)
        guard complete, canFitPicks else { return natural }
        let spare = availableHeight - GalleryPickSizes.clearance - natural.contentHeight
        if spare < 0 {
            // Fit the whole bonus row if the rail needs only a small trim.
            if -spare <= railHeight * 0.12 {
                return GalleryPickSizes(resumeWidth: resumeWidth, railHeight: railHeight + spare)
            }
            // In shorter windows, show both captions before the scroll.
            // Leave the bonus below them and avoid shrinking art excessively.
            let deficit = -spare - GalleryPickSizes.bonusTop - GalleryPickSizes.bonusHeight
            let scale = 1 - deficit / (natural.resumeHeight + railHeight)
            guard scale >= 0.8, scale < 1 else { return natural }
            return GalleryPickSizes(resumeWidth: resumeWidth * scale, railHeight: railHeight * scale)
        }
        let cover = min(152, floor(width * 0.38), resumeWidth + floor(spare / 3))
        let used = (cover - resumeWidth) * GalleryPickSizes.resumeRatio
        return GalleryPickSizes(
            resumeWidth: cover,
            railHeight: min(316, railHeight * 1.18, railHeight + max(0, spare - used)))
    }
}

struct GalleryPickSizes {
    static let resumeRatio: CGFloat = 1.2
    static let clearance: CGFloat = 12
    static let top: CGFloat = 17
    static let coverInset: CGFloat = 11
    static let headingTop: CGFloat = 23
    static let headingHeight: CGFloat = 28
    static let headingBottom: CGFloat = 12
    static let captionGap: CGFloat = 8
    static let captionHeight: CGFloat = 48
    static let bonusTop: CGFloat = 18
    static let bonusHeight: CGFloat = 70
    let resumeWidth: CGFloat
    let railHeight: CGFloat
    var resumeHeight: CGFloat { resumeWidth * Self.resumeRatio }

    /// Minimums only. Wrapped titles and Dynamic Type may grow each row
    /// naturally inside the scroll view without shrinking or clipping text.
    var contentHeight: CGFloat {
        let cover = Self.top + 2 * Self.coverInset + resumeHeight
        let heading = Self.headingTop + Self.headingHeight + Self.headingBottom
        let rail = railHeight + Self.captionGap + Self.captionHeight
        return cover + heading + rail + Self.bonusTop + Self.bonusHeight
    }
}

/// Curated items stay above the filters while browsing. An explicit subject,
/// level or search must include *all* matching pages, even today's drawing.
/// The default Home screen gives each available drawing exactly one place.
struct GalleryPresentation {
    let featured: Artwork?
    let daily: Artwork?
    let bonus: Bool
    let sections: [GallerySection]
    let count: Int

    init(
        _ selection: GallerySelection, catalog: GalleryCatalog, today: Artwork, offersTestAds: Bool
    ) {
        let pages = selection.pages(from: catalog)
        count = pages.count
        let landing = selection.tab == .home && !selection.hasQuery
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

/// Budget the two visual subjects together. When type grows or a viewport
/// becomes short, the landing page scrolls instead of clipping its controls.
struct StudioLayout {
    let contentWidth: CGFloat
    let bookWidth: CGFloat
    let drawingWidth: CGFloat
    let roomy: Bool
    let sideBySide: Bool
    let ledgeWidth: CGFloat
    let bookSpacing: CGFloat

    // Spend landscape width on the print, reflection and actions. Limit
    // separation on a large iPad and yield space to text in narrower windows.
    var todayWidth: CGFloat { max(0, min(850, contentWidth - 72)) }
    static let actionWidth: CGFloat = 218
    var todaySpacing: CGFloat {
        min(64, max(24, floor((todayWidth - drawingWidth - Self.actionWidth - 320) / 2)))
    }

    init(viewport: CGSize, count: Int, accessibility: Bool) {
        // Use the actual space remaining below the header and above the dock,
        // including during Split View. Short landscape phones keep a vertical flow.
        sideBySide =
            !accessibility && viewport.width >= 900 && viewport.height >= 500
            && viewport.width > viewport.height
        contentWidth = max(0, min(sideBySide ? 1000 : 800, viewport.width - (sideBySide ? 80 : 32)))
        roomy = contentWidth >= 590 && !accessibility
        bookSpacing = sideBySide ? 28 : 14
        let count = CGFloat(max(1, min(3, count)))
        if sideBySide {
            // The actions share a row with the print. Reserve only the outer
            // insets, caption, heading and ledge, then split the rest between
            // the two paper aspect ratios. Longer content can still scroll.
            let paperHeight = viewport.height - 174
            drawingWidth = min(244, max(150, floor(paperHeight * 0.47 * 0.76)))
            ledgeWidth = min(888, contentWidth - 8)
            let byColumn = (ledgeWidth - 20 - (count - 1) * bookSpacing) / count
            let byHeight = (paperHeight - drawingWidth / 0.76) * 0.72
            bookWidth = min(248, byColumn, max(156, floor(byHeight)))
        } else {
            ledgeWidth = max(0, min(640, contentWidth - 8))
            drawingWidth = roomy ? (viewport.height < 760 ? 142 : 168) : (contentWidth < 320 ? 90 : 106)
            let byColumn = max(0, ledgeWidth - 20 - (count - 1) * bookSpacing) / count
            let reserved: CGFloat = roomy ? 290 : 250
            let byHeight = max(108, (viewport.height - reserved - drawingWidth / 0.76) * 0.72)
            bookWidth = min(172, byColumn, byHeight)
        }
    }
}

/// Fit the whole jacket first. The inspector never grows to fill half the
/// window, and it can scroll independently without moving the live preview.
struct CoverWorkspace {
    let panelWidth: CGFloat?
    let jacketWidth: CGFloat
    let artworkHeight: CGFloat

    init(viewport: CGSize, accessibility: Bool) {
        if viewport.width >= 720 && viewport.width > viewport.height && !accessibility {
            let panel = min(364, max(300, floor(viewport.width * 0.30)))
            panelWidth = panel
            jacketWidth = max(0, min(viewport.width - panel - 48, (viewport.height - 28) * 0.72))
            artworkHeight = viewport.height >= 490 ? min(320, viewport.height - 330) : 0
        } else {
            panelWidth = nil
            jacketWidth = max(
                0,
                min(
                    min(680, viewport.width) - 48,
                    (min(510, max(240, viewport.height * 0.52)) - 48) * 0.72))
            artworkHeight = 0
        }
    }
}
