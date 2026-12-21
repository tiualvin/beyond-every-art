import Foundation

/// Saved by value at stroke boundaries. The cursor makes redo survive a close.
struct Drawing: Equatable {
    private(set) var strokes: [Stroke]
    private(set) var cursor: Int
    var starter: Bool
    var finished: Bool
    var canUndo: Bool { cursor > 0 }
    var canRedo: Bool { cursor < strokes.count }
    var started: Bool { !strokes.isEmpty }

    init(strokes: [Stroke] = [], cursor: Int = 0, starter: Bool = true, finished: Bool = false) {
        precondition((0...strokes.count).contains(cursor))
        self.strokes = strokes
        self.cursor = cursor
        self.starter = starter
        self.finished = finished
    }

    mutating func record(_ stroke: Stroke) {
        if canRedo { strokes.removeSubrange(cursor...) }
        finished = false
        strokes.append(stroke)
        cursor += 1
    }

    mutating func undo() { if canUndo { cursor -= 1; finished = false } }
    mutating func redo() { if canRedo { cursor += 1; finished = false } }
}

/// Only committed marks reach the document. The transient surface can always
/// roll back a finger when a second finger arrives or UIKit cancels a contact.
final class Painting {
    enum UndoResult { case unchanged, restored, replay(Drawing) }
    let surface: PaintSurface
    private(set) var document: Drawing
    private(set) var draft: Stroke?
    private static let maxPatches = 100
    private let cacheLimit: Int
    private var cacheCost = 0
    private var patches: [UUID: Patch] = [:]
    private var order: [UUID] = []

    init(
        guide: RegionGuide, document: Drawing = Drawing(), cacheLimit: Int = 24 * 1024 * 1024,
        replayCache: ReplayCache? = nil
    ) throws {
        self.document = document
        self.cacheLimit = max(0, cacheLimit)
        surface = try PaintSurface(guide: guide)
        let visible = document.strokes.prefix(document.cursor)
        guard visible.allSatisfy({ $0.valid(in: guide) }) else { throw PaintSurface.Failure.invalidStroke }
        let restored = replayCache?.restore(document, into: surface) ?? 0
        let firstCached = document.cursor - Self.maxPatches
        for index in restored..<document.cursor {
            let stroke = visible[index]
            let keep = index >= firstCached && self.cacheLimit > 0
            cache(surface.replay(stroke, keepingPatch: keep), for: stroke.id)
        }
    }

    /// Capture strong references on the owner thread. A memory warning can
    /// evict the dictionary while a non-interactive cover is being rendered.
    func checkpointTail() -> [Patch]? {
        guard draft == nil, document.cursor >= ReplayCache.threshold else { return nil }
        let recent = document.strokes.prefix(document.cursor).suffix(ReplayCache.tailCount)
        var tail: [Patch] = []
        for mark in recent.reversed() {
            guard let patch = patches[mark.id] else { break }
            tail.append(patch)
        }
        return tail
    }

    private func cache(_ patch: Patch?, for id: UUID) {
        guard let patch, patch.cost <= cacheLimit else { return }
        while cacheCost + patch.cost > cacheLimit || order.count >= Self.maxPatches {
            let key = order.removeFirst()
            cacheCost -= patches.removeValue(forKey: key)?.cost ?? 0
        }
        patches[id] = patch
        order.append(id)
        cacheCost += patch.cost
    }

    func discardPatches() {
        patches.removeAll()
        order.removeAll()
        cacheCost = 0
    }

    func setStarter(_ visible: Bool) {
        cancel()
        document.starter = visible
        document.finished = false
    }

    @discardableResult
    func begin(at point: Sample, kit: BrushKit, erasing: Bool = false) -> Bool {
        cancel()
        let guide = surface.guide
        guard point.valid, guide.onPaper(x: point.x, y: point.y),
            !erasing || document.starter || document.canUndo
        else { return false }
        let region = kit.insideLines ? guide.region(x: point.x, y: point.y) : nil
        guard !kit.insideLines || region != nil else { return false }
        let style = StrokeStyle(kit: kit, erase: erasing, region: region)
        draft = Stroke(style: style, start: point)
        surface.begin(style)
        surface.sweep(point, point)
        return true
    }

    @discardableResult
    func extend(to point: Sample) -> Bool {
        // Mutate in place first. Keeping a local copy of draft across append
        // would force Swift to copy the whole points array on every event.
        guard draft?.append(point) == true, let points = draft?.points,
            let last = points.last
        else { return false }
        surface.sweep(points.count < 2 ? last : points[points.count - 2], last)
        return true
    }

    @discardableResult
    func end() -> Stroke? {
        guard let stroke = draft else { return nil }
        draft = nil
        // A clipped or fully saturated mark must never discard the redo
        // branch. Patch allocation can fail independently of paint changes.
        guard surface.hasNewInk else {
            surface.cancel()
            return nil
        }
        if document.canRedo {
            // Only abandoned redo patches can go stale. Keep older undo.
            for saved in document.strokes.suffix(from: document.cursor) {
                if let patch = patches.removeValue(forKey: saved.id) {
                    cacheCost -= patch.cost
                }
            }
            order.removeAll { patches[$0] == nil }
        }
        cache(surface.finish(), for: stroke.id)
        document.record(stroke)
        return stroke
    }

    func cancel() {
        if draft != nil {
            draft = nil
            surface.cancel()
        }
    }

    func undo() -> UndoResult {
        cancel()
        guard document.canUndo else { return .unchanged }
        let id = document.strokes[document.cursor - 1].id
        guard let patch = patches[id] else {
            // The host builds this snapshot off the input thread and swaps it
            // in only after success. Keep the old page intact on failure.
            var snapshot = document
            snapshot.undo()
            return .replay(snapshot)
        }
        surface.swap(patch)
        document.undo()
        return .restored
    }

    struct RedoJob {
        fileprivate let source: PaintSurface
        fileprivate let stroke: Stroke

        func render() throws -> PreparedRedo {
            let patch = try source.prepareForwardPatch(stroke)
            return PreparedRedo(source: source, id: stroke.id, patch: patch)
        }
    }

    struct PreparedRedo {
        fileprivate let source: PaintSurface
        fileprivate let id: UUID
        fileprivate let patch: Patch
    }

    func uncachedRedo() -> RedoJob? {
        guard draft == nil, document.canRedo else { return nil }
        let next = document.strokes[document.cursor]
        guard patches[next.id] == nil else { return nil }
        return RedoJob(source: surface, stroke: next)
    }

    @discardableResult
    func apply(_ prepared: PreparedRedo) -> Bool {
        guard draft == nil, prepared.source === surface, document.canRedo,
            document.strokes[document.cursor].id == prepared.id, patches[prepared.id] == nil
        else { return false }
        surface.swap(prepared.patch)
        cache(prepared.patch, for: prepared.id)
        document.redo()
        return true
    }

    @discardableResult
    func redo() -> Bool {
        cancel()
        guard document.canRedo else { return false }
        let stroke = document.strokes[document.cursor]
        if let patch = patches[stroke.id] {
            surface.swap(patch)
        } else {
            guard stroke.valid(in: surface.guide) else { return false }
            cache(surface.replay(stroke), for: stroke.id)
        }
        document.redo()
        return true
    }
}
