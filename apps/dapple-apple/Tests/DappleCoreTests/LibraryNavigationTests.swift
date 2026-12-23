import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class LibraryNavigationTests: XCTestCase {
    func testEveryHomeLayoutHasOneRouteToEachAvailablePage() {
        for enabled in [false, true] {
            for unlocked in [false, true] {
                var shelf = GalleryCatalog(unlocked: unlocked ? [.moonriseCove] : [])
                for selected in shelf.available {
                    for page in shelf.available {
                        var summary = PageSummary(page)
                        if page == selected {
                            summary.history = 1
                            summary.updatedAt = 42
                        }
                        shelf[page] = summary
                    }
                    for today in DailyPage.rotation {
                        let home = GalleryPresentation(
                            .init(), catalog: shelf, today: today, offersTestAds: enabled)
                        var routes = [home.featured, home.daily].compactMap { $0 }
                        routes += home.sections.flatMap(\.pages)
                        if home.bonus && unlocked { routes.append(.moonriseCove) }
                        XCTAssertEqual(home.featured, selected)
                        XCTAssertEqual(routes.count, Set(routes).count, selected.title)
                        XCTAssertEqual(Set(routes), Set(shelf.available))
                        XCTAssertEqual(home.daily == nil, selected == today)
                        XCTAssertEqual(home.bonus, (enabled || unlocked) && selected != .moonriseCove)
                    }
                }
            }
        }
    }

    func testSearchAndFilterNeverBypassBonusOrRepeatTheHero() {
        var catalog = GalleryCatalog()
        let selection = GallerySelection(query: "cove")
        func results() -> [Artwork] {
            let display = GalleryPresentation(selection, catalog: catalog, today: .lunaMoth, offersTestAds: true)
            XCTAssertNil(display.featured)
            XCTAssertNil(display.daily)
            XCTAssertFalse(display.bonus)
            return display.sections.flatMap(\.pages)
        }
        XCTAssertTrue(results().isEmpty)
        catalog.unlocked.insert(.dawnAndDusk)
        XCTAssertTrue(results().isEmpty)
        catalog.unlocked.insert(.moonriseCove)
        XCTAssertEqual(results(), [.moonriseCove])
        let levels = GalleryPresentation(
            .init(filter: .allLevels), catalog: catalog, today: .lunaMoth, offersTestAds: true)
        XCTAssertEqual(levels.sections.flatMap(\.pages).count, 13)
        XCTAssertNil(levels.featured)
        // Changing a filter below the rail never collapses the content above it.
        XCTAssertEqual(levels.daily, .lunaMoth)
        XCTAssertTrue(levels.bonus)
    }

    func testEveryPageFinishedStillLeavesAReachableLibrary() {
        var catalog = GalleryCatalog(unlocked: [.moonriseCove])
        for page in catalog.available {
            catalog[page].history = 1
            catalog[page].finished = true
        }
        let home = GalleryPresentation(.init(), catalog: catalog, today: .lunaMoth, offersTestAds: true)
        XCTAssertNil(home.featured)
        XCTAssertEqual(home.daily, .lunaMoth)
        XCTAssertTrue(home.bonus)
        XCTAssertEqual(home.sections.flatMap(\.pages).count, 11)
        let studio = GallerySelection(tab: .studio, filter: .finished)
        XCTAssertEqual(studio.pages(from: catalog).count, 13)
    }

    func testFreshLibraryAndContinueOnlyForRealAvailableHistory() {
        var shelf = GalleryCatalog()
        let first = GalleryPresentation(.init(), catalog: shelf, today: .teaForTwo, offersTestAds: true)
        XCTAssertNil(first.featured)
        XCTAssertEqual(first.daily, .teaForTwo)
        XCTAssertTrue(first.bonus)
        XCTAssertEqual(first.sections.flatMap(\.pages), Artwork.free.filter { $0 != .teaForTwo })
        XCTAssertEqual(GalleryTab.allCases, [.library, .favorites, .studio])

        // A recovery or a newer finished drawing cannot displace a redo-only save.
        shelf[.moonriseCove].history = 1
        shelf[.moonriseCove].updatedAt = 400
        shelf[.bakeryNap].history = 2
        shelf[.bakeryNap].updatedAt = 300
        shelf[.bakeryNap].needsReview = true
        shelf[.pondPals].history = 1
        shelf[.pondPals].updatedAt = 200
        shelf[.pondPals].finished = true
        shelf[.windowSeat].updatedAt = 150
        XCTAssertNil(shelf.feature)
        shelf[.teaForTwo].history = 3
        shelf[.teaForTwo].updatedAt = 100
        XCTAssertEqual(shelf[.teaForTwo].marks, 0)
        let sameDay = GalleryPresentation(.init(), catalog: shelf, today: .teaForTwo, offersTestAds: true)
        XCTAssertEqual(sameDay.featured, .teaForTwo)
        XCTAssertNil(sameDay.daily)
        XCTAssertTrue(sameDay.sections.flatMap(\.pages).contains(.bakeryNap))
        shelf[.bakeryNap].needsReview = false
        XCTAssertEqual(shelf.feature, .bakeryNap)
        shelf.unlocked.insert(.moonriseCove)
        XCTAssertEqual(shelf.feature, .moonriseCove)
    }

    func testSubjectsLevelsSearchAndCreditsPreserveTheEntireMatchingSet() {
        var catalog = GalleryCatalog()
        catalog[.flowerShop].history = 1
        for filter in GalleryTab.library.filters + PageFilter.levels {
            let selection = GallerySelection(filter: filter)
            let expected = selection.pages(from: catalog)
            let search = GalleryPresentation(
                selection, catalog: catalog, today: .hillsideCottages, offersTestAds: true, searching: true)
            XCTAssertNil(search.featured)
            XCTAssertNil(search.daily)
            XCTAssertFalse(search.bonus)
            XCTAssertEqual(search.sections.flatMap(\.pages), expected)
            let browsing = GalleryPresentation(
                selection, catalog: catalog, today: .hillsideCottages, offersTestAds: true)
            XCTAssertEqual(browsing.featured, .flowerShop)
            XCTAssertEqual(browsing.daily, .hillsideCottages)
            XCTAssertTrue(browsing.bonus)
            if filter != .all { XCTAssertEqual(browsing.sections.flatMap(\.pages), expected) }
        }
        XCTAssertEqual(GallerySelection(query: "BEYOND every art").pages(from: catalog), Artwork.free)
        XCTAssertEqual(GallerySelection(query: "beyond pond").pages(from: catalog), [.pondPals])
        XCTAssertTrue(GallerySelection(query: "beyond cove").pages(from: catalog).isEmpty)
    }

    func testResponsiveGridInCompactPortraitLandscapeSplitViewAndLargeType() {
        let cases: [(CGFloat, CGFloat, Int)] = [
            (320, 430, 2), (390, 684, 2), (430, 723, 2), (610, 236, 3), (744, 245, 3),
            (820, 1000, 4), (1194, 700, 4), (1366, 940, 4),
        ]
        for (width, height, expected) in cases {
            let size = CGSize(width: width, height: height)
            for tab in GalleryTab.allCases {
                let metrics = GalleryLayout(viewport: size, tab: tab, accessibility: false, largeType: false)
                XCTAssertEqual(metrics.columns, tab == .library ? 2 : expected)
                XCTAssertLessThanOrEqual(metrics.width, width - 32)
                XCTAssertGreaterThan(metrics.tileHeight, 110)
                XCTAssertLessThanOrEqual(metrics.railHeight, height < 420 ? 180 : 266)
                XCTAssertLessThanOrEqual(metrics.resumeWidth, metrics.width / 3)
                XCTAssertGreaterThanOrEqual(metrics.dockHeight, 44)
                XCTAssertGreaterThanOrEqual(metrics.tabWidth, 44)
                let large = GalleryLayout(viewport: size, tab: tab, accessibility: true, largeType: true)
                XCTAssertLessThanOrEqual(large.columns, 2)
                if width < 520 { XCTAssertEqual(large.columns, 1) }
            }
        }
    }

    func testLowDockSharesOneSafeAreaAndDoesNotStretchOnIPad() {
        for (inset, expected) in [(0, 8), (20, 16), (21, 16), (34, 22)] {
            let phone = GalleryLayout(
                viewport: CGSize(width: 375, height: 734), tab: .library, accessibility: false,
                largeType: false, bottomSafeArea: CGFloat(inset))
            XCTAssertEqual(phone.dockBottom, CGFloat(expected))
            XCTAssertEqual(phone.dockWidth, 343)
            XCTAssertEqual(phone.dockHeight, 64)
            XCTAssertEqual(phone.tabHeight, 56)
            XCTAssertEqual(phone.tabWidth, 259 / 3, accuracy: 0.01)
        }
        let pad = GalleryLayout(
            viewport: CGSize(width: 1194, height: 790), tab: .library, accessibility: false,
            largeType: false, bottomSafeArea: 20)
        XCTAssertEqual(pad.dockWidth, 424)
        XCTAssertEqual(pad.width, 700)
        XCTAssertEqual(pad.columns, 2)
        XCTAssertEqual(pad.dockBottom, 16)
        let height =
            CGFloat(834 - 24) - GalleryLayout.headerTop - GalleryLayout.headerHeight
            - GalleryLayout.dockTop - pad.dockHeight - pad.dockBottom
        let landscape = pad.picks(availableHeight: height, complete: true)
        XCTAssertEqual(landscape.railHeight, 250)
        XCTAssertEqual(height - landscape.contentHeight, GalleryPickSizes.clearance)
    }

    func testDockSlotsDuringRotationAndInVeryNarrowWindows() {
        for width: CGFloat in [0, 220, 260, 320, 375, 393, 430, 507, 744, 1194] {
            for height: CGFloat in [0, 285, 430, 734, 812] {
                for inset: CGFloat in [0, 20, 21, 34, 50] {
                    let layout = GalleryLayout(
                        viewport: CGSize(width: width, height: height), tab: .library,
                        accessibility: true, largeType: true, bottomSafeArea: inset)
                    XCTAssertGreaterThanOrEqual(layout.tabWidth, 44)
                    XCTAssertGreaterThanOrEqual(layout.tabHeight, 44)
                    XCTAssertEqual(
                        layout.tabWidth * 3 + 2 * GalleryLayout.dockInset, layout.tabBarWidth, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(layout.dockBottom, inset - 12)
                    XCTAssertEqual(layout.tabBarWidth + GalleryLayout.dockGap + layout.dockHeight, layout.dockWidth)
                    if width >= 220 { XCTAssertLessThanOrEqual(layout.dockWidth, width) }
                    XCTAssertEqual(layout.tabHeight, height < 420 ? 44 : 56)
                }
            }
        }
    }

    func testReturningLibrarySpendsSpareHeightOnArtwork() {
        // Screen width, height and top inset, including the tall phone from the report.
        for (width, height, top): (CGFloat, CGFloat, CGFloat) in [
            (375, 812, 44), (390, 844, 47), (393, 852, 59), (414, 896, 48), (430, 932, 59), (440, 956, 62),
        ] {
            let layout = GalleryLayout(
                viewport: CGSize(width: width, height: height - top - 34), tab: .library,
                accessibility: false, largeType: false, bottomSafeArea: 34)
            let dockY = height - layout.dockHeight - layout.dockBottom
            let start = top + GalleryLayout.headerTop + GalleryLayout.headerHeight
            let available = dockY - GalleryLayout.dockTop - start
            let picks = layout.picks(availableHeight: available, complete: true)
            let gap = dockY - start - picks.contentHeight
            XCTAssertGreaterThanOrEqual(gap, 23, "\(width)")
            XCTAssertLessThanOrEqual(gap, 36, "\(width)")
            XCTAssertGreaterThan(picks.resumeWidth, layout.resumeWidth)
            XCTAssertGreaterThan(picks.railHeight, layout.railHeight)
            XCTAssertLessThanOrEqual(picks.resumeWidth, layout.width * 0.38)
            XCTAssertLessThanOrEqual(picks.railHeight, layout.railHeight * 1.18)
            if width == 414 {
                XCTAssertEqual(picks.resumeWidth, 145)
                XCTAssertEqual(picks.railHeight, 264, accuracy: 0.01)
                XCTAssertEqual(layout.tabWidth, 298 / 3, accuracy: 0.01)
            }
        }
    }

    func testCompactLibraryKeepsCaptionsTogetherAndScrollsToBonus() {
        for (width, height): (CGFloat, CGFloat) in [(320, 568), (375, 667)] {
            let layout = GalleryLayout(
                viewport: CGSize(width: width, height: height - 20), tab: .library,
                accessibility: false, largeType: false)
            let available =
                height - 20 - GalleryLayout.headerTop - GalleryLayout.headerHeight
                - GalleryLayout.dockTop - layout.dockHeight - layout.dockBottom
            let picks = layout.picks(availableHeight: available, complete: true)
            let bonusY = picks.contentHeight - GalleryPickSizes.bonusHeight
            XCTAssertGreaterThan(bonusY, available)
            XCTAssertLessThan(bonusY - GalleryPickSizes.bonusTop, available)
            XCTAssertGreaterThanOrEqual(picks.railHeight, layout.railHeight * 0.8)
            XCTAssertGreaterThanOrEqual(picks.resumeWidth, layout.resumeWidth * 0.8)
        }
    }

    func testPartialShortAndLargeTypeLayoutsKeepTheirNaturalHeights() {
        for (width, height): (CGFloat, CGFloat) in [(320, 548), (414, 814), (844, 354), (1194, 790), (834, 1150)] {
            for large in [true, false] {
                let layout = GalleryLayout(
                    viewport: CGSize(width: width, height: height), tab: .library,
                    accessibility: large, largeType: large, bottomSafeArea: 20)
                let partial = layout.picks(availableHeight: height, complete: false)
                XCTAssertEqual(partial.resumeWidth, layout.resumeWidth)
                XCTAssertEqual(partial.railHeight, layout.railHeight)
                let short = layout.picks(availableHeight: 120, complete: true)
                XCTAssertEqual(short.contentHeight, partial.contentHeight)
                let roomy = layout.picks(availableHeight: 1200, complete: true)
                XCTAssertLessThanOrEqual(roomy.railHeight, 316)
                XCTAssertLessThanOrEqual(roomy.resumeWidth, 152)
                if large || height < 420 {
                    XCTAssertEqual(roomy.contentHeight, partial.contentHeight)
                }
            }
        }
    }

    func testDockSlideTargetsStayInThePillAndMirrorInRightToLeft() {
        let layout = GalleryLayout(
            viewport: CGSize(width: 414, height: 814), tab: .library, accessibility: false, largeType: false)
        let tabs = GalleryTab.allCases
        for (index, tab) in tabs.enumerated() {
            let point = CGPoint(x: (CGFloat(index) + 0.5) * layout.tabWidth, y: layout.tabHeight / 2)
            XCTAssertEqual(layout.tab(at: point, rightToLeft: false), tab)
            XCTAssertEqual(layout.tab(at: point, rightToLeft: true), tabs[tabs.count - index - 1])
        }
        for point in [
            CGPoint(x: 1, y: -1), CGPoint(x: 1, y: layout.tabHeight + 1),
            CGPoint(x: -1, y: 18), CGPoint(x: layout.tabBarWidth + GalleryLayout.dockGap, y: 18),
        ] {
            XCTAssertNil(layout.tab(at: point, rightToLeft: false))
        }
    }

    func testHeaderPositionIsIndependentOfTabGridAndAvailableHeight() {
        for width: CGFloat in [320, 375, 393, 430, 550, 700, 820, 1194, 1366] {
            let margin: CGFloat = width >= 700 ? 30 : 16
            for height: CGFloat in [285, 730, 1024] {
                for tab in GalleryTab.allCases {
                    for large in [false, true] {
                        let layout = GalleryLayout(
                            viewport: CGSize(width: width, height: height), tab: tab, accessibility: large,
                            largeType: large, bottomSafeArea: 34)
                        XCTAssertEqual((width - layout.headerWidth) / 2, margin)
                        XCTAssertGreaterThanOrEqual(layout.headerWidth, layout.width)
                        XCTAssertGreaterThanOrEqual(GalleryLayout.headerHeight, 44)
                    }
                }
            }
        }
    }

    func testFilterToggleRemembersBothRowsAndPreservesSearchScope() {
        for subject in GalleryTab.library.filters {
            for level in PageFilter.levels {
                var browsing = GallerySelection(filter: subject, query: "cat")
                browsing.toggleLevels()
                XCTAssertEqual(browsing.filter, .allLevels)
                XCTAssertEqual(browsing.choices, PageFilter.levels)
                browsing.filter = level
                browsing.toggleLevels()
                XCTAssertEqual(browsing.choices, GalleryTab.library.filters)
                XCTAssertEqual(browsing.filter, subject)
                XCTAssertEqual(browsing.query, "cat")
                var search = browsing
                search.toggleLevels()
                XCTAssertEqual(search.filter, level)
                search.resetSearch()
                search.toggleLevels()
                XCTAssertTrue(search.isHome)
                XCTAssertEqual(browsing.filter, subject)
                XCTAssertEqual(browsing.query, "cat")
                browsing.toggleLevels()
                XCTAssertEqual(browsing.filter, level)
            }
        }
    }

    func testThemesTileAlsoRemembersDifficultyWhenReturningToSubjects() {
        var selection = GallerySelection(filter: .hard)
        selection.chooseSubject(.animals)
        XCTAssertEqual(selection.filter, .animals)
        selection.toggleLevels()
        XCTAssertEqual(selection.filter, .hard)
        selection.chooseSubject(.finished)
        XCTAssertEqual(selection.filter, .hard)
        selection.toggleLevels()
        XCTAssertEqual(selection.filter, .animals)
    }

    func testChangingTabsDropsPreviousLibraryMode() {
        var selection = GallerySelection(filter: .cozy)
        selection.toggleLevels()
        selection.filter = .hard
        for tab in [GalleryTab.studio, .favorites] {
            selection.select(tab)
            let before = selection
            selection.toggleLevels()
            XCTAssertEqual(selection, before)
        }
        selection.select(.library)
        XCTAssertEqual(selection, GallerySelection())
        selection.toggleLevels()
        XCTAssertEqual(selection.filter, .allLevels)
        selection.toggleLevels()
        XCTAssertTrue(selection.isHome)
    }

    func testSettingsFromTheOnePageBuildKeepTheirInkAndNewDefaults() throws {
        let data = Data(
            """
            {"appearance":"Dark","haptics":false,"brush":"Wash","pressure":false,"insideLines":true,
             "palette":2,"color":123456,"recent":[123456,444444],"overrides":{"Wash":{"size":28,"opacity":67}}}
            """.utf8)
        let old = try JSONDecoder().decode(BrushKit.self, from: data)
        XCTAssertEqual(old.appearance, .dark)
        XCTAssertFalse(old.haptics)
        XCTAssertTrue(old.tips)
        XCTAssertFalse(old.fixed)
        XCTAssertEqual(old.favorites.count, 4)
        XCTAssertEqual(old.brush, .wash)
        XCTAssertEqual(old.settings, BrushSettings(size: 28, opacity: 67))
        XCTAssertEqual(old.recent, [123456, 444444])
        XCTAssertTrue(old.insideLines)
        XCTAssertFalse(old.pressure)
        let valid = try JSONDecoder().decode(BrushKit.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(old, valid)
    }

    func testInvalidTestArgumentsNeverResolveToPersonalBook() throws {
        let base = FileManager.default.temporaryDirectory
        let live = try LibraryStorage.device(arguments: [], base: base)
        XCTAssertEqual(live.root.lastPathComponent, "DappleApple-v1")
        for args in [["-DappleTestBook"], ["-DappleTestBook", "../DappleApple-v1"]] {
            XCTAssertThrowsError(try LibraryStorage.device(arguments: args, base: base))
        }
        let id = UUID()
        let args = ["-DappleTestBook", id.uuidString]
        #if DEBUG
            let test = try LibraryStorage.device(arguments: args, base: base)
            XCTAssertNotEqual(live.root, test.root)
            XCTAssertEqual(test.root.lastPathComponent, id.uuidString)
        #else
            XCTAssertThrowsError(try LibraryStorage.device(arguments: args, base: base))
        #endif
    }
}
