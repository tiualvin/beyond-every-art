import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class GalleryTests: XCTestCase {
    func testSearchFindsFlowersWithinAnimalScenesAndBroadensWithoutLosingTheQuery() {
        let catalog = GalleryCatalog()
        var selection = GallerySelection.search(subject: .animals)
        func display() -> GalleryPresentation {
            GalleryPresentation(selection, catalog: catalog, today: .teaForTwo, offersTestAds: false)
        }
        selection.query = "flower"
        let animals = selection.pages(from: catalog)
        XCTAssertEqual(animals, [.bakeryNap, .pondPals, .moonlitStory])
        XCTAssertTrue(animals.allSatisfy { PageFilter.animals.includes($0, status: catalog[$0]) })
        XCTAssertEqual(selection.filter, .animals)
        let count = display().broaderCount
        selection.showAllMatches()
        let all = selection.pages(from: catalog)
        XCTAssertEqual(selection.query, "flower")
        XCTAssertEqual(selection.filter, .all)
        XCTAssertEqual(count, all.count)
        XCTAssertEqual(Array(all.prefix(2)), [.flowerShop, .gardenAnemones])
        XCTAssertTrue(Set(animals).isSubset(of: all))
        XCTAssertNil(display().broaderCount)

        selection.chooseSubject(.animals)
        selection.query = "lighthouse"
        XCTAssertEqual(display().count, 0)
        XCTAssertEqual(display().broaderCount, 1)
        selection.toggleLevels()
        selection.filter = .hard
        XCTAssertEqual(display().broaderCount, 1)
        selection.showAllMatches()
        XCTAssertEqual(selection.filter, .allLevels)
        XCTAssertEqual(selection.pages(from: catalog), [.coastalWalk])
        selection.query = "z9x8"
        XCTAssertNil(display().broaderCount)
    }

    func testSearchUnderstandsCollectionSubjectPluralAndPunctuation() {
        var search = GallerySelection.search()
        for (query, expected): (String, Artwork) in [
            ("water-lily ducks", .pondPals), ("  CÁFÉ   kittens", .bakeryNap),
            ("Artist’s TABLE, drawing", .windowSeat), ("bunnies", .pondPals),
            ("in bloom striped vase", .gardenAnemones), ("flowers bicycle", .flowerShop),
            ("teddy-bear apron", .breadDay), ("after hours, armchair", .moonlitStory),
            ("hot-air balloon", .aboveTheClouds), ("daisies, cookies", .bakeryNap),
        ] {
            search.query = query
            XCTAssertEqual(search.pages(from: GalleryCatalog()), [expected], query)
        }
        for page in Artwork.all {
            XCTAssertTrue(page.collection?.hasContent == true)
            search.query = page.groupName
            let all = GalleryCatalog(unlocked: [.daybreakPeaks, .moonriseCove])
            XCTAssertTrue(search.pages(from: all).contains(page))
        }
    }

    func testSearchIconsReflectPermissionsAndNeverGrantAccess() {
        var catalog = GalleryCatalog()
        XCTAssertTrue(Artwork.free.allSatisfy { catalog.searchAccess(for: $0) == .free })
        XCTAssertNil(catalog.searchAccess(for: .daybreakPeaks))
        XCTAssertFalse(catalog.discoverable.contains(.daybreakPeaks))
        catalog.unlocked.insert(.daybreakPeaks)
        XCTAssertEqual(catalog.searchAccess(for: .daybreakPeaks), .unlocked)
        XCTAssertTrue(catalog.discoverable.contains(.daybreakPeaks))
        for active in [false, true, false] {
            catalog.access.premium = active
            XCTAssertEqual(catalog.searchAccess(for: .starGarden), active ? .premium : .locked)
            XCTAssertEqual(catalog.available.contains(.starGarden), active)
            XCTAssertTrue(catalog.discoverable.contains(.starGarden))
            XCTAssertFalse(catalog.discoverable.contains(.moonriseCove))
        }
    }

    func testFreeCatalogFiltersSearchAndGroups() {
        let shelf = GalleryCatalog()
        XCTAssertEqual(shelf.available.count, 12)
        XCTAssertEqual(Artwork.all.count, 16)
        XCTAssertEqual(Set(Artwork.all.map(\.id)).count, 16)
        XCTAssertNil(shelf.feature)
        XCTAssertEqual(shelf.available.filter { shelf[$0].starter }.count, 4)
        var gallery = GallerySelection(filter: .allLevels)
        let groups = gallery.sections(gallery.pages(from: shelf))
        XCTAssertEqual(groups.map(\.id), ["Easy", "Medium", "Hard"])
        XCTAssertEqual(groups.map(\.pages.count), [4, 4, 4])
        gallery.query = "  ARTIST's   books  "
        XCTAssertEqual(gallery.pages(from: shelf), [.windowSeat])
        gallery.filter = .easy
        XCTAssertTrue(gallery.pages(from: shelf).isEmpty)
        gallery.query = "striped vase"
        XCTAssertEqual(gallery.pages(from: shelf), [.gardenAnemones])
        gallery.filter = .animals
        gallery.query = "BEAR"
        XCTAssertEqual(gallery.pages(from: shelf), [.breadDay])
        gallery.filter = .places
        gallery.query = "garden"
        XCTAssertTrue(gallery.pages(from: shelf).contains(.gardenAnemones))
        gallery.filter = .cozy
        gallery.query = "little cat"
        XCTAssertEqual(gallery.pages(from: shelf), [.bakeryNap])
        gallery.resetSearch()
        XCTAssertTrue(gallery.isHome)
    }

    func testStarterColorsAreNotPersonalProgressAndUndoKeepsResume() {
        var shelf = GalleryCatalog()
        var gallery = GallerySelection()
        gallery.selectProjects()
        XCTAssertTrue(gallery.pages(from: shelf).isEmpty)
        gallery.filter = .collections
        XCTAssertTrue(gallery.pages(from: shelf).isEmpty)
        gallery.select(.library)
        gallery.filter = .inProgress
        XCTAssertTrue(gallery.pages(from: shelf).isEmpty)

        // An explicit Finish from an older book still belongs in Finished.
        shelf[.pondPals].finished = true
        shelf[.bakeryNap].history = 1
        shelf[.bakeryNap].marks = 0
        XCTAssertEqual(gallery.pages(from: shelf), [.bakeryNap])
        gallery.selectProjects()
        XCTAssertEqual(gallery.pages(from: shelf), [.bakeryNap])
        gallery.filter = .finished
        XCTAssertEqual(gallery.pages(from: shelf), [.pondPals])
        gallery.filter = .collections
        XCTAssertEqual(gallery.sections(gallery.pages(from: shelf)).first?.pages, [.bakeryNap, .pondPals])
        shelf[.bakeryNap].starter = false
        XCTAssertEqual(shelf.feature, .bakeryNap)
        shelf[.pondPals].finished = false
        XCTAssertEqual(gallery.pages(from: shelf), [.bakeryNap])
    }

    func testPinOrderFiltersCompletionAndLastUnfinished() {
        var shelf = GalleryCatalog()
        var gallery = GallerySelection()
        gallery.select(.library)
        XCTAssertEqual(gallery.pages(from: shelf).map(\.id), shelf.kit.favorites)
        gallery.filter = .unstarted
        XCTAssertEqual(gallery.pages(from: shelf), [.moonlitStory, .bakeryNap, .flowerShop, .windowSeat])
        gallery.sort = .oldest
        XCTAssertEqual(gallery.pages(from: shelf), [.windowSeat, .flowerShop, .bakeryNap, .moonlitStory])
        shelf.kit.toggleFavorite(.gardenAnemones)
        shelf[.gardenAnemones].history = 1
        shelf[.gardenAnemones].updatedAt = 90
        shelf[.windowSeat].history = 1
        shelf[.windowSeat].updatedAt = 100
        XCTAssertEqual(shelf.feature, .windowSeat)
        gallery.sort = .recent
        gallery.filter = .inProgress
        XCTAssertEqual(gallery.pages(from: shelf).first, .gardenAnemones)
        shelf[.windowSeat].finished = true
        XCTAssertEqual(shelf.feature, .gardenAnemones)
        XCTAssertFalse(gallery.pages(from: shelf).contains(.windowSeat))
        gallery.filter = .allPages
        gallery.sort = .title
        XCTAssertEqual(gallery.pages(from: shelf).first, .bakeryNap)
        gallery.selectProjects()
        gallery.filter = .finished
        XCTAssertEqual(gallery.pages(from: shelf), [.windowSeat])
        shelf.kit.toggleFavorite(.gardenAnemones)
        XCTAssertFalse(shelf.kit.favorites.contains(Artwork.gardenAnemones.id))
        for page in Artwork.free { shelf[page].finished = true }
        XCTAssertNil(shelf.feature)
    }

    func testDailyPageUsesCivilMidnightEvenAcrossClockChanges() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let iso = ISO8601DateFormatter()
        for day in ["2026-03-08T08:00:00Z", "2026-11-01T07:00:00Z"] {
            let midnight = try XCTUnwrap(iso.date(from: day))
            let before = DailyPage.page(on: midnight.addingTimeInterval(-1), zone: zone)
            let after = DailyPage.page(on: midnight, zone: zone)
            let index = try XCTUnwrap(DailyPage.rotation.firstIndex(of: before))
            XCTAssertEqual(after, DailyPage.rotation[(index + 1) % 6])
            XCTAssertEqual(after, DailyPage.page(on: midnight.addingTimeInterval(22 * 3600), zone: zone))
        }
        let zoneEast = try XCTUnwrap(TimeZone(identifier: "Asia/Manila"))
        let day = try XCTUnwrap(iso.date(from: "2026-12-16T16:00:00Z"))
        let picks = (0...5).map { DailyPage.page(on: day.addingTimeInterval(Double($0) * 86400), zone: zoneEast) }
        XCTAssertEqual(Set(picks), Set(Artwork.free.filter { $0.kind == .drawing }))
        XCTAssertEqual(picks.first, DailyPage.page(on: day.addingTimeInterval(6 * 86400), zone: zoneEast))
        XCTAssertNotEqual(picks.first, DailyPage.page(on: day, zone: zone))
        XCTAssertEqual(
            DailyPage.page(on: Date(timeIntervalSince1970: -1), zone: TimeZone(secondsFromGMT: 0)!), .coastalWalk)
    }

    func testOriginalNativeSettingsLoadWithoutChangingTools() throws {
        let before = BrushKit()
        var value = try JSONDecoder().decode(BrushKit.self, from: JSONEncoder().encode(before))
        XCTAssertTrue(value.tips)
        XCTAssertFalse(value.fixed)
        XCTAssertEqual(value.favorites.count, 4)
        value.tips = false
        value.fixed = true
        value.favorites = []
        value.startingPalette(2)
        value.appearance = .pastel
        let loaded = try JSONDecoder().decode(BrushKit.self, from: JSONEncoder().encode(value)).sanitized
        XCTAssertEqual(value, loaded)
        XCTAssertEqual(loaded.color, Palette.all[2].colors[1])
        XCTAssertEqual(loaded.favorites, [])
        var dirty = loaded
        dirty.favorites = ["foreign", "window-seat", "window-seat"]
        XCTAssertEqual(dirty.sanitized.favorites, ["window-seat"])
    }
}
