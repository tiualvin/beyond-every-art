import Foundation

enum Tool: String, CaseIterable { case brush = "Brush", move = "Move", erase = "Erase" }
enum Tray: Hashable {
    case brushes, adjust, move, color

    var collapseLabel: String {
        switch self {
        case .brushes: return "Collapse brushes"
        case .adjust: return "Collapse brush settings"
        case .move: return "Collapse paper controls"
        case .color: return "Collapse colors"
        }
    }

    /// Only the footer chevron owns this gesture. Drags on color, size,
    /// preview strips or the canvas must remain with their original control.
    static func isDownwardPull(_ translation: CGSize) -> Bool {
        translation.height >= 24 && translation.height > 1.4 * abs(translation.width)
    }
}
enum Activation { case tap, hold, options }
enum PaperCommand { case fit, fill, straighten, zoomIn, zoomOut, rotateLeft, rotateRight }

struct ToolState: Equatable {
    private(set) var selected: Tool = .brush
    private(set) var tray: Tray?
    private(set) var hidden = false
    private(set) var locked = false

    /// Returns true for the one interaction that should emit a light haptic.
    @discardableResult
    mutating func select(_ tool: Tool, via activation: Activation = .tap) -> Bool {
        guard !hidden, tray == nil, tool != .move || !locked else { return false }
        let show = selected == tool || activation != .tap
        selected = tool
        if show && tool != .erase { tray = tool == .brush ? .brushes : .move }
        return activation == .hold && tray != nil
    }

    mutating func colors() {
        if !hidden && (tray == nil || tray == .brushes) { tray = .color }
    }

    mutating func adjust() { if tray == .brushes { tray = .adjust } }
    mutating func brushes() {
        guard tray == .adjust || tray == .color else { return }
        selected = .brush
        tray = .brushes
    }
    mutating func close() {
        if tray == .color { selected = .brush }
        tray = nil
    }
    mutating func hide() { close(); hidden = true }
    mutating func show() { hidden = false }

    mutating func toggleLock() {
        locked.toggle()
        if locked && selected == .move { selected = .brush }
        close()
    }
}
