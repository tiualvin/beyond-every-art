import Foundation

/// Bounds of the visible illustration, in the presenting window at tap time.
/// A thumbnail is cropped to the print, whereas the editor includes its paper.
struct PrintLocation: Equatable, Sendable {
    let bounds: CGRect
    let window: CGSize

    func usable(in viewport: CGSize) -> Bool {
        guard window.width.isFinite, window.height.isFinite,
            abs(window.width - viewport.width) < 1, abs(window.height - viewport.height) < 1,
            bounds.origin.x.isFinite, bounds.origin.y.isFinite,
            bounds.size.width.isFinite, bounds.size.height.isFinite,
            bounds.size.width >= 1, bounds.size.height >= 1,
            bounds.width <= viewport.width * 2, bounds.height <= viewport.height * 2
        else { return false }
        let visible = bounds.intersection(CGRect(origin: .zero, size: viewport))
        return !visible.isNull && visible.width > 1 && visible.height > 1
    }
}

/// The travelling image and the live editor finish at precisely the same
/// scale and center. Neither the canvas nor the user's pose is animated.
struct PageOpening {
    let start: PaperPose
    let end: PaperPose
    let fromTile: Bool

    init(page: Artwork, source: PrintLocation?, layout: EditorLayout) {
        end = layout.fitted
        if let source, source.usable(in: layout.frame.size), layout.usable {
            let print = page.illustration
            let scale = min(source.bounds.width / print.width, source.bounds.height / print.height)
            start = PaperPose(center: source.bounds.center, scale: scale, angle: 0, sheet: page.paper)
            fromTile = true
        } else {
            // A closed viewer, a newly rotated window or an offscreen source
            // has no honest tile origin. Keep the lift local to the final Fit.
            start = PaperPose(center: end.center, scale: end.scale * 0.92, angle: 0, sheet: page.paper)
            fromTile = false
        }
    }
}
