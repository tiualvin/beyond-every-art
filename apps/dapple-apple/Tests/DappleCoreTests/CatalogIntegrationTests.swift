import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class CatalogIntegrationTests: XCTestCase {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("DappleCatalog-\(UUID())")
    var library: LibraryStorage { LibraryStorage(root: root) }

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func guide(_ page: Artwork) throws -> RegionGuide {
        #if SWIFT_PACKAGE
            let file = Fixture.root.appendingPathComponent("App/Resources/" + page.id + ".regions")
        #else
            let file = try XCTUnwrap(Bundle.main.url(forResource: page.id, withExtension: "regions"))
        #endif
        return try RegionGuide(artwork: page, data: Data(contentsOf: file))
    }

    func testEveryPageClipsAndKeepsIndependentUndoAcrossRelaunch() throws {
        var checksums = [String: UInt64]()
        for item in Reward.allCases where item.page != nil {
            var reward = RewardSimulation(reward: item)
            let attempt = try XCTUnwrap(reward.start())
            XCTAssertTrue(reward.finish(.complete, attempt: attempt, active: true, receipts: library.receipts))
        }
        let access = CreativeAccess(premium: true)
        for (number, artwork) in Artwork.all.enumerated() {
            try library.authorize(artwork, access: access)
            let guide = try guide(artwork)
            XCTAssertEqual(guide.width * guide.height, guide.labels.count)
            XCTAssertEqual(guide.count, artwork.sourceRegions + (artwork == .bakeryNap ? 1 : 0))
            XCTAssertEqual(guide.height, artwork.heightPoints * Artwork.scale)
            let disk = PageStore(root: root, guide: guide)
            let initial = try disk.open()
            XCTAssertEqual(initial.drawing.starter, artwork.initiallyColored)
            let painting = try Painting(guide: guide, document: initial.drawing)
            let start = try XCTUnwrap(
                guide.labels.indices.dropFirst(guide.labels.count / 2).first { i in
                    (1...254).contains(guide.labels[i]) && i % guide.width > 200 && i % guide.width < 860
                })
            let x = (Float(start % guide.width) + 0.5) / Float(guide.scale)
            let y = (Float(start / guide.width) + 0.5) / Float(guide.scale)
            var kit = BrushKit()
            kit.color = UInt32(number + 1) * 0x0f0101
            kit.settings = BrushSettings(size: 22, opacity: 100)
            kit.insideLines = true
            XCTAssertTrue(painting.begin(at: Sample(x, y), kit: kit), artwork.title)
            painting.extend(to: Sample(355, y))
            let stroke = try XCTUnwrap(painting.end(), artwork.title)
            let label = try XCTUnwrap(stroke.style.region)
            XCTAssertEqual(label, guide.labels[start])
            let painted = painting.surface.copyPixels()
            XCTAssertGreaterThan(painted[start * 4 + 3], 0)
            let firstRow = max(0, Int(y * 3) - 50), lastRow = min(guide.height, Int(y * 3) + 50)
            let spill = ((firstRow * guide.width)..<(lastRow * guide.width)).first {
                painted[4 * $0 + 3] != 0 && guide.labels[$0] != label
            }
            XCTAssertNil(spill, artwork.title)
            checksums[artwork.id] = painted.dappleChecksum
            _ = painting.undo()
            try disk.save(painting.document)
            XCTAssertEqual(library.summary(artwork).marks, 0)
            XCTAssertEqual(library.summary(artwork).history, 1)
        }
        XCTAssertEqual(checksums.count, Artwork.all.count)
        XCTAssertEqual(Set(checksums.values).count, Artwork.all.count)
        var reopened = library.load()
        XCTAssertFalse(reopened.permits(.starGarden))
        XCTAssertEqual(reopened[.starGarden].history, 1)
        reopened.access = access
        var gallery = GallerySelection()
        gallery.selectProjects()
        XCTAssertEqual(Set(gallery.pages(from: reopened).map(\.id)), Set(Artwork.all.map(\.id)))
        gallery.select(.library)
        gallery.filter = .inProgress
        XCTAssertEqual(gallery.pages(from: reopened).map(\.id), reopened.kit.favorites)
        for artwork in Artwork.all.reversed() {
            let guide = try guide(artwork)
            let disk = PageStore(root: root, guide: guide)
            let cold = try disk.open()
            XCTAssertNil(cold.recovery)
            let painting = try Painting(guide: guide, document: cold.drawing)
            XCTAssertTrue(painting.redo())
            XCTAssertEqual(painting.surface.copyPixels().dappleChecksum, checksums[artwork.id])
            try disk.save(painting.document)
            try disk.verifySavedPage()
            XCTAssertEqual(library.summary(artwork).marks, 1)
        }
    }

    func testCompletionEditingStarterAndRecoveryArePerPage() throws {
        let page = Artwork.pondPals
        let guide = try guide(page)
        var summary = try library.change(.finished(true), guide: guide, revision: 0)
        XCTAssertTrue(summary.finished)
        XCTAssertThrowsError(try library.change(.starter(false), guide: guide, revision: 0))
        let disk = PageStore(root: root, guide: guide)
        let data = try disk.open()
        XCTAssertTrue(data.drawing.finished)
        var drawing = data.drawing
        drawing.record(Stroke(style: Fixture.style, start: Sample(130, 145)))
        XCTAssertFalse(drawing.finished)
        try disk.save(drawing)
        summary = library.summary(page)
        XCTAssertFalse(summary.finished)
        XCTAssertEqual(summary.history, 1)
        let empty = try library.change(.starter(false), guide: guide, revision: summary.revision)
        XCTAssertFalse(empty.starter)
        XCTAssertTrue(empty.personal)
        XCTAssertTrue(library.summary(.bakeryNap).starter)
        XCTAssertEqual(try disk.open().drawing.strokes, drawing.strokes)
        let file = root.appendingPathComponent(page.id).appendingPathComponent("page.json")
        let intact = try Data(contentsOf: file)
        let damaged = String(decoding: intact, as: UTF8.self).replacingOccurrences(
            of: "\"finished\":false", with: "\"finished\":true")
        XCTAssertNotEqual(intact, Data(damaged.utf8))
        try Data(damaged.utf8).write(to: file)
        XCTAssertTrue(library.load()[page].needsReview)
        XCTAssertFalse(library.load()[.breadDay].needsReview)
        XCTAssertThrowsError(try library.change(.finished(true), guide: guide, revision: empty.revision))
        XCTAssertTrue(try disk.open().recovery != nil)
        XCTAssertEqual(try Data(contentsOf: file), Data(damaged.utf8))
        try disk.keepRecoveredCopy()
        XCTAssertFalse(library.load()[page].needsReview)
        XCTAssertEqual(try disk.open().drawing.strokes, drawing.strokes)
    }

    func testEarlierNativeIndexOpensWithoutWritingAndUpgradesOnlyOnEdit() throws {
        let guide = Fixture.guide
        let dir = root.appendingPathComponent(Artwork.bakeryNap.id)
        let file = dir.appendingPathComponent("page.json")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // Original format-1 checksum covers the cursor, starter and entries.
        let checksum = Data(repeating: 0, count: 9).dappleChecksum
        let bytes = Data(
            """
            {"header":{"format":1,"page":"bakery-nap","guide":"\(Artwork.bakeryNap.guideVersion)"},"entries":[],"cursor":0,"starter":false,"checksum":\(checksum)}
            """.utf8)
        try bytes.write(to: file)
        let store = PageStore(root: root, guide: guide)
        let original = try store.open()
        XCTAssertNil(original.recovery)
        XCTAssertFalse(original.drawing.starter)
        XCTAssertFalse(original.drawing.finished)
        XCTAssertEqual(try Data(contentsOf: file), bytes)
        var drawing = original.drawing
        drawing.record(Stroke(style: Fixture.style, start: Fixture.sample))
        try store.save(drawing)
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("previous.json")), bytes)
        XCTAssertEqual(try store.open().drawing, drawing)
    }

    func testEachPaperSizeFillsAndRestoresOnPhoneAndTablet() throws {
        for art in Artwork.all {
            let phone = EditorLayout(size: CGSize(width: 390, height: 844), paper: art.paper)
            let tablet = EditorLayout(size: CGSize(width: 1194, height: 834), paper: art.paper)
            XCTAssertEqual(phone.filled.resized(from: phone, to: tablet), tablet.filled)
            XCTAssertEqual(tablet.fitted.resized(from: tablet, to: phone), phone.fitted)
            for layout in [phone, tablet] {
                let pose = layout.filled
                XCTAssertEqual(pose.paper(layout.frame.center), art.paper.center)
                for x in [CGFloat.zero, layout.frame.maxX] {
                    for y in [CGFloat.zero, layout.frame.maxY] {
                        XCTAssertTrue(art.paper.contains(pose.paper(CGPoint(x: x, y: y))))
                    }
                }
                for pair in [art.paper.center, CGPoint(x: 10, y: art.paper.height - 11)] {
                    let roundTrip = layout.fitted.paper(layout.fitted.screen(pair))
                    XCTAssertEqual(pair.x, roundTrip.x, accuracy: 0.001)
                    XCTAssertEqual(pair.y, roundTrip.y, accuracy: 0.001)
                }
            }
        }
    }

    func testWrongGuideCannotLoadEvenWithTheSamePaperDimensions() throws {
        #if SWIFT_PACKAGE
            let url = Fixture.root.appendingPathComponent("App/Resources/luna-moth.regions")
        #else
            let url = try XCTUnwrap(Bundle.main.url(forResource: "luna-moth", withExtension: "regions"))
        #endif
        let bytes = try Data(contentsOf: url)
        XCTAssertThrowsError(try RegionGuide(artwork: .coastalWalk, data: bytes))
        XCTAssertThrowsError(try RegionGuide(artwork: .lunaMoth, data: bytes.dropLast()))
        XCTAssertThrowsError(try library.change(.starter(true), guide: guide(.lunaMoth), revision: 0))
        XCTAssertThrowsError(try library.change(.finished(true), guide: guide(.moonriseCove), revision: 0))
    }

    func testLinePrintIsSeparateFromPaintAndDoesNotRecolorWithStarter() throws {
        let g = try guide(.gardenAnemones)
        let page = try Painting(guide: g, document: Drawing(starter: false))
        let index = (200 * g.width + 120) * 4
        var pixels = [UInt8](repeating: 0, count: g.labels.count * 4)
        pixels[index..<index + 4] = [57, 54, 60, 255]
        let art = PrintLayer(pixels: pixels, guide: g)
        let image = page.surface.composite(with: art, starter: false)
        XCTAssertEqual(Array(image[index..<index + 4]), [57, 54, 60, 255])
        XCTAssertEqual(image, page.surface.composite(with: art, starter: true))
        Fixture.draw(page, Sample(40, 66), Sample(40, 97))
        XCTAssertEqual(
            Array(page.surface.composite(with: art, starter: false)[index..<index + 4]), [57, 54, 60, 255])
    }
}
