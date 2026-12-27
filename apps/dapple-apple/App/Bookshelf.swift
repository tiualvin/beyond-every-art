import Foundation
#if canImport(CoreGraphics)
    import CoreGraphics
#endif
import Observation

/// Ephemeral, never persisted. The snapshot contains just the print, never a
/// screen capture, journal text or controls. The editor still loads from disk.
struct OpeningPrint: Identifiable {
    let id = UUID()
    let page: Artwork
    let image: CGImage
    let source: PrintLocation?
}

/// The gallery owns the preferences until the editor opens. Finish the last
/// queued write before handing the book to the editor's independent save queue.
@MainActor @Observable
final class Bookshelf {
    struct Problem: Identifiable {
        let id = UUID()
        let title: String
        let detail: String
    }

    let storage: LibraryStorage
    let collection: PersonalStore<CreativeShelf>
    let journal: PersonalStore<ColorJournal>
    var composing: JournalDraft?
    private(set) var editorOrigin = "Home"
    var access: CreativeAccess { catalog.access }
    #if DEBUG
        var previewPremium: Bool {
            get { access.premium }
            set { catalog.access.premium = newValue }
        }
    #endif
    let previews: PagePreviews
    let offersTestAds: Bool
    private(set) var catalog: GalleryCatalog
    private(set) var today = DailyPage.page(on: Date())
    private(set) var localDay = LocalDay()
    private(set) var studio: Studio?
    private(set) var opening: OpeningPrint?
    private(set) var busy = false
    private(set) var settingsIssue = false
    private(set) var savingSettings = false
    var selection = GallerySelection()
    var problem: Problem?
    var reward: Reward?
    var details: Artwork?
    private(set) var lastDisplays: [String: String] = [:]
    @ObservationIgnored private var settingsTask: Task<Void, Never>?
    @ObservationIgnored private var pending: BrushKit?

    init(storage: LibraryStorage, catalog: GalleryCatalog, arguments: [String] = ProcessInfo.processInfo.arguments)
    {
        self.storage = storage
        let files = CreativeFiles(root: storage.root)
        collection = PersonalStore(files.shelf, initial: CreativeShelf())
        journal = PersonalStore(files.journal, initial: ColorJournal())
        self.catalog = catalog
        previews = PagePreviews(library: storage)
        #if DEBUG
            offersTestAds = !arguments.contains("-DappleDisableTestAds")
        #else
            offersTestAds = false
        #endif
    }

    var kit: BrushKit { catalog.kit }

    func refreshDay() {
        let date = Date()
        today = DailyPage.page(on: date)
        localDay = LocalDay(date)
    }

    func editKit(_ edit: (inout BrushKit) -> Void) {
        guard !busy, studio == nil else { return }
        var next = kit
        edit(&next)
        guard catalog.permits(next.appearance), next != kit else { return }
        catalog.kit = next
        saveSettings()
    }

    func saveSettings() {
        pending = kit
        guard settingsTask == nil else { return }
        savingSettings = true
        settingsTask = Task {
            let preferences = storage.preferences
            while let next = pending {
                pending = nil
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try preferences.save(next)
                    }.value
                    settingsIssue = false
                } catch { settingsIssue = true }
            }
            savingSettings = false
            settingsTask = nil
        }
    }

    func finishOpening(_ id: UUID) {
        // A previous animation can complete after a cancellation or retry.
        if opening?.id == id { opening = nil }
    }

    func open(_ page: Artwork, from origin: String? = nil, preview: OpeningPrint? = nil) {
        guard !busy, studio == nil, catalog.permits(page) else { return }
        editorOrigin = origin ?? selection.tab.rawValue
        let needsReview = catalog[page].needsReview
        opening = !needsReview && preview?.page == page ? preview : nil
        busy = true
        Task {
            defer { busy = false }
            await settingsTask?.value
            let library = storage, tools = kit, access = self.access
            do {
                let book = try await Task.detached(priority: .userInitiated) {
                    try OpenBook.load(page, from: library, kit: tools, access: access)
                }.value
                // A quick first tap can land before the launch task finishes.
                if !collection.loaded && !collection.unavailable { await collection.load() }
                let editor = Studio(book, personalPalettes: collection.value.palettes)
                if book.recovery == nil {
                    if preview == nil && !needsReview {
                        opening = OpeningPrint(page: page, image: book.cover, source: nil)
                    }
                    editor.open()
                } else {
                    opening = nil
                }
                studio = editor
            } catch {
                opening = nil
                showProblem(error, page: page)
            }
        }
    }

    func cancelRecovery() {
        guard let editor = studio, editor.recovery != nil, !editor.busy else { return }
        opening = nil
        studio = nil
    }

    func closed(_ editor: Studio) {
        guard editor === studio, !editor.editing, editor.recovery == nil, !busy else { return }
        busy = true
        let library = storage, page = editor.artwork
        Task {
            let summary = await Task.detached(priority: .userInitiated) { library.summary(page) }.value
            if summary != catalog[page] {
                await previews.refresh(page, summary: summary, cover: editor.cover)
            }
            let previous = catalog[page]
            catalog[page] = summary
            lastDisplays[page.id] = editor.gpu == nil || editor.softwareDisplay ? "Software" : "Metal"
            catalog.kit = editor.kit
            opening = nil
            studio = nil
            busy = false
            if settingsIssue { saveSettings() }
            if editor.changedMarks && previous.revision != summary.revision {
                let day = LocalDay()
                await collection.change { $0.record(page, before: previous, after: summary, day: day) }
            }
        }
    }

    func change(_ page: Artwork, _ edit: LibraryStorage.PageEdit) {
        guard !busy, studio == nil, catalog.permits(page) else { return }
        busy = true
        let library = storage, previous = catalog[page]
        let revision = previous.revision, access = self.access
        Task {
            defer { busy = false }
            do {
                catalog[page] = try await Task.detached(priority: .userInitiated) {
                    try library.change(
                        edit, guide: ArtResources.guide(for: page), revision: revision, access: access)
                }.value
                if edit == .finished(true) {
                    let result = catalog[page], day = LocalDay()
                    await collection.change { $0.record(page, before: previous, after: result, day: day) }
                }
            } catch {
                catalog[page] = await Task.detached { library.summary(page) }.value
                showProblem(error, page: page)
            }
        }
    }

    private func showProblem(_ error: Error, page: Artwork) {
        let detail: String
        switch error {
        case PageStoreError.newerFormat:
            detail = "This drawing needs a newer version of Gleam. Its files are unchanged."
        case PageStoreError.incompatiblePage:
            detail = "The save belongs to a different edition of the artwork. Its files are unchanged."
        case PageStoreError.recoveryRequired:
            detail = "Open the drawing to review the recoverable marks before changing this page."
        case PageStoreError.changedOnDisk:
            detail = "The saved drawing changed. Check the page before trying again."
        default:
            detail = "Gleam couldn’t read or save this page. Check available storage and try again."
        }
        problem = Problem(title: page.title, detail: detail)
    }

    /// Called only after the simulator has written and verified its receipt.
    func applyReward(_ item: Reward) {
        guard offersTestAds, reward == item, storage.receipts.contains(item) else { return }
        catalog.unlocked.insert(item)
        if let page = item.page { catalog[page] = storage.summary(page) }
    }
}
