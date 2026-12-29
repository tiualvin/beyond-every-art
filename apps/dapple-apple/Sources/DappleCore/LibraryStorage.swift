import Foundation

/// The gallery consults the same native indexes as the editor. No second
/// database is needed to decide which page to resume after a cold launch.
struct LibraryStorage: Sendable {
    let root: URL
    var receipts: TestReceipts { TestReceipts(root: root) }
    var preferences: ToolPreferences { ToolPreferences(root: root) }

    enum PageEdit: Equatable { case starter(Bool), finished(Bool) }
    enum Failure: Error { case unavailable, invalidAction }

    static func device(
        arguments: [String] = ProcessInfo.processInfo.arguments, base: URL? = nil
    ) throws -> LibraryStorage {
        let parent =
            try base
            ?? FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        if let i = arguments.firstIndex(of: "-DappleTestBook") {
            #if DEBUG
                guard i + 1 < arguments.count, let id = UUID(uuidString: arguments[i + 1]) else {
                    throw PageStoreError.incompatiblePage
                }
                return LibraryStorage(
                    root: parent.appendingPathComponent("DappleTestBooks")
                        .appendingPathComponent(id.uuidString))
            #else
                // A UI test must never fall through to real drawings.
                throw PageStoreError.incompatiblePage
            #endif
        }
        return LibraryStorage(root: parent.appendingPathComponent("DappleApple-v1", isDirectory: true))
    }

    func load() -> GalleryCatalog {
        var result = GalleryCatalog(kit: preferences.load(), unlocked: receipts.unlocked)
        if !result.permits(result.kit.appearance) { result.kit.appearance = .system }
        for page in Artwork.all where page.access == .premium || result.permits(page) {
            result[page] = summary(page)
        }
        return result
    }

    func summary(_ artwork: Artwork) -> PageSummary {
        PageStore.summary(root: root, artwork: artwork)
    }

    func authorize(_ artwork: Artwork, access: CreativeAccess = CreativeAccess()) throws {
        guard Artwork.page(id: artwork.id) == artwork,
            artwork.access.permits(access, earned: receipts.contains)
        else { throw Failure.unavailable }
    }

    func replayCache(_ artwork: Artwork) -> ReplayCache? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first.map {
            ReplayCache(
                url: $0.appendingPathComponent("DappleApple-v1", isDirectory: true)
                    .appendingPathComponent(root.lastPathComponent + "-" + artwork.id + ".pigment"),
                artwork: artwork)
        }
    }

    /// Run off the main thread, only when the editor is closed. Reading the
    /// full document prevents a menu command from accepting partial recovery.
    func change(
        _ action: PageEdit, guide: RegionGuide, revision: UInt64, access: CreativeAccess = CreativeAccess()
    ) throws -> PageSummary {
        let artwork = guide.artwork
        try authorize(artwork, access: access)
        let store = PageStore(root: root, guide: guide)
        let book = try store.open()
        guard book.recovery == nil else { throw PageStoreError.recoveryRequired }
        guard summary(artwork).revision == revision else { throw PageStoreError.changedOnDisk }
        var drawing = book.drawing
        switch action {
        case .starter(let enabled):
            guard artwork.hasStarter else { throw Failure.invalidAction }
            drawing.starter = enabled
            drawing.finished = false
        case .finished(let enabled):
            guard drawing.started || drawing.starter else { throw Failure.invalidAction }
            drawing.finished = enabled
        }
        try store.save(drawing)
        try store.verifySavedPage()
        return summary(artwork)
    }
}
