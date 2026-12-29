import Observation
import SwiftUI
import UIKit
import os

/// The app has its own sandbox and a distinct, versioned native save root.
/// A UI test always uses a disposable, randomly named book across relaunches.
struct OpenBook {
    let store: PageWriter
    let replayCache: ReplayCache?
    let recovery: OpenedPage.Recovery?
    let kit: BrushKit
    let art: PrintLayer
    let cover: CGImage
    let painting: Painting
    let gpu: PaperGPU?

    static func load(
        _ artwork: Artwork, from library: LibraryStorage, kit: BrushKit,
        access: CreativeAccess = CreativeAccess()
    ) throws -> OpenBook {
        try library.authorize(artwork, access: access)
        let (guide, art) = try ArtResources.load(artwork)
        let store = PageStore(root: library.root, guide: guide)
        let document = try store.open()
        let cache = library.replayCache(artwork)
        let painting = try Painting(
            guide: guide, document: document.drawing,
            replayCache: document.recovery == nil ? cache : nil)
        let cover = try ArtResources.cover(painting, printLayer: art)
        return OpenBook(
            store: PageWriter(store), replayCache: cache, recovery: document.recovery, kit: kit,
            art: art, cover: cover, painting: painting, gpu: try? PaperGPU(artwork: art))
    }
}

@MainActor @Observable
final class Studio {
    enum Problem: String, Identifiable {
        case recovery, undo, cover, backup
        var id: String { rawValue }
        var detail: String {
            switch self {
            case .recovery:
                return
                    "The original files are still in place. Free some space and try keeping the recovered copy again."
            case .backup:
                return
                    "A separate copy couldn’t be prepared. Free some space and try again. Keep this drawing open."
            case .undo: return "There wasn’t enough memory to rebuild the page. Your drawing is unchanged."
            case .cover: return "The Library preview couldn’t refresh. Open the drawing and try closing it again."
            }
        }
    }

    @ObservationIgnored let printLayer: PrintLayer
    @ObservationIgnored private(set) var painting: Painting
    @ObservationIgnored weak var canvas: PaperView?
    @ObservationIgnored private let store: PageWriter
    @ObservationIgnored private let replayCache: ReplayCache?
    @ObservationIgnored private let writer: SaveQueue
    @ObservationIgnored private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    @ObservationIgnored private var previewDirty = false
    @ObservationIgnored private(set) var changedMarks = false
    @ObservationIgnored private var refreshingCover = false

    @ObservationIgnored let gpu: PaperGPU?
    @ObservationIgnored var softwareDisplay = false
    private(set) var recovery: OpenedPage.Recovery?
    private(set) var cover: CGImage
    private(set) var started: Bool
    private(set) var starter: Bool
    private(set) var kit: BrushKit
    let brushSamples = BrushPreview.Samples()
    // Only the picker and its live readout observe a scrub. Avoid invalidating
    // every kit observer and queuing a settings task at each wheel sample.
    private var colorPreview: UInt32?
    var displayedColor: UInt32 { colorPreview ?? kit.color }
    private(set) var tools = ToolState()
    private(set) var editing = false
    private(set) var busy = false {
        didSet { if !busy { endBackgroundTaskIfReady() } }
    }
    private(set) var closing = false
    private(set) var canUndo = false
    private(set) var canRedo = false
    private(set) var saving = false
    private(set) var pageError = false
    private(set) var conflict = false
    private(set) var kitError = false
    struct Backup: Identifiable {
        let id = UUID()
        let folder: URL
    }
    var backup: Backup?
    // A single handoff signal for this editor, never per-stroke view state.
    var firstFrameReady = false
    var needsFit = false
    var problem: Problem?

    let personalPalettes: [PersonalPalette]

    init(_ book: OpenBook, personalPalettes: [PersonalPalette] = []) {
        self.personalPalettes = personalPalettes
        printLayer = book.art
        painting = book.painting
        store = book.store
        replayCache = book.replayCache
        writer = SaveQueue(store: book.store)
        recovery = book.recovery
        cover = book.cover
        kit = book.kit
        gpu = book.gpu
        started = book.painting.document.started
        starter = book.painting.document.starter
        updateHistory()
        writer.changed = { [weak self] state in self?.saveState(state) }
    }

    var artwork: Artwork { painting.surface.guide.artwork }
    var acceptsDrawing: Bool { editing && !busy && !closing && recovery == nil }

    func beginContact(_ contact: Contact, in input: CanvasInput) {
        guard acceptsDrawing else { return }
        if tools.tray == .color { commitColorPreview() }
        input.begin(contact, tools: tools, kit: kit)
        if tools.tray != nil && input.tracks(contact.id) { dismissTray() }
    }

    func keepRecoveredCopy() {
        guard recovery != nil, !busy else { return }
        busy = true
        Task {
            do {
                try await store.keepRecoveredCopy()
                recovery = nil
            } catch { problem = .recovery }
            busy = false
            if recovery == nil { open() }
        }
    }

    func open() {
        guard recovery == nil, !busy else { return }
        needsFit = false
        tools = ToolState()
        if kit.fixed { tools.toggleLock() }
        editing = true
    }

    func close() {
        guard !closing, !busy else { return }
        canvas?.cancelContact()
        dismissTray()
        closing = true
        writer.flush(verify: true)
    }

    private func saveState(_ state: SaveQueue.Status) {
        if saving != state.busy { saving = state.busy }
        let hadError = hasSaveError
        if conflict != state.conflict { conflict = state.conflict }
        if pageError != state.pageFailed { pageError = state.pageFailed }
        if kitError != state.settingsFailed { kitError = state.settingsFailed }
        if hasSaveError && !hadError {
            if tools.hidden { showTools() }
            UIAccessibility.post(notification: .announcement, argument: saveStatus)
        }
        guard !state.busy else { return }
        endBackgroundTaskIfReady()
        guard closing, !refreshingCover else { return }
        if state.pageFailed || state.settingsFailed { closing = false; return }
        if previewDirty { refreshCover() } else { closing = false; editing = false }
    }

    private func refreshCover() {
        // No input is admitted until the immutable cover has been produced.
        // Keep thumbnail work off the animation and stroke paths.
        refreshingCover = true
        busy = true
        let page = painting, art = printLayer, cache = replayCache
        let tail = closing && cache != nil ? page.checkpointTail() : nil
        Task {
            do {
                cover = try await Task.detached(priority: .userInitiated) {
                    let image = try ArtResources.cover(page, printLayer: art)
                    if let cache, let tail, let prefix = page.surface.copyPixels(before: tail) {
                        cache.enqueue(prefix, for: page.document, skippingLast: tail.count)
                    }
                    return image
                }.value
                previewDirty = false
                if closing { editing = false }
            } catch { problem = .cover }
            refreshingCover = false
            busy = false
            closing = false
        }
    }

    var hasSaveError: Bool { pageError || kitError }
    var saveStatus: String {
        if conflict { return "The saved drawing changed. Your edits are still open." }
        if pageError { return "Drawing not saved. Retry saving." }
        if kitError { return "Tool settings not saved. Retry saving." }
        if saving { return "Saving" }
        return started ? "Saved on this device" : ""
    }

    func retrySave() { writer.retry() }

    /// Offer the native document to the system file picker only on explicit
    /// request. The conflicting book stays read-only and remains open.
    func prepareSeparateCopy() {
        guard pageError, !busy, !closing else { return }
        commitColorPreview()
        canvas?.cancelContact()
        busy = true
        let drawing = painting.document, preferences = kit, guide = painting.surface.guide
        Task {
            do {
                let folder = try await Task.detached(priority: .userInitiated) {
                    try PageStore.makeBackup(drawing, kit: preferences, guide: guide)
                }.value
                backup = Backup(folder: folder)
            } catch { problem = .backup }
            busy = false
        }
    }

    func suspend() {
        canvas?.pauseDisplay()
        commitColorPreview()
        if backgroundTask == .invalid {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Finish local coloring save") {
                [weak self] in
                self?.finishBackgroundTask()
            }
        }
        writer.flush()
    }

    private func endBackgroundTaskIfReady() {
        // A detached undo, redo or recovery may still generate a disk write.
        guard !busy, !writer.status.busy else { return }
        finishBackgroundTask()
    }

    private func finishBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    func previewColor(_ color: UInt32) {
        guard acceptsDrawing, tools.tray == .color, displayedColor != color else { return }
        colorPreview = color
    }

    func commitColorPreview() {
        guard let color = colorPreview else { return }
        colorPreview = nil
        editKit { $0.color = color }
    }

    func editKit(_ edit: (inout BrushKit) -> Void) {
        var next = kit
        edit(&next)
        guard next != kit else { return }
        kit = next
        writer.enqueue(kit: next)
    }

    func setStarter(_ visible: Bool) {
        guard !busy, !closing, starter != visible else { return }
        canvas?.cancelContact()
        painting.setStarter(visible)
        starter = visible
        changedPage(marks: false)
        if !editing { refreshCover() }
    }

    private func updateHistory() {
        let document = painting.document
        if canUndo != document.canUndo { canUndo = document.canUndo }
        if canRedo != document.canRedo { canRedo = document.canRedo }
        if started != document.started { started = document.started }
    }

    private func changedPage(marks: Bool = true) {
        if marks { changedMarks = true }
        previewDirty = true
        updateHistory()
        canvas?.render()
        writer.enqueue(page: painting.document)
    }

    func committed(_ stroke: Stroke) {
        if !stroke.style.erase && kit.recent.first != stroke.style.color {
            editKit { $0.remember(stroke.style.color) }
        }
        changedPage()
    }

    func undo() {
        guard !busy, !closing, canUndo else { return }
        canvas?.cancelContact()
        switch painting.undo() {
        case .unchanged: break
        case .restored: changedPage()
        case .replay(let document):
            busy = true
            let guide = painting.surface.guide, cache = replayCache
            painting.discardPatches()
            Task {
                do {
                    let rebuilt = try await Task.detached(priority: .userInitiated) {
                        try Painting(guide: guide, document: document, replayCache: cache)
                    }.value
                    painting = rebuilt
                    canvas?.replacePainting(rebuilt)
                    changedPage()
                } catch { problem = .undo }
                busy = false
            }
        }
    }

    func redo() {
        guard !busy, !closing, canRedo else { return }
        canvas?.cancelContact()
        guard let job = painting.uncachedRedo() else {
            if painting.redo() { changedPage() }
            return
        }
        busy = true
        Task {
            do {
                let prepared = try await Task.detached(priority: .userInitiated) {
                    try job.render()
                }.value
                if painting.apply(prepared) { changedPage() }
            } catch { problem = .undo }
            busy = false
        }
    }

    func select(_ tool: Tool, via activation: Activation = .tap) {
        guard !busy, !closing else { return }
        canvas?.cancelContact()
        if tools.select(tool, via: activation), kit.haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
        }
    }

    func toggleLock() {
        canvas?.cancelContact()
        dismissTray()
        tools.toggleLock()
    }

    func showColors() {
        canvas?.cancelContact()
        tools.colors()
    }

    func showBrushes() {
        rememberColorIfNeeded()
        tools.brushes()
    }
    func showAdjust() { tools.adjust() }

    private func rememberColorIfNeeded() {
        guard tools.tray == .color else { return }
        commitColorPreview()
        editKit { $0.remember($0.color) }
    }

    func dismissTray() {
        rememberColorIfNeeded()
        tools.close()
    }

    func hideTools() {
        canvas?.cancelContact()
        dismissTray()
        tools.hide()
        UIAccessibility.post(
            notification: .announcement,
            argument:
                "Tools hidden. \(tools.selected.rawValue) selected. Use Show tools or tap with two fingers to return."
        )
    }

    func showTools() { tools.show() }

    func paper(_ action: PaperCommand) {
        guard !busy, !closing else { return }
        if action == .fill {
            hideTools()
        } else {
            dismissTray()
            if action == .fit && tools.hidden { showTools() }
        }
        canvas?.perform(action)
    }
}
