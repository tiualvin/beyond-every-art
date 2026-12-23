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
        XCTAssertEqual(find("gallery-heading").label, "Library")
        XCTAssertFalse(item("continue-bakery-nap").exists)
        record("01 Library")
        revealGallery("open-bakery")
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        record("01a Library grid")
        tap("open-bakery")
        XCTAssertEqual(find("close-editor").label, "Back to Library")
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
        revealGallery("continue-bakery-nap", towardsTop: true)
        XCTAssertEqual(find("continue-bakery-nap").label, "Continue Bakery Nap")
        app.terminate()
        app.launch()
        XCTAssertTrue(find("continue-bakery-nap").isHittable)
        record("01b Returning to the Library")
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
            search(name)
            reveal("open-" + id)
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
        }
    }

    func testFillDrawAboveControlsAndRestoreFit() throws {
        app.launch()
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

    func testMixColorAndResume() throws {
        app.launch()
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
        revealGallery("open-bakery")
        tap("open-bakery")
        XCTAssertEqual(find("color").value as? String, chosen)
        XCTAssertFalse(find("undo").isEnabled)
    }

    func testDragFromAdjustAndColorDismissesAndDrawsOnce() throws {
        app.launch()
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

    /// Small, settled drags keep the first grid row from flying past the
    /// viewport on compact phones. Never tap through the floating controls.
    private func revealGallery(_ id: String, towardsTop: Bool = false) {
        let list = find("gallery-scroll")
        let dock = find("open-search")
        for _ in 0..<16 {
            let element = item(id)
            if element.exists && element.isHittable
                && element.frame.midY < dock.frame.minY - 4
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

    private func closeSettings(returningTo control: String = "open-search") {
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

    private func search(_ query: String) {
        tap("open-search")
        let field = find("search-drawings")
        field.tap()
        field.typeText(query + "\n")
    }

    private func checkDock(_ selected: String) {
        let names = ["Library", "Favorites", "Studio"]
        let search = find("open-search")
        XCTAssertTrue(search.isHittable)
        XCTAssertEqual(search.label, "Search " + selected)
        XCTAssertGreaterThanOrEqual(search.frame.width, 44)
        XCTAssertEqual(search.frame.height, search.frame.width, accuracy: 1)
        XCTAssertFalse(app.buttons["tab-settings"].exists)
        let buttons = names.map { find("tab-" + $0.lowercased()) }
        let first = buttons[0].frame
        let row = buttons.reduce(CGRect.null) { $0.union($1.frame) }
        let window = app.windows.firstMatch.frame
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(row))
        XCTAssertTrue(window.contains(search.frame))
        XCTAssertEqual(search.frame.minX - row.maxX, 16, accuracy: 1.5)
        XCTAssertEqual(row.height + 8, search.frame.height, accuracy: 1)
        XCTAssertLessThanOrEqual(find("gallery-scroll").frame.maxY, search.frame.minY - 10)
        let dock = row.union(search.frame)
        XCTAssertLessThanOrEqual(dock.width, 424)
        XCTAssertLessThanOrEqual(window.maxY - search.frame.maxY, 27)
        XCTAssertGreaterThanOrEqual(window.maxY - search.frame.maxY, 7)
        XCTAssertEqual(dock.midX, window.midX + 2, accuracy: 2)
        XCTAssertEqual(row.midY, search.frame.midY, accuracy: 1)
        if window.height > 540 {
            XCTAssertEqual(search.frame.height, 64, accuracy: 1)
            XCTAssertEqual(row.height, 56, accuracy: 1)
        }
        for (name, button) in zip(names, buttons) {
            XCTAssertTrue(button.isHittable, name)
            XCTAssertEqual(button.label, name)
            XCTAssertEqual(button.isSelected, name == selected, name)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, name)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, name)
            XCTAssertEqual(button.frame.width, first.width, accuracy: 1, name)
            XCTAssertEqual(button.frame.midY, first.midY, accuracy: 1, name)
            for other in buttons where other.label != name {
                XCTAssertFalse(button.frame.insetBy(dx: 1, dy: 1).intersects(other.frame), name)
            }
        }
    }

    func testCoverSearchAndEmptyStudioRoutes() {
        app.launch()
        XCTAssertEqual(find("gallery-heading").label, "Library")
        XCTAssertFalse(item("search-drawings").exists)
        XCTAssertFalse(item("continue-bakery-nap").exists)
        let gear = find("open-settings")
        XCTAssertGreaterThan(gear.frame.midX, find("gallery-heading").frame.maxX)
        let themes = find("browse-themes")
        let bonus = find("offer-moonrise-cove")
        XCTAssertLessThanOrEqual(themes.frame.maxY, bonus.frame.minY)
        revealGallery("levels")
        XCTAssertLessThanOrEqual(bonus.frame.maxY, find("levels").frame.minY)
        let cover = item("open-bakery")
        search("nonexistent-drawing")
        XCTAssertFalse(cover.exists)
        reveal("reset-filters")
        tap("reset-filters")
        XCTAssertTrue(cover.waitForExistence(timeout: 3))
        tap("close-search")
        XCTAssertTrue(find("levels").isHittable)
        tap("tab-studio")
        XCTAssertEqual(find("gallery-heading").label, "Studio")
        XCTAssertFalse(item("open-bakery").exists)
        reveal("browse-library")
        tap("browse-library")
        revealGallery("open-bakery")
        tap("open-bakery")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("tab-studio")
        XCTAssertEqual(find("drawing-count").label, "1 drawing")
        search("bakery")
        tap("open-bakery")
        XCTAssertEqual(find("close-editor").label, "Back to Studio")
        tap("close-editor")
        XCTAssertEqual(find("search-drawings").value as? String, "bakery")
        XCTAssertTrue(find("filter-in-progress").isSelected)
        record("Studio after returning to a search")
    }

    func testThemesGridCreditsAndLastPageClearTheDock() {
        app.launch()
        tap("browse-themes")
        menu("theme-filter-animals", label: "Animals")
        XCTAssertTrue(find("filter-animals").isSelected)
        revealGallery("open-bakery")
        let first = find("open-bakery")
        let second = find("open-bread-day")
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
        XCTAssertEqual(first.frame.minY, second.frame.minY, accuracy: 2)
        XCTAssertTrue((first.value as? String)?.contains("Beyond Every Art") == true)
        record("Animals after opening Themes")
        search("beyond cat")
        XCTAssertTrue(find("open-bakery").exists)
        XCTAssertFalse(item("open-bread-day").exists)
        tap("close-search")
        XCTAssertTrue(find("filter-animals").isSelected)
        tap("filter-all")
        let list = find("gallery-scroll")
        let last = item("options-coastal-walk")
        let alternate = item("options-luna-moth")
        let dock = find("open-search")
        // Either of the last two pages can be reserved for Today.
        for _ in 0..<10 {
            list.swipeUp()
            if [last, alternate].contains(where: {
                $0.exists && $0.isHittable && $0.frame.maxY < dock.frame.minY
            }) {
                break
            }
        }
        list.swipeUp()
        let end = last.exists ? last : alternate
        XCTAssertTrue(end.isHittable)
        XCTAssertLessThan(end.frame.maxY, dock.frame.minY)
        record("End of the Library above the dock")
    }

    func testTodayUsesOneContinueRouteAfterDrawing() {
        app.launch()
        let match = NSPredicate(
            format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)", "today-", "today-options-")
        let today = app.buttons.matching(match).firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 8))
        let page = String(today.identifier.dropFirst("today-".count))
        XCTAssertTrue(today.label.contains("free page"))
        today.tap()
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        let resume = find("continue-" + page)
        XCTAssertTrue(resume.label.contains("Today"))
        XCTAssertFalse(item("today-" + page).exists)
        XCTAssertTrue(find("browse-themes").isHittable)
        resume.tap()
        XCTAssertTrue(find("undo").isEnabled)
    }

    func testPinnedSettingsAndInlineLevels() {
        app.launch()
        let initial = find("open-settings").frame
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThanOrEqual(initial.width, 44)
        XCTAssertGreaterThanOrEqual(initial.height, 44)
        XCTAssertLessThanOrEqual(window.maxX - initial.maxX, 32)
        func checkGear() {
            let gear = find("open-settings")
            XCTAssertTrue(gear.isHittable)
            XCTAssertEqual(gear.frame.midX, initial.midX, accuracy: 1)
            XCTAssertEqual(gear.frame.midY, initial.midY, accuracy: 1)
        }
        checkGear()
        tap("browse-themes")
        menu("theme-filter-animals", label: "Animals")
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
        closeSettings()
        checkGear()
        XCTAssertTrue(find("filter-all").isHittable)
        XCTAssertFalse(item("browse-themes").exists && item("browse-themes").isHittable)

        search("cat")
        checkGear()
        tap("open-settings")
        closeSettings(returningTo: "search-drawings")
        XCTAssertEqual(find("search-drawings").value as? String, "cat")
        XCTAssertTrue(find("open-bakery").exists)
        tap("close-search")
        checkGear()
        for tab in ["tab-favorites", "tab-studio", "tab-library"] {
            tap(tab)
            checkGear()
        }
    }

    func testReturningLibraryFillsSpaceAboveTheDock() {
        app.launch()
        revealGallery("open-window-seat")
        tap("open-window-seat")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        revealGallery("continue-window-seat", towardsTop: true)
        app.terminate()
        app.launch()
        checkDock("Library")
        let resume = find("continue-window-seat")
        XCTAssertTrue(resume.isHittable)
        let themes = find("browse-themes")
        XCTAssertLessThan(resume.frame.maxY, themes.frame.minY)
        let window = app.windows.firstMatch.frame
        if UIDevice.current.userInterfaceIdiom == .phone && window.width >= 375 && window.height >= 812 {
            let bonus = find("offer-moonrise-cove")
            XCTAssertTrue(bonus.isHittable)
            XCTAssertLessThan(themes.frame.maxY, bonus.frame.minY)
            let gap = find("open-search").frame.minY - bonus.frame.maxY
            XCTAssertGreaterThanOrEqual(gap, 10)
            XCTAssertLessThanOrEqual(gap, 40)
        }
        record("Returning Library with Window Seat and spaced dock")
        let library = find("tab-library")
        let studio = find("tab-studio")
        library.press(forDuration: 0.12, thenDragTo: studio)
        checkDock("Studio")
        tap("tab-library")
        checkDock("Library")
        revealGallery("levels")
        XCTAssertTrue(find("levels").isHittable)
    }

    func testGalleryDockSelectionAndReselection() {
        app.launch()
        checkDock("Library")
        revealGallery("levels")
        tap("levels")
        revealGallery("filter-easy")
        tap("filter-easy")
        search("vase")
        XCTAssertTrue(find("filter-easy").isSelected)
        XCTAssertEqual(find("search-drawings").value as? String, "vase")
        tap("close-search")
        tap("tab-library")
        XCTAssertTrue(find("filter-easy").isSelected)

        tap("tab-favorites")
        checkDock("Favorites")
        XCTAssertTrue(find("filter-all-pages").isSelected)
        XCTAssertFalse(item("clear-search").exists)
        tap("open-settings")
        tap("theme-light")
        closeSettings()
        checkDock("Favorites")
        record("Light dock in portrait")
        tap("open-settings")
        tap("theme-dark")
        reveal("about-dapple")
        closeSettings()

        XCUIDevice.shared.orientation = .landscapeLeft
        tap("tab-studio")
        checkDock("Studio")
        XCTAssertTrue(find("filter-in-progress").isSelected)
        record("Dark Studio dock in landscape")
        tap("tab-library")
        checkDock("Library")
        let gear = find("open-settings").frame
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
        checkDock("Library")
        tap("tab-studio")
        checkDock("Studio")
        XCTAssertFalse(item("open-bakery").exists)
        record("Largest text Studio")
        XCUIDevice.shared.orientation = .landscapeLeft
        tap("tab-favorites")
        checkDock("Favorites")
        record("Largest text Favorites landscape")
        tap("open-settings")
        XCTAssertTrue(find("settings-scroll").exists)
        closeSettings()
        checkDock("Favorites")
    }

    func testLibraryLevelsFavoritesAndFinishedDrawing() throws {
        app.launch()
        tap("tab-studio")
        XCTAssertTrue(find("filter-in-progress").isSelected)
        XCTAssertFalse(item("open-bakery").exists)
        tap("tab-favorites")
        tap("filter-in-progress")
        XCTAssertFalse(item("open-bakery").exists)
        tap("filter-unstarted")
        XCTAssertEqual(find("open-bakery").label, "Start Bakery Nap")
        tap("tab-library")
        revealGallery("levels")
        tap("levels")
        revealGallery("filter-easy")
        tap("filter-easy")
        search("vase")
        XCTAssertFalse(item("open-bakery").exists)
        tap("options-garden-anemones")
        menu("favorite-garden-anemones", label: "Add to Favorites")
        tap("close-search")
        tap("tab-favorites")
        tap("filter-unstarted")
        XCTAssertTrue(find("unpin-garden-anemones").isHittable)
        record("17 Favorites")
        tap("open-garden-anemones")
        XCTAssertTrue(find("paper").label.contains("Garden anemones"))
        XCTAssertEqual(find("close-editor").label, "Back to Favorites")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("tab-studio")
        tap("options-garden-anemones")
        menu("finish-garden-anemones", label: "Mark as finished")
        tap("filter-finished")
        XCTAssertTrue(find("open-garden-anemones").isHittable)
        record("18 Finished")
        tap("open-garden-anemones")
        XCTAssertEqual(find("close-editor").label, "Back to Studio")
        tap("undo")
        tap("close-editor")
        tap("filter-in-progress")
        tap("open-garden-anemones")
        waitUntilEnabled("redo")
        tap("redo")
        waitUntilEnabled("undo")
        tap("close-editor")
        tap("tab-library")
        XCTAssertTrue(find("continue-garden-anemones").isHittable)
        app.terminate()
        app.launch()
        tap("continue-garden-anemones")
        XCTAssertTrue(find("undo").isEnabled)
        tap("close-editor")
        tap("tab-favorites")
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
            // miniature search field. The artwork may still be loading.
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
        checkDock("Library")
        record("Pastel Library dock in landscape")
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
        search("cove")
        XCTAssertFalse(item("open-moonrise-cove").exists)
        tap("clear-search")
        tap("close-search")
        revealGallery("offer-moonrise-cove")
        tap("offer-moonrise-cove")
        outcome("start-ad")
        outcome("complete-ad")
        outcome("open-reward")
        XCTAssertTrue(find("paper").label.contains("Moonrise Cove"))
        record("21 Bonus page")
        draw()
        waitUntilEnabled("undo")
        tap("close-editor")
        XCTAssertTrue(find("tab-library").exists)
        app.terminate()
        app.launchArguments.append("-DappleDisableTestAds")
        app.launch()
        tap("continue-moonrise-cove")
        XCTAssertTrue(find("undo").isEnabled)
        tap("close-editor")
        tap("open-settings")
        reveal("theme-dawn")
        XCTAssertTrue(find("theme-dawn").isSelected)
        XCTAssertFalse(item("offer-dawn-and-dusk").exists)
    }
}
