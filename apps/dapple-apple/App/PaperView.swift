import MetalKit
import QuartzCore
import SwiftUI
import UIKit
import os

struct DrawingCanvas: UIViewRepresentable {
    let studio: Studio
    let layout: EditorLayout
    let dark: Bool
    let reduceMotion: Bool

    func makeUIView(context: Context) -> PaperView {
        PaperView(studio: studio, layout: layout, dark: dark)
    }

    func updateUIView(_ view: PaperView, context: Context) {
        view.configure(layout: layout, dark: dark, reduceMotion: reduceMotion)
    }

    static func dismantleUIView(_ uiView: PaperView, coordinator: ()) {
        uiView.cancelContact()
    }
}

/// UIKit owns touch lifetimes, screen-to-paper transforms and redraws. SwiftUI
/// receives a committed change or a visibility change, never per-sample arrays.
@MainActor
final class PaperView: UIView {
    private let studio: Studio
    private(set) var input: CanvasInput
    private(set) var dark: Bool
    private var reduceMotion = false
    private var metal: MTKView?
    private var presenter: MetalPresenter?
    private var fallbackImage: UIImage?
    private var fallbackStarter: Bool?
    private var holdTimer: Timer?
    private var motion: CADisplayLink?
    private var firstPendingTouch: TimeInterval?
    private var trajectory: (from: PaperPose, to: PaperPose, start: CFTimeInterval)?

    init(studio: Studio, layout: EditorLayout, dark: Bool) {
        self.studio = studio
        self.dark = dark
        input = CanvasInput(painting: studio.painting, layout: layout)
        super.init(frame: layout.frame)
        isOpaque = true
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityIdentifier = "paper"
        accessibilityLabel = "Bakery Nap, drawing canvas"
        accessibilityHint = "Draw directly. Use two fingers to move, zoom or turn the paper."
        accessibilityTraits = [.allowsDirectInteraction]
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: "Show tools", target: self, selector: #selector(reveal)),
            UIAccessibilityCustomAction(name: "Show brush options", target: self, selector: #selector(brushes)),
            UIAccessibilityCustomAction(name: "Fit paper", target: self, selector: #selector(fit)),
        ]
        studio.canvas = self
        if let gpu = studio.gpu {
            let display = MTKView(frame: bounds, device: gpu.device)
            let renderer = MetalPresenter(gpu: gpu)
            renderer.host = self
            display.isPaused = true
            display.enableSetNeedsDisplay = true
            display.autoResizeDrawable = true
            display.framebufferOnly = true
            display.isUserInteractionEnabled = false
            display.isAccessibilityElement = false
            display.colorPixelFormat = .bgra8Unorm
            display.clearColor = MTLClearColorMake(1, 1, 1, 1)
            display.delegate = renderer
            display.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            addSubview(display)
            metal = display
            presenter = renderer
            input.painting.surface.invalidateAll()
        }
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window else {
            cancelContact()
            return
        }
        metal?.preferredFramesPerSecond = window.screen.maximumFramesPerSecond
        render()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        metal?.frame = bounds
        render()
    }

    func configure(layout: EditorLayout, dark: Bool, reduceMotion: Bool) {
        self.reduceMotion = reduceMotion
        // Tool selection, opacity and palette state belong to the chrome.
        // They should not consume a drawable or restart a gesture.
        guard input.layout != layout || dark != self.dark || (reduceMotion && trajectory != nil) else { return }
        if reduceMotion, let trajectory {
            stopMotion()
            input.display(trajectory.to)
            DispatchQueue.main.async { [weak self] in self?.refreshFit() }
        }
        if input.layout != layout {
            cancelContact()
            input.resize(layout)
            DispatchQueue.main.async { [weak self] in self?.refreshFit() }
        }
        if self.dark != dark { self.dark = dark }
        render()
    }

    func replacePainting(_ painting: Painting) {
        let lastPose = input.pose
        cancelContact()
        input = CanvasInput(painting: painting, layout: input.layout)
        input.display(lastPose)
        fallbackImage = nil
        painting.surface.invalidateAll()
        render()
    }

    func useSoftwareDisplay() {
        guard let metal else { return }
        metal.delegate = nil
        metal.removeFromSuperview()
        self.metal = nil
        presenter = nil
        firstPendingTouch = nil
        studio.disableGPU()
        setNeedsDisplay()
    }

    func render() {
        if let metal { metal.setNeedsDisplay() } else { setNeedsDisplay() }
    }

    override func draw(_ rect: CGRect) {
        guard metal == nil, let context = UIGraphicsGetCurrentContext() else { return }
        let page = input.painting
        if fallbackImage == nil || fallbackStarter != page.document.starter || !page.surface.dirtyRegions().isEmpty
        {
            if let image = try? ArtResources.cover(page, printLayer: studio.printLayer) {
                fallbackImage = UIImage(cgImage: image)
                fallbackStarter = page.document.starter
                page.surface.markClean()
            }
        }
        (dark ? UIColor(white: 0.067, alpha: 1) : .white).setFill()
        context.fill(bounds)
        let pose = input.pose
        context.saveGState()
        context.translateBy(x: pose.center.x, y: pose.center.y)
        context.rotate(by: pose.angle)
        context.scaleBy(x: pose.scale, y: pose.scale)
        context.translateBy(x: -BakeryNap.paper.midX, y: -BakeryNap.paper.midY)
        let paper = UIBezierPath(roundedRect: BakeryNap.paper, cornerRadius: 5)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: 5), blur: 12, color: UIColor.black.withAlphaComponent(0.18).cgColor)
        UIColor.white.setFill()
        paper.fill()
        context.restoreGState()
        paper.addClip()
        fallbackImage?.draw(in: BakeryNap.paper)
        context.restoreGState()
    }

    @objc private func reveal() -> Bool {
        studio.showTools()
        return true
    }

    @objc private func brushes() -> Bool {
        studio.showTools()
        studio.select(.brush, via: .options)
        return true
    }

    @objc private func fit() -> Bool {
        studio.paper(.fit)
        return true
    }

    private func stopMotion() {
        motion?.invalidate()
        motion = nil
        trajectory = nil
    }

    func cancelContact() {
        stopMotion()
        firstPendingTouch = nil
        holdTimer?.invalidate()
        holdTimer = nil
        input.cancel()
        render()
    }

    func perform(_ command: PaperCommand) {
        cancelContact()
        let next = input.target(command)
        guard !reduceMotion, window != nil, next.differs(from: input.pose) else {
            input.display(next)
            refreshFit()
            render()
            return
        }
        trajectory = (input.pose, next, CACurrentMediaTime())
        let link = CADisplayLink(target: self, selector: #selector(advance(_:)))
        let hz = Float(window?.screen.maximumFramesPerSecond ?? 60)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, hz), maximum: hz, preferred: hz)
        link.add(to: .main, forMode: .common)
        motion = link
    }

    @objc private func advance(_ link: CADisplayLink) {
        guard let path = trajectory else { stopMotion(); return }
        let t = min(1, max(0, (link.targetTimestamp - path.start) / 0.16))
        let progress = 1 - pow(1 - t, 3)
        input.display(t >= 1 ? path.to : path.from.interpolated(to: path.to, progress: CGFloat(progress)))
        if t >= 1 { stopMotion() }
        refreshFit()
        render()
    }

    private func refreshFit() {
        let visible = input.needsFit
        if studio.needsFit != visible { studio.needsFit = visible }
    }

    private func contact(_ touch: UITouch, id: Int) -> Contact {
        let pencil = touch.type == .pencil
        let hasForce = pencil || traitCollection.forceTouchCapability == .available
        let maximum = touch.maximumPossibleForce
        let pressure: Float? = hasForce && maximum > 0 && touch.force > 0 ? Float(touch.force / maximum) : nil
        return Contact(
            id: id, point: touch.preciseLocation(in: self), time: touch.timestamp,
            pencil: pencil, force: pressure, diameter: pencil ? nil : Float(touch.majorRadius * 2))
    }

    private func key(_ touch: UITouch) -> Int { Int(bitPattern: ObjectIdentifier(touch)) }

    /// Consume only on a successful submission. A busy upload ring can merge
    /// several contacts into one drawable, so retain the oldest pending time.
    func submittedTouchTime() -> TimeInterval? {
        defer { firstPendingTouch = nil }
        return firstPendingTouch
    }

    private func updateHoldTimer() {
        if input.needsHoldSampling {
            if holdTimer == nil {
                let timer = Timer(
                    timeInterval: 0.06, target: self, selector: #selector(sampleHold), userInfo: nil, repeats: true)
                RunLoop.main.add(timer, forMode: .common)
                holdTimer = timer
            }
        } else {
            holdTimer?.invalidate()
            holdTimer = nil
        }
    }

    @objc private func sampleHold() {
        if !input.hold(at: CACurrentMediaTime()) {
            holdTimer?.invalidate()
            holdTimer = nil
        }
        render()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard studio.acceptsDrawing else { return }
        stopMotion()
        os_signpost(.event, log: InkTrace.log, name: "Contact began")
        for touch in touches where touch.type == .direct || touch.type == .pencil {
            input.begin(contact(touch, id: key(touch)), tools: studio.tools, kit: studio.kit)
            if input.drawing, input.tracks(key(touch)), metal != nil {
                firstPendingTouch = firstPendingTouch ?? touch.timestamp
            } else if !input.drawing {
                firstPendingTouch = nil
            }
        }
        updateHoldTimer()
        render()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard input.hasContacts else { return }
        os_signpost(.event, log: InkTrace.log, name: "Contact samples")
        for touch in touches {
            let id = key(touch)
            guard input.tracks(id) else { continue }
            // Coalesced UITouches have separate identities. Always associate
            // them with the original contact, and never persist predictions.
            if let samples = event?.coalescedTouches(for: touch), !samples.isEmpty {
                if input.drawing, metal != nil { firstPendingTouch = firstPendingTouch ?? samples.first?.timestamp }
                for sample in samples { input.move(contact(sample, id: id)) }
            } else {
                if input.drawing, metal != nil { firstPendingTouch = firstPendingTouch ?? touch.timestamp }
                input.move(contact(touch, id: id))
            }
        }
        updateHoldTimer()
        if !input.drawing { refreshFit() }
        render()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            switch input.end(contact(touch, id: key(touch))) {
            case .committed(let stroke): studio.committed(stroke)
            case .revealTools: studio.showTools()
            case nil: break
            }
        }
        updateHoldTimer()
        refreshFit()
        render()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        // UIKit may cancel an ignored palm independently of the Pencil.
        guard touches.contains(where: { input.tracks(key($0)) }) else { return }
        cancelContact()
        refreshFit()
    }
}
