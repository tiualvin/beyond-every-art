import Foundation

/// Layout in points, measured in the current window (including iPad Split View).
/// The window height excludes the bottom safe area, which is passed separately.
struct GalleryLayout {
    static let headerTop: CGFloat = 8
    static let headerHeight: CGFloat = 46
    static let gap: CGFloat = 12
    static let dockInset: CGFloat = 4
    static let dockGap: CGFloat = 10
    // Keep both rows identical across all three tabs, including filled symbols.
    static let dockSymbolSize: CGFloat = 19
    static let dockLabelSize: CGFloat = 10.5
    static let symbolBox: CGFloat = 23
    static let captionBox: CGFloat = 16
    static let captionGap: CGFloat = 2
    static let dockTop: CGFloat = 12
    let titleInset: CGFloat
    let headerWidth: CGFloat
    let width: CGFloat
    let columns: Int
    let tileHeight: CGFloat
    let railHeight: CGFloat
    let resumeWidth: CGFloat
    let cardWidth: CGFloat
    let dockWidth: CGFloat
    let dockHeight: CGFloat
    let searchHeight: CGFloat
    let searchWidth: CGFloat
    var tabBarWidth: CGFloat { dockWidth - dockHeight - Self.dockGap }
    var tabWidth: CGFloat { (tabBarWidth - 2 * Self.dockInset) / CGFloat(GalleryTab.allCases.count) }
    var tabHeight: CGFloat { dockHeight - 2 * Self.dockInset }
    let dockBottom: CGFloat
    let dockPadding: CGFloat
    var dockClearance: CGFloat { dockHeight + dockBottom + Self.dockTop }

    init(
        viewport: CGSize, tab: GalleryTab, accessibility: Bool, largeType: Bool,
        bottomSafeArea: CGFloat = 0
    ) {
        // The mirrored screen is roughly 2 pixels per point. Stay inside
        // the safe area even on a phone with a notch or Dynamic Island.
        titleInset = tab == .studio ? 3.5 : Self.headerTop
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
        let ratio: CGFloat = home ? 1.25 : 1.17
        tileHeight = max(112, min(440, tile * ratio))
        resumeWidth = min(130, floor(width / 3))
        let shallow = viewport.height < 420
        // Leave part of the next print visible as a scrolling cue.
        let twoFullCards = width >= (accessibility ? 620 : 480)
        let preferred = twoFullCards ? (width - 64) / 2 : width * (accessibility ? 0.82 : 0.55)
        cardWidth = max(1, min(accessibility ? 310 : 238, floor(preferred)))
        railHeight = min(shallow ? 180 : 266, max(112, cardWidth * 1.15))

        // Use one inset for the tab pill. Do not add a second home-indicator
        // inset to a floating bar already laid out from the bottom edge.
        dockHeight = shallow ? 52 : 64
        let minimum = CGFloat(GalleryTab.allCases.count) * 44 + 2 * Self.dockInset + Self.dockGap + dockHeight
        // Rotation can transiently propose zero width. Keep every slot finite
        // and positive, even before the window has its final bounds.
        dockWidth = min(424, max(minimum, viewport.width - 32))
        dockBottom = bottomSafeArea > 0 ? max(16, bottomSafeArea - 12) : 8
        // SwiftUI already avoids the keyboard. Express the desired bottom
        // offset relative to that edge so a dismissal never adds it twice.
        dockPadding = dockBottom - bottomSafeArea
        searchHeight = accessibility ? 72 : largeType ? 56 : 50
        searchWidth = min(620, max(minimum, viewport.width - 16))
    }

    func tab(at point: CGPoint, rightToLeft: Bool) -> GalleryTab? {
        let tabs = GalleryTab.allCases
        guard point.y >= 0, point.y <= tabHeight, point.x >= 0, point.x < tabWidth * CGFloat(tabs.count)
        else { return nil }
        let i = min(tabs.count - 1, Int(point.x / tabWidth))
        return tabs[rightToLeft ? tabs.count - 1 - i : i]
    }
}

/// The magnifier is the same trailing surface throughout. First it takes
/// space from the tabs. Then the section chip retreats and X separates.
enum GalleryDockPhase {
    case tabs, opening, search

    var searching: Bool { self != .tabs }
}

struct GalleryDockLayout {
    let width: CGFloat
    let height: CGFloat
    let sections: CGFloat
    let field: CGFloat
    let trailingSpace: CGFloat

    init(_ layout: GalleryLayout, phase: GalleryDockPhase) {
        switch phase {
        case .tabs:
            width = layout.dockWidth
            height = layout.dockHeight
            sections = layout.tabBarWidth
            field = height
            trailingSpace = 0
        case .opening:
            width = layout.dockWidth
            height = layout.searchHeight
            sections = height
            field = width - sections - GalleryLayout.dockGap
            trailingSpace = 0
        case .search:
            width = layout.searchWidth
            height = layout.searchHeight
            sections = 0
            trailingSpace = height + 8
            field = width - trailingSpace
        }
    }
}

struct HomePick: Identifiable, Equatable {
    enum Action: Equatable {
        case color, unlock(Reward), premium
    }

    /// The caption is just the page title. VoiceOver still names the badge.
    enum Badge: String, CaseIterable {
        case ad = "Today · Free with a simulated ad"
        case unlocked = "Today · Unlocked"
        case daily = "Today · Free"
        case featured = "Featured · Free"
        case premium = "Premium"

        var symbol: String {
            switch self {
            case .ad: return "lock.fill"
            case .unlocked: return "lock.open.fill"
            case .daily: return "sun.max.fill"
            case .featured: return "star.fill"
            case .premium: return "crown.fill"
            }
        }
    }

    let page: Artwork
    let action: Action
    var id: String { page.id }

    func badge(today: Artwork) -> Badge {
        switch page.access {
        case .rewarded: return action == .color ? .unlocked : .ad
        case .premium: return .premium
        case .free: return page == today ? .daily : .featured
        }
    }

    // Use the same local-day clock as the journal, but keep its suggestion
    // free. A receipt always belongs to the print, even across midnight.
    static func carousel(
        catalog: GalleryCatalog, today: Artwork, excluding cover: Artwork?, offersTestAds: Bool
    ) -> [Self] {
        let index = DailyPage.rotation.firstIndex(of: today) ?? 0
        let unlock: Artwork = index.isMultiple(of: 2) ? .moonriseCove : .daybreakPeaks
        let featured: [Artwork] = [.pondPals, .flowerShop, .breadDay, .bakeryNap]
        let start = index % featured.count
        let free = (featured[start...] + featured[..<start]).filter { $0 != cover }
        let first = free[0], second = free[1]
        let pages: [Artwork] = [unlock, first, .starGarden, today, .aboveTheClouds, second]
        return pages.compactMap { page in
            guard page != cover else { return nil }
            if catalog.permits(page) { return Self(page: page, action: .color) }
            switch page.access {
            case .rewarded(let reward) where offersTestAds:
                return Self(page: page, action: .unlock(reward))
            case .premium:
                return Self(page: page, action: .premium)
            default: return nil
            }
        }
    }
}

/// Only the landing page has picks. Search includes accessible results and
/// locked Premium prints, even when the same page is featured on Home.
struct GalleryPresentation {
    let featured: Artwork?
    let picks: [HomePick]
    let sections: [GallerySection]
    let count: Int
    let broaderCount: Int?

    init(
        _ selection: GallerySelection, catalog: GalleryCatalog, today: Artwork, offersTestAds: Bool
    ) {
        let landing = selection.isHome
        let pages = landing ? [] : selection.pages(from: catalog)
        count = pages.count
        if selection.searching, selection.hasQuery, selection.filter != selection.choices.first {
            var all = selection
            all.showAllMatches()
            let total = all.pages(from: catalog).count
            broaderCount = total > pages.count ? total : nil
        } else {
            broaderCount = nil
        }
        sections = selection.sections(pages)
        let cover = landing ? catalog.feature : nil
        featured = cover
        picks =
            landing
            ? HomePick.carousel(catalog: catalog, today: today, excluding: cover, offersTestAds: offersTestAds)
            : []
    }
}

/// Keep the journal and the cover grid on the same margins. Four covers fit
/// across a tablet, while smaller windows break them into two even rows.
struct StudioLayout {
    let contentWidth: CGFloat
    let drawingWidth: CGFloat
    let roomy: Bool
    let sideBySide: Bool
    let bookColumns: Int
    let bookSpacing: CGFloat
    static let coverRatio: CGFloat = 0.75

    var todayWidth: CGFloat { max(0, min(850, contentWidth - 72)) }
    static let actionWidth: CGFloat = 218
    var todaySpacing: CGFloat {
        min(64, max(24, floor((todayWidth - drawingWidth - Self.actionWidth - 320) / 2)))
    }

    init(viewport: CGSize, accessibility: Bool) {
        sideBySide =
            !accessibility && viewport.width >= 900 && viewport.height >= 500
            && viewport.width > viewport.height
        contentWidth = max(0, min(sideBySide ? 1000 : 800, viewport.width - (sideBySide ? 80 : 32)))
        roomy = contentWidth >= 590 && !accessibility
        bookColumns = contentWidth >= 700 && !accessibility ? 4 : 2
        bookSpacing = bookColumns == 4 ? 18 : 12
        if sideBySide {
            drawingWidth = min(244, max(150, floor((viewport.height - 174) * 0.47 * 0.76)))
        } else {
            drawingWidth = roomy ? (viewport.height < 760 ? 142 : 168) : (contentWidth < 320 ? 90 : 106)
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
