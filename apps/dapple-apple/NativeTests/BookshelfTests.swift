import Foundation
import XCTest
#if canImport(UIKit)
    import UIKit
#endif
@testable import Dapple

final class BookshelfTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("DappleBooks-\(UUID())")
    private var storage: LibraryStorage { LibraryStorage(root: root) }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    @MainActor
    private func launch(arguments: [String] = []) -> Bookshelf {
        Bookshelf(storage: storage, catalog: storage.load(), arguments: arguments)
    }

    @MainActor
    private func settle(_ shelf: Bookshelf) async throws {
        for _ in 0..<1200 {
            if !shelf.busy && !shelf.savingSettings && shelf.studio?.busy != true && shelf.studio?.closing != true {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("The gallery or editor did not settle")
    }

    @MainActor
    private func close(_ shelf: Bookshelf, editor: Studio) async throws {
        editor.close()
        try await settle(shelf)
        XCTAssertFalse(editor.editing)
        shelf.closed(editor)
        try await settle(shelf)
        XCTAssertNil(shelf.studio)
    }

    @MainActor
    func testOpenAfterRapidPreferencesSaveAndMoveBetweenBooks() async throws {
        let shelf = launch()
        shelf.selection.filter = .easy
        shelf.selection.query = "vase"
        for index in 0..<20 {
            shelf.editKit {
                $0.fixed = index % 2 == 1
                $0.haptics = false
                $0.tips = false
                $0.startingPalette(index % 3)
            }
        }
        shelf.editKit {
            $0.appearance = .pastel
            $0.toggleFavorite(.gardenAnemones)
        }
        shelf.open(.gardenAnemones)
        shelf.open(.bakeryNap)
        try await settle(shelf)
        let editor = try XCTUnwrap(shelf.studio)
        XCTAssertEqual(editor.artwork, .gardenAnemones)
        XCTAssertTrue(editor.editing)
        XCTAssertTrue(editor.tools.locked)
        XCTAssertEqual(editor.kit, storage.preferences.load())
        XCTAssertFalse(editor.kit.tips)
        XCTAssertEqual(editor.kit.appearance, .pastel)
        XCTAssertEqual(editor.kit.palette, 1)
        XCTAssertTrue(editor.painting.begin(at: Sample(150, 80), kit: editor.kit))
        editor.committed(try XCTUnwrap(editor.painting.end()))
        editor.editKit { $0.insideLines = true }
        try await close(shelf, editor: editor)
        XCTAssertEqual(shelf.selection.query, "vase")
        XCTAssertEqual(shelf.selection.filter, .easy)
        XCTAssertEqual(shelf.catalog[.gardenAnemones].history, 1)
        XCTAssertEqual(shelf.catalog.feature, .gardenAnemones)

        let cold = launch()
        XCTAssertEqual(cold.catalog.feature, .gardenAnemones)
        XCTAssertEqual(cold.kit.favorites.first, Artwork.gardenAnemones.id)
        cold.open(.bakeryNap)
        try await settle(cold)
        let sample = try XCTUnwrap(cold.studio)
        XCTAssertTrue(sample.starter)
        XCTAssertFalse(sample.canUndo)
        XCTAssertTrue(sample.kit.insideLines)
        try await close(cold, editor: sample)
        XCTAssertEqual(cold.catalog.feature, .gardenAnemones)
        cold.change(.gardenAnemones, .finished(true))
        try await settle(cold)
        XCTAssertTrue(cold.catalog[.gardenAnemones].finished)
        cold.open(.gardenAnemones)
        try await settle(cold)
        let resumed = try XCTUnwrap(cold.studio)
        XCTAssertTrue(resumed.canUndo)
        resumed.undo()
        try await settle(cold)
        try await close(cold, editor: resumed)
        XCTAssertFalse(cold.catalog[.gardenAnemones].finished)
        XCTAssertEqual(cold.catalog[.gardenAnemones].marks, 0)
        XCTAssertEqual(cold.catalog[.gardenAnemones].history, 1)
    }

    @MainActor
    func testSeparateAdAccessAndReopeningWithOffersDisabled() async throws {
        let shelf = launch()
        shelf.open(.moonriseCove)
        XCTAssertFalse(shelf.busy)
        XCTAssertNil(shelf.studio)
        shelf.editKit { $0.appearance = .dusk }
        XCTAssertEqual(shelf.kit.appearance, .system)
        XCTAssertThrowsError(try OpenBook.load(.moonriseCove, from: storage, kit: shelf.kit))
        #if DEBUG
            XCTAssertTrue(shelf.offersTestAds)
            for reward in [Reward.dawnAndDusk, .moonriseCove] {
                shelf.reward = reward
                shelf.applyReward(reward)
                XCTAssertFalse(shelf.catalog.unlocked.contains(reward))
                var ad = RewardSimulation(reward: reward)
                let id = try XCTUnwrap(ad.start())
                XCTAssertTrue(ad.finish(.complete, attempt: id, active: true, receipts: storage.receipts))
                shelf.applyReward(reward)
                XCTAssertTrue(shelf.catalog.unlocked.contains(reward))
                shelf.reward = nil
                if reward == .dawnAndDusk {
                    XCTAssertFalse(shelf.catalog.permits(.moonriseCove))
                    shelf.editKit { $0.appearance = .dusk }
                    try await settle(shelf)
                }
            }
            let cold = launch(arguments: ["-DappleDisableTestAds"])
            XCTAssertFalse(cold.offersTestAds)
            XCTAssertEqual(cold.kit.appearance, .dusk)
            XCTAssertTrue(cold.catalog.permits(Appearance.dawn))
            XCTAssertTrue(cold.catalog.permits(.moonriseCove))
            cold.open(.moonriseCove)
            try await settle(cold)
            let editor = try XCTUnwrap(cold.studio)
            XCTAssertEqual(editor.artwork, .moonriseCove)
            XCTAssertTrue(editor.painting.begin(at: Sample(190, 297), kit: editor.kit))
            editor.committed(try XCTUnwrap(editor.painting.end()))
            try await close(cold, editor: editor)
            XCTAssertEqual(launch().catalog.feature, .moonriseCove)
        #else
            XCTAssertFalse(shelf.offersTestAds)
        #endif
    }

    @MainActor
    func testRecoveryCanBeCancelledAndDoesNotBlockAnotherPage() async throws {
        let shelf = launch()
        shelf.change(.breadDay, .starter(false))
        try await settle(shelf)
        let damaged = root.appendingPathComponent("bread-day/page.json")
        let bytes = Data("interrupted".utf8)
        try bytes.write(to: damaged, options: .atomic)
        shelf.open(.breadDay)
        try await settle(shelf)
        XCTAssertNotNil(shelf.studio?.recovery)
        XCTAssertFalse(shelf.studio?.editing ?? true)
        shelf.cancelRecovery()
        XCTAssertNil(shelf.studio)
        XCTAssertEqual(try Data(contentsOf: damaged), bytes)
        shelf.open(.pondPals)
        try await settle(shelf)
        try await close(shelf, editor: XCTUnwrap(shelf.studio))
        XCTAssertEqual(try Data(contentsOf: damaged), bytes)
        shelf.open(.breadDay)
        try await settle(shelf)
        let editor = try XCTUnwrap(shelf.studio)
        editor.keepRecoveredCopy()
        try await settle(shelf)
        XCTAssertTrue(editor.editing)
        XCTAssertNil(editor.recovery)
        try await close(shelf, editor: editor)
        XCTAssertFalse(shelf.catalog[.breadDay].needsReview)
        XCTAssertFalse(shelf.catalog[.breadDay].starter)
    }

    @MainActor
    func testFailedSettingsSaveCanRetryWithoutChangingPage() async throws {
        let shelf = launch()
        try Data("blocked".utf8).write(to: root)
        shelf.editKit { $0.appearance = .pastel }
        try await settle(shelf)
        XCTAssertTrue(shelf.settingsIssue)
        try FileManager.default.removeItem(at: root)
        shelf.saveSettings()
        try await settle(shelf)
        XCTAssertFalse(shelf.settingsIssue)
        XCTAssertEqual(launch().kit.appearance, .pastel)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("bakery-nap").path))
    }

    #if canImport(UIKit)
        @MainActor
        func testGalleryDockUsesTemplateSymbolsForBothStatesAndLargeContent() throws {
            var symbols = Set<String>()
            for (index, tab) in GalleryTab.allCases.enumerated() {
                let item = tab.makeDockItem(tag: index)
                XCTAssertEqual(item.tag, index)
                XCTAssertEqual(item.title, tab.rawValue)
                XCTAssertEqual(item.accessibilityIdentifier, "tab-" + tab.rawValue.lowercased())
                for selected in [false, true] {
                    let name = tab.dockSymbol(selected: selected)
                    XCTAssertTrue(symbols.insert(name).inserted, "Reused dock symbol \(name)")
                    XCTAssertNotNil(UIImage(systemName: name), "Unavailable dock symbol \(name)")
                }
                for image in [item.image, item.selectedImage, item.largeContentSizeImage] {
                    let icon = try XCTUnwrap(image, tab.rawValue)
                    XCTAssertTrue(icon.isSymbolImage, tab.rawValue)
                    XCTAssertEqual(icon.renderingMode, .alwaysTemplate, tab.rawValue)
                }
            }
        }

        func testAllBundledImagesAndGalleryThumbnailsDecode() async throws {
            let previews = PagePreviews(library: storage)
            for page in Artwork.all {
                let (guide, layer) = try ArtResources.load(page)
                XCTAssertEqual(layer.artwork, page)
                XCTAssertEqual(layer.rgba.count, page.pixelWidth * page.pixelHeight * 4)
                XCTAssertEqual(guide.artwork, page)
                let result = await previews.thumbnail(for: page, summary: PageSummary(page))
                let image = try XCTUnwrap(result, page.title)
                XCTAssertLessThanOrEqual(max(image.width, image.height), 900, page.title)
                XCTAssertGreaterThan(image.width, 140, page.title)
            }
            await previews.clear()
        }
    #endif
}
