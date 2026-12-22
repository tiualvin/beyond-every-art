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
        XCTAssertNil(levels.daily)
        XCTAssertFalse(levels.bonus)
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

    func testResponsiveGridInCompactPortraitLandscapeSplitViewAndLargeType() {
        let cases: [(CGFloat, CGFloat, Int)] = [
            (320, 430, 2), (390, 684, 2), (430, 723, 2), (610, 236, 3), (744, 245, 3),
            (820, 1000, 4), (1194, 700, 4), (1366, 940, 4),
        ]
        for (width, height, expected) in cases {
            let size = CGSize(width: width, height: height)
            for tab in GalleryTab.allCases {
                let metrics = GalleryLayout(viewport: size, tab: tab, accessibility: false, largeType: false)
                XCTAssertEqual(metrics.columns, expected)
                XCTAssertLessThanOrEqual(metrics.width, width - 32)
                XCTAssertGreaterThan(metrics.tileHeight, 110)
                XCTAssertGreaterThanOrEqual(metrics.featureHeight, 130)
                XCTAssertLessThanOrEqual(metrics.featureHeight, 300)
                if let image = metrics.featureArtWidth {
                    XCTAssertGreaterThanOrEqual(metrics.width - image - 20, 210, "Room for a caption and action")
                }
                let large = GalleryLayout(viewport: size, tab: tab, accessibility: true, largeType: true)
                XCTAssertLessThanOrEqual(large.columns, 2)
                XCTAssertNil(large.featureArtWidth)
                XCTAssertFalse(large.inlineHeader)
                if width < 520 { XCTAssertEqual(large.columns, 1) }
            }
        }
    }

    func testCoverAndSearchReflowWithoutChangingTheGridOrDrawing() {
        let phone = GalleryLayout(
            viewport: CGSize(width: 390, height: 684), tab: .library, accessibility: false, largeType: false)
        XCTAssertEqual(phone.featureHeight, 186)
        XCTAssertNil(phone.featureArtWidth)
        XCTAssertFalse(phone.inlineHeader)
        XCTAssertEqual(phone.columns, 2)
        for viewport in [CGSize(width: 750, height: 305), CGSize(width: 1194, height: 705)] {
            let metrics = GalleryLayout(
                viewport: viewport, tab: .library, accessibility: false, largeType: false)
            XCTAssertNotNil(metrics.featureArtWidth)
            XCTAssertTrue(metrics.inlineHeader)
            XCTAssertLessThanOrEqual(metrics.featureHeight + 74, viewport.height)
            let scaled = GalleryLayout(
                viewport: viewport, tab: .library, accessibility: false, largeType: true)
            XCTAssertNil(scaled.featureArtWidth)
            XCTAssertFalse(scaled.inlineHeader)
        }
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
