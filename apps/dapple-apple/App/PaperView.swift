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
    let tools: ToolState
    let needsFit: Bool

    func makeUIView(context: Context) -> PaperView {
        PaperView(studio: studio, layout: layout, dark: dark)
    }

    func updateUIView(_ view: PaperView, context: Context) {
        view.configure(layout: layout, dark: dark, reduceMotion: reduceMotion, tools: tools, needsFit: needsFit)
    }

    static func dismantleUIView(_ uiView: PaperView, coordinator: ()) {
        uiView.pauseDisplay()
    }
}

/// UIKit owns touch lifetimes, screen-to-paper transforms and redraws. SwiftUI
/// receives a committed change or a visibility change, never per-sample arrays.
@MainActor
final class PaperView: UIView {
    private let studio: Studio
    private(set) var input: CanvasInput
    private(set) var dark: Bool
    var deskColor: UInt32? { studio.kit.appearance.deskColor }
    private var reduceMotion = false
    private var metal: MTKView?
    private var presenter: MetalPresenter?
    private var fallbackImage: UIImage?
    private var fallbackPixels = Data()
    private var paused = false
    private var awaitingFirstFrame = true
    private var lastTools: ToolState?
    private var lastFit: Bool?
    var displayActive: Bool {
        !paused && window?.windowScene?.activationState == .foregroundActive
            && UIApplication.shared.applicationState == .active
    }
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
        accessibilityLabel = "\(studio.artwork.title), drawing canvas"
        accessibilityTraits = [.allowsDirectInteraction]
        studio.canvas = self
        attachMetal()
    }

    private func attachMetal() {
        if metal == nil, let gpu = studio.gpu {
            studio.softwareDisplay = false
            fallbackImage = nil
            fallbackPixels = Data()
            fallbackStarter = nil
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
        guard window != nil else {
            pauseDisplay()
            return
        }
        resumeDisplay()
    }

    func resumeDisplay() {
        paused = false
        attachMetal()
        metal?.preferredFramesPerSecond = window?.screen.maximumFramesPerSecond ?? 60
        input.painting.surface.invalidateAll()
        refreshFit()
        render()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        metal?.frame = bounds
        render()
    }

    // Keep hardware keyboard history while the SwiftUI buttons are absent.
    override var canBecomeFirstResponder: Bool { true }
    override var keyCommands: [UIKeyCommand]? {
        guard studio.tools.hidden else { return super.keyCommands }
        return [
            UIKeyCommand(input: "z", modifierFlags: .command, action: #selector(undoHidden)),
            UIKeyCommand(input: "z", modifierFlags: [.command, .shift], action: #selector(redoHidden)),
        ]
    }
    @objc private func undoHidden() { if studio.tools.hidden { studio.undo() } }
    @objc private func redoHidden() { if studio.tools.hidden { studio.redo() } }

    private func updateAccessibility(tools: ToolState, needsFit: Bool) {
        guard tools != lastTools || needsFit != lastFit else { return }
        if lastTools?.hidden != tools.hidden {
            if tools.hidden {
                becomeFirstResponder()
            } else if isFirstResponder {
                resignFirstResponder()
            }
        }
        lastTools = tools
        lastFit = needsFit
        let action: String
        switch tools.selected {
        case .brush: action = "Draw directly."
        case .erase: action = "Drag to erase."
        case .move: action = "Drag to move the paper."
        }
        let position = tools.locked ? "Paper position locked." : "Use two fingers to move, zoom or turn the paper."
        let revealHint = tools.hidden ? " Use the Show tools button to return." : ""
        accessibilityHint = "\(action) \(position)\(revealHint)"
        var actions: [UIAccessibilityCustomAction] = []
        if tools.hidden {
            actions.append(
                UIAccessibilityCustomAction(name: "Show tools", target: self, selector: #selector(reveal)))
        }
        actions.append(
            UIAccessibilityCustomAction(name: "Show brush options", target: self, selector: #selector(brushes)))
        if needsFit {
            actions.append(UIAccessibilityCustomAction(name: "Fit paper", target: self, selector: #selector(fit)))
        } else {
            actions.append(
                UIAccessibilityCustomAction(name: "Fill screen", target: self, selector: #selector(fill)))
        }
        accessibilityCustomActions = actions
    }

    func configure(layout: EditorLayout, dark: Bool, reduceMotion: Bool, tools: ToolState, needsFit: Bool) {
        self.reduceMotion = reduceMotion
        updateAccessibility(tools: tools, needsFit: needsFit)
        // Tool selection, opacity and palette state belong to the chrome.
        // They should not consume a drawable or restart a gesture.
        guard input.layout != layout || dark != self.dark || (reduceMotion && trajectory != nil)
        else { return }
        if reduceMotion, let trajectory {
            stopMotion()
            input.display(trajectory.to)
            DispatchQueue.main.async { [weak self] in self?.refreshFit() }
        }
        if input.layout != layout {
            finishMotion()
            cancelContact()
            input.resize(layout)
            DispatchQueue.main.async { [weak self] in self?.refreshFit() }
        }
        if self.dark != dark { self.dark = dark }
        render()
    }

    func replacePainting(_ painting: Painting) {
        finishMotion()
        let lastPose = input.pose
        cancelContact()
        input = CanvasInput(painting: painting, layout: input.layout)
        input.display(lastPose)
        fallbackImage = nil
        fallbackPixels = Data()
        painting.surface.invalidateAll()
        render()
    }

    func useSoftwareDisplay() {
        guard let metal else { return }
        metal.delegate = nil
        metal.removeFromSuperview()
        self.metal = nil
        presenter?.host = nil
        presenter = nil
        firstPendingTouch = nil
        // Retry the device on foreground or the next open. Only this view
        // falls back, and the first software frame always rebuilds in full.
        studio.softwareDisplay = true
        input.painting.surface.invalidateAll()
        setNeedsDisplay()
    }

    /// A successful GPU command or software draw is enough to begin the
    /// handoff. This is not a display timing or touch-latency measurement.
    func completedPaperFrame() {
        guard awaitingFirstFrame else { return }
        awaitingFirstFrame = false
        DispatchQueue.main.async { [weak studio] in studio?.firstFrameReady = true }
    }

    func render() {
        guard !paused else { return }
        if let metal { metal.setNeedsDisplay() } else { setNeedsDisplay() }
    }

    override func draw(_ rect: CGRect) {
        guard metal == nil, !paused, let context = UIGraphicsGetCurrentContext() else { return }
        let page = input.painting
        if fallbackImage == nil || fallbackStarter != page.document.starter || !page.surface.dirtyRegions().isEmpty
        {
            let rebuild = fallbackStarter != page.document.starter
            fallbackImage = nil
            page.surface.updateComposite(
                &fallbackPixels, with: studio.printLayer,
                starter: page.document.starter, rebuild: rebuild)
            if let image = ArtResources.image(
                fallbackPixels, width: page.surface.guide.width, height: page.surface.guide.height)
            {
                fallbackImage = UIImage(cgImage: image)
                fallbackStarter = page.document.starter
                page.surface.markClean()
            }
        }
        if let rgb = deskColor {
            UIColor(
                red: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1
            ).setFill()
        } else {
            (dark ? UIColor(white: 0.067, alpha: 1) : .white).setFill()
        }
        context.fill(bounds)
        let pose = input.pose
        context.saveGState()
        context.translateBy(x: pose.center.x, y: pose.center.y)
        context.rotate(by: pose.angle)
        context.scaleBy(x: pose.scale, y: pose.scale)
        context.translateBy(x: -input.pose.sheet.midX, y: -input.pose.sheet.midY)
        let paper = UIBezierPath(roundedRect: input.pose.sheet, cornerRadius: Artwork.corner)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: 5), blur: 12, color: UIColor.black.withAlphaComponent(0.18).cgColor)
        UIColor.white.setFill()
        paper.fill()
        context.restoreGState()
        paper.addClip()
        fallbackImage?.draw(in: input.pose.sheet)
        context.restoreGState()
        if fallbackImage != nil { completedPaperFrame() }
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

    @objc private func fill() -> Bool {
        studio.paper(.fill)
        return true
    }

    private func stopMotion() {
        motion?.invalidate()
        motion = nil
        trajectory = nil
    }

    private func finishMotion() {
        guard let destination = trajectory?.to else { return }
        stopMotion()
        input.display(destination)
    }

    func pauseDisplay() {
        paused = true
        finishMotion()
        cancelContact()
        firstPendingTouch = nil
    }

    func cancelContact() {
        guard input.hasContacts || input.drawing else { return }
        let changed = input.drawing && input.painting.surface.hasNewInk
        firstPendingTouch = nil
        holdTimer?.invalidate()
        holdTimer = nil
        input.cancel()
        if changed { render() }
    }

    func perform(_ command: PaperCommand) {
        stopMotion()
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
        let revision = input.painting.surface.inkRevision
        if !input.hold(at: CACurrentMediaTime()) {
            holdTimer?.invalidate()
            holdTimer = nil
        }
        if revision != input.painting.surface.inkRevision { render() }
    }

    /// Only real pixel changes count as ink latency. Palm rejection, clipped
    /// motion and duplicate samples must not ask Metal for a new drawable.
    private func recordChange(from revision: UInt64, time: TimeInterval) {
        if metal != nil, revision != input.painting.surface.inkRevision {
            firstPendingTouch = firstPendingTouch ?? time
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard studio.acceptsDrawing else { return }
        stopMotion()
        os_signpost(.event, log: InkTrace.log, name: "Contact began")
        let surface = input.painting.surface
        var redraw = false
        for touch in touches where touch.type == .direct || touch.type == .pencil {
            let before = surface.inkRevision
            let hadInk = input.drawing && surface.hasNewInk
            studio.beginContact(contact(touch, id: key(touch)), in: input)
            if hadInk && (!input.drawing || touch.type == .pencil) {
                firstPendingTouch = nil
                redraw = true
            }
            recordChange(from: before, time: touch.timestamp)
            if before != surface.inkRevision { redraw = true }
        }
        updateHoldTimer()
        if redraw { render() }
    }

    private func consume(_ touch: UITouch, id: Int) {
        let revision = input.painting.surface.inkRevision
        let time = input.pendingStartTime ?? touch.timestamp
        input.move(contact(touch, id: id))
        recordChange(from: revision, time: time)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard input.hasContacts else { return }
        os_signpost(.event, log: InkTrace.log, name: "Contact samples")
        let before = input.painting.surface.inkRevision, oldPose = input.pose
        for touch in touches {
            let id = key(touch)
            guard input.tracks(id) else { continue }
            // Coalesced UITouches have separate identities. Always associate
            // them with the original contact, and never persist predictions.
            if let samples = event?.coalescedTouches(for: touch), !samples.isEmpty {
                for sample in samples { consume(sample, id: id) }
            } else {
                consume(touch, id: id)
            }
        }
        updateHoldTimer()
        if input.pose != oldPose { refreshFit() }
        if input.pose != oldPose || before != input.painting.surface.inkRevision { render() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let tracked = touches.filter { input.tracks(key($0)) }
        guard !tracked.isEmpty else { return }
        let oldPose = input.pose
        var final: [Contact] = []
        for touch in tracked {
            let id = key(touch)
            if input.drawing || input.pendingStartTime != nil, let samples = event?.coalescedTouches(for: touch) {
                // UIKit includes the terminal sample. Process the lift once
                // below so its zero force cannot flatten or widen the tip.
                for sample in samples where sample.timestamp < touch.timestamp {
                    consume(sample, id: id)
                }
            }
            final.append(contact(touch, id: id))
        }
        let revision = input.painting.surface.inkRevision
        let time = input.pendingStartTime ?? final.first?.time
        let result = input.end(final)
        if let time { recordChange(from: revision, time: time) }
        switch result {
        case .committed(let stroke): studio.committed(stroke)
        case .revealTools: studio.showTools()
        case nil: break
        }
        updateHoldTimer()
        if oldPose != input.pose { refreshFit(); render() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        // UIKit may cancel an ignored palm independently of the Pencil.
        guard touches.contains(where: { input.tracks(key($0)) }) else { return }
        cancelContact()
        refreshFit()
    }
}
