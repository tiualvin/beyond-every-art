import Foundation
import XCTest
#if canImport(UIKit)
    import UIKit
    import SwiftUI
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
            if !shelf.busy && !shelf.collection.saving && !shelf.journal.saving && !shelf.savingSettings
                && shelf.studio?.busy != true && shelf.studio?.closing != true
            {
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
        sample.setStarter(false)
        XCTAssertFalse(sample.changedMarks)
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
    func testOpeningPrintCannotSwitchDocumentsBlockRecoveryOrSurviveAStaleCallback() async throws {
        let shelf = launch()
        let image = try OpenBook.load(.bakeryNap, from: storage, kit: shelf.kit).cover
        let location = PrintLocation(
            bounds: CGRect(x: 12, y: 162, width: 180, height: 216), window: CGSize(width: 414, height: 896))
        let first = OpeningPrint(page: .bakeryNap, image: image, source: location)
        shelf.open(.moonriseCove, preview: first)
        XCTAssertNil(shelf.opening)
        XCTAssertFalse(shelf.busy)
        shelf.open(.bakeryNap, from: "Search", preview: first)
        XCTAssertEqual(shelf.opening?.id, first.id)
        shelf.open(.breadDay)
        try await settle(shelf)
        let editor = try XCTUnwrap(shelf.studio)
        XCTAssertEqual(shelf.editorOrigin, "Search")
        XCTAssertEqual(editor.artwork, .bakeryNap)
        XCTAssertFalse(editor.canUndo)
        shelf.finishOpening(UUID())
        XCTAssertEqual(shelf.opening?.id, first.id)
        shelf.finishOpening(first.id)
        XCTAssertNil(shelf.opening)
        try await close(shelf, editor: editor)

        // Returning from a modal has no valid tile geometry. A completion
        // from the previous lift must not remove this new, centered print.
        shelf.open(.pondPals, from: "My Bookshelf")
        try await settle(shelf)
        let current = try XCTUnwrap(shelf.opening)
        XCTAssertNil(current.source)
        XCTAssertEqual(current.page, .pondPals)
        shelf.finishOpening(first.id)
        XCTAssertEqual(shelf.opening?.id, current.id)
        try await close(shelf, editor: XCTUnwrap(shelf.studio))
        XCTAssertNil(shelf.opening)
    }

    @MainActor
    func testFailedOpenClearsThePrintAndReenablesBrowsing() async throws {
        // A stale in-memory catalogue is insufficient. The real document
        // must still be authorized by the local receipt on disk.
        let old = GalleryCatalog(unlocked: [.moonriseCove])
        let shelf = Bookshelf(storage: storage, catalog: old)
        let image = try OpenBook.load(.bakeryNap, from: storage, kit: shelf.kit).cover
        let print = OpeningPrint(page: .moonriseCove, image: image, source: nil)
        shelf.open(.moonriseCove, from: "Search", preview: print)
        XCTAssertEqual(shelf.opening?.id, print.id)
        try await settle(shelf)
        XCTAssertNil(shelf.opening)
        XCTAssertNil(shelf.studio)
        XCTAssertNotNil(shelf.problem)
        XCTAssertFalse(shelf.busy)
        shelf.problem = nil
        shelf.open(.bakeryNap, from: "Search")
        try await settle(shelf)
        let editor = try XCTUnwrap(shelf.studio)
        XCTAssertEqual(editor.artwork, .bakeryNap)
        try await close(shelf, editor: editor)
    }

    @MainActor
    func testPremiumPageRequiresSessionAfterColdLaunch() async throws {
        let shelf = launch()
        shelf.open(.starGarden)
        XCTAssertFalse(shelf.busy)
        XCTAssertThrowsError(try OpenBook.load(.starGarden, from: storage, kit: shelf.kit))
        #if DEBUG
            shelf.previewPremium = true
            shelf.open(.starGarden)
            try await settle(shelf)
            let editor = try XCTUnwrap(shelf.studio)
            XCTAssertTrue(editor.painting.begin(at: Sample(180, 220), kit: editor.kit))
            editor.committed(try XCTUnwrap(editor.painting.end()))
            try await close(shelf, editor: editor)
            let cold = launch()
            XCTAssertFalse(cold.access.premium)
            XCTAssertNil(cold.catalog.feature)
            cold.open(.starGarden)
            XCTAssertFalse(cold.busy)
            cold.previewPremium = true
            XCTAssertEqual(cold.catalog.feature, .starGarden)
            cold.open(.starGarden)
            try await settle(cold)
            let resumed = try XCTUnwrap(cold.studio)
            XCTAssertTrue(resumed.painting.document.started)
            try await close(cold, editor: resumed)
        #endif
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
        let image = try OpenBook.load(.breadDay, from: storage, kit: shelf.kit).cover
        let preview = OpeningPrint(page: .breadDay, image: image, source: nil)
        let damaged = root.appendingPathComponent("bread-day/page.json")
        let bytes = Data("interrupted".utf8)
        try bytes.write(to: damaged, options: .atomic)
        shelf.open(.breadDay, preview: preview)
        try await settle(shelf)
        XCTAssertNil(shelf.opening, "A stale preview must never cover recovery actions")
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

    @MainActor
    func testDraftSaveAndDiscardWaitForInFlightAutosave() async throws {
        let files = CreativeFiles(root: root)
        let journal = PersonalStore(files.journal, initial: ColorJournal())
        await journal.load()
        var value = JournalDraft()
        value.value.thoughts = "First draft"
        let draft = value
        let first = Task {
            await journal.change { state in
                Thread.sleep(forTimeInterval: 0.04)
                try state.keep(draft)
            }
        }
        for _ in 0..<100 where !journal.saving { await Task.yield() }
        XCTAssertTrue(journal.saving)
        let canceled = await journal.change { $0.discard(id: draft.id) }
        let written = await first.value
        XCTAssertTrue(written && canceled)
        XCTAssertFalse(journal.saving)
        XCTAssertEqual(try files.journal.load().value.drafts, [])
        let writingAgain = Task {
            await journal.change { state in
                Thread.sleep(forTimeInterval: 0.04)
                try state.keep(draft)
            }
        }
        for _ in 0..<100 where !journal.saving { await Task.yield() }
        XCTAssertTrue(journal.saving)
        value.value.thoughts = "Final"
        let final = value
        let saved = await journal.change { try $0.save(final) }
        let autosaved = await writingAgain.value
        XCTAssertTrue(autosaved && saved)
        let reopened = try files.journal.load().value
        XCTAssertEqual(reopened.entries, [final.value])
        XCTAssertTrue(reopened.drafts.isEmpty)
    }

    @MainActor
    func testJournalAndBookUseOneDrawingWithProtectedNotesAcrossLaunch() async throws {
        let shelf = launch()
        await shelf.collection.load()
        await shelf.journal.load()
        let book = ArtBook(title: "Slow mornings", pages: [Artwork.gardenAnemones.id])
        let palette = PersonalPalette(title: "Rose", colors: [0xE65467, 0xC04455])
        let free = CreativeAccess()
        let created = await shelf.collection.change {
            try $0.save(book, replacing: nil, access: free)
            try $0.highlight(book.id, enabled: true)
            try $0.save(palette, replacing: nil, access: free)
        }
        XCTAssertTrue(created)
        var draft = JournalDraft()
        draft.value.pageID = Artwork.gardenAnemones.id
        draft.value.mood = "Curious"
        draft.value.thoughts = "Private test fixture"
        let copy = draft
        let savedDraft = await shelf.journal.change { try $0.keep(copy) }
        XCTAssertTrue(savedDraft)
        shelf.composing = copy
        shelf.open(.gardenAnemones, from: "Journal entry")
        try await settle(shelf)
        let editor = try XCTUnwrap(shelf.studio)
        XCTAssertEqual(shelf.editorOrigin, "Journal entry")
        XCTAssertEqual(editor.personalPalettes, [palette])
        editor.editKit { $0.color = palette.colors[0] }
        XCTAssertTrue(editor.painting.begin(at: Sample(150, 80), kit: editor.kit))
        editor.committed(try XCTUnwrap(editor.painting.end()))
        try await close(shelf, editor: editor)
        XCTAssertEqual(shelf.composing, copy)
        XCTAssertEqual(shelf.collection.value.activity.first?.pages, [Artwork.gardenAnemones.id])
        let saved = await shelf.journal.change { try $0.save(copy) }
        XCTAssertTrue(saved)
        shelf.composing = nil
        let files = CreativeFiles(root: root)
        let shelfData = try Data(contentsOf: files.shelf.url)
        XCTAssertNil(shelfData.range(of: Data(copy.value.thoughts.utf8)))
        #if os(iOS)
            let folder = files.journal.url.deletingLastPathComponent()
            let values = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey])
            XCTAssertEqual(values.isExcludedFromBackup, true)
            #if !targetEnvironment(simulator)
                let attributes = try FileManager.default.attributesOfItem(atPath: files.journal.url.path)
                XCTAssertEqual(attributes[.protectionKey] as? FileProtectionType, .complete)
            #endif
        #endif

        let cold = launch()
        await cold.collection.load()
        await cold.journal.load()
        XCTAssertEqual(cold.collection.value.featured, [book])
        XCTAssertEqual(cold.journal.value.entries, [copy.value])
        let removed = await cold.collection.change { try $0.remove(book) }
        let deleted = await cold.journal.change { try $0.delete(copy.value) }
        XCTAssertTrue(removed && deleted)
        XCTAssertEqual(cold.catalog.feature, .gardenAnemones)
        // Open immediately on relaunch, before a gallery task loads the shelf.
        let immediate = launch()
        immediate.open(.gardenAnemones, from: "Library")
        try await settle(immediate)
        let resumed = try XCTUnwrap(immediate.studio)
        XCTAssertTrue(resumed.canUndo)
        XCTAssertEqual(resumed.personalPalettes, [palette])
        XCTAssertEqual(resumed.kit.color, palette.colors.first)
        try await close(immediate, editor: resumed)
    }

    #if canImport(UIKit)
        @MainActor
        func testPortfolioExportRequiresPreviewAndKeepsPageCount() async throws {
            #if DEBUG
                let shelf = launch()
                let book = ArtBook(title: "Morning", pages: [Artwork.bakeryNap.id, Artwork.windowSeat.id])
                let free = await PortfolioRenderer.make(shelf: shelf, item: .book(book))
                XCTAssertNil(free)
                shelf.previewPremium = true
                let data = await PortfolioRenderer.make(shelf: shelf, item: .book(book))
                let bytes = try XCTUnwrap(data?.data)
                let provider = try XCTUnwrap(CGDataProvider(data: bytes as CFData))
                let pdf = try XCTUnwrap(CGPDFDocument(provider))
                XCTAssertEqual(pdf.numberOfPages, 3)
                let missing = ArtBook(title: "Missing", pages: [Artwork.moonriseCove.id])
                let denied = await PortfolioRenderer.make(shelf: shelf, item: .book(missing))
                XCTAssertNil(denied)
            #endif
        }

        @MainActor
        func testBookCurlHasOneOrTwoFacesAndASafeLastVerso() throws {
            let shelf = launch()
            let ids = [Artwork.flowerShop.id, Artwork.gardenAnemones.id, Artwork.oliveGrove.id]
            XCTAssertNil(PrintPresentation.book(ArtBook(title: "Garden", pages: ids)).arrangement)
            XCTAssertNil(PrintPresentation.collection(title: "In Bloom", pages: ids).arrangement)
            XCTAssertEqual(PrintPresentation.art(pages: ids, start: ids[0]).arrangement, .solo)
            for pad in [false, true] {
                let book = PageSpreads(pages: ids, bookOnPad: pad)
                var position = BookPosition()
                let binding = Binding(get: { position }, set: { position = $0 })
                let reader = CurlReader(shelf: shelf, book: book, position: binding)
                let delegate = reader.makeCoordinator()
                let controller = reader.makePageController(coordinator: delegate)
                XCTAssertEqual(controller.transitionStyle, .pageCurl)
                XCTAssertEqual(controller.spineLocation, pad ? .mid : .min)
                XCTAssertEqual(controller.isDoubleSided, pad)
                let original = try XCTUnwrap(controller.viewControllers)
                XCTAssertEqual(original.count, book.size)
                var leaf = try XCTUnwrap(original.first)
                XCTAssertNil(delegate.pageViewController(controller, viewControllerBefore: leaf))
                for number in 1..<book.leafCount {
                    leaf = try XCTUnwrap(delegate.pageViewController(controller, viewControllerAfter: leaf))
                    let host = try XCTUnwrap(leaf as? UIHostingController<BookLeaf>)
                    XCTAssertEqual(host.rootView.number, number)
                }
                XCTAssertNil(delegate.pageViewController(controller, viewControllerAfter: leaf))
                let last = delegate.spread(book.count - 1)
                XCTAssertEqual(last.count, book.size)
                let finalFace = try XCTUnwrap(last.last as? UIHostingController<BookLeaf>)
                XCTAssertEqual(book.page(at: finalFace.rootView.number), pad ? nil : ids.last)
                delegate.pageViewController(controller, willTransitionTo: last)
                XCTAssertEqual(position.turn, .gesture)
                delegate.pageViewController(
                    controller, didFinishAnimating: true, previousViewControllers: original,
                    transitionCompleted: false)
                XCTAssertEqual(position, BookPosition())
                delegate.pageViewController(controller, willTransitionTo: last)
                controller.setViewControllers(last, direction: .forward, animated: false, completion: nil)
                delegate.pageViewController(
                    controller, didFinishAnimating: true, previousViewControllers: original,
                    transitionCompleted: true)
                XCTAssertEqual(position.turn, .idle)
                XCTAssertEqual(position.index, book.count - 1)
                XCTAssertEqual(
                    delegate.pageViewController(controller, spineLocationFor: .landscapeLeft), reader.spine)
            }
        }

        @MainActor
        func testHomeBadgesAndCompactPremiumInvitation() throws {
            for badge in HomePick.Badge.allCases {
                XCTAssertNotNil(UIImage(systemName: badge.symbol), badge.rawValue)
            }
            #if DEBUG
                let shelf = launch()
                func height(_ type: DynamicTypeSize) -> CGFloat {
                    let view = PremiumInvitation(shelf: shelf).dynamicTypeSize(type)
                    let host = UIHostingController(rootView: view)
                    return host.sizeThatFits(in: CGSize(width: 382, height: 2000)).height
                }
                // The original 414 pt phone capture had a 260 pt tall offer.
                let standard = height(.large)
                XCTAssertEqual(standard, 260 * 0.70, accuracy: 15)
                XCTAssertGreaterThan(height(.accessibility3), standard)
            #endif
        }

        @MainActor
        func testGalleryDockHasDistinctMonochromeSymbolsForBothStates() throws {
            for access: GalleryCatalog.SearchAccess in [.free, .unlocked, .premium, .locked] {
                XCTAssertNotNil(UIImage(systemName: access.symbol))
            }
            var symbols = Set<String>()
            for tab in GalleryTab.allCases {
                for selected in [false, true] {
                    let name = tab.dockSymbol(selected: selected)
                    XCTAssertTrue(symbols.insert(name).inserted, "Reused dock symbol \(name)")
                    let icon = try XCTUnwrap(UIImage(systemName: name), name)
                    XCTAssertTrue(icon.isSymbolImage, name)
                    XCTAssertEqual(name.hasSuffix(".fill"), selected)
                    #if compiler(>=6.2)
                        if #available(iOS 26, *) {
                            let image = try XCTUnwrap(SystemGallery.icon(tab, selected: selected))
                            XCTAssertEqual(image.renderingMode, .alwaysTemplate)
                            XCTAssertTrue(image.isSymbolImage)
                            XCTAssertEqual(image.size, icon.size)
                        }
                    #endif
                }
            }
        }

        @MainActor
        func testPrintOriginFollowsHostScrollingAndDetachment() async throws {
            let scene = try XCTUnwrap(
                UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            let parent = UIViewController()
            window.rootViewController = parent
            window.isHidden = false
            defer {
                window.isHidden = true
                window.rootViewController = nil
            }
            let scroll = UIScrollView(frame: CGRect(x: 14, y: 65, width: 240, height: 240))
            scroll.contentInsetAdjustmentBehavior = .never
            scroll.contentSize = CGSize(width: 240, height: 720)
            parent.view.addSubview(scroll)
            let anchor = PrintAnchor()
            let image = try OpenBook.load(.bakeryNap, from: storage, kit: BrushKit()).cover
            let host = UIHostingController(
                rootView: Color.white.frame(width: 122, height: 146)
                    .locatePrint(.bakeryNap, image: image, at: anchor))
            parent.addChild(host)
            host.view.frame = CGRect(x: 22, y: 64, width: 122, height: 146)
            scroll.addSubview(host.view)
            host.didMove(toParent: parent)
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            await Task.yield()
            let start = try XCTUnwrap(anchor.snapshot(for: .bakeryNap)?.source)
            let target = host.view.convert(host.view.bounds, to: window)
            XCTAssertEqual(start.bounds.midX, target.midX, accuracy: 1)
            XCTAssertEqual(start.bounds.midY, target.midY, accuracy: 1)
            XCTAssertEqual(start.bounds.width, 122, accuracy: 1)
            XCTAssertEqual(start.bounds.height, 146, accuracy: 1)
            XCTAssertNil(anchor.snapshot(for: .breadDay))
            scroll.setContentOffset(CGPoint(x: 0, y: 52), animated: false)
            let moved = try XCTUnwrap(anchor.snapshot(for: .bakeryNap)?.source)
            XCTAssertEqual(start.bounds.minY - moved.bounds.minY, 52, accuracy: 1)
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
            XCTAssertNil(anchor.snapshot(for: .bakeryNap))
        }

        @MainActor
        func testSearchPushKeepsNativeDockSelectionAndHasNoPageDissolve() throws {
            #if compiler(>=6.2)
                if #available(iOS 26, *) {
                    let shelf = launch()
                    let routes = GalleryRouter()
                    let gallery = SystemGallery(shelf: shelf, routes: routes)
                    let delegate = gallery.makeCoordinator()
                    let controller = gallery.makeDockController(coordinator: delegate, phase: .active)
                    controller.loadViewIfNeeded()
                    let library = try XCTUnwrap(controller.tabs.first { $0.identifier == GalleryTab.library.id })
                    let search = try XCTUnwrap(controller.tabs.last as? UISearchTab)
                    XCTAssertNotNil(search.viewController)
                    XCTAssertTrue(delegate.tabBarController(controller, shouldSelectTab: library))
                    controller.selectedTab = library
                    delegate.tabBarController(controller, didSelectTab: library, previousTab: nil)
                    shelf.selection.selectProjects()
                    let before = shelf.selection
                    XCTAssertFalse(delegate.tabBarController(controller, shouldSelectTab: search))
                    XCTAssertEqual(routes.path.count, 1)
                    XCTAssertEqual(shelf.selection, before)
                    XCTAssertTrue(controller.selectedTab === library)
                    XCTAssertFalse(delegate.tabBarController(controller, shouldSelectTab: search))
                    XCTAssertEqual(routes.path.count, 1)
                    let animator = delegate.tabBarController(
                        controller, animationControllerForTransitionFrom: UIViewController(), to: UIViewController()
                    )
                    XCTAssertEqual(animator?.transitionDuration(using: nil), 0)
                }
            #endif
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
