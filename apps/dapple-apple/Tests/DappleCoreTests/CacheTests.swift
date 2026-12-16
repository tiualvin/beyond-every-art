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
        try cache.store(pixels, for: page.document)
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
        XCTAssertNil(page.checkpointTail())
        XCTAssertEqual(page.surface.copyPixels(), expected)
    }
}
