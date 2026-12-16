import Foundation

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

/// Coordinates are relative to the safe area presented by the root GeometryReader.
/// Reserve the largest tray once. No tray/selection/focus state is a layout input.
struct EditorLayout: Equatable {
    let frame: CGRect
    let side: Bool
    let largeText: Bool
    let workspace: CGRect
    let header: CGRect
    let tray: CGRect
    let quickTools: CGRect
    let history: CGRect
    let showTools: CGRect

    init(size: CGSize, largeText: Bool = false) {
        frame = CGRect(origin: .zero, size: size)
        let width = size.width, height = size.height
        let wide = width >= 900
        side = width > height && width >= 480
        self.largeText = largeText
        let outside: CGFloat = wide ? 20 : (width >= 360 ? 12 : 8)
        let top: CGFloat = wide ? 16 : 4
        let bottom: CGFloat = wide || height > 900 ? 20 : 6
        let buttonHeight: CGFloat = wide || width >= 700 ? 64 : 56
        let gap: CGFloat = width >= 360 ? 12 : 8
        let availableWidth = max(0, width - 2 * outside)
        let column = side ? min(max(304, floor(width * 0.36)), 456) : min(availableWidth, 476)
        let anchorX = side ? width - outside - column : (width - column) / 2
        let headerWidth = side ? column : min(availableWidth, 760)
        header = CGRect(
            x: side ? anchorX : (width - headerWidth) / 2,
            y: top, width: headerWidth, height: 48)
        let rowY = height - bottom - buttonHeight
        let rowWidth = max(0, column - gap)
        let historyWidth = min(144, max(88, floor(rowWidth / 3)))
        let needsStack = rowWidth - historyWidth < 176
        let quickWidth = needsStack ? column : rowWidth - historyWidth
        quickTools = CGRect(x: anchorX, y: rowY, width: quickWidth, height: buttonHeight)
        history = CGRect(
            x: anchorX + column - historyWidth,
            y: needsStack ? rowY - buttonHeight - 4 : rowY,
            width: historyWidth, height: buttonHeight)
        showTools = CGRect(
            x: width - outside - buttonHeight, y: rowY,
            width: buttonHeight, height: buttonHeight)
        let preferred: CGFloat
        if largeText {
            preferred = side ? 280 : (height > 680 ? 230 : 188)
        } else if side {
            preferred = wide ? 210 : 158
        } else {
            preferred = height > 880 ? 196 : (height > 630 ? 172 : 154)
        }
        let trayHeight = min(
            preferred + (needsStack ? buttonHeight + 4 : 0),
            max(buttonHeight, height - bottom - header.maxY - 6))
        tray = CGRect(x: anchorX, y: height - bottom - trayHeight, width: column, height: trayHeight)
        if side {
            workspace = CGRect(x: 0, y: 0, width: max(1, anchorX - 6), height: height)
        } else {
            workspace = CGRect(x: 0, y: header.maxY, width: width, height: max(1, tray.minY - header.maxY))
        }
    }

    var controlsHeight: CGFloat { tray.maxY - min(history.minY, quickTools.minY) }
    var contentHeight: CGFloat { max(0, tray.height - controlsHeight - 4) }
    var fitted: PaperPose { PaperPose.fit(in: workspace) }
    var minimumScale: CGFloat { min(0.4, fitted.scale) }
    var usable: Bool { workspace.width > 1 && workspace.height > 1 && frame.width > 1 && frame.height > 1 }
    func paintingBounds(hidden: Bool) -> CGRect { hidden ? frame : workspace }
}

struct PaperPose: Equatable {
    var center: CGPoint
    var scale: CGFloat
    var angle: CGFloat
    static let tilt: CGFloat = -.pi / 63

    static func fit(in rect: CGRect, angle: CGFloat = tilt) -> PaperPose {
        let c = abs(cos(angle)), s = abs(sin(angle))
        let page = BakeryNap.paper
        let w = page.width * c + page.height * s
        let h = page.height * c + page.width * s
        let pad: CGFloat = min(rect.width, rect.height) >= 500 ? 20 : 8
        let zoom = min(4, max(1, rect.width - 2 * pad) / w, max(1, rect.height - 2 * pad) / h)
        return PaperPose(center: rect.center, scale: zoom, angle: angle)
    }

    func screen(_ p: CGPoint) -> CGPoint {
        let d = CGPoint(x: p.x - BakeryNap.paper.midX, y: p.y - BakeryNap.paper.midY)
        let c = cos(angle), s = sin(angle)
        return CGPoint(
            x: center.x + scale * (d.x * c - d.y * s),
            y: center.y + scale * (d.x * s + d.y * c))
    }

    func paper(_ p: CGPoint) -> CGPoint {
        let dx = (p.x - center.x) / scale, dy = (p.y - center.y) / scale
        let c = cos(angle), s = sin(angle)
        return CGPoint(
            x: BakeryNap.paper.midX + dx * c + dy * s,
            y: BakeryNap.paper.midY - dx * s + dy * c)
    }

    func differs(from other: PaperPose) -> Bool {
        let delta = other.angle - angle
        return hypot(other.center.x - center.x, other.center.y - center.y) > 0.5
            || abs(other.scale - scale) > 0.001 || abs(atan2(sin(delta), cos(delta))) > 0.001
    }

    func transformed(
        anchor: CGPoint, to target: CGPoint, factor: CGFloat, turn: CGFloat,
        minimum: CGFloat = 0.4
    ) -> PaperPose {
        var result = self
        result.scale = min(4, max(min(scale, minimum), scale * factor))
        result.angle = angle + turn
        let point = result.screen(paper(anchor))
        result.center.x += target.x - point.x
        result.center.y += target.y - point.y
        return result
    }

    func pinch(startA: CGPoint, startB: CGPoint, nowA: CGPoint, nowB: CGPoint, minimum: CGFloat = 0.4) -> PaperPose
    {
        func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
        let x = startB.x - startA.x, y = startB.y - startA.y
        let u = nowB.x - nowA.x, v = nowB.y - nowA.y
        let before = hypot(x, y), after = hypot(u, v)
        let distinct = before > 0.01 && after > 0.01
        return transformed(
            anchor: midpoint(startA, startB), to: midpoint(nowA, nowB),
            factor: distinct ? after / before : 1,
            turn: distinct ? atan2(x * v - y * u, x * u + y * v) : 0, minimum: minimum)
    }

    /// On rotation retain the paper point at the workspace center, and its
    /// magnification relative to Fit. A fitted sheet remains fitted.
    func resized(from old: EditorLayout, to new: EditorLayout) -> PaperPose {
        guard new.usable else { return self }
        guard old.usable, differs(from: old.fitted) else { return new.fitted }
        return transformed(
            anchor: old.workspace.center, to: new.workspace.center,
            factor: new.fitted.scale / old.fitted.scale, turn: 0, minimum: new.minimumScale)
    }

    func interpolated(to other: PaperPose, progress t: CGFloat) -> PaperPose {
        let da = other.angle - angle
        return PaperPose(
            center: CGPoint(
                x: center.x + t * (other.center.x - center.x),
                y: center.y + t * (other.center.y - center.y)),
            scale: scale + (other.scale - scale) * t,
            angle: angle + atan2(sin(da), cos(da)) * t)
    }
}
