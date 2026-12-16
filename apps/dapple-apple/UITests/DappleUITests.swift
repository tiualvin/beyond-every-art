import CoreGraphics
import UIKit
import XCTest

/// Each test owns a new book in the Debug app's test directory. Relaunching
/// with the same UUID exercises the real disk path without opening user work.
final class DappleUITests: XCTestCase {
    private var app: XCUIApplication!
    private let book = UUID().uuidString

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-DappleTestBook", book, "-AppleLanguages", "(en)"]
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
        app?.terminate()
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    private func find(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let element = item(id)
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(id)", file: file, line: line)
        return element
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = find(id, file: file, line: line)
        XCTAssertTrue(element.isHittable, "Cannot tap \(id)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.width, 43.5, id, file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.height, 43.5, id, file: file, line: line)
        element.tap()
    }

    private func record(_ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// A small central patch contains only art. Comparing raw RGBA avoids
    /// false changes from the clock, controls, file headers or PNG encoding.
    private func paperPixels() throws -> Data {
        let screen = try XCTUnwrap(app.screenshot().image.cgImage)
        let width = screen.width / 5, height = screen.height / 6
        let rect = CGRect(
            x: (screen.width - width) / 2, y: screen.height * 2 / 5,
            width: width, height: height)
        let image = try XCTUnwrap(screen.cropping(to: rect))
        var result = Data(count: width * height * 4)
        try result.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(
                CGContext(
                    data: bytes.baseAddress, width: width, height: height,
                    bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return result
    }

    private func draw(_ y: CGFloat = 0.47) {
        let paper = find("paper")
        let start = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.41, dy: y))
        let end = paper.coordinate(withNormalizedOffset: CGVector(dx: 0.57, dy: y + 0.04))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    func testLibraryPaintHistoryAndColdResume() throws {
        app.launch()
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        record("01 Library")
        tap("open-bakery")
        XCTAssertFalse(find("undo").isEnabled)
        record("02 Bakery Nap")
        let blank = try paperPixels()
        draw()
        XCTAssertTrue(find("undo").isEnabled)
        let painted = try paperPixels()
        XCTAssertFalse(painted == blank, "The first contact left no visible pigment")
        let initialHistory = find("undo").frame
        tap("tool-brush")
        for name in ["pencil", "ink", "marker", "pastel", "wash"] {
            tap("brush-" + name)
            XCTAssertTrue(find("adjust").exists)
        }
        record("03 Brushes")
        XCTAssertTrue(try paperPixels() == painted, "The paper moved while changing brushes")
        XCTAssertEqual(find("undo").frame, initialHistory)
        tap("undo")
        XCTAssertTrue(find("redo").isEnabled)
        XCTAssertTrue(try paperPixels() == blank, "Undo left pigment behind")
        tap("redo")
        tap("brush-ink")
        tap("adjust")
        tap("larger")
        tap("larger")
        tap("pressure")
        tap("stay-inside")
        record("04 Adjust")
        XCTAssertTrue(try paperPixels() == painted, "Adjust moved or covered the paper")
        XCTAssertEqual(find("undo").frame, initialHistory)
        tap("brushes")
        tap("close-tray")
        tap("color")
        tap("swatch-7A243D")
        tap("close-tray")
        tap("undo")
        tap("close-editor")
        XCTAssertEqual(find("open-bakery").label, "Continue Bakery Nap")
        app.terminate()
        app.launch()
        tap("open-bakery")
        XCTAssertFalse(find("undo").isEnabled)
        XCTAssertTrue(find("redo").isEnabled)
        tap("redo")
        XCTAssertTrue(find("undo").isEnabled)
        XCTAssertTrue(try paperPixels() == painted, "Cold redo differed from the original drawing")
        record("05 Reopened")
        tap("tool-brush")
        XCTAssertTrue(find("brush-ink").isSelected)
        tap("adjust")
        XCTAssertEqual(find("larger").value as? String, "14 points")
        tap("stay-inside")
        tap("close-tray")
        tap("tool-erase")
        draw()
        XCTAssertFalse(try paperPixels() == painted, "The eraser had no visible effect")
        tap("undo")
        XCTAssertTrue(try paperPixels() == painted)
        tap("redo")
    }

    func testMovementFocusRotationAndCleanDismissal() {
        app.launch()
        tap("open-bakery")
        find("tool-brush").press(forDuration: 0.55)
        XCTAssertTrue(find("adjust").exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.44, dy: 0.42)).tap()
        XCTAssertFalse(find("undo").isEnabled)
        tap("tool-move")
        draw()
        XCTAssertTrue(find("fit").exists)
        tap("tool-move")
        tap("rotate-right")
        tap("tool-move")
        tap("zoom-in")
        tap("hide-tools")
        XCTAssertTrue(find("show-tools").isHittable)
        record("06 Show tools")
        tap("show-tools")
        tap("fit")
        XCTAssertFalse(item("fit").exists)
        XCUIDevice.shared.orientation = .landscapeLeft
        tap("tool-brush")
        tap("tool-brush")
        record("07 Landscape brushes")
        tap("adjust")
        record("08 Landscape adjust")
        tap("close-tray")
        let surface = find("paper")
        surface.pinch(withScale: 1.6, velocity: 1)
        XCTAssertTrue(find("fit").exists)
        XCTAssertFalse(find("undo").isEnabled)
        tap("fit")
        tap("paper-locked")
        XCTAssertFalse(find("tool-move").isEnabled)
        tap("paper-free")
        tap("hide-tools")
        find("paper").twoFingerTap()
        XCTAssertTrue(find("hide-tools").exists)
        XCTAssertFalse(find("undo").isEnabled)
        let left = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.26, dy: 0.48))
        let right = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.32, dy: 0.51))
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(find("undo").isEnabled)
        tap("undo")
        XCTAssertTrue(find("redo").isEnabled)
        record("09 Landscape history")
    }

    func testLargeTypeDarkControls() {
        app.launchArguments += [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
            "-AppleInterfaceStyle", "Dark",
        ]
        app.launch()
        tap("open-bakery")
        tap("tool-brush")
        record("10 Large text brushes")
        tap("adjust")
        record("11 Large text adjust")
        tap("close-tray")
        tap("hide-tools")
        tap("show-tools")
        XCTAssertFalse(find("undo").isEnabled)
    }
}
