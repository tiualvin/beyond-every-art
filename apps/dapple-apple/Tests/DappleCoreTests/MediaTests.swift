import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class MediaTests: XCTestCase {
    func testBrushSampleReuseKeepsColorAndSettingsIndependent() async throws {
        let samples = BrushPreview.Samples()
        var kit = BrushKit()
        let ink = try await samples.pixels(brush: .ink, kit: kit)
        kit.brush = .pencil
        let again = try await samples.pixels(brush: .ink, kit: kit)
        XCTAssertEqual(again, ink)
        for color in Palette.all[0].colors.prefix(3) {
            kit.color = color
            kit.pressure.toggle()
            kit[.ink] = BrushSettings(size: 33, opacity: 51)
            for brush in Brush.allCases {
                let cached = try await samples.pixels(brush: brush, kit: kit)
                XCTAssertEqual(cached, try BrushPreview.image(brush: brush, kit: kit))
                if brush == .ink { XCTAssertNotEqual(cached, ink) }
            }
        }
        let restored = try await samples.pixels(brush: .ink, kit: BrushKit())
        XCTAssertEqual(restored, ink)
    }

    func testLightAndDarkPigmentsRemainVisibleInBothThemes() {
        for dark in [true, false] {
            for color: UInt32 in [0xFFFFFF, 0xFADA91, 0xBCCEE6] {
                XCTAssertTrue(BrushPreview.darkBackground(color: color, darkChrome: dark))
            }
            for color: UInt32 in [0, 0x7A243D, 0x31244D] {
                XCTAssertFalse(BrushPreview.darkBackground(color: color, darkChrome: dark))
            }
        }
    }

    func testPreviewIdentityIgnoresChoiceAndUnrelatedChanges() {
        var kit = BrushKit()
        let ink = BrushPreview.Key(brush: .ink, kit: kit)
        kit.brush = .pencil
        kit.settings.size = 24
        kit.insideLines = true
        kit.haptics = false
        XCTAssertEqual(BrushPreview.Key(brush: .ink, kit: kit), ink)
        kit[.ink].size = 14
        XCTAssertNotEqual(BrushPreview.Key(brush: .ink, kit: kit), ink)
    }

    func testPreviewTracksRealSettingsPressureAndPigment() throws {
        var kit = BrushKit()
        let outputs = try Brush.allCases.map { try BrushPreview.image(brush: $0, kit: kit) }
        XCTAssertEqual(Set(outputs).count, 5)
        XCTAssertTrue(outputs.allSatisfy { $0.contains(where: { $0 != 0 }) })
        kit.pressure = false
        let fixed = try BrushPreview.image(brush: .ink, kit: kit)
        XCTAssertNotEqual(fixed, outputs[1])
        kit.color = 0x123456
        let dark = try BrushPreview.image(brush: .ink, kit: kit)
        XCTAssertNotEqual(fixed, dark)
        kit.settings = BrushSettings(size: 14, opacity: 80)
        let changed = try BrushPreview.image(brush: .ink, kit: kit)
        XCTAssertNotEqual(dark, changed)
        XCTAssertEqual(changed, try BrushPreview.image(brush: .ink, kit: kit))
    }

    func testAllPaletteSwatchesHaveNamesAndRoundTripThroughTheMixer() {
        XCTAssertEqual(Palette.all.map(\.name), ["Sunday Morning", "Flower Market", "After Hours"])
        for color in Palette.all.flatMap(\.colors) {
            XCTAssertEqual(Mixer(color).color, color)
            XCTAssertTrue(SwatchName.describe(color).contains(", #"))
            XCTAssertEqual(SwatchName.hex(color).count, 7)
        }
        for color: UInt32 in [0, 0xFFFFFF, 0x808080, 0x00FF00, 0x0000FF, 0xFF0000, 0x010204] {
            XCTAssertEqual(Mixer(color).color, color)
        }
        var kit = BrushKit()
        for c in 0..<10 { kit.remember(UInt32(c)) }
        kit.remember(5)
        XCTAssertEqual(kit.recent, [5, 9, 8, 7, 6, 4, 3])
    }

    func testWheelCursorAndTouchAgreeAcrossPalettesAndSizes() {
        for radius: CGFloat in [22, 46.5, 68] {
            for color in Palette.all.flatMap(\.colors) + [0, 0xFFFFFF, 0x777777, 0xFF0000, 0x00FFFF] {
                let original = Mixer(color)
                let point = original.offset(radius: radius)
                XCTAssertLessThanOrEqual(hypot(point.x, point.y), radius + 0.00001)
                var picked = Mixer(0x123456)
                picked.brightness = original.brightness
                picked.pick(offset: point, radius: radius)
                XCTAssertEqual(picked.color, color)
            }
        }
    }

    func testNeutralCenterRetainsHueAndOutOfBoundsDragClampsToWheel() {
        var picked = Mixer(0x00FF00)
        let hue = picked.hue
        picked.pick(offset: .zero, radius: 55)
        XCTAssertEqual(picked.hue, hue)
        XCTAssertEqual(picked.color, 0xFFFFFF)
        picked.pick(offset: CGPoint(x: 0, y: -300), radius: 55)
        XCTAssertEqual(picked.saturation, 1)
        XCTAssertEqual(picked.hue, 0.75)
        XCTAssertEqual(picked.offset(radius: 55).y, -55, accuracy: 0.0001)
        let unchanged = picked.color
        picked.pick(offset: .zero, radius: 0)
        picked.pick(offset: CGPoint(x: CGFloat.nan, y: 12), radius: 55)
        XCTAssertEqual(picked.color, unchanged)
        picked.brightness = 0
        XCTAssertEqual(picked.color, 0)
    }

    func testSwatchContrastAndTouchTargetsThroughWrapBoundary() {
        let grays = (0...255).map { UInt32($0) * 0x010101 }
        for color in Palette.all.flatMap(\.colors) + grays {
            let luminance = PigmentContrast.luminance(color) + 0.05
            let ratio = PigmentContrast.prefersBlack(on: color) ? luminance / 0.05 : 1.05 / luminance
            XCTAssertGreaterThanOrEqual(ratio, 4.5, SwatchName.hex(color))
        }
        for width: CGFloat in [264, 304, 319, 320, 366, 476, 508, 622, 628] {
            let layout = SwatchLayout(width: width)
            XCTAssertEqual(layout.columns, width < 320 ? 4 : 7)
            XCTAssertGreaterThanOrEqual(layout.cell, 44)
            if width >= 500 { XCTAssertGreaterThanOrEqual(layout.cell, 70) }
            if width == 476 { XCTAssertEqual(layout.cell, 58) }
            XCTAssertLessThanOrEqual(layout.cell * CGFloat(layout.columns) + 12, width)
        }
    }

    func testDeterministicRapidStrokesAndReplayAfterPressureChanges() throws {
        let guide = RegionGuide(previewWidth: 200, height: 200, scale: 2)
        let page = try Painting(guide: guide, cacheLimit: 512 * 1024)
        var state: UInt32 = 901
        func random() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(state % 1000) / 1000
        }
        var kit = BrushKit()
        for i in 0..<150 {
            kit.brush = Brush.allCases[i % 5]
            kit.color = Palette.all[i % 3].colors[i % 7]
            let x = 30 + random() * 115, y = 30 + random() * 115
            let start = Sample(x, y, pressure: random())
            page.begin(at: start, kit: kit, erasing: i.isMultiple(of: 9))
            for j in 0..<14 {
                let next = Sample(x + Float(j) * 2, y + random() * 3, pressure: random())
                page.extend(to: next)
                if j.isMultiple(of: 4) { page.extend(to: Sample(next.x, next.y, pressure: 1)) }
            }
            if i.isMultiple(of: 13) { page.cancel() } else { page.end() }
        }
        let replayed = try Painting(guide: guide, document: page.document)
        let original = page.surface.copyPixels()
        let replay = replayed.surface.copyPixels()
        let differing = zip(original, replay).filter { $0 != $1 }.count
        XCTAssertEqual(differing, 0)
    }
}
