import Foundation

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
}

/// The canvas always occupies the window. The safe area positions controls.
/// Only Fit reserves an open tray. Nothing clips the renderer to that rectangle.
struct EditorLayout: Equatable {
    struct Insets: Equatable {
        var top: CGFloat = 0
        var left: CGFloat = 0
        var bottom: CGFloat = 0
        var right: CGFloat = 0
    }

    let paper: CGRect
    let frame: CGRect
    let safeArea: CGRect
    let spacious: Bool
    let side: Bool
    let largeText: Bool
    let fitBounds: CGRect
    let header: CGRect
    let tray: CGRect
    let quickTools: CGRect
    let history: CGRect
    let showTools: CGRect

    init(
        size: CGSize, insets: Insets = Insets(), largeText: Bool = false,
        paper: CGRect = Artwork.bakeryNap.paper
    ) {
        self.paper = paper
        frame = CGRect(origin: .zero, size: size)
        let left = max(0, insets.left), topInset = max(0, insets.top)
        let width = max(0, size.width - left - max(0, insets.right))
        let height = max(0, size.height - topInset - max(0, insets.bottom))
        safeArea = CGRect(x: left, y: topInset, width: width, height: height)
        let wide = width >= 900
        // Size the rows from the window, including when an iPad is resized.
        // Only a short landscape window needs both rows in a side column.
        spacious = width >= 540 && height >= 480
        let compactSide = !spacious && width > height && width >= 480
        self.largeText = largeText
        let outside: CGFloat = wide ? 20 : (width >= 360 ? 12 : 8)
        let top: CGFloat = spacious || wide ? 16 : 4
        let bottom: CGFloat = spacious || wide || height > 900 ? 20 : 6
        let buttonHeight: CGFloat = spacious || width >= 700 ? 64 : 56
        let gap: CGFloat = spacious ? 28 : (width >= 360 ? 12 : 8)
        let availableWidth = max(0, width - 2 * outside)
        let column: CGFloat
        if spacious {
            // Give all six actions equal widths and limit the reach on large iPads.
            let cell = min(100, max(80, floor(width / 12)))
            column = 6 * cell + gap
        } else {
            column = compactSide ? min(max(304, floor(width * 0.36)), 456) : min(availableWidth, 476)
        }
        let anchorX = compactSide ? safeArea.maxX - outside - column : safeArea.midX - column / 2
        let headerWidth = spacious || compactSide ? column : min(availableWidth, 760)
        header = CGRect(
            x: compactSide ? anchorX : safeArea.midX - headerWidth / 2,
            y: topInset + top, width: headerWidth, height: 48)
        let rowY = safeArea.maxY - bottom - buttonHeight
        let rowWidth = max(0, column - gap)
        let historyWidth = spacious ? rowWidth / 3 : min(144, max(88, floor(rowWidth / 3)))
        let needsStack = rowWidth - historyWidth < 176
        let quickWidth = needsStack ? column : rowWidth - historyWidth
        quickTools = CGRect(x: anchorX, y: rowY, width: quickWidth, height: buttonHeight)
        history = CGRect(
            x: anchorX + column - historyWidth,
            y: needsStack ? rowY - buttonHeight - 4 : rowY,
            width: historyWidth, height: buttonHeight)
        showTools = CGRect(
            x: safeArea.maxX - outside - buttonHeight, y: rowY,
            width: buttonHeight, height: buttonHeight)
        let preferred: CGFloat
        if spacious {
            preferred = largeText ? 230 : 196
        } else if largeText {
            preferred = compactSide ? 280 : (height > 680 ? 230 : 188)
        } else if compactSide {
            preferred = wide ? 210 : buttonHeight + 104
        } else {
            preferred = height > 880 ? 196 : (height > 630 ? 172 : 154)
        }
        let trayHeight = min(
            preferred + (needsStack ? buttonHeight + 4 : 0),
            max(buttonHeight, safeArea.maxY - bottom - header.maxY - 6))
        let trayY = safeArea.maxY - bottom - trayHeight
        let below = CGRect(x: anchorX, y: trayY, width: column, height: trayHeight)
        let centralHeight = max(1, trayY - header.maxY)
        let aspect = paper.width / paper.height
        // A tall page can use the height down to the dock if its margin
        // can accommodate a menu. Never move the page when the menu opens.
        let minimumShelf: CGFloat = 304
        let roomBesidePage = (width - centralHeight * aspect) / 2 - outside
        if spacious && wide && width > height && aspect < 1 && roomBesidePage >= minimumShelf {
            side = true
            let fullHeight = rowY - header.maxY
            let margin = floor((width - fullHeight * aspect) / 2) - outside
            let shelf = min(420, max(minimumShelf, margin))
            tray = CGRect(x: safeArea.maxX - outside - shelf, y: trayY, width: shelf, height: trayHeight)
            fitBounds = CGRect(
                x: left + outside + shelf, y: header.maxY,
                width: width - 2 * (outside + shelf), height: fullHeight)
        } else if compactSide {
            side = true
            tray = below
            fitBounds = CGRect(x: left, y: topInset, width: max(1, anchorX - left - 6), height: height)
        } else {
            side = false
            tray = below
            fitBounds = CGRect(x: left, y: header.maxY, width: width, height: centralHeight)
        }
    }

    var controlsHeight: CGFloat { tray.maxY - min(history.minY, quickTools.minY) }
    private var panelGap: CGFloat { spacious || (side && safeArea.width >= 900) ? 12 : 8 }
    private var panelBottom: CGFloat { min(history.minY, quickTools.minY) - panelGap }
    var contentHeight: CGFloat { max(0, tray.height - controlsHeight - panelGap) }

    // Only a shelf beside the page can grow vertically. Other windows and
    // wide drawings keep the five samples in a strip above the tools.
    static let brushListHeight: CGFloat = 5 * 60 + 24
    var showsBrushList: Bool {
        side && safeArea.width >= 900 && !largeText
            && panelBottom - header.maxY >= Self.brushListHeight + 12
    }

    // Give the chevron a whole tool slot without taking space from the
    // palette menu on a phone. Use the entire height as its touch region.
    var collapseWidth: CGFloat { min(80, max(48, quickTools.width / 4)) }

    /// Use these actual panel bounds for both SwiftUI and input rejection.
    /// The larger fit reservation never changes when a menu opens or closes.
    func panel(for choice: Tray) -> CGRect {
        let height: CGFloat
        switch choice {
        case .brushes where showsBrushList: height = Self.brushListHeight
        case .brushes where spacious && !largeText: height = min(96, contentHeight)
        case .brushes, .move: height = largeText ? contentHeight : min(76, contentHeight)
        case .adjust, .color: height = contentHeight
        }
        return CGRect(x: tray.minX, y: panelBottom - height, width: tray.width, height: height)
    }

    /// Open and Fit share an upright page. Locking restricts gestures only.
    var fitted: PaperPose {
        let pad: CGFloat = min(fitBounds.width, fitBounds.height) >= 500 ? 20 : 8
        let scale = min(
            4, max(1, fitBounds.width - 2 * pad) / paper.width,
            max(1, fitBounds.height - 2 * pad) / paper.height)
        return PaperPose(center: fitBounds.center, scale: scale, angle: 0, sheet: paper)
    }

    var minimumScale: CGFloat { min(0.4, fitted.scale) }
    var usable: Bool { fitBounds.width > 1 && fitBounds.height > 1 && safeArea.width > 1 && safeArea.height > 1 }

    var back: CGRect { CGRect(x: header.minX, y: header.minY, width: 48, height: 48) }
    var hide: CGRect { CGRect(x: header.maxX - 48, y: header.minY, width: 48, height: 48) }
    private var modeWidth: CGFloat { spacious ? 128 : 98 }
    private var framingWidth: CGFloat {
        largeText || header.width < 288 ? 48 : (spacious ? 82 : 70)
    }
    private var headerGap: CGFloat {
        (header.width - back.width - modeWidth - framingWidth - hide.width) / 3
    }
    var framing: CGRect {
        let gap = spacious ? headerGap : 6
        return CGRect(x: hide.minX - gap - framingWidth, y: header.minY, width: framingWidth, height: 48)
    }
    var modes: CGRect {
        let x = spacious ? back.maxX + headerGap : (back.maxX + framing.minX - modeWidth) / 2
        return CGRect(x: x, y: header.minY, width: modeWidth, height: 48)
    }

    /// Protect even disabled buttons from passing through to UIKit. The empty
    /// space beside and between controls is still canvas, including the area
    /// occupied by a closed tray. A stroke already underway can cross an edge.
    func acceptsContact(at point: CGPoint, tools: ToolState) -> Bool {
        guard frame.contains(point) else { return false }
        if tools.hidden { return !showTools.contains(point) }
        if let choice = tools.tray, panel(for: choice).contains(point) { return false }
        if quickTools.contains(point) || history.contains(point) { return false }
        guard header.contains(point) else { return true }
        return !back.contains(point) && !modes.contains(point) && !framing.contains(point) && !hide.contains(point)
    }

    /// Aspect-fill, never stretch. The extra point hides the antialiased paper
    /// boundary. On matching aspect ratios, cover the rounded corners too.
    var filled: PaperPose {
        let w = frame.width + 2, h = frame.height + 2
        let edges = max(w / paper.width, h / paper.height)
        let corners = min(w / (paper.width - 2 * Artwork.corner), h / (paper.height - 2 * Artwork.corner))
        return PaperPose(center: frame.center, scale: max(edges, corners), angle: 0, sheet: paper)
    }
}

struct PaperPose: Equatable {
    var center: CGPoint
    var scale: CGFloat
    var angle: CGFloat
    var sheet: CGRect = Artwork.bakeryNap.paper

    func screen(_ p: CGPoint) -> CGPoint {
        let d = CGPoint(x: p.x - sheet.midX, y: p.y - sheet.midY)
        let c = cos(angle), s = sin(angle)
        return CGPoint(
            x: center.x + scale * (d.x * c - d.y * s),
            y: center.y + scale * (d.x * s + d.y * c))
    }

    func paper(_ p: CGPoint) -> CGPoint {
        let dx = (p.x - center.x) / scale, dy = (p.y - center.y) / scale
        let c = cos(angle), s = sin(angle)
        return CGPoint(
            x: sheet.midX + dx * c + dy * s,
            y: sheet.midY - dx * s + dy * c)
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
        result.scale = min(max(4, scale), max(min(scale, minimum), scale * factor))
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

    /// On rotation retain the paper point at the Fit center, and its
    /// magnification relative to Fit. A fitted sheet remains fitted.
    func resized(from old: EditorLayout, to new: EditorLayout) -> PaperPose {
        guard new.usable else { return self }
        guard old.usable, differs(from: old.fitted) else { return new.fitted }
        if !differs(from: old.filled) { return new.filled }
        return transformed(
            anchor: old.fitBounds.center, to: new.fitBounds.center,
            factor: new.fitted.scale / old.fitted.scale, turn: 0, minimum: new.minimumScale)
    }

    func interpolated(to other: PaperPose, progress t: CGFloat) -> PaperPose {
        let da = other.angle - angle
        return PaperPose(
            center: CGPoint(
                x: center.x + t * (other.center.x - center.x),
                y: center.y + t * (other.center.y - center.y)),
            scale: scale + (other.scale - scale) * t,
            angle: angle + atan2(sin(da), cos(da)) * t, sheet: sheet)
    }
}
