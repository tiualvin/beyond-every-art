import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

enum Fixture {
    #if SWIFT_PACKAGE
        static let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        static let guide = try! RegionGuide(
            bakery: Data(contentsOf: root.appendingPathComponent("App/Resources/bakery-nap.regions")))
    #else
        static let guide = try! RegionGuide(
            bakery: Data(contentsOf: Bundle.main.url(forResource: "bakery-nap", withExtension: "regions")!))
    #endif
    static let sample = Sample(63, 36, pressure: 0.8)
    static let style = StrokeStyle(kit: BrushKit(), erase: false, region: nil)

    static func draw(
        _ page: Painting, _ from: Sample, _ to: Sample, _ kit: BrushKit = BrushKit(), erase: Bool = false
    ) {
        XCTAssertTrue(page.begin(at: from, kit: kit, erasing: erase))
        page.extend(to: to)
        XCTAssertNotNil(page.end())
    }

    static func pixel(_ surface: PaintSurface, _ x: Int, _ y: Int) -> [UInt8] {
        let p = (y * surface.guide.width + x) * surface.guide.scale * 4
        return Array(UnsafeBufferPointer(start: surface.pixels + p, count: 4))
    }
}

final class PaintTests: XCTestCase {
    let guide = Fixture.guide

    func testRealAwningAndBackgroundHoles() throws {
        XCTAssertEqual(guide.count, 215)
        // #270 clips the illustration to a rounded rectangle with radius 10.
        // These four components lie entirely beyond those rounded corners.
        let missing = Set(UInt8(1)...UInt8(214)).subtracting(guide.labels)
        XCTAssertEqual(missing, [13, 17, 18, 20])
        XCTAssertEqual(guide.region(x: 63, y: 36), 190)
        XCTAssertEqual(guide.region(x: 106, y: 36), 185)
        XCTAssertNil(guide.region(x: 0, y: 0))
        XCTAssertNil(guide.region(x: .infinity, y: 0))
        XCTAssertNil(guide.region(x: .nan, y: 0))
        XCTAssertEqual(guide.region(x: 70, y: 320), 113)
        XCTAssertNotEqual(guide.region(x: 109, y: 343), 214)
        XCTAssertThrowsError(try RegionGuide(bakery: Data("[]".utf8)))
    }

    func testDoughnutHoleAndIcingStaySeparateThroughReplay() throws {
        let hole = Sample(210, 436), icing = Sample(225, 436)
        XCTAssertEqual(guide.labels[1309 * guide.width + 631], 215)
        XCTAssertEqual(guide.region(x: hole.x, y: hole.y), 215)
        XCTAssertEqual(guide.region(x: icing.x, y: icing.y), 170)
        XCTAssertEqual(guide.labels.filter { $0 == 215 }.count, 598)
        let page = try Painting(guide: guide)
        var kit = BrushKit()
        kit.insideLines = true
        kit.brush = .wash
        kit.settings = BrushSettings(size: 56, opacity: 42)
        Fixture.draw(page, icing, hole, kit)
        XCTAssertEqual(Fixture.pixel(page.surface, 210, 436)[3], 0)
        let painted = Fixture.pixel(page.surface, 225, 436)
        XCTAssertEqual(painted[3], 107)
        kit.brush = .ink
        Fixture.draw(page, hole, icing, kit)
        XCTAssertEqual(Fixture.pixel(page.surface, 210, 436)[3], 255)
        XCTAssertEqual(Fixture.pixel(page.surface, 225, 436), painted)
        Fixture.draw(page, hole, icing, kit, erase: true)
        XCTAssertEqual(Fixture.pixel(page.surface, 225, 436), painted)
        XCTAssertEqual(page.document.strokes.map { $0.style.region }, [170, 215, 215])
        let replayed = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), replayed.surface.copyPixels())
    }

    func testLineStartIsAMissAndFreeStrokesStayOffTheMargin() throws {
        let page = try Painting(guide: guide)
        var kit = BrushKit()
        kit.insideLines = true
        let line = try XCTUnwrap((63...106).first { guide.region(x: Float($0), y: 36) == nil })
        XCTAssertFalse(page.begin(at: Sample(Float(line), 36), kit: kit))
        XCTAssertNil(page.end())
        XCTAssertFalse(page.document.canUndo)
        kit.insideLines = false
        Fixture.draw(page, Sample(Float(line), 36), Sample(-10, 36), kit)
        XCTAssertEqual(Fixture.pixel(page.surface, line, 36)[3], 255)
        XCTAssertEqual(Fixture.pixel(page.surface, 10, 36)[3], 0)
    }

    func testWideWashAndEraserDoNotJumpStripes() throws {
        let page = try Painting(guide: guide)
        var kit = BrushKit()
        kit.brush = .wash
        kit.settings = BrushSettings(size: 56, opacity: 42)
        kit.insideLines = true
        let left = Sample(63, 36), right = Sample(106, 36)
        Fixture.draw(page, left, right, kit)
        XCTAssertEqual(Fixture.pixel(page.surface, 63, 36)[3], 107)
        XCTAssertEqual(Fixture.pixel(page.surface, 106, 36)[3], 0)
        kit.insideLines = false
        Fixture.draw(page, left, right, kit)
        let untouched = Fixture.pixel(page.surface, 106, 36)
        XCTAssertEqual(untouched[3], 107)
        kit.insideLines = true
        Fixture.draw(page, left, right, kit, erase: true)
        XCTAssertEqual(Fixture.pixel(page.surface, 63, 36), [253, 249, 240, 255])
        XCTAssertEqual(Fixture.pixel(page.surface, 106, 36), untouched)
        XCTAssertEqual(page.document.strokes.map { $0.style.region }, [190, nil, 190])
        let replayed = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), replayed.surface.copyPixels())
    }

    func testInkAlwaysSitsAbovePigmentAndEraser() throws {
        let mini = RegionGuide(previewWidth: 8, height: 8, scale: 1)
        let printLayer = PrintLayer(pixels: [UInt8](repeating: 0, count: 8 * 8 * 4), guide: mini)
        let page = try Painting(guide: mini)
        let start = Sample(1, 1), end = Sample(7, 7)
        Fixture.draw(page, start, end)
        Fixture.draw(page, start, end, erase: true)
        for starter in [false, true] {
            let color = page.surface.composite(with: printLayer, starter: starter)
            XCTAssertEqual(Array(color.prefix(4)), [51, 26, 23, 255])
        }
    }

    func testSelfCrossingWashIsOneApplicationAndTapGrowsInPlace() throws {
        let page = try Painting(guide: guide)
        var kit = BrushKit()
        kit.brush = .wash
        let center = Sample(150, 300)
        page.begin(at: Sample(100, 300), kit: kit)
        page.extend(to: center)
        page.extend(to: Sample(200, 300))
        page.extend(to: center)
        page.extend(to: Sample(150.1, 300, pressure: 1))
        XCTAssertFalse(page.extend(to: Sample(150.1, 300, pressure: 0.01)))
        let stroke = try XCTUnwrap(page.end())
        XCTAssertEqual(stroke.points.count, 5)
        XCTAssertEqual(stroke.points.last?.pressure, 1)
        XCTAssertEqual(Fixture.pixel(page.surface, 150, 300)[3], 107)
        XCTAssertGreaterThan(Fixture.pixel(page.surface, 150, 330)[3], 0)
        let replayed = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), replayed.surface.copyPixels())
    }

    func testStationaryPressureChangesOnlyTheTipAndReplaysExactly() throws {
        let page = try Painting(guide: guide)
        let kit = BrushKit()
        XCTAssertTrue(page.begin(at: Sample(63, 36, pressure: 0.2), kit: kit))
        page.extend(to: Sample(100, 36, pressure: 0.2))
        let incoming = Fixture.pixel(page.surface, 80, 41)
        for pressure: Float in [0.4, 0.7, 1] {
            page.extend(to: Sample(100, 36, pressure: pressure))
        }
        XCTAssertEqual(Fixture.pixel(page.surface, 80, 41), incoming)
        XCTAssertEqual(page.end()?.points.count, 3)
        let reloaded = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), reloaded.surface.copyPixels())
    }

    func testPressureDabPreservesInnerEdgeOnReopen() throws {
        let page = try Painting(guide: guide)
        var kit = BrushKit()
        kit.settings.size = 2
        page.begin(at: Sample(63.5, 36.2, pressure: 0.60), kit: kit)
        page.extend(to: Sample(63, 36.3, pressure: 0.28))
        page.extend(to: Sample(63.6, 36.8, pressure: 0.65))
        page.extend(to: Sample(63.6, 36.8, pressure: 0.77))
        XCTAssertNotNil(page.end())
        let reopened = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), reopened.surface.copyPixels())
    }

    func testInvisibleMarksKeepRedoAndScheduleNoInkUpload() throws {
        for tiny in [true, false] {
            let page = try Painting(guide: guide)
            var kit = BrushKit()
            if !tiny {
                kit.settings.size = 56
                Fixture.draw(page, Sample(63, 36), Sample(63, 36), kit)
                kit = BrushKit()
            }
            Fixture.draw(page, Sample(200, 200), Sample(200, 200))
            _ = page.undo()
            let saved = page.document
            let revision = page.surface.inkRevision
            page.surface.markClean()
            if tiny {
                kit.brush = .pencil
                kit.settings.size = 1
            }
            let point = tiny ? Sample(55, 30, pressure: 0.26) : Sample(63, 36)
            XCTAssertTrue(page.begin(at: point, kit: kit))
            XCTAssertNil(page.end())
            XCTAssertEqual(page.document, saved)
            XCTAssertEqual(page.surface.inkRevision, revision)
            XCTAssertTrue(page.surface.dirtyRegions().isEmpty)
            XCTAssertTrue(page.redo())
        }
    }

    func testCancellationDirtyBoundsAndHistoryBranch() throws {
        let page = try Painting(guide: guide)
        page.surface.markClean()
        let empty = page.surface.copyPixels()
        page.begin(at: Fixture.sample, kit: BrushKit())
        XCTAssertLessThan(page.surface.dirtyRegions().reduce(0) { $0 + $1.width * $1.height }, 30_000)
        page.surface.markClean()
        page.cancel()
        XCTAssertFalse(page.surface.dirtyRegions().isEmpty)
        XCTAssertEqual(empty, page.surface.copyPixels())
        XCTAssertFalse(page.document.canUndo)
        Fixture.draw(page, Fixture.sample, Sample(332, 492))
        let diagonal = page.surface.copyPixels()
        Fixture.draw(page, Sample(250, 242), Sample(305, 240))
        let both = page.surface.copyPixels()
        guard case .restored = page.undo() else { return XCTFail() }
        XCTAssertEqual(diagonal, page.surface.copyPixels())
        XCTAssertTrue(page.redo())
        XCTAssertEqual(both, page.surface.copyPixels())
        _ = page.undo()
        Fixture.draw(page, Sample(50, 445), Sample(210, 441))
        XCTAssertFalse(page.redo())
        XCTAssertEqual(page.document.cursor, 2)
        XCTAssertNotEqual(both, page.surface.copyPixels())
        let replayed = try Painting(guide: guide, document: page.document)
        XCTAssertEqual(page.surface.copyPixels(), replayed.surface.copyPixels())
    }

    func testEvictionRebuildRetainsOldPageAndRedo() throws {
        let page = try Painting(guide: guide, cacheLimit: 0)
        Fixture.draw(page, Fixture.sample, Sample(100, 25))
        let original = page.surface.copyPixels()
        guard case .replay(let snapshot) = page.undo() else { return XCTFail() }
        XCTAssertEqual(page.document.cursor, 1)
        let rebuilt = try Painting(guide: guide, document: snapshot)
        XCTAssertTrue(rebuilt.redo())
        XCTAssertEqual(rebuilt.surface.copyPixels(), original)
    }

    func testAllNibsDistinctAndReplayIndependentOfCurrentKit() throws {
        var kit = BrushKit()
        let mini = RegionGuide(previewWidth: 98, height: 60, scale: 2)
        var outputs = Set<Data>()
        for brush in Brush.allCases {
            let page = try Painting(guide: mini)
            kit.brush = brush
            kit.settings = BrushSettings(size: 25, opacity: 80)
            Fixture.draw(page, Sample(18, 30, pressure: 0.1), Sample(80, 30, pressure: 0.95), kit)
            let bytes = page.surface.copyPixels()
            outputs.insert(bytes)
            XCTAssertEqual(try Painting(guide: mini, document: page.document).surface.copyPixels(), bytes)
        }
        XCTAssertEqual(outputs.count, 5)
    }

    func testVectorWashMatchesScalarCoverageOnOneRegionIncludingPartialTiles() throws {
        // Freehand exercises the four-lane kernel where available. A single
        // region over the same page runs the scalar clipping path.
        let guide = RegionGuide(previewWidth: 79, height: 87, scale: 3)
        let fast = try Painting(guide: guide)
        let clipped = try Painting(guide: guide)
        var seed: UInt32 = 323
        func value(_ bound: UInt32) -> UInt32 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return (seed >> 8) % bound
        }
        for i in 0..<48 {
            var kit = BrushKit()
            kit.brush = .wash
            kit.color = value(0x1000000)
            kit.settings = BrushSettings(size: Int(value(56)) + 1, opacity: Int(value(96)) + 5)
            let start = Sample(Float(value(77)) + 0.28, Float(value(85)) + 0.91, pressure: 0.82)
            fast.begin(at: start, kit: kit)
            kit.insideLines = true
            clipped.begin(at: start, kit: kit)
            for _ in 0..<5 {
                let sample = Sample(
                    Float(value(116)) - 15.4, Float(value(120)) - 13.9,
                    pressure: Float(value(101)) / 100)
                fast.extend(to: sample)
                clipped.extend(to: sample)
            }
            if i.isMultiple(of: 9) {
                fast.cancel()
                clipped.cancel()
            } else {
                XCTAssertEqual(fast.end() != nil, clipped.end() != nil)
            }
            XCTAssertEqual(fast.surface.copyPixels(), clipped.surface.copyPixels())
        }
    }

    func testIncrementalSoftwareDisplayMatchesFullPage() throws {
        let page = try Painting(guide: guide)
        let art = PrintLayer(pixels: [UInt8](repeating: 201, count: page.surface.byteCount), guide: guide)
        var image = Data()
        func check(rebuild: Bool = false) {
            page.surface.updateComposite(&image, with: art, starter: page.document.starter, rebuild: rebuild)
            XCTAssertEqual(image, page.surface.composite(with: art, starter: page.document.starter))
            page.surface.markClean()
        }
        check()
        let lastFrame = image
        Fixture.draw(page, Sample(52, 31), Sample(52, 31))
        XCTAssertEqual(page.surface.dirtyRegions().count, 1)
        check()
        XCTAssertNotEqual(lastFrame, image)
        Fixture.draw(page, Sample(290, 350), Sample(349, 521))
        check()
        _ = page.undo()
        check()
        page.begin(at: Sample(122, 182), kit: BrushKit())
        check()
        page.cancel()
        check()
        page.setStarter(false)
        check(rebuild: true)
    }

    func testPressureResponseAndKitParity() {
        var p = PressureResponse()
        XCTAssertEqual(p.sample(force: .nan, diameter: 12, heldMS: 0, speed: 0), 0.5)
        XCTAssertGreaterThan(p.sample(force: nil, diameter: 17, heldMS: 0, speed: 0), 0.7)
        p = PressureResponse()
        XCTAssertLessThan(p.sample(force: nil, diameter: nil, heldMS: 0, speed: 1.5), 0.4)
        p = PressureResponse()
        XCTAssertGreaterThan(p.sample(force: nil, diameter: nil, heldMS: 680, speed: 0), 0.9)
        p = PressureResponse()
        XCTAssertEqual(p.sample(force: 1.9, diameter: nil, heldMS: 0, speed: 0), 1)
        var kit = BrushKit()
        kit.settings = BrushSettings(size: 14, opacity: 80)
        kit.brush = .wash
        XCTAssertEqual(kit.settings, BrushSettings(size: 34, opacity: 42))
        kit.brush = .ink
        XCTAssertEqual(kit.settings, BrushSettings(size: 14, opacity: 80))
        XCTAssertEqual(Sample(1, 1).radius(size: 12), 6)
    }
}
