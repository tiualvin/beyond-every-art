import Foundation
import XCTest
@testable import Dapple

/// Use the same observable controller, disk writer and cover refresh as the
/// app. Every test owns its files independently of the default book.
final class StudioTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("DappleStudio-\(UUID())")

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    @MainActor
    private func launch() throws -> Studio {
        let (guide, art) = try ArtResources.load()
        let store = PageStore(root: root, guide: guide)
        let document = try store.open()
        let page = try Painting(guide: guide, document: document.drawing)
        let cover = try ArtResources.cover(page, printLayer: art)
        let kit = store.loadKit()
        return Studio(
            OpenBook(
                store: PageWriter(store), replayCache: nil, recovery: document.recovery,
                kit: kit, art: art, cover: cover, painting: page, gpu: nil))
    }

    @MainActor
    private func settle(_ studio: Studio) async throws {
        for _ in 0..<500 {
            if !studio.closing && !studio.busy { return }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTFail("The editor did not finish saving or refreshing the cover")
    }

    @MainActor
    private func draw(_ studio: Studio) throws {
        XCTAssertTrue(studio.acceptsDrawing)
        let layout = EditorLayout(size: CGSize(width: 375, height: 647))
        let input = CanvasInput(painting: studio.painting, layout: layout)
        let start = Contact(id: 1, point: input.pose.screen(CGPoint(x: 63, y: 36)), time: 1)
        let end = Contact(id: 1, point: input.pose.screen(CGPoint(x: 106, y: 36)), time: 1.04)
        input.begin(start, tools: studio.tools, kit: studio.kit)
        input.move(end)
        guard case .committed(let stroke)? = input.end(end) else { return XCTFail("Missing stroke") }
        studio.committed(stroke)
    }

    @MainActor
    func testAdjustDrawCloseColdResumeAndDiscardedUndoCache() async throws {
        let studio = try launch()
        XCTAssertFalse(studio.started)
        studio.open()
        studio.select(.brush, via: .options)
        XCTAssertFalse(studio.acceptsDrawing)
        studio.editKit { $0.brush = .wash }
        studio.editKit { $0.brush = .ink }
        XCTAssertEqual(studio.tools.tray, .brushes)
        studio.showAdjust()
        studio.editKit {
            $0.settings = BrushSettings(size: 14, opacity: 80)
            $0.insideLines = true
            $0.pressure = false
        }
        studio.dismissTray()
        try draw(studio)
        let expected = studio.painting.surface.copyPixels()
        XCTAssertEqual(studio.painting.document.strokes.first?.style.region, 190)
        XCTAssertTrue(studio.canUndo)
        studio.painting.discardPatches()
        studio.undo()
        try await settle(studio)
        XCTAssertFalse(studio.canUndo)
        XCTAssertTrue(studio.canRedo)
        studio.close()
        try await settle(studio)
        XCTAssertFalse(studio.editing)
        XCTAssertFalse(studio.pageError)
        XCTAssertFalse(studio.saving)
        let cold = try launch()
        XCTAssertTrue(cold.started)
        XCTAssertEqual(cold.kit, studio.kit)
        XCTAssertEqual(cold.kit[.wash], Brush.wash.initial)
        cold.open()
        cold.redo()
        XCTAssertTrue(cold.busy)
        XCTAssertFalse(cold.acceptsDrawing)
        try await settle(cold)
        XCTAssertEqual(cold.painting.surface.copyPixels(), expected)
        cold.undo()
        XCTAssertFalse(cold.canUndo)
        cold.redo()
        XCTAssertFalse(cold.busy)
        XCTAssertEqual(cold.painting.surface.copyPixels(), expected)
        cold.close()
        try await settle(cold)
        XCTAssertEqual(try launch().painting.surface.copyPixels(), expected)
    }

    @MainActor
    func testChoosingColorFromEveryToolReturnsToBrush() async throws {
        let studio = try launch()
        studio.open()
        for tool in [Tool.erase, .move, .brush] {
            if studio.tools.selected != tool { studio.select(tool) }
            studio.showColors()
            XCTAssertEqual(studio.tools.tray, .color)
            studio.editKit { $0.color = 0x7A243D }
            studio.dismissTray()
            XCTAssertNil(studio.tools.tray)
            XCTAssertEqual(studio.tools.selected, .brush)
            XCTAssertEqual(studio.kit.recent, [0x7A243D])
        }
        try draw(studio)
        XCTAssertFalse(try XCTUnwrap(studio.painting.document.strokes.last).style.erase)
        studio.close()
        try await settle(studio)
        XCTAssertEqual(try launch().kit.recent, [0x7A243D])
    }

    @MainActor
    func testConflictKeepsBothBooksIndependent() async throws {
        let studio = try launch()
        studio.open()
        try draw(studio)
        studio.close()
        try await settle(studio)
        studio.open()
        let guide = studio.painting.surface.guide
        let other = PageStore(root: root, guide: guide)
        var changed = try other.open().drawing
        changed.starter = false
        try other.save(changed)
        studio.editKit { $0.color = 0x7A243D }
        try draw(studio)
        studio.close()
        try await settle(studio)
        XCTAssertTrue(studio.conflict)
        XCTAssertTrue(studio.editing)
        studio.prepareSeparateCopy()
        try await settle(studio)
        let folder = try XCTUnwrap(studio.backup?.folder)
        defer { try? FileManager.default.removeItem(at: folder.deletingLastPathComponent()) }
        let copy = PageStore(root: folder, guide: guide)
        XCTAssertEqual(try copy.open().drawing, studio.painting.document)
        XCTAssertEqual(copy.loadKit(), studio.kit)
        XCTAssertEqual(try other.open().drawing, changed)
        XCTAssertTrue(studio.pageError)
    }

    @MainActor
    func testFailedCloseKeepsUnsavedPageUntilRetrySucceeds() async throws {
        let studio = try launch()
        studio.open()
        let obstacle = root.appendingPathComponent(BakeryNap.id)
        try Data("test obstacle".utf8).write(to: obstacle)
        try draw(studio)
        let expected = studio.painting.document
        studio.close()
        try await settle(studio)
        XCTAssertTrue(studio.pageError)
        XCTAssertTrue(studio.editing)
        XCTAssertEqual(studio.painting.document, expected)
        try FileManager.default.removeItem(at: obstacle)
        studio.retrySave()
        studio.close()
        try await settle(studio)
        XCTAssertFalse(studio.pageError)
        XCTAssertFalse(studio.editing)
        XCTAssertEqual(try launch().painting.document, expected)
    }
}
