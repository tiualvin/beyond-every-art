import Foundation

protocol PageWriting: AnyObject {
    func save(_ drawing: Drawing) throws
    func saveKit(_ kit: BrushKit) throws
}
extension PageStore: PageWriting {}

/// Bound the I/O backlog to one active write and the newest immutable value.
/// Commits arrive on the main actor. The private queue performs all disk I/O.
@MainActor
final class SaveQueue {
    struct Status: Equatable {
        var busy = false
        var pageFailed = false
        var settingsFailed = false
    }

    private let disk: PageWriting
    private let queue = DispatchQueue(label: "local.dapple.write", qos: .utility)
    private var page: Drawing?
    private var kit: BrushKit?
    private var timer: Task<Void, Never>?
    private(set) var status = Status()
    var changed: ((Status) -> Void)?

    init(store: PageWriting) { disk = store }

    func enqueue(page latest: Drawing? = nil, kit tools: BrushKit? = nil) {
        if let latest {
            page = latest
            status.pageFailed = false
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

    func flush() {
        timer?.cancel()
        timer = nil
        guard !status.busy else { return }
        let pageWrite = status.pageFailed ? nil : page
        let kitWrite = status.settingsFailed ? nil : kit
        guard pageWrite != nil || kitWrite != nil else { changed?(status); return }
        if pageWrite != nil { page = nil }
        if kitWrite != nil { kit = nil }
        status.busy = true
        changed?(status)
        queue.async { [disk, self] in
            let badPage: Bool
            do {
                if let pageWrite { try disk.save(pageWrite) }
                badPage = false
            } catch { badPage = true }
            let badKit: Bool
            do {
                if let kitWrite { try disk.saveKit(kitWrite) }
                badKit = false
            } catch { badKit = true }
            DispatchQueue.main.async {
                // Prefer a more recent value if a write failed during a burst.
                if badPage && self.page == nil {
                    self.page = pageWrite
                    self.status.pageFailed = true
                }
                if badKit && self.kit == nil {
                    self.kit = kitWrite
                    self.status.settingsFailed = true
                }
                self.status.busy = false
                self.flush()
            }
        }
    }

    func retry() {
        status.pageFailed = false
        status.settingsFailed = false
        flush()
    }
}
