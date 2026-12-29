import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class LibraryNavigationTests: XCTestCase {
    func testOnlySearchHasTheCompleteGridAndHomeHasNoDuplicates() {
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
                        let routes = home.picks.map(\.page) + [selected]
                        XCTAssertTrue(home.sections.isEmpty)
                        XCTAssertEqual(home.featured, selected)
                        XCTAssertEqual(routes.count, Set(routes).count, selected.title)
                        XCTAssertTrue(routes.contains(today))
                        let search = GalleryPresentation(
                            .search(), catalog: shelf, today: today, offersTestAds: enabled)
                        let results = search.sections.flatMap(\.pages)
                        XCTAssertEqual(results.filter(shelf.permits), shelf.available)
                        XCTAssertEqual(results.filter { !shelf.permits($0) }, [.starGarden, .aboveTheClouds])
                        XCTAssertEqual(search.count, shelf.available.count + 2)
                        XCTAssertNil(search.featured)
                        XCTAssertTrue(search.picks.isEmpty)
                        for pick in home.picks {
                            XCTAssertEqual(pick.action == .color, shelf.permits(pick.page))
                            if case .unlock(let reward) = pick.action {
                                XCTAssertTrue(enabled)
                                XCTAssertEqual(reward.page, pick.page)
                                XCTAssertFalse(shelf.unlocked.contains(reward))
                            }
                        }
                    }
                }
            }
        }
    }

    func testDailyRewardAndPremiumCarouselFollowAccessWithoutChangingFreeJournal() throws {
        var catalog = GalleryCatalog()
        let premium: [Artwork] = [.starGarden, .aboveTheClouds]
        for (i, today) in DailyPage.rotation.enumerated() {
            let reward: Reward = i.isMultiple(of: 2) ? .moonriseCove : .daybreakPeaks
            func picks(ads: Bool = true) -> [HomePick] {
                GalleryPresentation(.init(), catalog: catalog, today: today, offersTestAds: ads).picks
            }
            XCTAssertEqual(picks().first?.action, .unlock(reward))
            XCTAssertEqual(picks().first?.page, reward.page)
            XCTAssertEqual(
                picks().map { $0.badge(today: today) },
                [.ad, .featured, .premium, .daily, .premium, .featured])
            XCTAssertEqual(picks().filter { $0.action == .premium }.map(\.page), premium)
            XCTAssertGreaterThanOrEqual(picks().filter { $0.action == .color }.count, 2)
            XCTAssertEqual(picks(ads: false), Array(picks().dropFirst()))
            XCTAssertEqual(catalog.journalDrawing(for: nil, daily: today), today)
            catalog.unlocked.insert(reward)
            XCTAssertEqual(picks(ads: false).first?.action, .color)
            XCTAssertEqual(picks(ads: false).first?.page, reward.page)
            XCTAssertEqual(picks(ads: false).first?.badge(today: today), .unlocked)
            catalog.access.premium = true
            XCTAssertTrue(picks().allSatisfy { $0.action == .color })
            XCTAssertEqual(
                picks().map { $0.badge(today: today) },
                [.unlocked, .featured, .premium, .daily, .premium, .featured])
            catalog = GalleryCatalog()
        }
    }

    func testPremiumProjectsNeedAccessAcrossGalleryAndJournal() {
        var catalog = GalleryCatalog()
        var projects = GallerySelection()
        projects.selectProjects()
        let page = Artwork.starGarden
        catalog[page].history = 1
        catalog.kit.toggleFavorite(page)
        var saved = GallerySelection()
        saved.select(.library)
        for premium in [false, true, false, true] {
            catalog.access.premium = premium
            for selection in [projects, saved] {
                XCTAssertEqual(selection.pages(from: catalog).contains(page), premium)
            }
            XCTAssertTrue(GallerySelection.search().pages(from: catalog).contains(page))
            XCTAssertEqual(catalog.searchAccess(for: page), premium ? .premium : .locked)
            XCTAssertEqual(catalog.permits(page), premium)
            XCTAssertEqual(catalog.feature, premium ? page : nil)
            XCTAssertEqual(catalog.journalDrawing(for: nil, daily: page), premium ? page : nil)
            XCTAssertEqual(catalog[page].history, 1)
        }
    }

    func testSearchAndFilterNeverBypassBonusOrRepeatTheHero() {
        var catalog = GalleryCatalog()
        var selection = GallerySelection.search()
        selection.query = "cove"
        func results() -> [Artwork] {
            let display = GalleryPresentation(selection, catalog: catalog, today: .lunaMoth, offersTestAds: true)
            XCTAssertNil(display.featured)
            XCTAssertTrue(display.picks.isEmpty)
            return display.sections.flatMap(\.pages)
        }
        XCTAssertTrue(results().isEmpty)
        catalog.unlocked.insert(.dawnAndDusk)
        XCTAssertTrue(results().isEmpty)
        catalog.unlocked.insert(.moonriseCove)
        XCTAssertEqual(results(), [.moonriseCove])
        selection.resetSearch()
        selection.toggleLevels()
        let levels = GalleryPresentation(
            selection, catalog: catalog, today: .lunaMoth, offersTestAds: true)
        let matches = levels.sections.flatMap(\.pages)
        XCTAssertEqual(matches.filter(catalog.permits).count, 13)
        XCTAssertEqual(matches.count, 15)
        XCTAssertNil(levels.featured)
        XCTAssertTrue(levels.picks.isEmpty)
        XCTAssertTrue(selection.searching)
        XCTAssertFalse(selection.isHome)
    }

    func testEveryPageFinishedStillLeavesAReachableLibrary() {
        var catalog = GalleryCatalog(unlocked: [.moonriseCove])
        for page in catalog.available {
            catalog[page].history = 1
            catalog[page].finished = true
        }
        let home = GalleryPresentation(.init(), catalog: catalog, today: .lunaMoth, offersTestAds: true)
        XCTAssertNil(home.featured)
        XCTAssertTrue(home.picks.map(\.page).contains(.lunaMoth))
        XCTAssertTrue(home.sections.isEmpty)
        var studio = GallerySelection()
        studio.selectProjects()
        studio.filter = .finished
        XCTAssertEqual(studio.pages(from: catalog).count, 13)
    }

    func testFreshLibraryAndContinueOnlyForRealAvailableHistory() {
        var shelf = GalleryCatalog()
        let first = GalleryPresentation(.init(), catalog: shelf, today: .teaForTwo, offersTestAds: true)
        XCTAssertNil(first.featured)
        XCTAssertTrue(first.picks.map(\.page).contains(.teaForTwo))
        XCTAssertTrue(first.sections.isEmpty)
        XCTAssertEqual(GalleryTab.allCases, [.home, .library, .studio])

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
        XCTAssertFalse(sameDay.picks.map(\.page).contains(.teaForTwo))
        XCTAssertTrue(sameDay.sections.isEmpty)
        XCTAssertTrue(GallerySelection.search().pages(from: shelf).contains(.bakeryNap))
        shelf[.bakeryNap].needsReview = false
        XCTAssertEqual(shelf.feature, .bakeryNap)
        shelf.unlocked.insert(.moonriseCove)
        XCTAssertEqual(shelf.feature, .moonriseCove)
    }

    func testSubjectsLevelsSearchAndCreditsPreserveTheEntireMatchingSet() {
        var catalog = GalleryCatalog()
        catalog[.flowerShop].history = 1
        for filter in GalleryTab.home.filters + PageFilter.levels {
            var selection = GallerySelection.search(subject: filter)
            if PageFilter.levels.contains(filter) {
                selection.toggleLevels()
                selection.filter = filter
            }
            let expected = GallerySelection(filter: filter).pages(from: catalog)
            let locked = Artwork.all.filter { $0.access == .premium && filter.includes($0, status: catalog[$0]) }
            for query in ["", "   ", "beyond every art"] {
                selection.query = query
                let result = GalleryPresentation(
                    selection, catalog: catalog, today: .hillsideCottages, offersTestAds: true)
                XCTAssertNil(result.featured)
                XCTAssertTrue(result.picks.isEmpty)
                let pages = result.sections.flatMap(\.pages)
                XCTAssertEqual(pages.filter(catalog.permits), expected)
                XCTAssertEqual(Set(pages.filter { !catalog.permits($0) }), Set(locked))
                XCTAssertEqual(result.count, expected.count + locked.count)
            }
        }
        XCTAssertEqual(GallerySelection(query: "BEYOND every art").pages(from: catalog), Artwork.free)
        XCTAssertEqual(GallerySelection(query: "beyond pond").pages(from: catalog), [.pondPals])
        XCTAssertTrue(GallerySelection(query: "beyond cove").pages(from: catalog).isEmpty)
    }

    func testGlobalSearchDoesNotBorrowOrOverwriteSavedProjectsOrStudio() {
        var catalog = GalleryCatalog()
        catalog[.pondPals].history = 1
        for tab in GalleryTab.allCases {
            var parent = GallerySelection()
            parent.select(tab)
            if tab == .library {
                parent.selectProjects()
                parent.sort = .title
                parent.query = "pond"
            }
            let original = parent
            var search = GallerySelection.search(subject: .animals)
            XCTAssertEqual(search.choices, [.all, .cozy, .animals, .places])
            XCTAssertFalse(search.projects)
            XCTAssertFalse(search.savedOnly)
            XCTAssertTrue(search.query.isEmpty)
            XCTAssertEqual(search.filter, .animals)
            search.query = "cat"
            XCTAssertTrue(search.pages(from: catalog).contains(.bakeryNap))
            search.toggleLevels()
            search.filter = .hard
            search.toggleLevels()
            XCTAssertEqual(search.filter, .animals)
            XCTAssertEqual(search.query, "cat")
            search.resetSearch()
            XCTAssertEqual(search.pages(from: catalog).filter(catalog.permits), Artwork.free)
            XCTAssertTrue(search.searching)
            XCTAssertEqual(parent, original)
            if tab == .library {
                XCTAssertEqual(parent.pages(from: catalog), [.pondPals])
            }
        }
        XCTAssertEqual(GallerySelection.search(subject: .finished), .search())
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
                XCTAssertEqual(metrics.columns, tab == .home ? 2 : expected)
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

    func testDockSymbolsAndCaptionsLeaveTheWholeTargetAvailable() {
        XCTAssertLessThan(GalleryLayout.dockSymbolSize, GalleryLayout.symbolBox)
        XCTAssertLessThan(GalleryLayout.dockLabelSize, GalleryLayout.captionBox)
        let rows = GalleryLayout.symbolBox + GalleryLayout.captionGap + GalleryLayout.captionBox
        for width: CGFloat in [320, 375, 390, 414, 430, 744, 834, 1194, 1366] {
            let dock = GalleryLayout(
                viewport: CGSize(width: width, height: 730), tab: .home,
                accessibility: false, largeType: false)
            XCTAssertGreaterThanOrEqual(dock.tabWidth, 68)
            XCTAssertGreaterThanOrEqual(dock.tabHeight - rows, 12)
            XCTAssertGreaterThanOrEqual(dock.tabHeight, 44)
            XCTAssertGreaterThanOrEqual(dock.dockHeight, 44)
            XCTAssertLessThan(dock.tabBarWidth + dock.dockHeight, dock.dockWidth)
            XCTAssertEqual(dock.dockWidth, min(424, width - 32))
        }
    }

    func testSearchExpandsFromMagnifierAndReleasesTheCloseButton() {
        for width in stride(from: 220, through: 1370, by: 5) {
            for height in [240, 375, 714, 1024] {
                for (large, accessibility) in [(false, false), (true, false), (true, true)] {
                    let layout = GalleryLayout(
                        viewport: CGSize(width: width, height: height), tab: .home,
                        accessibility: accessibility, largeType: large, bottomSafeArea: 34)
                    let tabs = GalleryDockLayout(layout, phase: .tabs)
                    let opening = GalleryDockLayout(layout, phase: .opening)
                    let search = GalleryDockLayout(layout, phase: .search)
                    XCTAssertEqual(tabs.sections, layout.tabBarWidth)
                    XCTAssertEqual(tabs.field, tabs.height)
                    XCTAssertEqual(opening.sections, opening.height)
                    XCTAssertEqual(opening.width, tabs.width)
                    XCTAssertEqual(opening.sections + GalleryLayout.dockGap + opening.field, opening.width)
                    XCTAssertEqual(opening.trailingSpace, 0)
                    XCTAssertGreaterThan(opening.field, tabs.field)
                    XCTAssertEqual(search.sections, 0)
                    XCTAssertGreaterThan(search.field, opening.field)
                    XCTAssertEqual(search.field + search.trailingSpace, search.width)
                    XCTAssertGreaterThanOrEqual(search.height, 44)
                    XCTAssertGreaterThan(search.trailingSpace, search.height)
                    XCTAssertLessThanOrEqual(search.width, min(CGFloat(width), 620))
                    if width >= 320 {
                        // Clear, the magnifier and the X each have their own slot.
                        XCTAssertGreaterThanOrEqual(search.field - 2 * 44 - 4, 120)
                    }
                }
            }
        }
    }

    func testLowDockSharesOneSafeAreaAndDoesNotStretchOnIPad() {
        for (inset, expected) in [(0, 8), (20, 16), (21, 16), (34, 22)] {
            let phone = GalleryLayout(
                viewport: CGSize(width: 375, height: 734), tab: .home, accessibility: false,
                largeType: false, bottomSafeArea: CGFloat(inset))
            XCTAssertEqual(phone.dockBottom, CGFloat(expected))
            XCTAssertEqual(phone.dockPadding + CGFloat(inset), CGFloat(expected))
            XCTAssertEqual(phone.dockClearance, phone.dockHeight + CGFloat(expected) + GalleryLayout.dockTop)
            XCTAssertEqual(phone.dockWidth, 343)
            XCTAssertEqual(phone.dockHeight, 64)
            XCTAssertEqual(phone.tabHeight, 56)
            XCTAssertEqual(phone.tabWidth, 261 / 3, accuracy: 0.01)
        }
        let pad = GalleryLayout(
            viewport: CGSize(width: 1194, height: 790), tab: .home, accessibility: false,
            largeType: false, bottomSafeArea: 20)
        XCTAssertEqual(pad.dockWidth, 424)
        XCTAssertEqual(pad.width, 700)
        XCTAssertEqual(pad.columns, 2)
        XCTAssertEqual(pad.dockBottom, 16)
    }

    func testDockSlotsDuringRotationAndInVeryNarrowWindows() {
        for width: CGFloat in [0, 220, 260, 320, 375, 393, 430, 507, 744, 1194] {
            for height: CGFloat in [0, 285, 430, 734, 812] {
                for inset: CGFloat in [0, 20, 21, 34, 50, 336] {
                    let layout = GalleryLayout(
                        viewport: CGSize(width: width, height: height), tab: .home,
                        accessibility: true, largeType: true, bottomSafeArea: inset)
                    XCTAssertGreaterThanOrEqual(layout.tabWidth, 44)
                    XCTAssertGreaterThanOrEqual(layout.tabHeight, 44)
                    XCTAssertEqual(
                        layout.tabWidth * 3 + 2 * GalleryLayout.dockInset, layout.tabBarWidth, accuracy: 0.001)
                    XCTAssertGreaterThanOrEqual(layout.dockBottom, inset - 12)
                    XCTAssertLessThanOrEqual(abs(layout.dockPadding), 12)
                    XCTAssertEqual(layout.tabBarWidth + GalleryLayout.dockGap + layout.dockHeight, layout.dockWidth)
                    XCTAssertGreaterThanOrEqual(layout.dockHeight, 44)
                    if width >= 220 { XCTAssertLessThanOrEqual(layout.dockWidth, width) }
                    XCTAssertEqual(layout.tabHeight, height < 420 ? 44 : 56)
                }
            }
        }
    }

    func testCarouselShowsTheNextCardAndAdaptsToLargeType() {
        for width: CGFloat in [320, 375, 390, 430, 610, 744, 820, 1194, 1366] {
            for height: CGFloat in [275, 548, 734, 1024] {
                let size = CGSize(width: width, height: height)
                let phone = GalleryLayout(viewport: size, tab: .home, accessibility: false, largeType: false)
                let large = GalleryLayout(viewport: size, tab: .home, accessibility: true, largeType: true)
                XCTAssertGreaterThan(large.cardWidth, phone.cardWidth)
                for layout in [phone, large] {
                    XCTAssertGreaterThanOrEqual(layout.cardWidth, 150)
                    let stride = layout.cardWidth + GalleryLayout.gap
                    let complete = floor((layout.width + GalleryLayout.gap) / stride)
                    XCTAssertGreaterThanOrEqual(layout.width - complete * stride, 32)
                    XCTAssertLessThanOrEqual(layout.railHeight, height < 420 ? 180 : 266)
                    XCTAssertGreaterThan(4 * layout.cardWidth + 3 * GalleryLayout.gap, layout.width)
                }
            }
        }
    }

    func testDockSlideTargetsStayInThePillAndMirrorInRightToLeft() {
        let layout = GalleryLayout(
            viewport: CGSize(width: 414, height: 814), tab: .home, accessibility: false, largeType: false)
        let tabs = GalleryTab.allCases
        for (index, tab) in tabs.enumerated() {
            let point = CGPoint(x: (CGFloat(index) + 0.5) * layout.tabWidth, y: layout.tabHeight / 2)
            XCTAssertEqual(layout.tab(at: point, rightToLeft: false), tab)
            XCTAssertEqual(layout.tab(at: point, rightToLeft: true), tabs[tabs.count - index - 1])
        }
        for point in [
            CGPoint(x: 1, y: -1), CGPoint(x: 1, y: layout.tabHeight + 1),
            CGPoint(x: -1, y: 18), CGPoint(x: layout.tabBarWidth + 1, y: 18),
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
                        XCTAssertEqual(layout.titleInset, tab == .studio ? 3.5 : 8)
                        XCTAssertGreaterThan(layout.titleInset, 0)
                    }
                }
            }
        }
    }

    func testFilterToggleRemembersBothRowsAndPreservesSearchScope() {
        for subject in GalleryTab.home.filters {
            for level in PageFilter.levels {
                var browsing = GallerySelection(filter: subject, query: "cat")
                browsing.toggleLevels()
                XCTAssertEqual(browsing.filter, .allLevels)
                XCTAssertEqual(browsing.choices, PageFilter.levels)
                browsing.filter = level
                browsing.toggleLevels()
                XCTAssertEqual(browsing.choices, GalleryTab.home.filters)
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

    func testChoosingASubjectRemembersDifficultyWhenReturningToSubjects() {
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
        for tab in [GalleryTab.studio, .library] {
            selection.select(tab)
            let before = selection
            selection.toggleLevels()
            XCTAssertEqual(selection, before)
        }
        selection.select(.home)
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
