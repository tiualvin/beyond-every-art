import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class StoreTests: XCTestCase {
    private var directory: URL!
    private var store: PageStore!
    private var book: URL { directory.appendingPathComponent(BakeryNap.id) }
    private var index: URL { book.appendingPathComponent("page.json") }
    private var previous: URL { book.appendingPathComponent("previous.json") }
    private var marks: URL { book.appendingPathComponent("marks") }
    private func file(_ stroke: Stroke) -> URL { marks.appendingPathComponent(stroke.id.uuidString + ".stroke") }
    private func newStore() -> PageStore { PageStore(root: directory, guide: Fixture.guide) }

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "Dapple-Tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = newStore()
        XCTAssertEqual(try store.open().drawing, Drawing())
    }

    override func tearDownWithError() throws {
        // Linux XCTest can retain the test instance until process exit. Drop
        // the loaded save indexes as soon as this test releases its files.
        store = nil
        defer { directory = nil }
        try FileManager.default.removeItem(at: directory)
    }

    func testCloseRelaunchUndoRedoStarterAndToolMemory() throws {
        let legacy = directory.appendingPathComponent("dapple.project.bakery-nap")
        let original = Data(##"{"version":2,"strokes":[{"color":"#C07956"}]}"##.utf8)
        try original.write(to: legacy)
        let page = try Painting(guide: Fixture.guide)
        var kit = BrushKit()
        kit.insideLines = true
        kit.pressure = false
        kit.brush = .wash
        kit.settings = BrushSettings(size: 42, opacity: 35)
        kit.remember(0xF4B35D)
        page.setStarter(false)
        try store.save(page.document)
        XCTAssertFalse(try newStore().open().drawing.starter)
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit)
        try store.save(page.document)
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit, erase: true)
        let afterEraser = page.surface.copyPixels()
        _ = page.undo()
        try store.save(page.document)
        try store.saveKit(kit)
        let reopened = newStore()
        let loaded = try reopened.open()
        XCTAssertNil(loaded.recovery)
        XCTAssertEqual(loaded.drawing, page.document)
        XCTAssertTrue(loaded.drawing.canRedo)
        XCTAssertEqual(reopened.loadKit(), kit)
        let replay = try Painting(guide: Fixture.guide, document: loaded.drawing)
        XCTAssertEqual(page.surface.copyPixels(), replay.surface.copyPixels())
        XCTAssertTrue(replay.redo())
        XCTAssertEqual(afterEraser, replay.surface.copyPixels())
        XCTAssertEqual(try Data(contentsOf: legacy), original)
    }

    func testDamagedMarkRetainsOtherStrokesAndOriginalBeforeAcceptingCopy() throws {
        var drawing = Drawing()
        for x in [Float(23), 50, 83] { drawing.record(Stroke(style: Fixture.style, start: Sample(x, 41))) }
        drawing.undo()
        try store.save(drawing)
        let damaged = file(drawing.strokes[1])
        let malformed = Data("{".utf8)
        try malformed.write(to: damaged)
        let before = try Data(contentsOf: index)
        let restored = try store.open()
        XCTAssertEqual(restored.recovery, .init(previousSnapshot: false, skipped: 1))
        XCTAssertEqual(restored.drawing.strokes, [drawing.strokes[0], drawing.strokes[2]])
        XCTAssertEqual(restored.drawing.cursor, 1)
        XCTAssertThrowsError(try store.save(Drawing()))
        XCTAssertEqual(try Data(contentsOf: index), before)
        try store.keepRecoveredCopy()
        let archives = try FileManager.default.contentsOfDirectory(
            at: directory.appendingPathComponent("Recovery"),
            includingPropertiesForKeys: nil)
        let copy = try XCTUnwrap(archives.first)
        XCTAssertEqual(try Data(contentsOf: copy.appendingPathComponent("page.json")), before)
        XCTAssertEqual(
            try Data(contentsOf: copy.appendingPathComponent("marks/" + damaged.lastPathComponent)), malformed)
        let reopened = try newStore().open()
        XCTAssertNil(reopened.recovery)
        XCTAssertEqual(reopened.drawing, restored.drawing)
    }

    func testTornIndexRecoversLastGoodGeneration() throws {
        var drawing = Drawing()
        drawing.record(Stroke(style: Fixture.style, start: Fixture.sample))
        try store.save(drawing)
        let first = drawing
        drawing.record(Stroke(style: Fixture.style, start: Sample(111, 346)))
        try store.save(drawing)
        try Data("{".utf8).write(to: index)
        let restored = try store.open()
        XCTAssertEqual(restored.drawing, first)
        XCTAssertEqual(restored.recovery, .init(previousSnapshot: true, skipped: 0))
        XCTAssertThrowsError(try store.save(drawing))
        try store.keepRecoveredCopy()
        XCTAssertEqual(try newStore().open().drawing, first)
    }

    func testWellFormedButDamagedCursorCannotSilentlyUndoWork() throws {
        var drawing = Drawing()
        drawing.record(Stroke(style: Fixture.style, start: Fixture.sample))
        try store.save(drawing)
        let before = drawing
        drawing.record(Stroke(style: Fixture.style, start: Sample(141, 200)))
        try store.save(drawing)
        let bytes = try String(contentsOf: index, encoding: .utf8)
        for cursor in ["0", "-1"] {
            let changed = bytes.replacingOccurrences(of: #""cursor":2"#, with: "\"cursor\":" + cursor)
            XCTAssertNotEqual(changed, bytes)
            try Data(changed.utf8).write(to: index)
            let restored = try store.open()
            XCTAssertEqual(restored.drawing, before)
            XCTAssertEqual(restored.recovery, .init(previousSnapshot: true, skipped: 0))
            XCTAssertThrowsError(try store.save(drawing))
        }
    }

    func testASeparateFormatAndAChangedGuideStayReadOnlyDespiteBackup() throws {
        try store.save(Drawing(starter: false))
        let current = try String(contentsOf: index, encoding: .utf8)
        let otherEdition = current.replacingOccurrences(of: "apple-1", with: "apple-3")
        XCTAssertNotEqual(current, otherEdition)
        for foreign in [#"{"version":2,"strokes":[]}"#, otherEdition] {
            try Data(foreign.utf8).write(to: index)
            XCTAssertThrowsError(try store.open()) { XCTAssertEqual($0 as? PageStoreError, .incompatiblePage) }
            XCTAssertThrowsError(try store.save(Drawing()))
            XCTAssertThrowsError(try store.keepRecoveredCopy())
            XCTAssertEqual(try Data(contentsOf: index), Data(foreign.utf8))
        }
    }

    func testUnknownVersionOrTwoBadIndexesCannotBeOverwritten() throws {
        try store.save(Drawing(starter: false))
        let future = Data(#"{"header":{"format":9},"unknownPayload":[]}"#.utf8)
        try future.write(to: index)
        XCTAssertThrowsError(try store.open()) { XCTAssertEqual($0 as? PageStoreError, .newerFormat) }
        XCTAssertThrowsError(try store.save(Drawing()))
        XCTAssertThrowsError(try store.keepRecoveredCopy())
        XCTAssertEqual(try Data(contentsOf: index), future)
        try Data("broken".utf8).write(to: index)
        try Data("broken".utf8).write(to: previous)
        XCTAssertThrowsError(try store.open()) { XCTAssertEqual($0 as? PageStoreError, .unreadable) }
        XCTAssertThrowsError(try store.save(Drawing()))
        XCTAssertEqual(try Data(contentsOf: index), Data("broken".utf8))
    }

    func testWriteFailureRetryAndStaleSnapshot() throws {
        let stale = newStore()
        _ = try stale.open()
        let failure = Data("a file, not a directory".utf8)
        try failure.write(to: book)
        let draft = Drawing(starter: false)
        XCTAssertThrowsError(try store.save(draft))
        XCTAssertEqual(try Data(contentsOf: book), failure)
        try FileManager.default.removeItem(at: book)
        try store.save(draft)
        XCTAssertThrowsError(try stale.save(Drawing())) { XCTAssertEqual($0 as? PageStoreError, .changedOnDisk) }
        XCTAssertEqual(try newStore().open().drawing, draft)
    }

    func testBranchCollectionWaitsForPreviousGeneration() throws {
        var drawing = Drawing()
        let a = Stroke(style: Fixture.style, start: Fixture.sample)
        let b = Stroke(style: Fixture.style, start: Fixture.sample)
        drawing.record(a)
        drawing.record(b)
        try store.save(drawing)
        drawing.undo()
        drawing.record(Stroke(style: Fixture.style, start: Sample(33, 209)))
        try store.save(drawing)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(b).path))
        drawing.undo()
        try store.save(drawing)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file(b).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(a).path))
        XCTAssertEqual(try store.open().drawing, drawing)
    }

    func testInitialInterruptionRecoversOnlyWrittenMarksAndPreservesStarter() throws {
        let first = Stroke(style: Fixture.style, start: Fixture.sample)
        let last = Stroke(style: Fixture.style, start: Sample(201, 255))
        let expected = Drawing(strokes: [first, last], cursor: 1, starter: false)
        try FileManager.default.createDirectory(at: marks, withIntermediateDirectories: true)
        let obstacle = Data("foreign".utf8)
        try obstacle.write(to: file(last))
        XCTAssertThrowsError(try store.save(expected))
        XCTAssertFalse(FileManager.default.fileExists(atPath: index.path))
        let cold = newStore()
        let partial = try cold.open()
        XCTAssertEqual(partial.drawing, Drawing(strokes: [first], cursor: 1, starter: false))
        XCTAssertEqual(partial.recovery, .init(previousSnapshot: true, skipped: 1))
        try cold.keepRecoveredCopy()
        XCTAssertEqual(try newStore().open().drawing, partial.drawing)
        XCTAssertEqual(try Data(contentsOf: file(last)), obstacle)
    }

    func testForeignAndAmbiguousHeadersAreReadOnlyEvenWithABackup() throws {
        try store.save(Drawing(starter: false))
        let original = try Data(contentsOf: previous)
        for string in [
            #"{"header":{"format":"2","page":"other"},"replacement":[]}"#,
            #"{"header":{"format":1,"page":"other","guide":"other"},"future":[]}"#,
            #"{"version":9,"header":{"format":1},"replacement":[]}"#,
            #"{"header":{"format":1,"page":"bakery-nap","guide":"changed"},"future":true}"#,
            #"{"header":{"format":true},"replacement":[]}"#,
        ] {
            let foreign = Data(string.utf8)
            try foreign.write(to: index)
            XCTAssertThrowsError(try store.open())
            XCTAssertThrowsError(try store.save(Drawing()))
            XCTAssertThrowsError(try store.keepRecoveredCopy())
            XCTAssertEqual(try Data(contentsOf: index), foreign)
            XCTAssertEqual(try Data(contentsOf: previous), original)
        }
    }

    func testSecondIndexAndAcceptedRecoveryAreRevalidated() throws {
        let mark = Stroke(style: Fixture.style, start: Fixture.sample)
        let document = Drawing(strokes: [mark], cursor: 1)
        try store.save(document)
        let backup = try Data(contentsOf: previous)
        let foreign = Data(#"{"header":{"format":9}}"#.utf8)
        try foreign.write(to: previous)
        XCTAssertThrowsError(try store.save(Drawing())) {
            XCTAssertEqual($0 as? PageStoreError, .changedOnDisk)
        }
        XCTAssertEqual(try Data(contentsOf: previous), foreign)
        try backup.write(to: previous)
        try Data("torn".utf8).write(to: index)
        XCTAssertEqual(try store.open().drawing, document)
        try Data("changed".utf8).write(to: file(mark))
        XCTAssertThrowsError(try store.keepRecoveredCopy())
        XCTAssertThrowsError(try store.verifySavedPage())
        XCTAssertEqual(try Data(contentsOf: index), Data("torn".utf8))
    }

    func testDuplicateIDsAndAbandonedIncompleteBranch() throws {
        let first = Stroke(style: Fixture.style, start: Fixture.sample)
        let orphan = Stroke(style: Fixture.style, start: Sample(200, 250))
        let last = Stroke(style: Fixture.style, start: Sample(208, 268))
        try store.save(Drawing(strokes: [first], cursor: 1))
        XCTAssertThrowsError(try store.save(Drawing(strokes: [first, first], cursor: 2)))
        try Data("obstacle".utf8).write(to: file(last))
        XCTAssertThrowsError(try store.save(Drawing(strokes: [first, orphan, last], cursor: 3)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file(orphan).path))
        try store.save(Drawing(strokes: [first], cursor: 0))
        XCTAssertFalse(FileManager.default.fileExists(atPath: file(orphan).path))
        XCTAssertEqual(try Data(contentsOf: file(last)), Data("obstacle".utf8))
    }

    #if os(Linux)
        func testRepeatedRecoveryFailureArchivesOnce() throws {
            let manager = FileManager.default
            let mark = Stroke(style: Fixture.style, start: Fixture.sample)
            try store.save(Drawing(strokes: [mark], cursor: 1))
            try Data("torn".utf8).write(to: index)
            _ = try store.open()
            try manager.setAttributes([.posixPermissions: 0o500], ofItemAtPath: book.path)
            defer { try? manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: book.path) }
            guard !manager.isWritableFile(atPath: book.path) else {
                throw XCTSkip("Probe requires an unprivileged process")
            }
            for _ in 0..<3 { XCTAssertThrowsError(try store.keepRecoveredCopy()) }
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: book.path)
            try store.keepRecoveredCopy()
            let frozen = directory.appendingPathComponent("Recovery")
            let copies = try manager.contentsOfDirectory(at: frozen, includingPropertiesForKeys: nil)
            XCTAssertEqual(copies.count, 1)
            // The archive inherits the test-only read-only mode. Permit teardown.
            for copy in copies { try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: copy.path) }
            XCTAssertEqual(try newStore().open().drawing.strokes, [mark])
        }
    #endif

    func testPreferencesDoNotBlockArtwork() throws {
        try store.save(Drawing(starter: false))
        try Data("bad preferences".utf8).write(to: directory.appendingPathComponent("tools-v1.json"))
        XCTAssertEqual(store.loadKit(), BrushKit())
        XCTAssertFalse(try store.open().drawing.starter)
    }
}
