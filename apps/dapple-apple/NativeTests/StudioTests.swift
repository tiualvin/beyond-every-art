import Foundation
import XCTest
#if canImport(UIKit)
    import UIKit
#endif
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

    #if canImport(UIKit)
        @MainActor
        func testSoftwareFillHasNoGapWithToolsVisible() throws {
            let studio = try launch()
            studio.open()
            XCTAssertNil(studio.gpu)
            let layouts = [
                EditorLayout(size: CGSize(width: 390, height: 844), insets: .init(top: 47, bottom: 34)),
                EditorLayout(size: CGSize(width: 1194, height: 834), insets: .init(top: 24, bottom: 20)),
            ]
            for layout in layouts {
                let view = PaperView(studio: studio, layout: layout, dark: true)
                view.perform(.fill)
                XCTAssertEqual(view.input.pose, layout.filled)
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                let renderer = UIGraphicsImageRenderer(size: layout.frame.size, format: format)
                let visible = renderer.image { _ in view.draw(view.bounds) }
                let first = try XCTUnwrap(visible.pngData())
                studio.hideTools()
                let hidden = renderer.image { _ in view.draw(view.bounds) }
                let second = try XCTUnwrap(hidden.pngData())
                XCTAssertTrue(first == second, "Toggling tools cropped the software drawing surface")
                // Every full-bleed corner is inside the page's cream margin.
                let cg = try XCTUnwrap(visible.cgImage)
                for x in [0, cg.width - 1] {
                    for y in [0, cg.height - 1] {
                        let rect = CGRect(x: CGFloat(x), y: CGFloat(y), width: 1, height: 1)
                        let pixel = try XCTUnwrap(cg.cropping(to: rect))
                        var rgba = [UInt8](repeating: 0, count: 4)
                        try rgba.withUnsafeMutableBytes { raw in
                            let ctx = try XCTUnwrap(
                                CGContext(
                                    data: raw.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                            ctx.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                        }
                        XCTAssertGreaterThan(rgba[0], 220)
                    }
                }
                studio.showTools()
            }
        }
    #endif

    @MainActor
    func testFillRemovesControlsAndFitRestoresThemWithoutLosingHistory() async throws {
        let studio = try launch()
        studio.open()
        let point = Sample(86, 142)
        XCTAssertTrue(studio.painting.begin(at: point, kit: studio.kit))
        studio.committed(try XCTUnwrap(studio.painting.end()))
        studio.paper(.fill)
        XCTAssertTrue(studio.tools.hidden)
        XCTAssertNil(studio.tools.tray)
        XCTAssertTrue(studio.canUndo)
        studio.undo()
        XCTAssertTrue(studio.tools.hidden)
        studio.paper(.fit)
        XCTAssertFalse(studio.tools.hidden)
        XCTAssertTrue(studio.canRedo)
        studio.close()
        try await settle(studio)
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
        studio.beginContact(start, in: input)
        XCTAssertNil(studio.tools.tray)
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
        XCTAssertTrue(studio.acceptsDrawing)
        studio.editKit { $0.brush = .wash }
        studio.editKit { $0.brush = .ink }
        XCTAssertEqual(studio.tools.tray, .brushes)
        studio.showAdjust()
        studio.editKit {
            $0.settings = BrushSettings(size: 14, opacity: 80)
            $0.insideLines = true
            $0.pressure = false
        }
        XCTAssertEqual(studio.tools.tray, .adjust)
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
    func testTrayTapOnlyClosesOnExposedCanvasAndLeavesHistoryAlone() async throws {
        let studio = try launch()
        let layout = EditorLayout(size: CGSize(width: 390, height: 844))
        let input = CanvasInput(painting: studio.painting, layout: layout)
        let tap = Contact(id: 1, point: layout.fitBounds.center, time: 1)
        studio.beginContact(tap, in: input)
        XCTAssertFalse(input.hasContacts)
        studio.open()
        studio.select(.erase)
        studio.showColors()
        studio.editKit { $0.color = 0x7A243D }
        studio.beginContact(Contact(id: 2, point: layout.tray.center, time: 1), in: input)
        XCTAssertEqual(studio.tools.tray, .color)
        XCTAssertFalse(input.hasContacts)
        studio.beginContact(tap, in: input)
        XCTAssertNil(studio.tools.tray)
        XCTAssertEqual(studio.tools.selected, .brush)
        XCTAssertEqual(studio.kit.recent.first, 0x7A243D)
        XCTAssertNil(input.end(tap))
        XCTAssertFalse(studio.painting.document.canUndo)
        studio.close()
        try await settle(studio)
        XCTAssertFalse(try launch().started)
    }

    @MainActor
    func testBrushColorRoundTripRemembersShadeWithoutChangingHistory() async throws {
        let studio = try launch()
        studio.open()
        studio.select(.brush)
        studio.showColors()
        studio.editKit { $0.color = 0x397898 }
        studio.showBrushes()
        XCTAssertEqual(studio.kit.recent, [0x397898])
        XCTAssertEqual(studio.tools.tray, .brushes)
        XCTAssertFalse(studio.canUndo)
        studio.close()
        try await settle(studio)
        let reopened = try launch()
        XCTAssertEqual(reopened.kit.recent, [0x397898])
        XCTAssertFalse(reopened.started)
    }

    @MainActor
    func testWheelPreviewCommitsOnceBeforeDrawingSuspendingOrClosing() async throws {
        let studio = try launch()
        studio.open()
        studio.showColors()
        let original = studio.kit
        for color: UInt32 in 0..<120 { studio.previewColor(color) }
        XCTAssertEqual(studio.displayedColor, 119)
        XCTAssertEqual(studio.kit, original)
        XCTAssertFalse(studio.saving)
        XCTAssertFalse(studio.canUndo)
        studio.previewColor(0x397898)
        studio.commitColorPreview()
        studio.commitColorPreview()
        XCTAssertEqual(studio.kit.color, 0x397898)
        XCTAssertTrue(studio.kit.recent.isEmpty)
        studio.previewColor(0x3F2C43)
        studio.suspend()
        for _ in 0..<500 {
            if !studio.saving { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(studio.saving)
        XCTAssertEqual(try launch().kit.color, 0x3F2C43)
        XCTAssertFalse(studio.started)

        // Touching the page with the other hand can precede .onEnded.
        studio.previewColor(0xD06047)
        try draw(studio)
        XCTAssertEqual(studio.painting.document.strokes.last?.style.color, 0xD06047)
        XCTAssertEqual(studio.kit.recent.first, 0xD06047)
        studio.previewColor(0xFFFFFF)
        XCTAssertEqual(studio.displayedColor, 0xD06047, "A late wheel sample overwrote the stroke color")
        studio.showColors()
        studio.previewColor(0x443366)
        studio.close()
        try await settle(studio)
        let reopened = try launch()
        XCTAssertEqual(reopened.kit.color, 0x443366)
        XCTAssertEqual(reopened.kit.recent, [0x443366, 0xD06047])
        XCTAssertEqual(reopened.painting.document.strokes.count, 1)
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
