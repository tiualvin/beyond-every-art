import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class InteractionTests: XCTestCase {
    private let small = EditorLayout(size: CGSize(width: 320, height: 548))
    private let pad = EditorLayout(size: CGSize(width: 1194, height: 790))
    private let kit = BrushKit()
    private let tools = ToolState()
    private func input() throws -> CanvasInput {
        CanvasInput(painting: try Painting(guide: Fixture.guide), layout: small)
    }

    private func contact(
        _ id: Int, _ x: CGFloat, _ y: CGFloat, _ time: TimeInterval,
        pencil: Bool = false, force: Float? = nil
    ) -> Contact {
        Contact(id: id, point: CGPoint(x: x, y: y), time: time, pencil: pencil, force: force)
    }

    private func equal(_ a: CGPoint, _ b: CGPoint, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: 0.0001, file: file, line: line)
    }

    func testZeroSizedLayoutPassCanRecoverToFit() throws {
        let empty = EditorLayout(size: .zero)
        for box in [empty.header, empty.tray, empty.quickTools, empty.fitBounds] {
            XCTAssertGreaterThanOrEqual(box.size.width, 0)
            XCTAssertGreaterThanOrEqual(box.size.height, 0)
        }
        let engine = CanvasInput(painting: try Painting(guide: Fixture.guide), layout: empty)
        engine.resize(small)
        XCTAssertEqual(engine.pose, small.fitted)
        XCTAssertFalse(engine.needsFit)
    }

    func testOpeningUsesTheActualPrintThenLandsExactlyOnFit() {
        let windows: [(CGFloat, CGFloat, EditorLayout.Insets)] = [
            (320, 568, .init(top: 20)), (414, 896, .init(top: 48, bottom: 34)),
            (844, 390, .init(left: 47, bottom: 21, right: 47)), (504, 760, .init(top: 24, bottom: 20)),
            (834, 1194, .init(top: 24, bottom: 20)), (1194, 834, .init(top: 24, bottom: 20)),
        ]
        for page in Artwork.all {
            let print = page.illustration
            for (width, height, insets) in windows {
                let viewport = CGSize(width: width, height: height)
                for largeType in [false, true] {
                    let layout = EditorLayout(
                        size: viewport, insets: insets, largeText: largeType, paper: page.paper)
                    let scale = min(140 / print.width, 164 / print.height)
                    for x in [CGFloat(12), width - 152] {
                        let frame = CGRect(x: x, y: 154, width: print.width * scale, height: print.height * scale)
                        let source = PrintLocation(bounds: frame, window: viewport)
                        let lift = PageOpening(page: page, source: source, layout: layout)
                        XCTAssertTrue(lift.fromTile)
                        XCTAssertEqual(lift.start.screen(print.origin).x, frame.minX, accuracy: 0.001)
                        XCTAssertEqual(lift.start.screen(print.origin).y, frame.minY, accuracy: 0.001)
                        XCTAssertEqual(lift.start.center, frame.center)
                        XCTAssertEqual(lift.start.angle, 0)
                        XCTAssertEqual(lift.end, layout.fitted)
                        XCTAssertEqual(lift.end.angle, 0)
                    }
                }
            }
        }
    }

    func testOpeningRejectsOffscreenInvalidAndPreRotationLocations() {
        let page = Artwork.hillsideCottages
        let viewport = CGSize(width: 1194, height: 834)
        let layout = EditorLayout(size: viewport, paper: page.paper)
        let bounds = CGRect(x: 12, y: 180, width: 160, height: 100)
        let sources: [PrintLocation?] = [
            nil, .init(bounds: .null, window: viewport), .init(bounds: .zero, window: viewport),
            .init(bounds: bounds, window: CGSize(width: 834, height: 1194)),
            .init(bounds: bounds.offsetBy(dx: -190, dy: 0), window: viewport),
            .init(bounds: bounds.offsetBy(dx: 0, dy: -310), window: viewport),
            .init(bounds: CGRect(x: CGFloat.nan, y: 0, width: 20, height: 20), window: viewport),
            .init(bounds: CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 20), window: viewport),
        ]
        for source in sources {
            let lift = PageOpening(page: page, source: source, layout: layout)
            XCTAssertFalse(lift.fromTile)
            XCTAssertEqual(lift.start.center, layout.fitted.center)
            XCTAssertGreaterThan(lift.start.scale, 0)
            XCTAssertLessThan(lift.start.scale, lift.end.scale)
            XCTAssertEqual(lift.end, layout.fitted)
        }
        let partial = PrintLocation(bounds: bounds.offsetBy(dx: 0, dy: -210), window: viewport)
        XCTAssertTrue(PageOpening(page: page, source: partial, layout: layout).fromTile)
    }

    func testAllPagesOpenAndRefitUprightAcrossOrientationChanges() throws {
        let painting = try Painting(guide: Fixture.guide)
        // Also exercise a wide sheet, even though today's catalog is portrait.
        let sheets = Artwork.all.map(\.paper) + [CGRect(x: 0, y: 0, width: 540, height: 360)]
        for sheet in sheets {
            let phone = EditorLayout(size: small.frame.size, paper: sheet)
            let landscape = EditorLayout(
                size: CGSize(width: 1194, height: 834), insets: .init(top: 24, bottom: 20),
                paper: sheet)
            let engine = CanvasInput(painting: painting, layout: phone)
            for layout in [phone, landscape, phone] {
                engine.resize(layout)
                XCTAssertFalse(engine.needsFit)
                XCTAssertEqual(engine.pose.angle, 0)
                let origin = engine.pose.screen(.zero)
                let corner = engine.pose.screen(CGPoint(x: sheet.width, y: sheet.height))
                XCTAssertTrue(layout.fitBounds.contains(origin))
                XCTAssertTrue(layout.fitBounds.contains(corner))
                equal(engine.pose.screen(CGPoint(x: sheet.width, y: 0)), CGPoint(x: corner.x, y: origin.y))
                equal(engine.pose.screen(sheet.center), layout.fitBounds.center)
                engine.display(engine.target(.rotateRight))
                XCTAssertTrue(engine.needsFit)
                XCTAssertEqual(engine.pose.angle, .pi / 12, accuracy: 0.0001)
                XCTAssertEqual(engine.target(.straighten), layout.fitted)
                XCTAssertEqual(engine.target(.fill).angle, 0)
                engine.display(engine.target(.fit))
                XCTAssertEqual(engine.pose, layout.fitted)
            }
        }
    }

    func testViewportMatrixAllFittedCornersAndControlsClearInsets() {
        // Full viewport, then top, right, bottom and left safe-area insets.
        let frames: [[CGFloat]] = [
            [320, 568, 20, 0, 0, 0], [375, 667, 20, 0, 0, 0],
            [375, 812, 50, 0, 34, 0], [390, 844, 47, 0, 34, 0],
            [402, 874, 62, 0, 34, 0], [440, 956, 62, 0, 34, 0],
            [568, 320, 0, 0, 0, 0], [640, 360, 24, 48, 0, 0],
            [812, 375, 0, 44, 21, 44], [874, 402, 0, 62, 21, 62],
            [834, 1194, 24, 0, 20, 0], [1194, 834, 24, 0, 20, 0],
            [1366, 1024, 24, 0, 20, 0], [320, 1024, 24, 0, 20, 0],
        ]
        for f in frames {
            for large in [false, true] {
                let size = CGSize(width: f[0], height: f[1])
                let viewport = EditorLayout(
                    size: size, insets: .init(top: f[2], left: f[5], bottom: f[4], right: f[3]), largeText: large)
                let frame = CGRect(x: f[5], y: f[2], width: f[0] - f[3] - f[5], height: f[1] - f[2] - f[4])
                XCTAssertEqual(viewport.frame, CGRect(origin: .zero, size: size))
                XCTAssertEqual(viewport.safeArea, frame)
                let slots = [viewport.back, viewport.modes, viewport.framing, viewport.hide]
                for (i, slot) in slots.enumerated() {
                    XCTAssertTrue(viewport.header.contains(slot))
                    XCTAssertGreaterThanOrEqual(slot.width, 44)
                    XCTAssertGreaterThanOrEqual(slot.height, 44)
                    if i > 0 { XCTAssertFalse(slot.intersects(slots[i - 1])) }
                }
                for r in [
                    viewport.header, viewport.quickTools, viewport.history, viewport.showTools, viewport.tray,
                ] {
                    XCTAssertTrue(frame.contains(r), "Clipped controls in \(f)")
                }
                XCTAssertGreaterThanOrEqual(viewport.quickTools.width / 4, 44)
                XCTAssertGreaterThanOrEqual(viewport.history.width / 2, 44)
                XCTAssertGreaterThanOrEqual(viewport.quickTools.height, 56)
                XCTAssertGreaterThanOrEqual(viewport.contentHeight, 88)
                XCTAssertFalse(viewport.quickTools.intersects(viewport.history))
                for choice in [Tray.brushes, .adjust, .color, .move] {
                    let panel = viewport.panel(for: choice)
                    XCTAssertTrue(frame.contains(panel), "Escaped safe area at \(size)")
                    XCTAssertFalse(panel.intersects(viewport.header))
                    XCTAssertFalse(panel.intersects(viewport.history))
                    XCTAssertFalse(panel.intersects(viewport.quickTools))
                    // An expanded panel can share the fit boundary, but no
                    // part of its area can cover the fitted paper.
                    if viewport.side {
                        XCTAssertGreaterThanOrEqual(panel.minX, viewport.fitBounds.maxX)
                    } else {
                        XCTAssertGreaterThanOrEqual(panel.minY, viewport.fitBounds.maxY)
                    }
                    XCTAssertGreaterThanOrEqual(panel.height, 44)
                    XCTAssertGreaterThanOrEqual((panel.width - 12) / 5, 44)
                    var open = tools
                    switch choice {
                    case .color: open.colors()
                    case .brushes: open.select(.brush)
                    case .adjust:
                        open.select(.brush)
                        open.adjust()
                    case .move: open.select(.move, via: .options)
                    }
                    XCTAssertEqual(open.tray, choice)
                    XCTAssertFalse(viewport.acceptsContact(at: panel.center, tools: open))
                    XCTAssertTrue(viewport.acceptsContact(at: panel.center, tools: tools))
                    let gap = CGPoint(x: panel.midX, y: panel.maxY + 3)
                    XCTAssertTrue(viewport.acceptsContact(at: gap, tools: open))
                }
                let filled = viewport.filled
                equal(filled.center, viewport.frame.center)
                for x in [CGFloat.zero, f[0]] {
                    for y in [CGFloat.zero, f[1]] {
                        let point = CGPoint(x: x, y: y)
                        let p = filled.paper(point)
                        // All four corners land inside the rounded sheet, including
                        // regions outside the safe area. Artwork is never stretched.
                        XCTAssertTrue(BakeryNap.paper.contains(p))
                        let edge = BakeryNap.corner
                        let inner = BakeryNap.paper.insetBy(dx: edge, dy: edge)
                        XCTAssertTrue(inner.minX...inner.maxX ~= p.x || inner.minY...inner.maxY ~= p.y)
                        equal(filled.screen(p), point)
                    }
                }
                let fit = viewport.fitted
                for x in [CGFloat(0), 360] {
                    for y in [CGFloat(0), 535] {
                        let point = CGPoint(x: x, y: y)
                        let p = fit.screen(point)
                        XCTAssertTrue(viewport.fitBounds.contains(p))
                        XCTAssertFalse(viewport.tray.contains(p))
                        XCTAssertFalse(viewport.header.contains(p))
                        equal(fit.paper(p), point)
                    }
                }
            }
        }
        XCTAssertEqual(small.quickTools.width / 4, 49.5)
        XCTAssertEqual(small.history.width / 2, 49)
        XCTAssertTrue(pad.side)
        XCTAssertFalse(small.side)
    }

    func testTabletToolbarsShareTheSafeCenterAndSpreadTheirTargets() {
        for size in [
            CGSize(width: 768, height: 1024), CGSize(width: 834, height: 1194),
            CGSize(width: 1024, height: 768), CGSize(width: 1194, height: 834),
            CGSize(width: 1366, height: 1024), CGSize(width: 640, height: 570),
        ] {
            for large in [false, true] {
                let l = EditorLayout(
                    size: size, insets: .init(top: 24, left: 8, bottom: 20, right: 16), largeText: large)
                let row = l.quickTools.union(l.history)
                XCTAssertEqual(l.header.midX, l.safeArea.midX, accuracy: 0.01)
                XCTAssertEqual(row.midX, l.safeArea.midX, accuracy: 0.01)
                XCTAssertEqual(l.back.minX, row.minX, accuracy: 0.01)
                XCTAssertEqual(l.hide.maxX, row.maxX, accuracy: 0.01)
                XCTAssertEqual(l.fitted.center.x, l.safeArea.midX, accuracy: 0.01)
                XCTAssertEqual(l.quickTools.width / 4, l.history.width / 2, accuracy: 0.01)
                XCTAssertGreaterThanOrEqual(l.quickTools.width / 4, 80)
                XCTAssertLessThanOrEqual(l.quickTools.width / 4, 100)
                XCTAssertGreaterThanOrEqual(l.modes.width / 2, 60)
                XCTAssertGreaterThanOrEqual(l.history.minX - l.quickTools.maxX, 24)
                for (a, b) in [(l.back, l.modes), (l.modes, l.framing), (l.framing, l.hide)] {
                    XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 48)
                    XCTAssertEqual(b.minX - a.maxX, l.modes.minX - l.back.maxX, accuracy: 0.01)
                    let gap = CGPoint(x: (a.maxX + b.minX) / 2, y: a.midY)
                    XCTAssertTrue(l.acceptsContact(at: gap, tools: tools))
                }
                let gap = CGPoint(x: (l.quickTools.maxX + l.history.minX) / 2, y: row.midY)
                XCTAssertTrue(l.acceptsContact(at: gap, tools: tools))
            }
        }
    }

    func testTabletFitKeepsCenteredPaperClearOfControlsAndAllMenuChoices() {
        let wide = CGRect(x: 0, y: 0, width: 540, height: 377)
        let sheets = Artwork.all.map(\.paper) + [wide]
        for size in [
            CGSize(width: 1024, height: 768), CGSize(width: 1194, height: 834),
            CGSize(width: 1366, height: 1024), CGSize(width: 834, height: 1194),
            CGSize(width: 940, height: 904), CGSize(width: 540, height: 524),
        ] {
            for sheet in sheets {
                for large in [false, true] {
                    let l = EditorLayout(
                        size: size, insets: .init(top: 24, bottom: 20), largeText: large, paper: sheet)
                    let paper = CGRect(
                        origin: l.fitted.screen(.zero),
                        size: CGSize(width: sheet.width * l.fitted.scale, height: sheet.height * l.fitted.scale))
                    XCTAssertEqual(paper.midX, l.safeArea.midX, accuracy: 0.01)
                    XCTAssertTrue(l.safeArea.contains(paper))
                    for rect in [l.header, l.quickTools, l.history] {
                        XCTAssertFalse(rect.intersects(paper))
                    }
                    for choice in [Tray.brushes, .color, .move, .adjust] {
                        let panel = l.panel(for: choice)
                        XCTAssertTrue(l.safeArea.contains(panel))
                        XCTAssertFalse(panel.intersects(paper))
                        XCTAssertFalse(panel.intersects(l.header))
                        XCTAssertLessThan(panel.maxY, l.quickTools.minY)
                        if sheet == wide {
                            XCTAssertEqual(panel.midX, l.safeArea.midX, accuracy: 0.01)
                            XCTAssertFalse(l.showsBrushList)
                        }
                    }
                }
            }
        }
    }

    func testBrushPanelReclaimsSpaceWithoutChangingFitOrBlockingExposedInk() throws {
        let phone = EditorLayout(
            size: CGSize(width: 390, height: 844), insets: .init(top: 47, bottom: 34))
        let preview = phone.panel(for: .brushes)
        XCTAssertEqual(phone.quickTools.maxY - preview.minY, 140)
        XCTAssertEqual(preview.minY - phone.tray.minY, 32)
        XCTAssertEqual(phone.panel(for: .adjust).minY, phone.tray.minY)
        XCTAssertTrue(pad.showsBrushList)
        XCTAssertEqual(pad.panel(for: .brushes).height, 324)
        XCTAssertFalse(EditorLayout(size: CGSize(width: 980, height: 380)).showsBrushList)
        XCTAssertFalse(EditorLayout(size: pad.frame.size, largeText: true).showsBrushList)

        let engine = try canvas(phone)
        let exposed = CGPoint(x: preview.midX, y: preview.minY - 16)
        let sheet = CGPoint(x: 63, y: 36)
        let pose = phone.fitted.transformed(anchor: phone.fitted.screen(sheet), to: exposed, factor: 1.6, turn: 0.2)
        engine.display(pose)
        var open = tools
        open.select(.brush)
        XCTAssertTrue(phone.acceptsContact(at: exposed, tools: open))
        for pencil in [false, true] {
            let initial = Contact(id: 1, point: exposed, time: 1, pencil: pencil, force: 0.45)
            engine.begin(initial, tools: open, kit: kit)
            XCTAssertNil(engine.end(initial))
            XCTAssertFalse(engine.painting.document.canUndo)
            engine.begin(initial, tools: open, kit: kit)
            let last = Contact(id: 1, point: CGPoint(x: exposed.x + 28, y: exposed.y), time: 1.05, pencil: pencil)
            guard case .committed(let stroke)? = engine.end(last) else { return XCTFail("Lost exposed drag") }
            let first = try XCTUnwrap(stroke.points.first)
            XCTAssertEqual(first.x, 63, accuracy: 0.001)
            XCTAssertEqual(first.y, 36, accuracy: 0.001)
            XCTAssertEqual(engine.pose, pose)
            _ = engine.painting.undo()
        }
        open.adjust()
        XCTAssertFalse(phone.acceptsContact(at: exposed, tools: open))
        engine.begin(Contact(id: 1, point: exposed, time: 2), tools: open, kit: kit)
        XCTAssertFalse(engine.hasContacts)
    }

    func testTrayPullIsDeliberateAndLeavesRoomForAdjacentTools() {
        XCTAssertTrue(Tray.isDownwardPull(CGSize(width: 2, height: 24)))
        XCTAssertTrue(Tray.isDownwardPull(CGSize(width: -12, height: 38)))
        for pull in [
            CGSize.zero, CGSize(width: 0, height: 19), CGSize(width: 8, height: -90),
            CGSize(width: 48, height: 32), CGSize(width: -33, height: 35),
        ] {
            XCTAssertFalse(Tray.isDownwardPull(pull))
        }
        let names = [Tray.brushes, .color, .adjust, .move].map(\.collapseLabel)
        XCTAssertEqual(Set(names).count, 4)
        for (w, h) in [(320, 568), (375, 667), (390, 844), (844, 390), (507, 834), (1194, 834)] {
            for large in [false, true] {
                let layout = EditorLayout(size: CGSize(width: w, height: h), largeText: large)
                let tools = layout.quickTools
                XCTAssertGreaterThanOrEqual(layout.collapseWidth, 48)
                XCTAssertGreaterThanOrEqual(tools.height, 48)
                // Margins, pigment chip, divider and the remaining action.
                XCTAssertGreaterThanOrEqual(tools.width - 10 - 48 - 1 - layout.collapseWidth, 44)
                XCTAssertFalse(tools.intersects(layout.history))
            }
        }
    }

    func testBrushAndColorShortcutsKeepTheActiveToolAndLock() {
        var state = tools
        state.toggleLock()
        state.select(.brush)
        state.colors()
        XCTAssertEqual(state.tray, .color)
        state.brushes()
        XCTAssertEqual(state.tray, .brushes)
        XCTAssertTrue(state.locked)
        state.adjust()
        state.colors()
        XCTAssertEqual(state.tray, .adjust)
        state.close()
        state.select(.erase)
        state.colors()
        state.brushes()
        XCTAssertEqual(state.selected, .brush)
        XCTAssertEqual(state.tray, .brushes)
        state.hide()
        state.colors()
        state.brushes()
        XCTAssertNil(state.tray)
        XCTAssertTrue(state.hidden)
    }

    func testPinchUsesMidpointEvenAtClampsAndCoincidentContacts() {
        let start = small.fitted
        let a = CGPoint(x: 140, y: 40), b = CGPoint(x: 180, y: 40)
        let u = CGPoint(x: -20, y: 110), v = CGPoint(x: -20, y: 190)
        let pinch = start.pinch(startA: a, startB: b, nowA: u, nowB: v)
        XCTAssertEqual(pinch.angle, start.angle + .pi / 2, accuracy: 0.0001)
        XCTAssertEqual(pinch.scale, start.scale * 2, accuracy: 0.0001)
        equal(start.paper(CGPoint(x: 160, y: 40)), pinch.paper(CGPoint(x: -20, y: 150)))
        let diagonal = start.pinch(startA: a, startB: a, nowA: u, nowB: u)
        equal(start.paper(a), diagonal.paper(u))
        let zoom = start.transformed(anchor: a, to: u, factor: 100, turn: 1)
        XCTAssertEqual(zoom.scale, 4)
        equal(start.paper(a), zoom.paper(u))
        XCTAssertFalse(start.transformed(anchor: a, to: a, factor: 1, turn: 2 * .pi).differs(from: start))
    }

    func testPinchCancelsFirstDotAndCannotAccidentallyResumeInking() throws {
        let engine = try input()
        let snapshot = engine.painting.surface.copyPixels()
        let a = contact(1, 160, 220, 1), b = contact(2, 200, 220, 1.015)
        engine.begin(a, tools: tools, kit: kit)
        XCTAssertTrue(engine.drawing)
        engine.begin(b, tools: tools, kit: kit)
        XCTAssertFalse(engine.drawing)
        engine.move(contact(2, 250, 270, 1.04))
        XCTAssertGreaterThan(engine.pose.angle, 0)
        XCTAssertTrue(engine.needsFit)
        XCTAssertNil(engine.end(contact(2, 250, 270, 1.06)))
        engine.move(contact(1, 130, 220, 1.1))
        XCTAssertNil(engine.end(contact(1, 130, 220, 1.15)))
        XCTAssertEqual(snapshot, engine.painting.surface.copyPixels())
        XCTAssertFalse(engine.painting.document.canUndo)
        engine.display(engine.target(.fit))
        XCTAssertEqual(engine.pose.angle, 0)
        XCTAssertFalse(engine.needsFit)
    }

    func testHiddenTwoFingerTapDistinctFromRoundTripPinchAndLongHold() throws {
        let engine = try input()
        var hidden = tools
        hidden.hide()
        for mode in 0..<3 {
            let before = engine.pose
            engine.begin(contact(1, 150, 190, 1), tools: hidden, kit: kit)
            engine.begin(contact(2, 220, 190, 1.01), tools: hidden, kit: kit)
            if mode == 1 { engine.move(contact(2, 270, 190, 1.04)) }
            engine.move(contact(2, 221, 192, 1.06))
            _ = engine.end(contact(1, 150, 190, 1.12))
            let event = engine.end(contact(2, 221, 192, mode == 2 ? 1.5 : 1.14))
            if mode == 0 {
                guard case .revealTools? = event else { return XCTFail("Expected reveal") }
                XCTAssertEqual(engine.pose, before)
            } else {
                XCTAssertNil(event)
            }
            XCTAssertFalse(engine.painting.document.canUndo)
        }
    }

    func testRotationPreservesFocusAndRegionAtTiltAndMagnification() throws {
        let engine = try input()
        engine.resize(pad)
        XCTAssertEqual(engine.pose, pad.fitted)
        engine.display(engine.target(.zoomIn))
        engine.display(engine.target(.rotateLeft))
        let original = engine.pose.paper(pad.fitBounds.center)
        engine.resize(small)
        equal(engine.pose.paper(small.fitBounds.center), original)
        XCTAssertEqual(engine.pose.angle, -.pi / 12, accuracy: 0.0001)
        XCTAssertTrue(engine.needsFit)
        var lines = kit
        lines.insideLines = true
        let point = engine.pose.screen(CGPoint(x: 63, y: 36))
        let begin = Contact(id: 1, point: point, time: 2)
        engine.begin(begin, tools: tools, kit: lines)
        guard case .committed(let stroke)? = engine.end(begin) else { return XCTFail() }
        XCTAssertEqual(stroke.style.region, 190)
        XCTAssertEqual(stroke.points.first?.x ?? 0, 63, accuracy: 0.001)
        XCTAssertEqual(stroke.points.first?.y ?? 0, 36, accuracy: 0.001)
    }

    func testPanFitLockAndTrayCannotMakeAMark() throws {
        let engine = try input()
        var t = tools
        XCTAssertFalse(t.select(.move))
        let a = contact(1, 180, 210, 1)
        engine.begin(a, tools: t, kit: kit)
        _ = engine.end(contact(1, 210, 210, 1.04))
        XCTAssertTrue(engine.needsFit)
        let moved = engine.pose
        t.toggleLock()
        XCTAssertEqual(t.selected, .brush)
        engine.begin(a, tools: t, kit: kit)
        engine.begin(contact(2, 230, 210, 1.01), tools: t, kit: kit)
        engine.move(contact(2, 250, 160, 1.02))
        engine.cancel()
        XCTAssertEqual(moved, engine.pose)
        t.select(.brush, via: .options)
        engine.begin(a, tools: t, kit: kit)
        XCTAssertNil(engine.end(a))
        XCTAssertFalse(engine.painting.document.canUndo)
        XCTAssertEqual(moved, engine.pose)
    }

    func testFirstStrokeThroughTrayKeepsOriginalContactPressureRegionAndPose() throws {
        var lines = kit
        lines.insideLines = true
        for layout in [small, pad] {
            let engine = try canvas(layout)
            let original = CGPoint(x: 63, y: 36)
            let pose = layout.fitted.transformed(
                anchor: layout.fitted.screen(original), to: layout.fitBounds.center, factor: 1.4, turn: 0.28)
            engine.display(pose)
            for pencil in [false, true] {
                var t = tools
                if pencil {
                    t.select(.erase)
                    t.colors()
                } else {
                    t.select(.brush)
                }
                let initial = Contact(id: 1, point: pose.screen(original), time: 1, pencil: pencil, force: 0.25)
                let end = Contact(id: 1, point: pose.screen(CGPoint(x: 120, y: 36)), time: 1.04, pencil: pencil)
                engine.begin(initial, tools: t, kit: lines)
                XCTAssertEqual(engine.pendingStartTime, initial.time)
                XCTAssertFalse(engine.drawing)
                XCTAssertFalse(engine.needsHoldSampling)
                t.close()
                if !pencil { engine.move(end) }  // A fast Pencil flick can first cross the threshold on lift.
                guard case .committed(let stroke)? = engine.end(end) else { return XCTFail("Lost the first drag") }
                XCTAssertFalse(stroke.style.erase)
                XCTAssertEqual(stroke.style.region, 190)
                let first = try XCTUnwrap(stroke.points.first)
                XCTAssertEqual(first.x, 63, accuracy: 0.001)
                XCTAssertEqual(first.y, 36, accuracy: 0.001)
                XCTAssertEqual(first.pressure, 0.25)
                XCTAssertEqual(stroke.points.last?.x ?? 0, 120, accuracy: 0.001)
                XCTAssertEqual(engine.pose, pose)
                XCTAssertNil(engine.pendingStartTime)
                XCTAssertEqual(engine.painting.document.cursor, 1)
                _ = engine.painting.undo()
            }
        }
    }

    func testTrayDismissalRejectsControlsTapsCancellationAndPinchWithoutInk() throws {
        let engine = try input()
        var t = tools
        t.select(.brush)
        t.adjust()
        for box in [small.back, small.modes, small.framing, small.hide, small.tray, small.history] {
            engine.begin(Contact(id: 9, point: box.center, time: 1), tools: t, kit: kit)
            XCTAssertFalse(engine.hasContacts)
        }
        let initial = contact(1, 160, 210, 1)
        let before = engine.painting.surface.copyPixels()
        engine.begin(initial, tools: t, kit: kit)
        engine.move(contact(1, 162, 211, 1.1))
        XCTAssertFalse(engine.hold(at: 1.5))
        XCTAssertNil(engine.end(contact(1, 163, 210, 1.6)))
        engine.begin(initial, tools: t, kit: kit)
        engine.cancel()
        XCTAssertNil(engine.end(contact(1, 188, 210, 1.1)))
        XCTAssertFalse(engine.needsFit)
        engine.begin(initial, tools: t, kit: kit)
        engine.begin(contact(2, 210, 210, 1.01), tools: tools, kit: kit)
        XCTAssertNil(engine.end([initial, contact(2, 240, 190, 1.1)]))
        XCTAssertTrue(engine.needsFit)
        XCTAssertEqual(engine.painting.surface.copyPixels(), before)
        XCTAssertFalse(engine.painting.document.canUndo)
        engine.display(small.fitted)
        engine.begin(initial, tools: tools, kit: kit)
        guard case .committed? = engine.end(initial) else { return XCTFail("Normal taps must still draw") }
    }

    func testMoveTrayPansAndPencilTakesPriorityOverPendingPalm() throws {
        let engine = try input()
        var t = tools
        t.select(.move, via: .options)
        let finger = contact(1, 140, 210, 1)
        engine.begin(finger, tools: t, kit: kit)
        XCTAssertNil(engine.end(contact(1, 160, 210, 1.04)))
        XCTAssertEqual(engine.pose.center.x, small.fitted.center.x + 20, accuracy: 0.001)
        t.close()
        t.colors()
        engine.begin(finger, tools: t, kit: kit)
        t.close()
        let pen = contact(2, 160, 200, 1.01, pencil: true, force: 0.4)
        engine.begin(pen, tools: t, kit: kit)
        XCTAssertFalse(engine.tracks(1))
        XCTAssertNil(engine.end(pen))
        XCTAssertFalse(engine.painting.document.canUndo)
    }

    func testOneHapticRouteAndAccessibleOptions() {
        var t = ToolState()
        XCTAssertFalse(t.select(.erase))
        XCTAssertFalse(t.select(.brush))
        XCTAssertNil(t.tray)
        XCTAssertFalse(t.select(.brush))
        XCTAssertEqual(t.tray, .brushes)
        t.adjust()
        XCTAssertEqual(t.tray, .adjust)
        t.brushes()
        XCTAssertEqual(t.tray, .brushes)
        t.close()
        XCTAssertTrue(t.select(.move, via: .hold))
        XCTAssertFalse(t.select(.move, via: .hold))
        t.close()
        XCTAssertFalse(t.select(.brush, via: .options))
        XCTAssertEqual(t.tray, .brushes)
        t.close()
        XCTAssertFalse(t.select(.erase, via: .hold))
        XCTAssertNil(t.tray)
        t.colors()
        XCTAssertEqual(t.tray, .color)
        t.hide()
        XCTAssertNil(t.tray)
        t.show()
        XCTAssertEqual(t.selected, .brush)
    }

    func testFingerPausePressureOffAndPencilPriority() throws {
        let engine = try input()
        let finger = contact(1, 160, 222, 1)
        engine.begin(finger, tools: tools, kit: kit)
        XCTAssertTrue(engine.needsHoldSampling)
        for tick in 1...12 { engine.hold(at: 1 + Double(tick) * 0.06) }
        XCTAssertGreaterThan(engine.painting.draft?.points[0].pressure ?? 0, 0.9)
        let pencil = contact(2, 162, 220, 2, pencil: true, force: 0.1)
        engine.begin(pencil, tools: tools, kit: kit)
        engine.begin(contact(3, 105, 110, 2.01), tools: tools, kit: kit)
        XCTAssertFalse(engine.tracks(1))
        XCTAssertTrue(engine.tracks(2))
        XCTAssertFalse(engine.tracks(3))
        engine.move(contact(2, 171, 223, 2.04, pencil: true, force: 1))
        let up = contact(2, 171, 223, 2.1, pencil: true)
        guard case .committed(let stroke)? = engine.end(up) else { return XCTFail() }
        XCTAssertEqual(stroke.points[0].pressure, 0.1)
        XCTAssertGreaterThan(stroke.points[1].pressure, 0.5)
        XCTAssertFalse(engine.needsFit)
        XCTAssertEqual(engine.painting.document.cursor, 1)
        var fixed = kit
        fixed.pressure = false
        engine.begin(finger, tools: tools, kit: fixed)
        XCTAssertFalse(engine.needsHoldSampling)
        XCTAssertFalse(engine.hold(at: 1.5))
        guard case .committed(let dot)? = engine.end(finger) else { return XCTFail() }
        XCTAssertEqual(dot.points[0].pressure, 0.5)
    }

    func testFitAnimationTakesShortRotationAndEndsAtFit() {
        let fit = pad.fitted
        var start = fit
        start.angle += 2 * .pi - 0.12
        start.scale *= 2
        start.center.x += 190
        let half = start.interpolated(to: fit, progress: 0.5)
        XCTAssertEqual(half.angle - start.angle, 0.06, accuracy: 0.0001)
        XCTAssertEqual(half.center.x, fit.center.x + 95, accuracy: 0.0001)
        XCTAssertEqual(half.scale, 1.5 * fit.scale, accuracy: 0.0001)
        XCTAssertFalse(start.interpolated(to: fit, progress: 1).differs(from: fit))
    }
    private func layout(_ width: Int, _ height: Int, _ large: Bool = false) -> EditorLayout {
        EditorLayout(size: CGSize(width: width, height: height), largeText: large)
    }

    private func canvas(_ geometry: EditorLayout) throws -> CanvasInput {
        CanvasInput(painting: try Painting(guide: Fixture.guide), layout: geometry)
    }

    private func assertRoundTrip(
        _ start: EditorLayout, _ temporary: EditorLayout, _ zoom: CGFloat, file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let input = try canvas(start)
        let center = start.fitBounds.center
        input.display(
            start.fitted.transformed(
                anchor: center, to: CGPoint(x: center.x - 22, y: center.y + 12), factor: zoom, turn: 0.17))
        let old = input.pose
        input.resize(temporary)
        input.resize(start)
        let new = input.pose
        XCTAssertEqual(new.scale, old.scale, accuracy: 1e-6, file: file, line: line)
        XCTAssertEqual(new.angle, old.angle, accuracy: 1e-6, file: file, line: line)
        XCTAssertEqual(new.paper(center).x, old.paper(center).x, accuracy: 1e-6, file: file, line: line)
        XCTAssertEqual(new.paper(center).y, old.paper(center).y, accuracy: 1e-6, file: file, line: line)
    }

    func testZoomThroughZeroLayout() throws {
        try assertRoundTrip(layout(375, 647), layout(0, 0), 1.25)
    }

    func testZoomThroughOrientationChange() throws {
        try assertRoundTrip(layout(375, 647), layout(667, 375), 0.5)
    }

    func testZoomThroughNarrowSplitView() throws {
        try assertRoundTrip(layout(1194, 790), layout(320, 980), 0.4)
    }

    func testZoomThroughExpandedSplitView() throws {
        try assertRoundTrip(layout(320, 980), layout(1194, 790), 4.5)
    }

    func testZoomOutCanUndoZoomInBelowNominalFloor() throws {
        let l = layout(320, 400, true)
        let input = try canvas(l)
        input.display(input.target(.zoomIn))
        XCTAssertTrue(input.needsFit)
        input.display(input.target(.zoomOut))
        XCTAssertEqual(input.pose.scale, l.fitted.scale, accuracy: 1e-6)
    }

    func testZoomedPortraitCanDrawInTheGapButADismissalCannotPaint() throws {
        let l = layout(375, 647)
        let input = try canvas(l)
        input.display(input.target(.zoomIn))
        let point = input.pose.screen(CGPoint(x: 180, y: 510))
        XCTAssertTrue(l.tray.contains(point))
        XCTAssertFalse(l.quickTools.contains(point) || l.history.contains(point))
        var kit = BrushKit()
        kit.insideLines = true
        let c = Contact(id: 1, point: point, time: 1)
        var options = ToolState()
        options.select(.brush, via: .options)
        let pose = input.pose
        input.begin(c, tools: options, kit: kit)
        XCTAssertNil(input.end(c))
        XCTAssertFalse(input.painting.document.canUndo)
        options.close()
        input.begin(c, tools: options, kit: kit)
        guard case .committed(let mark)? = input.end(c) else { return XCTFail("Closed tray blocked visible paper") }
        XCTAssertEqual(mark.points.first?.x ?? 0, 180, accuracy: 0.001)
        XCTAssertEqual(mark.points.first?.y ?? 0, 510, accuracy: 0.001)
        XCTAssertEqual(pose, input.pose)
        XCTAssertTrue(input.painting.document.canUndo)
    }

    func testFilledPhoneAndTabletProtectOnlyVisibleControls() throws {
        let phone = EditorLayout(
            size: CGSize(width: 390, height: 844), insets: .init(top: 47, bottom: 34))
        let tablet = EditorLayout(
            size: CGSize(width: 1194, height: 834), insets: .init(top: 24, left: 8, bottom: 20, right: 12))
        for l in [phone, tablet] {
            let input = try canvas(l)
            input.display(input.target(.fill))
            XCTAssertTrue(input.needsFit)
            let controls = [l.back, l.modes, l.framing, l.hide, l.quickTools, l.history]
            for (i, r) in controls.enumerated() {
                let c = Contact(id: i, point: r.center, time: 1)
                input.begin(c, tools: ToolState(), kit: kit)
                XCTAssertFalse(input.hasContacts)
                XCTAssertNil(input.end(c))
            }
            XCTAssertFalse(input.painting.document.canUndo)
            // A tablet can put a menu beside the page and the tools below it.
            // Ink must start both above the dock and in the closed menu's space.
            let menu = l.panel(for: .adjust).center
            XCTAssertTrue(l.tray.contains(menu))
            XCTAssertFalse(l.fitBounds.contains(menu))
            let gap = CGPoint(x: l.quickTools.midX, y: l.quickTools.minY - 28)
            var exposed = [menu, gap]
            if l.spacious {
                exposed.append(CGPoint(x: (l.quickTools.maxX + l.history.minX) / 2, y: l.history.midY))
                exposed.append(CGPoint(x: (l.framing.maxX + l.hide.minX) / 2, y: l.header.midY))
            }
            for (index, point) in exposed.enumerated() {
                let c = Contact(id: 7 + index, point: point, time: 2 + Double(index) / 4, pencil: true, force: 0.7)
                input.begin(c, tools: ToolState(), kit: kit)
                guard case .committed(let mark)? = input.end(c) else {
                    return XCTFail("Cannot ink on exposed paper")
                }
                let mapped = l.filled.paper(point)
                XCTAssertEqual(mark.points[0].x, Float(mapped.x), accuracy: 0.001)
                XCTAssertEqual(mark.points[0].y, Float(mapped.y), accuracy: 0.001)
            }
            var focus = ToolState()
            focus.hide()
            XCTAssertTrue(l.acceptsContact(at: l.quickTools.center, tools: focus))
            XCTAssertFalse(l.acceptsContact(at: l.showTools.center, tools: focus))
            let second = Contact(id: 11, point: l.quickTools.center, time: 4)
            input.begin(second, tools: focus, kit: kit)
            guard case .committed? = input.end(second) else { return XCTFail("Hidden controls blocked the stroke") }
            focus.show()
            XCTAssertFalse(l.acceptsContact(at: l.quickTools.center, tools: focus))
            XCTAssertEqual(input.pose, l.filled)
            input.display(input.target(.fit))
            XCTAssertEqual(input.pose, l.fitted)
            XCTAssertFalse(input.needsFit)
        }
    }

    func testFillSurvivesRotationResizingAndFitRestoresThePage() throws {
        let l = EditorLayout(size: CGSize(width: 390, height: 844), insets: .init(top: 47, bottom: 34))
        let phoneLandscape = EditorLayout(
            size: CGSize(width: 844, height: 390), insets: .init(left: 47, bottom: 21, right: 47))
        let input = try canvas(l)
        input.display(input.target(.fill))
        for next in [phoneLandscape, l, pad, layout(320, 1024, true), layout(1366, 1024), l] {
            input.resize(next)
            XCTAssertEqual(input.pose, next.filled)
            XCTAssertTrue(input.needsFit)
        }
        input.display(input.target(.fit))
        input.resize(phoneLandscape)
        XCTAssertEqual(input.pose, phoneLandscape.fitted)
        XCTAssertFalse(input.needsFit)
        XCTAssertFalse(input.painting.document.canUndo)
    }

    func testLiftSetIsOrderIndependentAndRegripNeverDraws() throws {
        for reverse in [false, true] {
            let engine = try input()
            let start = engine.pose
            let a = contact(1, 100, 180, 0), b = contact(2, 220, 180, 0.02)
            engine.begin(a, tools: tools, kit: kit)
            engine.begin(b, tools: tools, kit: kit)
            let endA = contact(1, 130, 180, 0.05), endB = contact(2, 250, 180, 0.05)
            XCTAssertNil(engine.end(reverse ? [endA, endB] : [endB, endA]))
            equal(engine.pose.center, CGPoint(x: start.center.x + 30, y: start.center.y))
            XCTAssertEqual(engine.pose.angle, start.angle, accuracy: 0.0001)
            XCTAssertEqual(engine.pose.scale, start.scale, accuracy: 0.0001)
            XCTAssertFalse(engine.painting.document.canUndo)
        }
        let engine = try input()
        var hidden = tools
        hidden.hide()
        let a = contact(1, 90, 180, 0), b = contact(2, 220, 180, 0.02)
        let c = contact(3, 200, 180, 0.06), d = contact(4, 80, 250, 0.08)
        let original = engine.pose
        engine.begin(a, tools: hidden, kit: kit)
        engine.begin(b, tools: hidden, kit: kit)
        XCTAssertNil(engine.end(b))
        engine.move(contact(1, 170, 180, 0.05))
        XCTAssertEqual(engine.pose.center.x, original.center.x + 80, accuracy: 0.0001)
        engine.begin(c, tools: hidden, kit: kit)
        engine.begin(d, tools: hidden, kit: kit)
        XCTAssertNil(engine.end(d))
        engine.move(contact(3, 230, 180, 0.13))
        XCTAssertEqual(engine.pose.scale, original.scale * 2, accuracy: 0.0001)
        XCTAssertNil(engine.end([contact(3, 230, 180, 0.2), contact(1, 170, 180, 0.2)]))
        XCTAssertFalse(engine.painting.document.canUndo)
    }

    func testMovingPencilLiftRetainsLastFilteredPressure() throws {
        let engine = try input()
        engine.begin(contact(1, 150, 180, 1, pencil: true, force: 0.1), tools: tools, kit: kit)
        engine.move(contact(1, 160, 180, 1.05, pencil: true, force: 1))
        let lift = contact(1, 170, 180, 1.08, pencil: true)
        guard case .committed(let stroke)? = engine.end(lift) else { return XCTFail() }
        XCTAssertEqual(stroke.points.map(\.pressure), [0.10, 0.60, 0.60])
    }

    func testHiddenMoveNeverConvertsToInk() throws {
        let engine = try input()
        var state = tools
        state.select(.move)
        for i in 0...2 {
            if i == 1 { state.hide() } else { state.show() }
            let start = contact(1, 160, 220, 1)
            engine.begin(start, tools: state, kit: kit)
            XCTAssertNil(engine.end(start))
            let pose = engine.pose
            engine.begin(start, tools: state, kit: kit)
            XCTAssertNil(engine.end(contact(1, 176, 220, 1.1)))
            XCTAssertEqual(engine.pose.center.x, pose.center.x + 16, accuracy: 0.0001)
            XCTAssertFalse(engine.painting.document.canUndo)
        }
    }
}
