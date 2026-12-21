import Foundation

protocol PageWriting: Actor {
    func save(_ drawing: Drawing) async throws
    func saveKit(_ kit: BrushKit) throws
    func verifySavedPage() throws
}

/// Opening a book uses synchronous I/O on the loading task. Once opened,
/// transfer its mutable store to one actor for saves, checks and recovery.
actor PageWriter: PageWriting {
    private let store: PageStore

    init(_ store: sending PageStore) { self.store = store }

    func save(_ drawing: Drawing) throws { try store.save(drawing) }
    func saveKit(_ kit: BrushKit) throws { try store.saveKit(kit) }
    func verifySavedPage() throws { try store.verifySavedPage() }
    func keepRecoveredCopy() throws { try store.keepRecoveredCopy() }
}

/// Bound the I/O backlog to one active write and the newest immutable value.
/// Commits arrive on the main actor. The writer actor performs all disk I/O.
@MainActor
final class SaveQueue {
    struct Status: Equatable {
        var busy = false
        var pageFailed = false
        var conflict = false
        var settingsFailed = false
    }

    private let disk: any PageWriting
    private var page: Drawing?
    private var kit: BrushKit?
    private var verificationPending = false
    private var timer: Task<Void, Never>?
    private(set) var status = Status()
    var changed: ((Status) -> Void)?

    init(store: any PageWriting) { disk = store }

    func enqueue(page latest: Drawing? = nil, kit tools: BrushKit? = nil) {
        if let latest {
            page = latest
            if !status.conflict { status.pageFailed = false }
        }
        if let tools {
            kit = tools
            status.settingsFailed = false
        }
        if latest != nil {
            flush()
        } else {
            timer?.cancel()
            timer = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 250_000_000) } catch { return }
                self?.flush()
            }
        }
    }

    func flush(verify: Bool = false) {
        if verify { verificationPending = true }
        timer?.cancel()
        timer = nil
        guard !status.busy else { return }
        let pageWrite = status.pageFailed ? nil : page
        let kitWrite = status.settingsFailed ? nil : kit
        let verifyPage = verificationPending && !status.pageFailed
        guard pageWrite != nil || kitWrite != nil || verifyPage else { changed?(status); return }
        if verifyPage { verificationPending = false }
        if pageWrite != nil { page = nil }
        if kitWrite != nil { kit = nil }
        status.busy = true
        changed?(status)
        Task(priority: .utility) {
            let badPage: Bool, conflict: Bool
            do {
                if let pageWrite { try await disk.save(pageWrite) }
                if verifyPage { try await disk.verifySavedPage() }
                badPage = false
                conflict = false
            } catch {
                badPage = true
                conflict = (error as? PageStoreError) == .changedOnDisk
            }
            let badKit: Bool
            do {
                if let kitWrite { try await disk.saveKit(kitWrite) }
                badKit = false
            } catch { badKit = true }
            // Prefer a more recent value if a write failed during a burst.
            if badPage {
                if verifyPage { self.verificationPending = true }
                if self.page == nil || conflict {
                    if self.page == nil { self.page = pageWrite }
                    self.status.pageFailed = true
                    self.status.conflict = conflict
                }
            }
            if badKit && self.kit == nil {
                self.kit = kitWrite
                self.status.settingsFailed = true
            }
            self.status.busy = false
            self.flush()
        }
    }

    func retry() {
        status.pageFailed = false
        status.conflict = false
        status.settingsFailed = false
        flush()
    }
}
