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
    }

    let painting: Painting
    private(set) var pose: PaperPose
    private(set) var layout: EditorLayout
    private var mode: Mode = .idle
    private var contacts: [Int: Contact] = [:]
    private var starts: [Int: Contact] = [:]
    private var tapPossible = false
    private var trackingPair = false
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
    var hasContacts: Bool { !contacts.isEmpty }
    func tracks(_ id: Int) -> Bool { contacts[id] != nil }

    func resize(_ next: EditorLayout) {
        guard next != layout else { return }
        cancel()
        pose = pose.resized(from: layout, to: next)
        layout = next
    }

    func target(_ command: PaperCommand) -> PaperPose {
        let pivot = layout.workspace.center
        var factor: CGFloat = 1, turn: CGFloat = 0
        switch command {
        case .fit: return layout.fitted
        case .straighten: return .fit(in: layout.workspace, angle: 0)
        case .zoomIn: factor = 1.25
        case .zoomOut: factor = 0.8
        case .rotateLeft: turn = -.pi / 12
        case .rotateRight: turn = .pi / 12
        }
        return pose.transformed(anchor: pivot, to: pivot, factor: factor, turn: turn)
    }

    func display(_ next: PaperPose) {
        if contacts.isEmpty { pose = next }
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
    }

    func begin(_ contact: Contact, tools: ToolState, kit: BrushKit) {
        guard tools.tray == nil else { return }
        // Pencil takes priority over an incidental palm. Its other contacts
        // cannot turn an in-flight Pencil stroke into a pinch.
        if contacts.values.contains(where: \.pencil) { return }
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
            guard contacts.count == 2, starts.count == 2,
                let first = contacts.values.first(where: { $0.id != contact.id })
            else {
                mode = .blocked
                tapPossible = false
                return
            }
            trackingPair = true
            mode = .pair(first, contact, pose)
            return
        }
        guard !trackingPair else { mode = .blocked; return }
        let p = pose.paper(contact.point)
        if tools.effective == .move || !BakeryNap.paper.contains(p) {
            mode = locked ? .blocked : .drag(contact, pose)
            return
        }
        lastMotion = contact
        lastSampleTime = contact.time
        pressure = kit.pressure ? PressureResponse() : nil
        let sample = inkPoint(contact, speed: 0, heldMS: 0)
        if painting.begin(at: sample, kit: kit, erasing: tools.effective == .erase) {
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
        case .drag(let initial, let startPose):
            pose = startPose.transformed(anchor: initial.point, to: contact.point, factor: 1, turn: 0)
        case .pair(let a, let b, let startPose):
            guard !locked, let u = contacts[a.id], let v = contacts[b.id] else { return }
            pose = startPose.pinch(startA: a.point, startB: b.point, nowA: u.point, nowB: v.point)
        default: break
        }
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

    func end(_ contact: Contact) -> Event? {
        guard let previous = contacts[contact.id] else { return nil }
        if distance(previous, contact) > 0 {
            var final = contact
            // A Pencil release often reports zero force. Reuse the last
            // pressure for the final bit of movement rather than a new dab.
            if (final.force ?? 0) <= 0 { final.force = previous.force }
            if final.diameter == nil { final.diameter = previous.diameter }
            move(final)
        }
        contacts.removeValue(forKey: contact.id)
        var result: Event?
        if case .ink(let id) = mode, id == contact.id, let stroke = painting.end() {
            result = .committed(stroke)
        }
        if contacts.isEmpty {
            if trackingPair && tapPossible && starts.count == 2,
                let first = starts.values.map(\.time).min(), contact.time - first <= 0.33
            {
                // A little natural finger jitter should not move the sheet.
                if case .pair(_, _, let original) = mode { pose = original }
                result = .revealTools
            }
            cancel()
        } else if !trackingPair {
            mode = .blocked
        }
        return result
    }
}
