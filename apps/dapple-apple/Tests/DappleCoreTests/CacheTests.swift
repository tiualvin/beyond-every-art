import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class CacheTests: XCTestCase {
    private let guide = Fixture.guide
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DappleCache-\(UUID())")
    private var cache: ReplayCache { ReplayCache(url: folder.appendingPathComponent("image.pigment")) }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
    }

    private func makePage() throws -> Painting {
        let page = try Painting(guide: guide)
        XCTAssertNil(page.checkpointTail())
        for i in 0..<(ReplayCache.threshold + 4) {
            var kit = BrushKit()
            kit.brush = Brush.allCases[i % 5]
            kit.color = Palette.all[i % 3].colors[i % 7]
            let a = Sample(Float((i * 11) % 293 + 30), Float((i * 17) % 448 + 40))
            Fixture.draw(page, a, Sample(a.x + 8, a.y + 13, pressure: 0.82), kit, erase: i % 7 == 0)
        }
        _ = page.undo()
        return page
    }

    private func cachePage(_ page: Painting) throws {
        let before = page.surface.copyPixels()
        let tail = try XCTUnwrap(page.checkpointTail())
        let pixels = try XCTUnwrap(page.surface.copyPixels(before: tail))
        try cache.store(pixels, for: page.document, skippingLast: tail.count)
        XCTAssertEqual(before, page.surface.copyPixels())
    }

    func testReconstructionKeepsRecentUndoAndRedoExact() throws {
        let page = try makePage()
        try cachePage(page)
        let snapshot = page.document
        let loaded = try Painting(guide: guide, document: snapshot, replayCache: cache)
        XCTAssertEqual(loaded.surface.copyPixels(), page.surface.copyPixels())
        for _ in 0..<ReplayCache.tailCount {
            guard case .restored = loaded.undo() else { return XCTFail("Lost recent undo") }
            _ = page.undo()
        }
        XCTAssertEqual(loaded.surface.copyPixels(), page.surface.copyPixels())
        guard case .replay(let older) = loaded.undo() else { return XCTFail("Cache was not used") }
        _ = page.undo()
        let earlier = try Painting(guide: guide, document: older, replayCache: cache)
        XCTAssertEqual(earlier.surface.copyPixels(), page.surface.copyPixels())
        while page.redo() { XCTAssertTrue(earlier.redo()) }
        XCTAssertEqual(earlier.surface.copyPixels(), page.surface.copyPixels())
        XCTAssertFalse(earlier.redo())
    }

    func testGrowingHistoryAndShortTailReuseOnlyTheValidatedPrefix() throws {
        let page = try makePage()
        page.discardPatches()
        for i in 0..<2 {
            Fixture.draw(page, Sample(40, 90), Sample(120, 110 + Float(i * 50)))
        }
        XCTAssertEqual(page.checkpointTail()?.count, 2)
        let prefix = page.document.cursor - 2
        try cachePage(page)
        Fixture.draw(page, Sample(215, 222), Sample(270, 315))
        let scratch = try PaintSurface(guide: guide)
        XCTAssertEqual(cache.restore(page.document, into: scratch), prefix)
        let reopened = try Painting(guide: guide, document: page.document, replayCache: cache)
        XCTAssertEqual(reopened.surface.copyPixels(), page.surface.copyPixels())
        // A valid, re-encoded mark retaining its UUID must invalidate the cache.
        var strokes = page.document.strokes
        XCTAssertTrue(strokes[0].append(Sample(300, 450)))
        let changed = Drawing(strokes: strokes, cursor: strokes.count)
        XCTAssertEqual(cache.restore(changed, into: scratch), 0)
        let writable = try FileHandle(forWritingTo: cache.url)
        try writable.truncate(atOffset: 128 * 1024 * 1024)
        try writable.close()
        XCTAssertEqual(cache.restore(page.document, into: scratch), 0)
    }

    func testColdRedoOnlyPublishesAfterSuccessAndRejectsStaleWork() throws {
        let page = try makePage()
        page.discardPatches()
        let before = page.surface.copyPixels()
        let job = try XCTUnwrap(page.uncachedRedo())
        let prepared = try job.render()
        XCTAssertEqual(page.surface.copyPixels(), before)
        XCTAssertTrue(page.apply(prepared))
        let after = page.surface.copyPixels()
        XCTAssertNotEqual(after, before)
        XCTAssertEqual(after, try Painting(guide: guide, document: page.document).surface.copyPixels())
        XCTAssertFalse(page.apply(prepared))
        guard case .restored = page.undo() else { return XCTFail("Expected an undo patch") }
        XCTAssertEqual(page.surface.copyPixels(), before)
        XCTAssertNil(page.uncachedRedo())
        page.discardPatches()
        let stale = try XCTUnwrap(page.uncachedRedo()).render()
        Fixture.draw(page, Sample(50, 110), Sample(180, 240))
        _ = page.undo()
        XCTAssertFalse(page.apply(stale))
        XCTAssertEqual(page.surface.copyPixels(), before)
    }

    func testCorruptMissingOrStaleFileFallsBackToStrokeReplay() throws {
        let page = try makePage()
        let expected = page.surface.copyPixels()
        func checkFallback(_ drawing: Drawing, _ original: Data) throws {
            let surface = try PaintSurface(guide: guide)
            XCTAssertEqual(cache.restore(drawing, into: surface), 0)
            let loaded = try Painting(guide: guide, document: drawing, replayCache: cache)
            XCTAssertEqual(loaded.surface.copyPixels(), original)
        }
        try checkFallback(page.document, expected)
        try cachePage(page)
        var other = page.document.strokes
        other[0] = Stroke(style: Fixture.style, start: Sample(63, 36))
        let changed = Drawing(strokes: other, cursor: page.document.cursor)
        try checkFallback(changed, try Painting(guide: guide, document: changed).surface.copyPixels())
        var damaged = try Data(contentsOf: cache.url)
        damaged[87] ^= 0xAA
        try damaged.write(to: cache.url)
        try checkFallback(page.document, expected)
        try Data("torn".utf8).write(to: cache.url)
        try checkFallback(page.document, expected)
        page.discardPatches()
        XCTAssertEqual(page.checkpointTail()?.count, 0)
        XCTAssertEqual(page.surface.copyPixels(), expected)
    }
}
