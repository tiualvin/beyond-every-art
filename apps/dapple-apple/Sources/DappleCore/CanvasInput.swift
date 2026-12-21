import Foundation

struct Contact {
    let id: Int
    let point: CGPoint
    let time: TimeInterval
    var pencil = false
    var force: Float?
    var diameter: Float?
}

/// A native interaction can produce a hundred samples but at most one edit.
/// Only the finished stroke and a request to reveal tools leave this object.
final class CanvasInput {
    enum Event { case committed(Stroke), revealTools }
    private enum Mode {
        case idle, blocked, ink(Int), drag(Contact, PaperPose), pair(Contact, Contact, PaperPose)
        // Only a tray dismissal needs to retain the original contact and brush.
        indirect case pending(Contact, Tool, BrushKit)
    }

    let painting: Painting
    private(set) var pose: PaperPose
    private(set) var layout: EditorLayout
    private var mode: Mode = .idle
    private var contacts: [Int: Contact] = [:]
    private var starts: [Int: Contact] = [:]
    private var tapPossible = false
    private var trackingPair = false
    private var pairOrigin: PaperPose?
    // Derive consecutive geometry changes from the last user pose. A clamped
    // intermediate split-view size must not destroy the requested zoom.
    private var resizeOrigin: (layout: EditorLayout, pose: PaperPose)?
    private var pressure: PressureResponse?
    private var lastMotion: Contact?
    private var lastSampleTime: TimeInterval = 0
    private var locked = false

    init(painting: Painting, layout: EditorLayout) {
        self.painting = painting
        self.layout = layout
        pose = layout.fitted
    }

    var needsFit: Bool { pose.differs(from: layout.fitted) }
    var drawing: Bool { painting.draft != nil }
    var pendingStartTime: TimeInterval? {
        if case .pending(let start, _, _) = mode { return start.time }
        return nil
    }
    var hasContacts: Bool { !contacts.isEmpty }
    func tracks(_ id: Int) -> Bool { contacts[id] != nil }

    func resize(_ next: EditorLayout) {
        guard next != layout, next.usable else { return }
        cancel()
        let original = resizeOrigin ?? (layout: layout, pose: pose)
        resizeOrigin = original
        pose = original.pose.resized(from: original.layout, to: next)
        layout = next
    }

    func target(_ command: PaperCommand) -> PaperPose {
        let pivot = layout.fitBounds.center
        var factor: CGFloat = 1, turn: CGFloat = 0
        switch command {
        case .fit: return layout.fitted
        case .fill: return layout.filled
        case .straighten: return .fit(in: layout.fitBounds, angle: 0, sheet: layout.paper)
        case .zoomIn: factor = 1.25
        case .zoomOut: factor = 0.8
        case .rotateLeft: turn = -.pi / 12
        case .rotateRight: turn = .pi / 12
        }
        return pose.transformed(anchor: pivot, to: pivot, factor: factor, turn: turn, minimum: layout.minimumScale)
    }

    func display(_ next: PaperPose) {
        if contacts.isEmpty {
            resizeOrigin = nil
            pose = next
        }
    }

    func cancel() {
        painting.cancel()
        mode = .idle
        contacts.removeAll(keepingCapacity: true)
        starts.removeAll(keepingCapacity: true)
        pressure = nil
        lastMotion = nil
        tapPossible = false
        trackingPair = false
        pairOrigin = nil
    }

    func begin(_ contact: Contact, tools: ToolState, kit: BrushKit) {
        guard layout.acceptsContact(at: contact.point, tools: tools) else { return }
        // Pencil takes priority over an incidental palm. Its other contacts
        // cannot turn an in-flight Pencil stroke into a pinch.
        if contacts.values.contains(where: \.pencil) { return }
        let dismissing = tools.tray != nil || (contact.pencil && pendingStartTime != nil)
        if contact.pencil { cancel() }
        if contacts.isEmpty {
            tapPossible = tools.hidden && !contact.pencil
            locked = tools.locked
        }
        contacts[contact.id] = contact
        starts[contact.id] = contact
        if contacts.count >= 2 {
            painting.cancel()
            pressure = nil
            if trackingPair { tapPossible = false }
            guard contacts.count == 2,
                let first = contacts.values.first(where: { $0.id != contact.id })
            else {
                mode = .blocked
                tapPossible = false
                return
            }
            trackingPair = true
            if pairOrigin == nil { pairOrigin = pose }
            mode = .pair(first, contact, pose)
            return
        }
        guard !trackingPair else { mode = .blocked; return }
        if dismissing {
            var next = tools
            next.close()  // Leaving Colors returns to the brush, even from Erase or Move.
            mode = .pending(contact, next.selected, kit)
            return
        }
        start(contact, tool: tools.selected, kit: kit)
    }

    // Ignore tap jitter in screen points at every zoom. A quick flick can
    // cross the threshold on lift, even without an intermediate move event.
    private func promoteIfNeeded(_ contact: Contact) {
        guard case .pending(let initial, let tool, let kit) = mode, initial.id == contact.id,
            distance(initial, contact) >= (initial.pencil ? 2 : 4)
        else { return }
        start(initial, tool: tool, kit: kit)
    }

    private func start(_ contact: Contact, tool: Tool, kit: BrushKit) {
        let p = pose.paper(contact.point)
        if tool == .move || !layout.paper.contains(p) {
            mode = locked ? .blocked : .drag(contact, pose)
            return
        }
        lastMotion = contact
        lastSampleTime = contact.time
        pressure = kit.pressure ? PressureResponse() : nil
        let sample = inkPoint(contact, speed: 0, heldMS: 0)
        if painting.begin(at: sample, kit: kit, erasing: tool == .erase) {
            mode = .ink(contact.id)
        } else {
            mode = .blocked
        }
    }

    private func inkPoint(_ contact: Contact, speed: Float, heldMS: Float) -> Sample {
        let value =
            pressure?.sample(
                force: contact.force, diameter: contact.diameter,
                heldMS: heldMS, speed: speed) ?? 0.5
        let p = pose.paper(contact.point)
        return Sample(Float(p.x), Float(p.y), pressure: value)
    }

    private func distance(_ a: Contact, _ b: Contact) -> CGFloat {
        hypot(a.point.x - b.point.x, a.point.y - b.point.y)
    }

    func move(_ contact: Contact) {
        guard let previous = contacts[contact.id], contact.time >= previous.time else { return }
        contacts[contact.id] = contact
        if let initial = starts[contact.id], distance(contact, initial) > 9 { tapPossible = false }
        promoteIfNeeded(contact)
        switch mode {
        case .ink(let id) where id == contact.id:
            guard let last = lastMotion, contact.time >= lastSampleTime else { return }
            let travel = distance(contact, last)
            let elapsed = Float((contact.time - last.time) * 1000)
            if travel >= 0.45 { lastMotion = contact }
            let next = inkPoint(
                contact, speed: Float(travel) / max(8, elapsed),
                heldMS: travel >= 0.45 ? 0 : elapsed)
            lastSampleTime = contact.time
            painting.extend(to: next)
        default: updateTransform()
        }
    }

    private func updateTransform() {
        guard !locked else { return }
        let previous = pose
        switch mode {
        case .drag(let initial, let startPose):
            guard let contact = contacts[initial.id] else { return }
            pose = startPose.transformed(anchor: initial.point, to: contact.point, factor: 1, turn: 0)
        case .pair(let a, let b, let startPose):
            guard let u = contacts[a.id], let v = contacts[b.id] else { return }
            pose = startPose.pinch(
                startA: a.point, startB: b.point, nowA: u.point, nowB: v.point,
                minimum: layout.minimumScale)
        default: break
        }
        if previous != pose { resizeOrigin = nil }
    }

    /// A finger held still does not generate a stream of platform events.
    /// Schedule a short-lived timer only while a non-force contact is active.
    var needsHoldSampling: Bool {
        guard case .ink(let id) = mode, pressure != nil, let point = contacts[id] else { return false }
        return !point.pencil && (point.force ?? 0) <= 0
    }

    @discardableResult
    func hold(at time: TimeInterval) -> Bool {
        guard needsHoldSampling, case .ink(let id) = mode,
            let contact = contacts[id], let last = lastMotion
        else { return false }
        let elapsed = Float((time - last.time) * 1000)
        if elapsed >= 120 && time >= lastSampleTime {
            painting.extend(to: inkPoint(contact, speed: 0, heldMS: min(720, elapsed)))
        }
        return elapsed < 720
    }

    func end(_ contact: Contact) -> Event? { end([contact]) }

    /// UIKit lifts a set of contacts. Apply their final locations together
    /// before removing any finger, even if UIKit varies the enumeration order.
    func end(_ lifted: [Contact]) -> Event? {
        let final = lifted.filter { contacts[$0.id] != nil }
        guard !final.isEmpty else { return nil }
        for contact in final {
            guard let previous = contacts[contact.id], contact.time >= previous.time,
                distance(previous, contact) > 0
            else { continue }
            promoteIfNeeded(contact)
            if case .ink(let id) = mode, id == contact.id {
                if contact.pencil && (contact.force ?? 0) <= 0,
                    let emitted = painting.draft?.points.last
                {
                    // Reusing the raw force would run the low-pass filter twice.
                    let p = pose.paper(contact.point)
                    painting.extend(to: Sample(Float(p.x), Float(p.y), pressure: emitted.pressure))
                } else {
                    var last = contact
                    if last.diameter == nil { last.diameter = previous.diameter }
                    move(last)
                }
            } else {
                contacts[contact.id] = contact
                if let start = starts[contact.id], distance(start, contact) > 9 { tapPossible = false }
            }
        }
        updateTransform()
        for contact in final { contacts.removeValue(forKey: contact.id) }
        var result: Event?
        if case .ink = mode, let stroke = painting.end() { result = .committed(stroke) }
        if contacts.isEmpty {
            if trackingPair && tapPossible && starts.count == 2,
                let first = starts.values.map(\.time).min(), let last = final.map(\.time).max(),
                last - first <= 0.33, let original = pairOrigin
            {
                pose = original
                result = .revealTools
            }
            cancel()
        } else {
            // Once a second contact arrives the remaining fingers can regrip
            // and move the paper, but none can restart a stroke until all lift.
            if !tapPossible { starts = contacts }
            let remaining = Array(contacts.values)
            switch remaining.count {
            case 1 where !locked: mode = .drag(remaining[0], pose)
            case 2 where !locked: mode = .pair(remaining[0], remaining[1], pose)
            default: mode = .blocked
            }
        }
        return result
    }
}
