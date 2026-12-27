import Foundation

enum Reward: String, CaseIterable, Identifiable, Sendable {
    case moonriseCove = "moonrise-cove", daybreakPeaks = "daybreak-peaks"
    case dawnAndDusk = "dawn-and-dusk"
    var id: String { rawValue }
    var page: Artwork? { Artwork.page(id: rawValue) }
    var title: String { page?.title ?? "Dawn & Dusk" }
}

/// Test receipts are private to this native book. A preference reset or a
/// failed save in one page must never lose another page's earned access.
struct TestReceipts: Sendable {
    let root: URL
    private func url(_ reward: Reward) -> URL {
        root.appendingPathComponent("TestRewards-v1", isDirectory: true)
            .appendingPathComponent(reward.id + ".receipt")
    }

    private func bytes(_ reward: Reward) -> Data {
        Data("Dapple/reward-simulation/1/\(reward.id)/complete\n".utf8)
    }

    func contains(_ reward: Reward) -> Bool {
        (try? Data(contentsOf: url(reward))) == bytes(reward)
    }

    var unlocked: Set<Reward> { Set(Reward.allCases.filter(contains)) }

    fileprivate func commit(_ reward: Reward) throws {
        let path = url(reward)
        try FileManager.default.createDirectory(
            at: path.deletingLastPathComponent(),
            withIntermediateDirectories: true)
        try bytes(reward).write(to: path, options: .atomic)
        guard contains(reward) else { throw CocoaError(.fileWriteUnknown) }
    }
}

/// The test ad has no timer-based grant, tracking or third-party SDK. Only
/// the completion event from the current foreground attempt can write a receipt.
struct RewardSimulation: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        case offer, playing(UUID), skipped, interrupted, failed, storageError, unlocked
    }
    enum Outcome { case skip, error, complete }
    let reward: Reward
    private(set) var phase: Phase = .offer

    @discardableResult
    mutating func start() -> UUID? {
        if case .playing = phase { return nil }
        guard phase != .unlocked else { return nil }
        let id = UUID()
        phase = .playing(id)
        return id
    }

    mutating func cancel() {
        if case .playing = phase { phase = .interrupted }
    }

    @discardableResult
    mutating func finish(_ outcome: Outcome, attempt: UUID, active: Bool, receipts: TestReceipts) -> Bool {
        guard phase == .playing(attempt) else { return false }
        guard active else { cancel(); return false }
        switch outcome {
        case .skip: phase = .skipped
        case .error: phase = .failed
        case .complete:
            do {
                try receipts.commit(reward)
                phase = .unlocked
                return true
            } catch {
                phase = .storageError
            }
        }
        return false
    }
}
