import Foundation

struct OpenedPage {
    let drawing: Drawing
    let recovery: Recovery?

    struct Recovery: Equatable {
        let previousSnapshot: Bool
        let skipped: Int
    }
}

enum PageStoreError: Error, Equatable {
    case newerFormat, incompatiblePage, unreadable, recoveryRequired, changedOnDisk, invalidMark
}

/// Confined to one serial I/O queue. A commit writes immutable, individually
/// checked strokes first, then atomically switches a small index. A prior
/// generation remains available independently of the current index.
final class PageStore {
    private struct Entry: Codable {
        let id: UUID
        let checksum: UInt64
    }

    private struct Header: Codable {
        let format: Int
        let page: String
        let guide: String
    }

    private struct Index: Codable {
        let header: Header
        let entries: [Entry]
        let cursor: Int
        let starter: Bool
        let checksum: UInt64

        init(entries: [Entry], drawing: Drawing) {
            header = Header(format: 1, page: BakeryNap.id, guide: BakeryNap.guideVersion)
            self.entries = entries
            cursor = drawing.cursor
            starter = drawing.starter
            checksum = Self.digest(entries, cursor: drawing.cursor, starter: drawing.starter)
        }

        /// Cover the history order, redo cursor and starter switch, including
        /// damage that still parses as plausible JSON. Use a fixed byte order
        /// independent of Foundation's whitespace and escaping choices.
        private static func digest(_ entries: [Entry], cursor: Int, starter: Bool) -> UInt64 {
            var data = Data(capacity: 9 + 24 * entries.count)
            var offset = UInt64(cursor).littleEndian
            withUnsafeBytes(of: &offset) { data.append(contentsOf: $0) }
            data.append(starter ? 1 : 0)
            for entry in entries {
                var uuid = entry.id.uuid
                var hash = entry.checksum.littleEndian
                withUnsafeBytes(of: &uuid) { data.append(contentsOf: $0) }
                withUnsafeBytes(of: &hash) { data.append(contentsOf: $0) }
            }
            return data.dappleChecksum
        }

        var valid: Bool {
            (0...entries.count).contains(cursor)
                && checksum == Self.digest(entries, cursor: cursor, starter: starter)
        }
    }

    private struct Container: Decodable {
        struct Version: Decodable { let format: Int }
        let header: Version
    }

    private let root: URL
    private let manager = FileManager.default
    private let guide: RegionGuide
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var directory: URL { root.appendingPathComponent(BakeryNap.id, isDirectory: true) }
    private var current: URL { directory.appendingPathComponent("page.json") }
    private var previous: URL { directory.appendingPathComponent("previous.json") }
    private var marks: URL { directory.appendingPathComponent("marks", isDirectory: true) }
    private var tools: URL { root.appendingPathComponent("tools-v1.json") }
    private var entries: [UUID: Entry] = [:]
    private var currentBytes: Data?
    private var lastValidBytes: Data?
    private var previousIDs = Set<UUID>()
    private var currentIDs = Set<UUID>()
    private var writable = false
    private var pendingRecovery: Drawing?

    init(root: URL, guide: RegionGuide) {
        self.root = root
        self.guide = guide
        encoder.outputFormatting = [.sortedKeys]
    }

    private func markURL(_ id: UUID) -> URL {
        marks.appendingPathComponent(id.uuidString + ".stroke")
    }

    private func read(_ url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) } catch let error as CocoaError
            where error.code == .fileReadNoSuchFile
        { return nil }
    }

    private func decodeIndex(_ bytes: Data?) throws -> Index? {
        guard let bytes else { return nil }
        // Detect a future envelope before asking the v1 decoder to interpret
        // the payload. Never replace a newer file with an older backup.
        guard let envelope = try? decoder.decode(Container.self, from: bytes) else {
            // A complete, differently versioned document is not a torn save.
            // Even an explicit recovery must never replace one by accident.
            if let value = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                value["version"] != nil || value["format"] != nil
            {
                throw PageStoreError.incompatiblePage
            }
            return nil
        }
        guard envelope.header.format == 1 else { throw PageStoreError.newerFormat }
        guard let index = try? decoder.decode(Index.self, from: bytes) else { return nil }
        guard index.header.page == BakeryNap.id, index.header.guide == BakeryNap.guideVersion else {
            throw PageStoreError.incompatiblePage
        }
        return index.valid ? index : nil
    }

    func open() throws -> OpenedPage {
        writable = false
        pendingRecovery = nil
        entries.removeAll()
        currentIDs.removeAll()
        previousIDs.removeAll()
        currentBytes = try read(current)
        lastValidBytes = nil
        let previousBytes = try read(previous)
        let main = try decodeIndex(currentBytes)
        let backup = try decodeIndex(previousBytes)
        guard let index = main ?? backup else {
            // Absence is different from corruption, unreadable storage or an
            // interrupted save that left unindexed strokes.
            guard currentBytes == nil, previousBytes == nil else { throw PageStoreError.unreadable }
            if manager.fileExists(atPath: marks.path),
                try manager.contentsOfDirectory(atPath: marks.path).contains(where: { $0.hasSuffix(".stroke") })
            {
                throw PageStoreError.unreadable
            }
            writable = true
            return OpenedPage(drawing: Drawing(), recovery: nil)
        }
        var valid: [Stroke] = []
        var cursor = 0
        for (i, entry) in index.entries.enumerated() {
            guard entries[entry.id] == nil,
                let bytes = try read(markURL(entry.id)),
                bytes.dappleChecksum == entry.checksum,
                let stroke = try? decoder.decode(Stroke.self, from: bytes),
                stroke.id == entry.id, stroke.valid(in: guide)
            else { continue }
            entries[entry.id] = entry
            valid.append(stroke)
            if i < index.cursor { cursor += 1 }
        }
        let drawing = Drawing(strokes: valid, cursor: cursor, starter: index.starter)
        let skipped = index.entries.count - valid.count
        let recovery: OpenedPage.Recovery?
        currentIDs = Set(entries.keys)
        previousIDs = Set(backup?.entries.map(\.id) ?? [])
        if main == nil || skipped > 0 {
            pendingRecovery = drawing
            recovery = .init(previousSnapshot: main == nil, skipped: skipped)
        } else {
            writable = true
            lastValidBytes = currentBytes
            recovery = nil
        }
        return OpenedPage(drawing: drawing, recovery: recovery)
    }

    /// Only the explicit recovery action permits a write. Copy every original
    /// file first, including unreadable marks, and leave it out of future GC.
    func keepRecoveredCopy() throws {
        guard let drawing = pendingRecovery else { throw PageStoreError.recoveryRequired }
        guard try read(current) == currentBytes else { throw PageStoreError.changedOnDisk }
        let archive = root.appendingPathComponent("Recovery", isDirectory: true)
        try manager.createDirectory(at: archive, withIntermediateDirectories: true)
        try manager.copyItem(at: directory, to: archive.appendingPathComponent(UUID().uuidString))
        writable = true
        do {
            try save(drawing)
            pendingRecovery = nil
        } catch {
            writable = false
            throw error
        }
    }

    func save(_ drawing: Drawing) throws {
        guard writable else { throw PageStoreError.recoveryRequired }
        guard try read(current) == currentBytes else { throw PageStoreError.changedOnDisk }
        try manager.createDirectory(at: marks, withIntermediateDirectories: true)
        if currentBytes == nil, pendingRecovery == nil, try read(previous) == nil {
            // If the very first save is interrupted while writing a mark,
            // recovery can still distinguish this book from an empty install.
            let empty = try encoder.encode(Index(entries: [], drawing: Drawing()))
            try empty.write(to: previous, options: .atomic)
        }
        var list: [Entry] = []
        list.reserveCapacity(drawing.strokes.count)
        for stroke in drawing.strokes {
            if let existing = entries[stroke.id] {
                list.append(existing)
                continue
            }
            guard stroke.valid(in: guide) else { throw PageStoreError.invalidMark }
            let bytes = try encoder.encode(stroke)
            let url = markURL(stroke.id)
            if let existing = try read(url) {
                guard bytes == existing else { throw PageStoreError.changedOnDisk }
            } else {
                try bytes.write(to: url, options: .atomic)
            }
            let entry = Entry(id: stroke.id, checksum: bytes.dappleChecksum)
            entries[stroke.id] = entry
            list.append(entry)
        }
        let data = try encoder.encode(Index(entries: list, drawing: drawing))
        if data == currentBytes && lastValidBytes != nil { return }
        try (lastValidBytes ?? data).write(to: previous, options: .atomic)
        try data.write(to: current, options: .atomic)

        // Only collect stroke files that fell out of *both* committed
        // generations. Never inspect unrelated folders or legacy saves.
        let newIDs = Set(list.map(\.id))
        let expired = previousIDs.subtracting(currentIDs).subtracting(newIDs)
        previousIDs = lastValidBytes == nil ? newIDs : currentIDs
        currentIDs = newIDs
        currentBytes = data
        lastValidBytes = data
        for id in expired {
            entries.removeValue(forKey: id)
            try? manager.removeItem(at: markURL(id))
        }
    }

    func loadKit() -> BrushKit {
        guard let bytes = try? read(tools),
            let kit = try? decoder.decode(BrushKit.self, from: bytes)
        else { return BrushKit() }
        return kit.sanitized
    }

    func saveKit(_ kit: BrushKit) throws {
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        try encoder.encode(kit.sanitized).write(to: tools, options: .atomic)
    }
}
