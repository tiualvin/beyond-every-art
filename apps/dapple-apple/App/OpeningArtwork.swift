import SwiftUI
import UIKit

/// A geometry preference cannot cross a UIHostingController. Keep a weak
/// reference to the exact print in the tapped button and read its window
/// coordinates once, on activation. Scrolling publishes no geometry changes.
@MainActor final class PrintAnchor {
    fileprivate weak var marker: PrintMarkerView?

    func snapshot(for page: Artwork) -> OpeningPrint? {
        guard let marker, marker.page == page, let window = marker.window, let image = marker.image
        else { return nil }
        let source = PrintLocation(bounds: marker.convert(marker.bounds, to: window), window: window.bounds.size)
        guard source.usable(in: window.bounds.size) else { return nil }
        return OpeningPrint(page: page, image: image, source: source)
    }
}

fileprivate final class PrintMarkerView: UIView {
    var page: Artwork?
    var image: CGImage?
}

private struct PrintMarker: UIViewRepresentable {
    let anchor: PrintAnchor
    let page: Artwork
    let image: CGImage

    func makeUIView(context: Context) -> PrintMarkerView {
        let view = PrintMarkerView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PrintMarkerView, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height, width.isFinite, height.isFinite
        else { return nil }
        return CGSize(width: width, height: height)
    }

    func updateUIView(_ view: PrintMarkerView, context: Context) {
        view.page = page
        view.image = image
        anchor.marker = view
    }
}

private struct PrintAnchorKey: EnvironmentKey {
    static let defaultValue: PrintAnchor? = nil
}

extension EnvironmentValues {
    var printAnchor: PrintAnchor? {
        get { self[PrintAnchorKey.self] }
        set { self[PrintAnchorKey.self] = newValue }
    }
}

extension View {
    @ViewBuilder func locatePrint(_ page: Artwork, image: CGImage, at anchor: PrintAnchor?) -> some View {
        if let anchor {
            background { PrintMarker(anchor: anchor, page: page, image: image).allowsHitTesting(false) }
        } else {
            self
        }
    }
}

struct DrawingLink<Content: View>: View {
    let shelf: Bookshelf
    let page: Artwork?
    let origin: String?
    @ViewBuilder let content: () -> Content
    @State private var anchor = PrintAnchor()

    var body: some View {
        Button {
            if let page { shelf.open(page, from: origin, preview: anchor.snapshot(for: page)) }
        } label: {
            content().environment(\.printAnchor, anchor)
        }
    }
}

/// Resolve exactly the same edge-to-edge window and safe insets for the
/// opening print and the canvas. The paper does not jump when tools arrive.
struct EditorGeometry<Content: View>: View {
    let page: Artwork
    @ViewBuilder let content: (EditorLayout) -> Content
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { safe in
            let edges = safe.safeAreaInsets
            let insets = EditorLayout.Insets(
                top: edges.top, left: direction == .leftToRight ? edges.leading : edges.trailing,
                bottom: edges.bottom, right: direction == .leftToRight ? edges.trailing : edges.leading)
            GeometryReader { window in
                content(
                    EditorLayout(
                        size: window.size, insets: insets, largeText: type >= .xxLarge, paper: page.paper))
            }
            .ignoresSafeArea(.container, edges: .all)
        }
        // A keyboard dismissing over Search must not move the destination.
        .ignoresSafeArea(.keyboard)
    }
}

/// Only the light thumbnail moves. The real document loads in parallel and
/// the Metal or software canvas renders at final scale behind this layer.
struct OpeningArtwork: View {
    let preview: OpeningPrint
    let shelf: Bookshelf
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dappleTheme) private var theme
    @State private var expanded = false
    @State private var landed = false

    var body: some View {
        EditorGeometry(page: preview.page) { layout in
            let lift = PageOpening(page: preview.page, source: preview.source, layout: layout)
            let pose = expanded ? lift.end : lift.start
            ZStack(alignment: .topLeading) {
                (theme.deskColor.map { Color(rgb: $0) } ?? Color.desk(scheme))
                    .frame(width: layout.frame.width, height: layout.frame.height)
                    .opacity(expanded ? 1 : 0)
                    .animation(.smooth(duration: lift.fromTile ? 0.24 : 0.16), value: expanded)
                paper
                    .scaleEffect(pose.scale)
                    .position(pose.center)
            }
            .frame(width: layout.frame.width, height: layout.frame.height)
            .onAppear { expand(fromTile: lift.fromTile) }
            .onChange(of: layout.frame.size) { _, _ in
                // A resize invalidates the captured window coordinates.
                expanded = true
                landed = true
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: landed && shelf.studio?.firstFrameReady == true, initial: true) { _, ready in
            if ready { finish() }
        }
        .task(id: landed && shelf.studio != nil) {
            // The compositor may suspend a fully occluded layer. Never leave
            // a ready editor trapped behind the print in that case.
            guard landed, shelf.studio != nil else { return }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            finish()
        }
    }

    private var paper: some View {
        let sheet = preview.page.paper
        let printArea = preview.source == nil ? sheet : preview.page.illustration
        return ZStack {
            // Match the pigment kernel. Grow the margin with the page so
            // other cards never show through a partially transparent rim.
            Color(rgb: 0xFDF9F0)
            Image(decorative: preview.image, scale: 1)
                .resizable().interpolation(.high)
                .frame(width: printArea.width, height: printArea.height)
        }
        .frame(
            width: expanded ? sheet.width : printArea.width,
            height: expanded ? sheet.height : printArea.height
        )
        .clipShape(RoundedRectangle(cornerRadius: Artwork.corner, style: .continuous))
        .frame(width: sheet.width, height: sheet.height)
        .shadow(color: .black.opacity(expanded ? 0.16 : 0), radius: 10, y: 4)
    }

    private func expand(fromTile: Bool) {
        guard !expanded else { return }
        let motion = fromTile ? Animation.spring(duration: 0.36, bounce: 0.16) : .smooth(duration: 0.2)
        withAnimation(motion, completionCriteria: .logicallyComplete) {
            expanded = true
        } completion: {
            landed = true
        }
    }

    private func finish() {
        withAnimation(.smooth(duration: 0.16)) { shelf.finishOpening(preview.id) }
    }
}
