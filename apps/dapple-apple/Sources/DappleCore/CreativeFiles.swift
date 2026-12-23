import Foundation

struct CreativeFiles: Sendable {
    let shelf: StudioFile<CreativeShelf>
    let journal: StudioFile<ColorJournal>

    init(root: URL) {
        shelf = StudioFile(root: root, name: "CreativeShelf", empty: CreativeShelf())
        journal = StudioFile(root: root, name: "PrivateJournal", empty: ColorJournal(), confidential: true)
    }
}

private let creativeFileLock = NSLock()

/// Each edit is a read/check/write transaction over one small metadata file.
/// No drawing, legacy preference or reward receipt participates. A failed
/// decode never initializes a replacement, including when a device is locked.
struct StudioFile<Value: Codable & Sendable & Equatable>: Sendable {
    struct Snapshot: Codable, Sendable, Equatable {
        let version: Int
        let revision: UInt64
        var value: Value
    }
    private struct Header: Decodable { let version: Int }

    let url: URL
    private let empty: Value
    private let confidential: Bool

    fileprivate init(root: URL, name: String, empty: Value, confidential: Bool = false) {
        url = root.appendingPathComponent(name, isDirectory: true).appendingPathComponent("data.json")
        self.empty = empty
        self.confidential = confidential
    }

    func load() throws -> Snapshot {
        creativeFileLock.lock()
        defer { creativeFileLock.unlock() }
        return try readUnlocked()
    }

    @discardableResult
    func update(expected: UInt64? = nil, _ edit: (inout Value) throws -> Void) throws -> Snapshot {
        creativeFileLock.lock()
        defer { creativeFileLock.unlock() }
        let current = try readUnlocked()
        guard expected == nil || expected == current.revision else { throw CreativeError.changed }
        var value = current.value
        try edit(&value)
        guard current.value != value else { return current }
        guard current.revision < .max else { throw CreativeError.newerFormat }
        let next = Snapshot(version: 1, revision: current.revision + 1, value: value)
        let data = try JSONEncoder().encode(next)
        var folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var options = Data.WritingOptions.atomic
        #if os(iOS)
            if confidential {
                var attributes = URLResourceValues()
                attributes.isExcludedFromBackup = true
                try folder.setResourceValues(attributes)
                // iOS Simulator lacks device passcode-backed Data Protection.
                #if !targetEnvironment(simulator)
                    try FileManager.default.setAttributes(
                        [.protectionKey: FileProtectionType.complete], ofItemAtPath: folder.path)
                    options.insert(.completeFileProtection)
                #endif
            }
        #endif
        try data.write(to: url, options: options)
        return next
    }

    private func readUnlocked() throws -> Snapshot {
        let data: Data
        do { data = try Data(contentsOf: url) } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile
        {
            return Snapshot(version: 1, revision: 0, value: empty)
        }
        let decoder = JSONDecoder()
        guard try decoder.decode(Header.self, from: data).version == 1 else { throw CreativeError.newerFormat }
        return try decoder.decode(Snapshot.self, from: data)
    }
}
