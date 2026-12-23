import Foundation
import Observation

/// Keep disk reads, JSON work and protection failures out of the drawing path.
/// A document that cannot be read stays read-only until it can be reopened.
@MainActor @Observable
final class PersonalStore<Value: Codable & Sendable & Equatable> {
    private let file: StudioFile<Value>
    private(set) var value: Value
    private(set) var loaded = false
    private(set) var unavailable = false
    private(set) var saving = false
    private(set) var message: String?
    @ObservationIgnored private var revision: UInt64 = 0
    @ObservationIgnored private var request = 0
    @ObservationIgnored private var writeTail: Task<Bool, Never>?

    init(_ file: StudioFile<Value>, initial: Value) {
        self.file = file
        value = initial
    }

    func load() async {
        let file = file
        request += 1
        let ticket = request
        do {
            let next = try await Task.detached { try file.load() }.value
            guard ticket == request else { return }
            guard next.revision >= revision else { throw CreativeError.changed }
            apply(next)
        } catch {
            guard ticket == request else { return }
            loaded = false
            unavailable = true
            message =
                "This collection couldn’t be read. Your files are unchanged. Unlock this device and try again."
        }
    }

    @discardableResult
    func change(_ edit: @Sendable @escaping (inout Value) throws -> Void) async -> Bool {
        // A final save or discard must be ordered after any pending
        // draft write. Neither waits on the main thread nor polls a flag.
        let prior = writeTail
        saving = true
        let next = Task {
            _ = await prior?.value
            return await commit(edit)
        }
        writeTail = next
        let success = await next.value
        if writeTail == next {
            writeTail = nil
            saving = false
        }
        return success
    }

    private func commit(_ edit: @Sendable @escaping (inout Value) throws -> Void) async -> Bool {
        if !loaded { await load() }
        guard loaded else { return false }
        let file = file, expected = revision
        request += 1
        do {
            let next = try await Task.detached(priority: .userInitiated) {
                try file.update(expected: expected, edit)
            }.value
            if next.revision >= revision { apply(next) }
            return true
        } catch let extra as CreativeAccess.Extra {
            message = "\(extra.rawValue) is a Premium option. Your changes are still here."
        } catch CreativeError.highlightLimit {
            message = "Choose up to three books. Unhighlight a book before adding another."
        } catch CreativeError.changed {
            await load()
            message = "This collection changed. Reopen the latest version before editing."
        } catch CreativeError.emptyEntry {
            message = "Choose a color, add a thought or pick a drawing first."
        } catch {
            message = "Couldn’t save. Check the available space and try again."
        }
        return false
    }

    private func apply(_ snapshot: StudioFile<Value>.Snapshot) {
        request += 1
        value = snapshot.value
        revision = snapshot.revision
        loaded = true
        unavailable = false
        message = nil
    }
}
