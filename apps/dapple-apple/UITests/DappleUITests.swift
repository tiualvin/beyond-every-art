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
        app.launchArguments = [
            "-DappleTestBook", book, "-AppleLanguages", "(en)", "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryL",
        ]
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

    private func assertSwitch(_ id: String, on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let actual = find(id).value as? String ?? ""
        let valid = on ? ["On", "1"] : ["Off", "0"]
        XCTAssertTrue(valid.contains(actual), "\(id) reported \(actual)", file: file, line: line)
    }

    private func scrollTo(_ id: String) {
        let scroller = app.scrollViews.firstMatch
        XCTAssertTrue(scroller.waitForExistence(timeout: 4))
        for _ in 0..<4 {
            let element = item(id)
            if element.exists && element.isHittable { return }
            scroller.swipeUp()
        }
        XCTAssertTrue(find(id).isHittable)
    }

    private func waitUntilEnabled(_ id: String) {
        let enabled = NSPredicate(format: "enabled == true")
        let ready = XCTNSPredicateExpectation(predicate: enabled, object: find(id))
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
    }

    func testLibraryPaintHistoryAndColdResume() throws {
        app.launch()
        XCTAssertEqual(find("gallery-heading").label, "Home")
        XCTAssertFalse(item("continue-bakery-nap").exists)
        record("01 Home")
        openSearch()
        revealGallery("open-bakery")
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        record("01a Search grid")
        tap("open-bakery")
        XCTAssertEqual(find("close-editor").label, "Back to Search")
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
            XCTAssertTrue(find("brush-" + name).isSelected)
            XCTAssertTrue(find("adjust").exists)
        }
        record("03 Brushes")
        XCTAssertTrue(try paperPixels() == painted, "The paper moved while changing brushes")
        XCTAssertEqual(find("undo").frame, initialHistory)
        tap("undo")
        XCTAssertTrue(find("redo").isEnabled)
        XCTAssertTrue(try paperPixels() == blank, "Undo left pigment behind")
        tap("redo")
        tap("brush-marker")
        tap("adjust")
        tap("larger")
        tap("larger")
        assertSwitch("pressure", on: true)
        assertSwitch("stay-inside", on: false)
        tap("pressure")
        tap("stay-inside")
        assertSwitch("pressure", on: false)
        assertSwitch("stay-inside", on: true)
        record("04 Adjust")
        XCTAssertTrue(try paperPixels() == painted, "Adjust moved or covered the paper")
        XCTAssertEqual(find("undo").frame, initialHistory)
        tap("brushes")
        tap("close-tray")
        tap("color")
        tap("swatch-7A243D")
        XCTAssertTrue(find("swatch-7A243D").isSelected)
        tap("close-tray")
        XCTAssertEqual(find("color").value as? String, "Berry, #7A243D")
        tap("undo")
        tap("close-editor")
        XCTAssertTrue(find("open-bakery").isHittable)
        tap("close-search")
        revealGallery("continue-bakery-nap", towardsTop: true)
        XCTAssertEqual(find("continue-bakery-nap").label, "Continue Bakery Nap")
        app.terminate()
        app.launch()
        XCTAssertTrue(find("continue-bakery-nap").isHittable)
        record("01b Returning to Home")
        tap("continue-bakery-nap")
        XCTAssertFalse(find("undo").isEnabled)
        XCTAssertTrue(find("redo").isEnabled)
        tap("redo")
        waitUntilEnabled("undo")
        XCTAssertTrue(try paperPixels() == painted, "Cold redo differed from the original drawing")
        record("05 Reopened")
        tap("tool-brush")
        XCTAssertTrue(find("brush-marker").isSelected)
        tap("adjust")
        XCTAssertEqual(find("larger").value as? String, "23 points")
        assertSwitch("pressure", on: false)
        assertSwitch("stay-inside", on: true)
        tap("stay-inside")
        tap("close-tray")
        XCTAssertEqual(find("color").value as? String, "Berry, #7A243D")
        tap("tool-erase")
        draw()
        XCTAssertFalse(try paperPixels() == painted, "The eraser had no visible effect")
        tap("undo")
        XCTAssertTrue(try paperPixels() == painted)
        tap("redo")
    }

    /// Infer the printed awning centers from the actual safe-area header and
    /// expanded tray. The full window and the fitted art have different bounds.
    func testClippedAwningAndColorAfterEraser() throws {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        tap("tool-brush")
        tap("adjust")
        tap("stay-inside")
        tap("close-tray")
        tap("tool-erase")
        tap("color")
        tap("swatch-7A243D")
        tap("close-tray")
        XCTAssertTrue(find("tool-brush").isSelected)
        let paper = find("paper")
        let frame = paper.frame
        XCTAssertGreaterThan(frame.height, frame.width)
        let top = find("close-editor").frame.maxY
        tap("tool-brush")
        let bottom = find("brush-ink").frame.minY
        let height = bottom - top
        let pad: CGFloat = min(frame.width, height) >= 500 ? 20 : 8
        let scale = min((frame.width - 2 * pad) / 360, (height - 2 * pad) / 535)
        func awning(_ x: CGFloat) -> XCUICoordinate {
            let sx = frame.midX + scale * (x - 180)
            let sy = (top + bottom) / 2 + scale * (36 - 267.5)
            // The open tray takes accessibility focus. Touch the exposed
            // paper through the app window without closing the tray first.
            return app.coordinate(
                withNormalizedOffset: CGVector(
                    dx: (sx - app.frame.minX) / app.frame.width, dy: (sy - app.frame.minY) / app.frame.height))
        }
        let first = awning(63), neighbor = awning(106)
        func sample(_ point: XCUICoordinate) throws -> Data {
            let screen = try XCTUnwrap(app.screenshot().image.cgImage)
            let density = CGFloat(screen.width) / app.frame.width
            let p = point.screenPoint
            let rect = CGRect(
                x: (p.x * density).rounded() - 2, y: (p.y * density).rounded() - 2, width: 5, height: 5)
            let patch = try XCTUnwrap(screen.cropping(to: rect))
            return try XCTUnwrap(UIImage(cgImage: patch).pngData())
        }
        let untouched = try sample(first), original = try sample(neighbor)
        first.press(forDuration: 0.05, thenDragTo: neighbor)
        waitUntilEnabled("undo")
        XCTAssertFalse(item("close-tray").exists)
        XCTAssertNotEqual(try sample(first), untouched)
        XCTAssertEqual(try sample(neighbor), original)
        tap("undo")
        XCTAssertEqual(try sample(first), untouched)
        tap("tool-brush")
        tap("adjust")
        tap("stay-inside")
        tap("close-tray")
        first.press(forDuration: 0.05, thenDragTo: neighbor)
        waitUntilEnabled("undo")
        XCTAssertNotEqual(try sample(neighbor), original)
    }

    func testScenicPagesOpenInLandscapeAndReturnToFit() throws {
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        for (name, id) in [
            ("Hillside cottages", "hillside-cottages"),
            ("Coastal walk", "coastal-walk"),
            ("Olive grove", "olive-grove"),
        ] {
            openSearch()
            revealGallery("levels")
            tap("levels")
            revealGallery("open-" + id)
            tap("open-" + id)
            let canvas = find("paper")
            XCTAssertTrue(canvas.label.contains(name))
            XCTAssertGreaterThan(canvas.frame.width, canvas.frame.height)
            XCTAssertTrue(find("fill-screen").isHittable)
            let original = try paperPixels()
            record("\(name) • Landscape opening")
            tap("tool-brush")
            XCTAssertTrue(find("brush-ink").isHittable)
            record("\(name) • Brushes")
            tap("close-tray")
            tap("fill-screen")
            XCTAssertTrue(find("show-tools").isHittable)
            record("\(name) • Fill")
            tap("show-tools")
            tap("fit")
            XCTAssertTrue(find("fill-screen").isHittable)
            XCTAssertEqual(try paperPixels(), original)
            tap("close-editor")
            tap("close-search")
            tap("tab-library")
            tap("tab-home")
        }
    }

    func testFillDrawAboveControlsAndRestoreFit() throws {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let paper = find("paper")
            let frame = paper.frame
            let window = app.windows.firstMatch.frame
            XCTAssertEqual(frame.minX, window.minX, accuracy: 1)
            XCTAssertEqual(frame.minY, window.minY, accuracy: 1)
            XCTAssertEqual(frame.maxX, window.maxX, accuracy: 1)
            XCTAssertEqual(frame.maxY, window.maxY, accuracy: 1)
            checkTabletRows(in: window, framing: "fill-screen")
            let whole = try paperPixels()
            tap("fill-screen")
            XCTAssertTrue(find("show-tools").isHittable)
            for name in ["undo", "redo", "tool-brush", "hide-tools", "fit"] {
                XCTAssertFalse(item(name).exists, "Fill left the \(name) control behind")
            }
            record(orientation == .portrait ? "15 Filled portrait" : "16 Filled landscape")
            tap("show-tools")
            XCTAssertTrue(find("fit").isHittable)
            checkTabletRows(in: window, framing: "fit")
            XCTAssertNotEqual(try paperPixels(), whole)
            XCTAssertFalse(find("undo").isEnabled)

            let brush = find("tool-brush").frame
            let swatch = find("color").frame
            let y = brush.minY - 36
            func point(_ x: CGFloat) -> XCUICoordinate {
                paper.coordinate(
                    withNormalizedOffset: CGVector(
                        dx: (x - frame.minX) / frame.width, dy: (y - frame.minY) / frame.height))
            }
            let start = point(brush.midX), end = point(swatch.midX)
            func band() throws -> Data {
                let image = try XCTUnwrap(app.screenshot().image.cgImage)
                let density = CGFloat(image.width) / app.frame.width
                let rect = CGRect(
                    x: (brush.midX - app.frame.minX) * density, y: (y - app.frame.minY - 8) * density,
                    width: (swatch.midX - brush.midX) * density, height: 16 * density)
                let strip = try XCTUnwrap(image.cropping(to: rect.integral))
                return try XCTUnwrap(UIImage(cgImage: strip).pngData())
            }
            let blank = try band()
            start.press(forDuration: 0.08, thenDragTo: end)
            waitUntilEnabled("undo")
            XCTAssertNotEqual(try band(), blank, "The former gap did not receive visible ink")
            let filled = try paperPixels()
            record(orientation == .portrait ? "13 Full portrait" : "14 Full landscape")
            tap("hide-tools")
            XCTAssertTrue(find("show-tools").isHittable)
            XCTAssertFalse(item("undo").exists)
            XCTAssertFalse(item("redo").exists)
            XCTAssertEqual(try paperPixels(), filled, "Hiding tools moved the artwork")
            tap("show-tools")
            XCTAssertEqual(try paperPixels(), filled)
            tap("undo")
            XCTAssertEqual(try band(), blank)
            tap("fit")
            XCTAssertTrue(find("fill-screen").isHittable)
            XCTAssertEqual(try paperPixels(), whole)
        }
    }

    private func checkTabletRows(in window: CGRect, framing: String) {
        guard window.width >= 700, window.height >= 600 else { return }
        let back = find("close-editor").frame
        let paper = find("paper-free").frame
        let lock = find("paper-locked").frame
        let zoom = find(framing).frame
        let hide = find("hide-tools").frame
        let tools = find("tool-brush").frame.union(find("color").frame)
        let history = find("undo").frame.union(find("redo").frame)
        XCTAssertEqual(back.union(hide).midX, window.midX, accuracy: 2)
        XCTAssertEqual(tools.union(history).midX, window.midX, accuracy: 2)
        XCTAssertEqual(back.minX, tools.minX, accuracy: 2)
        XCTAssertEqual(hide.maxX, history.maxX, accuracy: 2)
        XCTAssertGreaterThanOrEqual(paper.width, 60)
        XCTAssertGreaterThanOrEqual(history.minX - tools.maxX, 24)
        XCTAssertEqual(tools.width / 4, history.width / 2, accuracy: 2)
        let gap = paper.minX - back.maxX
        XCTAssertGreaterThanOrEqual(gap, 48)
        XCTAssertEqual(zoom.minX - lock.maxX, gap, accuracy: 2)
        XCTAssertEqual(hide.minX - zoom.maxX, gap, accuracy: 2)
    }

    func testAnchoredBrushStripColorShortcutAndHistory() {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let history = find("undo").frame
            let redo = find("redo").frame
            let initial = find("tool-brush").frame
            tap("tool-brush")
            let previews = ["pencil", "ink", "marker", "pastel", "wash"].map { find("brush-" + $0) }
            for (index, brush) in previews.enumerated() {
                XCTAssertTrue(brush.isHittable)
                XCTAssertGreaterThanOrEqual(brush.frame.height, 44)
                XCTAssertGreaterThanOrEqual(brush.frame.width, 44)
                XCTAssertLessThan(brush.frame.maxY, initial.minY)
                for other in previews.dropFirst(index + 1) {
                    XCTAssertTrue(brush.frame.intersection(other.frame).isEmpty)
                }
            }
            if orientation.isLandscape && app.frame.width >= 1000 && app.frame.height >= 650 {
                XCTAssertGreaterThan(previews[4].frame.minY, previews[0].frame.maxY)
            } else if !orientation.isLandscape || app.frame.width < 900 {
                XCTAssertEqual(previews[0].frame.midY, previews[4].frame.midY, accuracy: 1)
            }
            tap("brush-wash")
            tap("brush-color")
            tap("swatch-7A243D")
            tap("brushes")
            XCTAssertTrue(find("brush-wash").isSelected)
            XCTAssertEqual(find("undo").frame, history)
            XCTAssertEqual(find("redo").frame, redo)
            XCTAssertFalse(item("undo").isEnabled)
            record("Anchored brushes \(orientation.rawValue)")
            tap("close-tray")
            XCTAssertEqual(find("tool-brush").frame, initial)
        }
    }

    func testPullDownTrayKeepsPigmentHistoryAndTool() {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        let history = find("undo").frame
        tap("color")
        tap("swatch-7A243D")
        let button = find("close-tray")
        XCTAssertEqual(button.label, "Collapse colors")
        XCTAssertGreaterThanOrEqual(button.frame.width, 48)
        let start = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 52)))
        XCTAssertTrue(find("tool-brush").isSelected)
        XCTAssertFalse(item("close-tray").exists)
        XCTAssertEqual(find("color").value as? String, "Berry, #7A243D")
        XCTAssertFalse(find("undo").isEnabled)
        XCTAssertEqual(find("undo").frame, history)
        find("tool-brush").press(forDuration: 0.5)
        XCTAssertEqual(find("close-tray").label, "Collapse brushes")
        tap("adjust")
        XCTAssertEqual(find("close-tray").label, "Collapse brush settings")
        tap("close-tray")
        tap("tool-move")
        tap("tool-move")
        XCTAssertEqual(find("close-tray").label, "Collapse paper controls")
        tap("close-tray")
        XCTAssertTrue(find("tool-move").isSelected)
    }

    func testMixColorAndResume() throws {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        tap("color")
        tap("swatch-7A243D")
        tap("close-tray")
        tap("color")
        if item("recent-palette").exists {
            tap("recent-palette")
            XCTAssertTrue(find("swatch-7A243D").isSelected)
        }
        tap("mix")
        let wheel = find("color-wheel")
        XCTAssertGreaterThanOrEqual(wheel.frame.width, 44)
        XCTAssertGreaterThanOrEqual(wheel.frame.height, 44)
        let center = wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let target = wheel.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.68))
        center.press(forDuration: 0.08, thenDragTo: target)
        let readout = try XCTUnwrap(find("palette-menu").value as? String)
        XCTAssertTrue(readout.contains("#"))
        XCTAssertFalse(readout.contains("#7A243D"))
        record("Custom color")
        tap("close-tray")
        let chosen = try XCTUnwrap(find("color").value as? String)
        XCTAssertTrue(readout.hasSuffix(chosen))
        XCTAssertFalse(find("undo").isEnabled)
        tap("close-editor")
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        app.terminate()
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        XCTAssertEqual(find("color").value as? String, chosen)
        XCTAssertFalse(find("undo").isEnabled)
    }

    func testDragFromAdjustAndColorDismissesAndDrawsOnce() throws {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            let portrait = orientation == .portrait
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: portrait ? 0.41 : 0.26, dy: 0.47))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: portrait ? 0.57 : 0.32, dy: 0.51))
            XCTAssertTrue(find("fill-screen").isHittable)
            let blank = try paperPixels()
            if portrait {
                tap("tool-brush")
                tap("adjust")
            } else {
                tap("tool-erase")
                tap("color")
                tap("swatch-7A243D")
            }
            XCTAssertTrue(find("close-tray").exists)
            start.press(forDuration: 0.05, thenDragTo: end)
            waitUntilEnabled("undo")
            XCTAssertTrue(find("tool-brush").isSelected)
            XCTAssertFalse(item("close-tray").exists)
            XCTAssertFalse(item("fit").exists)
            if portrait { XCTAssertNotEqual(try paperPixels(), blank) }
            tap("undo")
            XCTAssertFalse(find("undo").isEnabled)
            XCTAssertTrue(find("redo").isEnabled)
            XCTAssertEqual(try paperPixels(), blank)
        }
    }

    func testMovementFocusRotationAndCleanDismissal() {
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        find("tool-brush").press(forDuration: 0.55)
        XCTAssertTrue(find("adjust").exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.44, dy: 0.42)).tap()
        XCTAssertFalse(item("close-tray").exists)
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
        draw()
        tap("show-tools")
        XCTAssertTrue(find("tool-move").isSelected)
        XCTAssertFalse(find("undo").isEnabled)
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
        app.launchArguments = [
            "-DappleTestBook", book, "-AppleLanguages", "(en)",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL",
            "-AppleInterfaceStyle", "Dark",
        ]
        app.launch()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        tap("tool-brush")
        record("10 Large text brushes")
        tap("adjust")
        record("11 Large text adjust")
        let initial = find("opacity").value as? String
        scrollTo("pressure")
        tap("pressure")
        assertSwitch("pressure", on: false)
        scrollTo("stay-inside")
        tap("stay-inside")
        assertSwitch("stay-inside", on: true)
        app.scrollViews.firstMatch.swipeDown()
        XCTAssertEqual(find("opacity").value as? String, initial)
        tap("close-tray")
        tap("color")
        tap("palette-menu")
        find("mix-mode").tap()
        let before = find("palette-menu").value as? String
        scrollTo("brightness")
        let slider = find("brightness")
        slider.adjust(toNormalizedSliderPosition: 0.3)
        XCTAssertNotEqual(find("palette-menu").value as? String, before)
        record("12 Large text mixer")
        tap("close-tray")
        tap("hide-tools")
        tap("show-tools")
        XCTAssertFalse(find("undo").isEnabled)
    }

    private func openSearch(keepFocus: Bool = false) {
        tap("open-search")
        // Focus is delayed until the section pill has contracted. It also
        // works with a hardware keyboard attached to the simulator.
        let hide = find("hide-search-keyboard")
        let field = find("search-drawings")
        let close = find("close-search")
        XCTAssertTrue(close.isHittable)
        XCTAssertEqual(close.label, "Close search")
        XCTAssertGreaterThanOrEqual(close.frame.minX, field.frame.maxX)
        XCTAssertEqual(close.frame.midY, field.frame.midY, accuracy: 2)
        XCTAssertEqual(find("gallery-heading").label, "Search")
        if !keepFocus {
            hide.tap()
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        }
        XCTAssertFalse(item("tab-home").exists && item("tab-home").isHittable)
    }

    /// Small, settled drags keep the first grid row from flying past the
    /// viewport on compact phones. Never tap through the floating controls.
    private func revealGallery(_ id: String, towardsTop: Bool = false) {
        let list = find("gallery-scroll")
        let dock = item("search-drawings").exists ? item("search-drawings") : item("tab-home")
        let bottom = dock.exists && dock.isHittable ? dock.frame.minY : list.frame.maxY
        for _ in 0..<16 {
            let element = item(id)
            if element.exists && element.isHittable
                && element.frame.midY < bottom - 4
                && element.frame.midY > list.frame.minY
            {
                return
            }
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: towardsTop ? 0.36 : 0.68))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: towardsTop ? 0.68 : 0.36))
            from.press(forDuration: 0.07, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Couldn’t expose \(id) above the dock")
    }

    private func closeSettings(returningTo control: String = "tab-home") {
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 4))
        back.tap()
        XCTAssertTrue(find(control).isHittable)
    }

    private func reveal(_ id: String, in container: String? = nil, swipes: Int = 8) {
        let list = find(container ?? (item("settings-scroll").exists ? "settings-scroll" : "gallery-scroll"))
        for _ in 0..<swipes {
            let element = item(id)
            if element.exists && element.isHittable { return }
            list.swipeUp()
        }
        XCTAssertTrue(find(id).isHittable, "Couldn’t scroll to \(id)")
    }

    private func menu(_ id: String, label: String) {
        let action = item(id)
        if action.waitForExistence(timeout: 1) {
            action.tap()
        } else {
            let matching = app.buttons[label].firstMatch
            XCTAssertTrue(matching.waitForExistence(timeout: 4))
            matching.tap()
        }
    }

    private func checkDock(_ selected: String) {
        let names = ["Home", "Library", "Studio"]
        let search = find("open-search")
        XCTAssertTrue(search.isHittable)
        XCTAssertGreaterThanOrEqual(search.frame.width, 44)
        XCTAssertGreaterThanOrEqual(search.frame.height, 44)
        XCTAssertFalse(app.buttons["tab-settings"].exists)
        let buttons = names.map { find("tab-" + $0.lowercased()) }
        let first = buttons[0].frame
        let row = buttons.reduce(CGRect.null) { $0.union($1.frame) }
        let dock = row.union(search.frame)
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(dock))
        XCTAssertGreaterThanOrEqual(search.frame.minX, row.maxX)
        XCTAssertEqual(search.frame.midY, row.midY, accuracy: 2)
        let scroll = selected == "Studio" ? "studio-scroll" : "gallery-scroll"
        // A reserved, opaque dock row used to cut off artwork above the glass.
        XCTAssertGreaterThan(find(scroll).frame.maxY, row.midY)
        XCTAssertLessThanOrEqual(window.maxY - dock.maxY, 48)
        XCTAssertGreaterThanOrEqual(window.maxY - dock.maxY, 0)
        XCTAssertEqual(dock.midX, window.midX, accuracy: 6)
        if selected == "Library" { XCTAssertFalse(item("drawing-count").exists) }
        for (name, button) in zip(names, buttons) {
            XCTAssertTrue(button.isHittable, name)
            XCTAssertEqual(button.label, name)
            XCTAssertEqual(button.isSelected, name == selected, name)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, name)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, name)
            XCTAssertEqual(button.frame.width, first.width, accuracy: 1, name)
            XCTAssertEqual(button.frame.midY, first.midY, accuracy: 1, name)
            let target = button.frame.insetBy(dx: 1, dy: 1)
            for other in buttons where other.label != name {
                XCTAssertFalse(target.intersects(other.frame), name)
            }
        }
    }

    func testHomeAndVisualStudioRoutes() {
        app.launch()
        XCTAssertEqual(find("gallery-heading").label, "Home")
        XCTAssertFalse(item("search-drawings").exists)
        XCTAssertFalse(item("continue-bakery-nap").exists)
        let gear = find("open-settings")
        XCTAssertGreaterThan(gear.frame.midX, find("gallery-heading").frame.maxX)
        let themes = find("today-themes")
        XCTAssertEqual(themes.label, "Today & Themes")
        XCTAssertFalse(item("browse-themes").exists)
        let rail = find("home-carousel")
        XCTAssertLessThanOrEqual(themes.frame.maxY, rail.frame.minY)
        XCTAssertTrue(rail.frame.intersects(find(dailyOffer()).frame))
        revealGallery("start-home-trial")
        XCTAssertLessThan(rail.frame.maxY, find("start-home-trial").frame.minY)
        find("gallery-scroll").swipeUp()
        XCTAssertFalse(item("levels").exists)
        XCTAssertFalse(item("open-bakery").exists)
        XCTAssertTrue(find("open-search").isHittable)
        tap("tab-studio")
        checkDock("Studio")
        XCTAssertTrue(find("studio-today").exists)
        XCTAssertFalse(item("open-bakery").exists)
        XCTAssertFalse(item("filter-in-progress").exists)
        let today = find("studio-today")
        let books = find("studio-bookshelf")
        XCTAssertLessThanOrEqual(today.frame.maxY, books.frame.minY)
        record("Fresh Studio")
        if app.frame.width >= 700 {
            XCUIDevice.shared.orientation = .landscapeLeft
            let drawNow = find("journal-color-today")
            let add = find("journal-add")
            XCTAssertGreaterThan(drawNow.frame.minX, today.frame.maxX)
            XCTAssertGreaterThan(add.frame.minY, drawNow.frame.maxY)
            XCTAssertGreaterThanOrEqual(add.frame.height, 44)
            XCTAssertLessThanOrEqual(add.frame.maxY, books.frame.minY)
            record("Landscape Studio with direct coloring")
            tap("journal-color-today")
            XCTAssertEqual(find("close-editor").label, "Back to Studio")
            tap("close-editor")
            XCTAssertTrue(find("studio-today").isHittable)
            XCUIDevice.shared.orientation = .portrait
        }
        tap("tab-home")
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("close-search")
        tap("tab-library")
        tap("library-projects")
        XCTAssertFalse(item("drawing-count").exists)
        tap("open-bakery")
        XCTAssertEqual(find("close-editor").label, "Back to Library")
        tap("close-editor")
        XCTAssertTrue(find("filter-in-progress").isSelected)
        record("Library projects after returning from the editor")
    }

    func testThemesGridCollectionsAndLastPageClearTheDock() {
        app.launch()
        openSearch()
        tap("filter-animals")
        XCTAssertTrue(find("filter-animals").isSelected)
        revealGallery("open-bakery")
        let first = find("open-bakery")
        let second = find("open-bread-day")
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 2)
        XCTAssertTrue((first.value as? String)?.contains("Little Companions") == true)
        XCTAssertTrue((first.value as? String)?.contains("Free") == true)
        XCTAssertFalse((first.value as? String)?.contains("Beyond Every Art") == true)
        record("Animals in Search")
        XCTAssertFalse(item("open-search").exists)
        XCTAssertTrue(find("filter-animals").isSelected)
        tap("filter-all")
        let list = find("gallery-scroll")
        let last = item("search-premium-above-the-clouds")
        let dock = find("search-drawings")
        let start = dock.frame
        // Even the daily page belongs to the complete Search catalogue.
        for _ in 0..<10 {
            list.swipeUp()
            if last.exists && last.isHittable && last.frame.maxY <= dock.frame.minY { break }
        }
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThanOrEqual(last.frame.maxY, dock.frame.minY)
        XCTAssertEqual(start.midY, dock.frame.midY, accuracy: 1)
        record("End of Search")
        tap("close-search")
        checkDock("Home")
        XCTAssertFalse(item("filter-all").exists)
    }

    func testSearchFocusAndCloseRestoreScrolledHome() {
        app.launch()
        revealGallery("home-cozy")
        let start = find("home-cozy").frame.midY
        openSearch(keepFocus: true)
        let field = find("search-drawings")
        field.typeText("flower")
        XCTAssertEqual(field.value as? String, "flower")
        let close = find("close-search")
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && keyboard.frame.width >= app.frame.width * 0.9 {
            XCTAssertLessThanOrEqual(close.frame.maxY, keyboard.frame.minY + 1)
        }
        XCTAssertLessThan(find("clear-search").frame.maxX, close.frame.minX)
        tap("clear-search")
        XCTAssertTrue(find("hide-search-keyboard").exists)
        record("Focused Search with a separate glass close button")
        tap("close-search")
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
        checkDock("Home")
        XCTAssertEqual(find("home-cozy").frame.midY, start, accuracy: 2)
        XCTAssertFalse(item("search-drawings").exists)
    }

    func testSearchDockFollowsKeyboardAndBroadensFlowerResults() {
        app.launch()
        openSearch()
        tap("filter-animals")
        let field = find("search-drawings")
        let list = find("gallery-scroll")
        let resting = field.frame
        XCTAssertGreaterThan(list.frame.maxY, resting.midY)
        XCTAssertLessThan(app.frame.maxY - resting.maxY, 64)
        field.tap()
        field.typeText("flower")
        XCTAssertTrue(find("filter-animals").isSelected)
        XCTAssertTrue(find("open-bakery").exists)
        XCTAssertTrue(find("open-pond-pals").exists)
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists && keyboard.frame.width >= app.frame.width * 0.9 {
            XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY + 1)
            XCTAssertLessThan(field.frame.midY, resting.midY)
        }
        XCTAssertGreaterThan(list.frame.maxY, field.frame.midY)
        record("Flowers in animal scenes above the keyboard")
        tap("search-all-matches")
        XCTAssertTrue(find("filter-all").isSelected)
        XCTAssertEqual(field.value as? String, "flower")
        XCTAssertTrue(find("open-flower-shop").exists)
        revealGallery("open-garden-anemones")
        XCTAssertEqual(field.frame.midY, resting.midY, accuracy: 1)
        record("All flower results with docked query")
        tap("clear-search")
        XCTAssertFalse(item("hide-search-keyboard").exists)
        field.tap()
        field.typeText("mandala")
        tap("hide-search-keyboard")
        XCTAssertEqual(field.frame.midY, resting.midY, accuracy: 1)
        XCTAssertEqual(field.value as? String, "mandala")
        let locked = find("search-premium-star-garden")
        XCTAssertTrue((locked.value as? String)?.contains("locked") == true)
        XCTAssertFalse(item("options-star-garden").exists)
        XCTAssertFalse(item("open-star-garden").exists)
        locked.tap()
        find("close-premium").tap()
        XCTAssertEqual(field.value as? String, "mandala")
        XCTAssertFalse(item("paper").exists)
        locked.tap()
        reveal("start-drawing-trial", in: "premium-scroll")
        tap("start-drawing-trial")
        XCTAssertEqual(find("close-editor").label, "Back to Search")
        tap("close-editor")
        XCTAssertTrue(find("open-star-garden").isHittable)
        XCTAssertEqual(field.value as? String, "mandala")
    }

    func testSearchSurvivesDrawingAndReturnsToTheOriginalSection() {
        app.launch()
        tap("tab-library")
        tap("library-projects")
        openSearch()
        XCTAssertTrue(find("filter-all").isSelected)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        tap("filter-animals")
        let field = find("search-drawings")
        field.tap()
        let keyboard = app.keyboards.firstMatch
        let submit = keyboard.buttons.matching(NSPredicate(format: "label ==[c] 'search'")).firstMatch
        field.typeText("bear")
        XCTAssertEqual(field.value as? String, "bear")
        if submit.waitForExistence(timeout: 5) {
            submit.tap()
        } else {
            // A hardware keyboard can leave the software keyboard hidden.
            field.typeText("\n")
        }
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8))
        XCTAssertFalse(item("open-bakery").exists)
        tap("open-bread-day")
        XCTAssertEqual(find("close-editor").label, "Back to Search")
        tap("close-editor")
        XCTAssertTrue(find("filter-animals").isSelected)
        XCTAssertEqual(field.value as? String, "bear")
        XCTAssertTrue(find("open-bread-day").isHittable)
        tap("clear-search")
        XCTAssertTrue(find("open-bakery").exists)
        tap("close-search")
        checkDock("Library")
        XCTAssertTrue(find("library-projects").isSelected)
        XCTAssertFalse(item("drawing-count").exists)
        tap("tab-studio")
        openSearch()
        XCTAssertTrue(find("filter-all").isSelected)
        tap("close-search")
        checkDock("Studio")
    }

    private func dailyOffer() -> String {
        let offers = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "offer-"))
        XCTAssertTrue(offers.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(offers.count, 1)
        return offers.firstMatch.identifier
    }

    private func scrollCarousel(to tile: XCUIElement) {
        let rail = find("home-carousel")
        for _ in 0..<6 {
            if tile.exists && tile.isHittable
                && rail.frame.contains(CGPoint(x: tile.frame.midX, y: tile.frame.midY))
            {
                return
            }
            let from = rail.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4))
            let to = rail.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.4))
            from.press(forDuration: 0.06, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTFail("Couldn’t expose drawing in Today & Themes")
    }

    func testTodayUsesOneContinueRouteAfterDrawing() {
        app.launch()
        let today = app.buttons.matching(
            NSPredicate(
                format: "identifier BEGINSWITH %@ AND label BEGINSWITH %@", "home-pick-", "Today · Free")
        ).firstMatch
        scrollCarousel(to: today)
        let id = today.identifier
        let page = String(id.dropFirst("home-pick-".count))
        tap(id)
        XCTAssertEqual(find("close-editor").label, "Back to Home")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        let resume = find("continue-" + page)
        XCTAssertTrue(resume.label.contains("Today"))
        XCTAssertFalse(item(id).exists)
        XCTAssertTrue(find("today-themes").exists)
        resume.tap()
        XCTAssertTrue(find("undo").isEnabled)
    }

    func testCarouselPaywallCancelActivateAndExpire() {
        app.launch()
        let locked = "premium-star-garden"
        scrollCarousel(to: item(locked))
        tap(locked)
        find("close-premium").tap()
        XCTAssertTrue(find(locked).isHittable)
        tap(locked)
        reveal("start-drawing-trial", in: "premium-scroll")
        tap("start-drawing-trial")
        XCTAssertTrue(find("paper").label.contains("Star Garden"))
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        XCTAssertTrue(find("continue-star-garden").exists)
        XCTAssertFalse(item("start-home-trial").exists)
        app.terminate()
        app.launchArguments.append("-DappleDisableTestAds")
        app.launch()
        XCTAssertTrue(find("home-carousel").exists)
        XCTAssertFalse(item("offer-moonrise-cove").exists)
        XCTAssertFalse(item("offer-daybreak-peaks").exists)
        XCTAssertFalse(item("continue-star-garden").exists)
        revealGallery("start-home-trial")
        tap("start-home-trial")
        XCTAssertTrue(find("home-premium-active").exists)
        revealGallery("continue-star-garden", towardsTop: true)
        tap("continue-star-garden")
        XCTAssertTrue(find("undo").isEnabled)
    }

    func testHomeFeatureDestinations() {
        app.launch()
        revealGallery("home-cozy")
        tap("home-cozy")
        XCTAssertTrue(find("filter-cozy").isSelected)
        XCTAssertTrue(find("show-search-keyboard").exists)
        tap("close-search")
        revealGallery("home-journal")
        tap("home-journal")
        tap("journal-color-today")
        XCTAssertEqual(find("close-editor").label, "Back to Color Journal")
        tap("close-editor")
        closeSettings()
        revealGallery("home-palettes")
        tap("home-palettes")
        XCTAssertTrue(find("new-palette").exists)
        closeSettings()
        checkDock("Home")
    }

    func testGlassHeadersStayOverAllFourScrollViews() {
        app.launch()
        func check(_ name: String) {
            let viewport = find(name == "Studio" ? "studio-scroll" : "gallery-scroll")
            let title = find("gallery-heading")
            let gear = find("open-settings")
            let heading = title.frame
            let button = gear.frame
            XCTAssertEqual(title.label, name)
            XCTAssertLessThan(heading.maxX, button.minX)
            XCTAssertLessThan(viewport.frame.minY, button.midY)
            XCTAssertGreaterThanOrEqual(button.height, 44)
            viewport.swipeUp()
            XCTAssertEqual(title.frame.midY, heading.midY, accuracy: 1)
            XCTAssertEqual(gear.frame.midY, button.midY, accuracy: 1)
            XCTAssertTrue(gear.isHittable)
            record(name + " after scrolling beneath the glass header")
        }
        check("Home")
        tap("tab-library")
        check("Library")
        tap("tab-studio")
        check("Studio")
        openSearch()
        check("Search")
        tap("close-search")
        checkDock("Studio")
    }

    func testPinnedSettingsAndInlineLevels() {
        app.launch()
        let initial = find("open-settings").frame
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(initial.width, 44)
        XCTAssertGreaterThanOrEqual(initial.height, 44)
        XCTAssertLessThanOrEqual(window.maxX - initial.maxX, 32)
        func checkGear(studio: Bool = false) {
            let gear = find("open-settings")
            XCTAssertTrue(gear.isHittable)
            XCTAssertEqual(gear.frame.midX, initial.midX, accuracy: 1)
            XCTAssertEqual(gear.frame.midY, initial.midY - (studio ? 4.5 : 0), accuracy: 1)
        }
        checkGear()
        openSearch()
        tap("filter-animals")
        let mode = find("levels")
        XCTAssertEqual(mode.frame.midY, find("filter-animals").frame.midY, accuracy: 1)
        XCTAssertLessThanOrEqual(initial.maxY, mode.frame.minY)
        XCTAssertEqual(mode.label, "Show levels")
        checkGear()
        tap("levels")
        XCTAssertEqual(mode.label, "Show themes")
        XCTAssertEqual(mode.frame.midY, find("filter-easy").frame.midY, accuracy: 1)
        tap("filter-hard")
        checkGear()
        tap("levels")
        XCTAssertTrue(find("filter-animals").isSelected)
        tap("filter-all")
        let list = find("gallery-scroll")
        list.swipeUp()
        list.swipeUp()
        checkGear()
        XCTAssertFalse(item("browse-themes").exists && item("browse-themes").isHittable)
        record("Fixed Settings and one filter row")
        tap("open-settings")
        closeSettings(returningTo: "close-search")
        checkGear()
        XCTAssertTrue(find("filter-all").isHittable)
        XCTAssertFalse(item("browse-themes").exists && item("browse-themes").isHittable)

        XCTAssertFalse(item("open-search").exists)
        tap("close-search")
        checkGear()
        for tab in ["tab-library", "tab-studio", "tab-home"] {
            tap(tab)
            checkGear(studio: tab == "tab-studio")
        }
    }

    func testReturningHomeKeepsContinueAboveCarousel() {
        app.launch()
        openSearch()
        revealGallery("open-window-seat")
        tap("open-window-seat")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("close-search")
        revealGallery("continue-window-seat", towardsTop: true)
        app.terminate()
        app.launch()
        checkDock("Home")
        let resume = find("continue-window-seat")
        XCTAssertTrue(resume.isHittable)
        let themes = find("today-themes")
        XCTAssertLessThan(resume.frame.maxY, themes.frame.minY)
        let rail = find("home-carousel")
        XCTAssertLessThanOrEqual(themes.frame.maxY, rail.frame.minY)
        XCTAssertTrue(find(dailyOffer()).isHittable)
        record("Returning Home with Window Seat and carousel")
        let library = find("tab-home")
        let studio = find("tab-studio")
        library.press(forDuration: 0.12, thenDragTo: studio)
        checkDock("Studio")
        tap("tab-home")
        checkDock("Home")
        XCTAssertFalse(item("levels").exists)
        openSearch()
        XCTAssertTrue(find("levels").isHittable)
    }

    /// Sample a patch away from text and the selection highlight.
    private func colorSample(_ area: CGRect, on screen: CGImage) throws -> [Int] {
        let scale = CGFloat(screen.width) / app.frame.width
        let patch = area.offsetBy(dx: -app.frame.minX, dy: -app.frame.minY)
            .applying(CGAffineTransform(scaleX: scale, y: scale))
        let sample = try XCTUnwrap(screen.cropping(to: patch.integral))
        var pixel = [UInt8](repeating: 0, count: 4)
        try pixel.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
            context.interpolationQuality = .high
            context.draw(sample, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return pixel.prefix(3).map(Int.init)
    }

    func testHomeArtworkChangesTheGlassUnderTheDock() throws {
        app.launch()
        tap("open-settings")
        tap("theme-dark")
        closeSettings()
        checkDock("Home")
        record("Dark Home and glass dock")
        // These settings deliberately replace the frosted fallback with
        // solid, high-contrast surfaces. Their layout still runs above.
        if UIAccessibility.isReduceTransparencyEnabled || UIAccessibility.isDarkerSystemColorsEnabled { return }
        let tab = find("tab-library").frame
        let dock = CGRect(x: tab.minX + tab.width * 0.13, y: tab.midY - 5, width: tab.width * 0.09, height: 10)
        let header = CGRect(x: app.frame.midX - 4, y: find("open-settings").frame.midY - 5, width: 8, height: 10)
        let baseline = try XCTUnwrap(app.screenshot().image.cgImage)
        let firstDock = try colorSample(dock, on: baseline)
        let firstHeader = try colorSample(header, on: baseline)
        var dockChanged = false
        var headerChanged = false
        let scroll = find("gallery-scroll")
        for _ in 0..<8 {
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.65))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.46))
            start.press(forDuration: 0.06, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
            let screen = try XCTUnwrap(app.screenshot().image.cgImage)
            let bottom = try colorSample(dock, on: screen)
            let top = try colorSample(header, on: screen)
            if zip(firstDock, bottom).contains(where: { abs($0.0 - $0.1) > 3 }) { dockChanged = true }
            if zip(firstHeader, top).contains(where: { abs($0.0 - $0.1) > 3 }) { headerChanged = true }
            if dockChanged && headerChanged {
                record("Home content behind the header and dock")
                break
            }
        }
        XCTAssertTrue(dockChanged, "The dock stayed flat as artwork moved behind it")
        XCTAssertTrue(headerChanged, "Content stopped below the floating header")
    }

    func testGalleryDockSelectionAndReselection() {
        app.launch()
        checkDock("Home")
        openSearch()
        revealGallery("levels")
        tap("levels")
        revealGallery("filter-easy")
        tap("filter-easy")
        XCTAssertTrue(find("filter-easy").isSelected)
        tap("close-search")
        tap("tab-home")
        XCTAssertFalse(item("filter-easy").exists)

        tap("tab-library")
        checkDock("Library")
        XCTAssertTrue(find("filter-all-pages").isSelected)
        tap("tab-library")
        XCTAssertTrue(find("open-search").isHittable)
        find("sort-pages").tap()
        menu("filter-by-text", label: "Filter by text")
        let field = find("library-filter")
        field.tap()
        field.typeText("bakery\n")
        XCTAssertTrue(find("open-bakery").exists)
        XCTAssertFalse(item("open-window-seat").exists)
        app.buttons["Clear and close filter"].tap()
        tap("open-settings")
        tap("theme-light")
        closeSettings()
        checkDock("Library")
        record("Light dock in portrait")
        tap("open-settings")
        tap("theme-dark")
        reveal("about-dapple")
        closeSettings()

        XCUIDevice.shared.orientation = .landscapeLeft
        tap("tab-studio")
        checkDock("Studio")
        XCTAssertTrue(find("studio-today").exists)
        record("Dark Studio dock in landscape")
        tap("tab-home")
        checkDock("Home")
        let gear = find("open-settings").frame
        openSearch()
        revealGallery("levels")
        XCTAssertEqual(find("open-settings").frame.midY, gear.midY, accuracy: 1)
        XCTAssertEqual(find("open-settings").frame.midX, gear.midX, accuracy: 1)
        XCTAssertTrue(find("levels").isHittable)
        revealGallery("filter-all")
        XCTAssertTrue(find("filter-all").isSelected)
    }

    func testLargestTextDockAndFreshStudio() {
        app.launchArguments[app.launchArguments.count - 1] = "UICTContentSizeCategoryAccessibilityXXXL"
        app.launch()
        checkDock("Home")
        tap("tab-studio")
        checkDock("Studio")
        XCTAssertFalse(item("open-bakery").exists)
        record("Largest text Studio")
        XCUIDevice.shared.orientation = .landscapeLeft
        tap("tab-library")
        checkDock("Library")
        record("Largest text Library landscape")
        tap("open-settings")
        XCTAssertTrue(find("settings-scroll").exists)
        closeSettings()
        checkDock("Library")
    }

    func testLibraryLevelsFavoritesAndFinishedDrawing() throws {
        app.launch()
        tap("tab-library")
        tap("library-projects")
        XCTAssertTrue(find("filter-in-progress").isSelected)
        XCTAssertFalse(item("open-bakery").exists)
        tap("library-saved")
        tap("filter-in-progress")
        XCTAssertFalse(item("open-bakery").exists)
        tap("filter-unstarted")
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        tap("tab-home")
        openSearch()
        revealGallery("levels")
        tap("levels")
        revealGallery("filter-easy")
        tap("filter-easy")
        revealGallery("options-garden-anemones")
        tap("options-garden-anemones")
        menu("favorite-garden-anemones", label: "Save to Library")
        tap("close-search")
        tap("tab-library")
        tap("filter-unstarted")
        XCTAssertTrue(find("unpin-garden-anemones").isHittable)
        record("17 Saved pages")
        tap("open-garden-anemones")
        XCTAssertTrue(find("paper").label.contains("Garden anemones"))
        XCTAssertEqual(find("close-editor").label, "Back to Library")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("library-projects")
        tap("options-garden-anemones")
        menu("finish-garden-anemones", label: "Mark as finished")
        tap("filter-finished")
        XCTAssertTrue(find("open-garden-anemones").isHittable)
        record("18 Finished")
        tap("open-garden-anemones")
        XCTAssertEqual(find("close-editor").label, "Back to Library")
        tap("undo")
        tap("close-editor")
        tap("filter-in-progress")
        tap("open-garden-anemones")
        waitUntilEnabled("redo")
        tap("redo")
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("tab-home")
        XCTAssertTrue(find("continue-garden-anemones").isHittable)
        app.terminate()
        app.launch()
        tap("continue-garden-anemones")
        XCTAssertTrue(find("undo").isEnabled)
        tap("close-editor")
        tap("tab-library")
        tap("unpin-garden-anemones")
        XCTAssertFalse(item("open-garden-anemones").exists)
    }

    func testAppearancePreviewColorsAcrossSchemes() throws {
        app.launch()
        tap("open-settings")
        for appearance in ["light", "dark"] {
            tap("theme-" + appearance)
            XCTAssertTrue(find("theme-" + appearance).isSelected)
            let screen = try XCTUnwrap(app.screenshot().image.cgImage)
            let scale = CGFloat(screen.width) / app.frame.width
            // Sample the neutral margin between the tile border and its
            // miniature header. The artwork may still be loading.
            func brightness(_ name: String, at x: CGFloat) throws -> Double {
                let box = find("theme-" + name).frame
                let rect = CGRect(
                    x: (box.minX + box.width * x - app.frame.minX) * scale,
                    y: (box.minY + 5 - app.frame.minY) * scale, width: 1, height: 1)
                let patch = try XCTUnwrap(screen.cropping(to: rect.integral))
                var rgba = [UInt8](repeating: 0, count: 4)
                try rgba.withUnsafeMutableBytes { data in
                    let context = try XCTUnwrap(
                        CGContext(
                            data: data.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                    context.draw(patch, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                }
                return rgba.prefix(3).reduce(0.0) { $0 + Double($1) } / (3 * 255)
            }
            XCTAssertGreaterThan(try brightness("light", at: 0.5), 0.85)
            XCTAssertLessThan(try brightness("dark", at: 0.5), 0.15)
            XCTAssertGreaterThan(try brightness("system", at: 0.25), 0.85)
            XCTAssertLessThan(try brightness("system", at: 0.75), 0.15)
            record("Appearance previews in " + appearance)
        }
    }

    func testSettingsFixedModePaletteAndLandscape() {
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        tap("open-settings")
        record("19 Landscape settings")
        reveal("theme-pastel")
        tap("theme-pastel")
        reveal("default-fixed")
        tap("default-fixed")
        reveal("gesture-tips")
        tap("gesture-tips")
        assertSwitch("gesture-tips", on: false)
        reveal("haptic-feedback")
        tap("haptic-feedback")
        assertSwitch("haptic-feedback", on: false)
        reveal("starting-palette")
        tap("starting-palette")
        tap("starting-palette-1")
        XCTAssertEqual(find("starting-palette").value as? String, "Flower Market")
        closeSettings()
        checkDock("Home")
        record("Pastel Home dock in landscape")
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        XCTAssertTrue(find("paper-locked").isSelected)
        XCTAssertFalse(find("tool-move").isEnabled)
        XCTAssertTrue((find("color").value as? String)?.contains("DA667B") == true)
        tap("close-editor")
        app.terminate()
        app.launch()
        tap("open-settings")
        reveal("theme-pastel")
        XCTAssertTrue(find("theme-pastel").isSelected)
        reveal("default-fixed")
        XCTAssertTrue(find("default-fixed").isSelected)
    }

    private func outcome(_ id: String) {
        reveal(id, in: "reward-scroll", swipes: 4)
        tap(id)
    }

    func testSimulatedUnlocksSkipFailInterruptCompleteAndRelaunch() {
        app.launch()
        tap("open-settings")
        reveal("theme-dusk")
        tap("theme-dusk")
        outcome("start-ad")
        outcome("skip-ad")
        XCTAssertTrue(find("reward-message").label.contains("skipped"))
        outcome("start-ad")
        outcome("fail-ad")
        XCTAssertTrue(find("reward-message").label.contains("failed"))
        outcome("start-ad")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(find("reward-message").label.contains("interrupted"))
        find("close-reward").tap()
        XCTAssertFalse(find("theme-dusk").isSelected)
        tap("theme-dusk")
        outcome("start-ad")
        record("20 Simulated ad")
        outcome("complete-ad")
        outcome("use-dusk")
        XCTAssertTrue(find("theme-dusk").isSelected)
        tap("theme-dawn")
        XCTAssertTrue(find("theme-dawn").isSelected)
        closeSettings()
        let offer = dailyOffer()
        let page = String(offer.dropFirst("offer-".count))
        let title = page == "moonrise-cove" ? "Moonrise Cove" : "Daybreak Peaks"
        revealGallery(offer)
        tap(offer)
        outcome("start-ad")
        outcome("skip-ad")
        find("close-reward").tap()
        tap(offer)
        outcome("start-ad")
        outcome("complete-ad")
        outcome("open-reward")
        XCTAssertTrue(find("paper").label.contains(title))
        record("21 Today’s unlock")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        XCTAssertTrue(find("tab-home").exists)
        app.terminate()
        app.launchArguments.append("-DappleDisableTestAds")
        app.launch()
        tap("continue-" + page)
        XCTAssertTrue(find("undo").isEnabled)
        tap("close-editor")
        tap("open-settings")
        reveal("theme-dawn")
        XCTAssertTrue(find("theme-dawn").isSelected)
        XCTAssertFalse(item("offer-dawn-and-dusk").exists)
    }

    private func openBookshelf() {
        tap("tab-studio")
        reveal("studio-bookshelf", in: "studio-scroll")
        tap("studio-bookshelf")
        XCTAssertTrue(find("bookshelf-scroll").exists)
        XCTAssertFalse(item("tab-studio").exists && item("tab-studio").isHittable)
    }

    private func firstButton(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    func testQuickJournalSaveAndRecoverAColorOnlyDraft() {
        app.launch()
        tap("tab-studio")
        tap("journal-add")
        XCTAssertFalse(find("journal-save").isEnabled)
        XCTAssertFalse(item("journal-thoughts").exists)
        XCTAssertFalse(item("entry-color").exists)
        tap("mood-happy")
        XCTAssertTrue(find("journal-save").isEnabled)
        let suggestion = firstButton("journal-attach-")
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5))
        suggestion.tap()
        XCTAssertTrue(find("entry-color").exists)
        tap("entry-remove")
        XCTAssertTrue(find("mood-happy").isSelected)
        XCTAssertFalse(item("entry-color").exists)
        XCTAssertEqual(app.buttons.matching(identifier: "journal-save").count, 1)
        record("Quick mood without a drawing or text")
        tap("journal-save")
        let saved = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Happy"), object: find("studio-today"))
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 6), .completed)
        tap("studio-today")
        reveal("journal-entry", in: "journal-scroll")
        tap("journal-entry")
        XCTAssertTrue(find("journal-detail").label.contains("Happy"))
        XCTAssertTrue(find("journal-delete").isHittable)
        record("Saved quick mood")
        app.navigationBars.buttons.firstMatch.tap()
        let list = find("journal-scroll")
        if !item("journal-add").isHittable { list.swipeDown() }
        tap("journal-add")
        let swatch = "journal-color-\(0x6BA899)"
        tap(swatch)
        XCTAssertTrue(find(swatch).isSelected)
        find("journal-cancel").tap()
        let keep = app.buttons["Keep draft"].firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 4))
        keep.tap()
        reveal("journal-draft", in: "journal-scroll")
        app.terminate()
        app.launch()
        tap("tab-studio")
        tap("studio-today")
        reveal("journal-draft", in: "journal-scroll")
        tap("journal-draft")
        XCTAssertTrue(find(swatch).isSelected)
        XCTAssertFalse(find("mood-peaceful").isSelected)
        XCTAssertFalse(item("entry-color").exists)
        tap("journal-save")
        XCTAssertTrue(find("journal-add").exists)
        XCTAssertFalse(item("journal-draft").exists)
    }

    func testTodayJournalDrawReflectColdReturnEditAndDelete() {
        app.launch()
        tap("tab-studio")
        tap("studio-today")
        XCTAssertFalse(item("tab-studio").isHittable)
        tap("journal-add")
        tap("mood-happy")
        reveal("entry-choose", in: "journal-compose-scroll")
        find("entry-choose").tap()
        tap("pick-bakery-nap")
        tap("entry-color")
        XCTAssertEqual(find("close-editor").label, "Back to Journal entry")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        XCTAssertTrue(find("mood-happy").isSelected)
        record("Draft after coloring")
        reveal("journal-reflect", in: "journal-compose-scroll")
        tap("journal-reflect")
        let thought = find("journal-thoughts")
        thought.tap()
        thought.typeText("Morning light")
        record("Private reflection")
        tap("journal-save")
        reveal("journal-entry", in: "journal-scroll")
        XCTAssertTrue(find("journal-entry").exists)
        app.terminate()
        app.launch()
        tap("tab-studio")
        let linked = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Happy", "Bakery Nap")
        let today = XCTNSPredicateExpectation(predicate: linked, object: find("studio-today"))
        XCTAssertEqual(XCTWaiter.wait(for: [today], timeout: 6), .completed)
        tap("studio-today")
        tap("journal-color-today")
        XCTAssertEqual(find("close-editor").label, "Back to Color Journal")
        XCTAssertTrue(find("undo").isEnabled)
        tap("close-editor")
        XCTAssertTrue(find("journal-add").exists)
        reveal("journal-daily-page", in: "journal-scroll")
        tap("journal-daily-page")
        XCTAssertFalse(find("undo").isEnabled)
        tap("close-editor")
        XCTAssertTrue(find("journal-add").exists)
        app.segmentedControls.buttons["Calendar"].tap()
        XCTAssertTrue(find("journal-calendar").exists)
        record("Journal calendar")
        app.segmentedControls.buttons["Look back"].tap()
        XCTAssertTrue(find("journal-lookback").exists)
        app.segmentedControls.buttons["Entries"].tap()
        reveal("journal-entry", in: "journal-scroll")
        find("journal-entry").tap()
        find("journal-edit").tap()
        tap("mood-curious")
        tap("journal-save")
        let revised = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Morning light", "Curious"),
            object: find("journal-detail"))
        XCTAssertEqual(XCTWaiter.wait(for: [revised], timeout: 6), .completed)
        find("journal-delete").tap()
        let destructive = app.buttons.matching(
            NSPredicate(format: "label == %@ AND identifier != %@", "Delete entry", "journal-delete")
        ).firstMatch
        XCTAssertTrue(destructive.waitForExistence(timeout: 3))
        destructive.tap()
        XCTAssertTrue(find("journal-add").exists)
        XCTAssertFalse(item("journal-entry").exists)
        closeSettings(returningTo: "tab-studio")
        tap("tab-library")
        tap("library-projects")
        tap("open-bakery")
        XCTAssertTrue(find("undo").isEnabled)
    }

    private func checkBookProgress(_ expected: String) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", expected), object: find("book-progress"))
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
    }

    func testFourStudioCoversOpenTheBoundCollectionReader() {
        app.launch()
        tap("tab-studio")
        let scroll = find("studio-scroll")
        reveal("studio-volume-After Hours", in: "studio-scroll")
        if find("studio-volume-After Hours").frame.maxY > find("tab-studio").frame.minY { scroll.swipeUp() }
        let covers = ["Little Companions", "In Bloom", "Small Rituals", "After Hours"].map {
            find("studio-volume-" + $0)
        }
        XCTAssertEqual(covers[0].frame.minY, covers[1].frame.minY, accuracy: 1)
        XCTAssertLessThan(covers[0].frame.maxX, covers[1].frame.minX)
        for cover in covers { XCTAssertGreaterThan(cover.frame.height, cover.frame.width) }
        XCTAssertLessThanOrEqual(covers[3].frame.maxY, find("tab-studio").frame.minY)
        record("Four illustrated Studio books")
        if !covers[1].isHittable { scroll.swipeDown() }
        tap("studio-volume-In Bloom")
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        checkBookProgress(pad ? "1–2 of 3" : "1 of 3")
        XCTAssertFalse(find("viewer-previous").isEnabled)
        let left = find("reader-page-flower-shop")
        let right = pad ? find("reader-page-garden-anemones") : left
        if pad { XCTAssertLessThanOrEqual(left.frame.maxX, right.frame.minX) }
        record("In Bloom open at the first page")
        let from = right.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.65))
        let to = left.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.65))
        from.press(forDuration: 0.08, thenDragTo: to)
        checkBookProgress(pad ? "3 of 3" : "2 of 3")
        if !pad { tap("viewer-next") }
        checkBookProgress("3 of 3")
        XCTAssertFalse(find("viewer-next").isEnabled)
        XCTAssertTrue(find("reader-page-olive-grove").exists)
        record("In Bloom final page")
        tap("viewer-previous")
        checkBookProgress(pad ? "1–2 of 3" : "2 of 3")
        find("close-preview").tap()
        if !find("studio-bookshelf").isHittable { scroll.swipeDown() }
        tap("studio-bookshelf")
        reveal("collection-In Bloom", in: "bookshelf-scroll")
        tap("collection-In Bloom")
        tap("viewer-next")
        checkBookProgress(pad ? "3 of 3" : "2 of 3")
        XCTAssertEqual(find("viewer-color").label, pad ? "Color Olive grove" : "Color Garden anemones")
        tap("viewer-color")
        XCTAssertEqual(find("close-editor").label, "Back to My Bookshelf")
        tap("close-editor")
        XCTAssertTrue(find("bookshelf-scroll").exists)
    }

    func testHighlightedBookPreviewTurnRotateAndColdReturn() {
        app.launch()
        openBookshelf()
        find("new-book").tap()
        let title = find("book-title")
        title.tap()
        title.typeText("By the window\n")
        tap("pick-bakery-nap")
        tap("pick-bread-day")
        reveal("pick-window-seat", in: "book-pages")
        tap("pick-window-seat")
        find("book-next").tap()
        if app.frame.width >= 700 {
            XCUIDevice.shared.orientation = .landscapeLeft
            let inspector = find("cover-inspector")
            let jacket = find("cover-preview")
            XCTAssertLessThanOrEqual(inspector.frame.width, 365)
            XCTAssertGreaterThan(jacket.frame.height, app.frame.height * 0.70)
            XCTAssertTrue(app.frame.contains(jacket.frame))
            XCTAssertLessThanOrEqual(jacket.frame.maxX, inspector.frame.minX)
            record("Wide cover and artwork inspector")
            tap("cover-art-preview")
            XCTAssertTrue(find("pick-bakery-nap").isHittable)
            tap("cover-material")
            XCUIDevice.shared.orientation = .portrait
        }
        find("cover-linen").tap()
        find("book-review").tap()
        reveal("standard-book-cover", in: "book-review-scroll")
        XCTAssertTrue(item("premium-preview").exists)
        XCTAssertFalse(item("save-book").exists)
        tap("standard-book-cover")
        reveal("highlight-book", in: "book-review-scroll")
        find("highlight-book").tap()
        reveal("save-book", in: "book-review-scroll")
        tap("save-book")
        let bookButton = firstButton("book-")
        XCTAssertTrue(bookButton.waitForExistence(timeout: 6))
        bookButton.tap()
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        checkBookProgress(pad ? "1–2 of 3" : "1 of 3")
        tap("viewer-next")
        checkBookProgress(pad ? "3 of 3" : "2 of 3")
        XCUIDevice.shared.orientation = .landscapeLeft
        checkBookProgress(pad ? "3 of 3" : "2 of 3")
        XCTAssertTrue(find("close-preview").isHittable)
        record("Landscape book preview")
        find("close-preview").tap()
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        app.launch()
        tap("tab-studio")
        let shelf = find("studio-bookshelf")
        XCTAssertTrue((shelf.value as? String)?.contains("By the window") == true)
        record("Highlighted book in Studio")
        shelf.tap()
        XCTAssertTrue(firstButton("highlight-").waitForExistence(timeout: 6))
        XCTAssertTrue(firstButton("highlight-").isSelected)
        firstButton("highlight-").tap()
        XCTAssertFalse(firstButton("highlight-").isSelected)
        XCTAssertTrue(firstButton("book-").exists)
    }

    func testPaletteAndPremiumPreviewReturnToFree() {
        app.launch()
        tap("open-settings")
        reveal("preview-premium")
        find("preview-premium").tap()
        assertSwitch("preview-premium", on: true)
        find("settings-scroll").swipeDown()
        reveal("my-palettes")
        find("my-palettes").tap()
        tap("new-palette")
        let title = find("palette-title")
        title.tap()
        title.typeText("Slow afternoon\n")
        find("palette-save").tap()
        XCTAssertTrue(app.staticTexts["Slow afternoon"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        tap("open-settings")
        reveal("preview-premium")
        assertSwitch("preview-premium", on: false)
        closeSettings()
        openSearch()
        revealGallery("open-bakery")
        tap("open-bakery")
        tap("color")
        tap("palette-menu")
        let custom = app.buttons["Slow afternoon"].firstMatch
        XCTAssertTrue(custom.waitForExistence(timeout: 5))
        custom.tap()
        XCTAssertTrue((find("palette-menu").value as? String)?.contains("Slow afternoon") == true)
        tap("close-tray")
        tap("color")
        XCTAssertTrue((find("palette-menu").value as? String)?.contains("Slow afternoon") == true)
        XCTAssertFalse(find("undo").isEnabled)
    }

    func testFinishedPrintOpensInBookshelfAndExhibitionPreview() {
        app.launch()
        openSearch()
        revealGallery("options-bakery-nap")
        tap("options-bakery-nap")
        menu("finish-bakery-nap", label: "Mark as finished")
        tap("close-search")
        openBookshelf()
        reveal("finished-bakery-nap", in: "bookshelf-scroll")
        tap("finished-bakery-nap")
        XCTAssertTrue(find("viewer-color").isHittable)
        find("close-preview").tap()
        reveal("new-exhibition", in: "bookshelf-scroll")
        tap("new-exhibition")
        XCUIDevice.shared.orientation = .landscapeLeft
        record("Exhibition designer landscape")
        find("exhibition-preview").tap()
        XCTAssertTrue(find("premium-preview").exists)
        XCTAssertFalse(item("save-exhibition").exists)
    }
}
