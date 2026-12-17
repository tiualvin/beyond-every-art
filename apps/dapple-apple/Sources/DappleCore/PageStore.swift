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

/// Each store has a single owner. The loading task transfers the open store
/// to PageWriter. A commit writes immutable, individually checked strokes
/// first, then atomically switches a small index. A previous generation
/// remains available independently of the current index.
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
        private enum Keys: String, CodingKey { case header, version, format }
        private enum Fields: String, CodingKey { case page, guide, format, version }

        init(from decoder: Decoder) throws {
            let body = try decoder.container(keyedBy: Keys.self)
            guard !body.contains(.version), !body.contains(.format),
                let header = try? body.nestedContainer(keyedBy: Fields.self, forKey: .header),
                !header.contains(.version), let format = try? header.decode(Int.self, forKey: .format)
            else { throw PageStoreError.incompatiblePage }
            guard format == 1 else { throw PageStoreError.newerFormat }
            guard (try? header.decode(String.self, forKey: .page)) == BakeryNap.id,
                (try? header.decode(String.self, forKey: .guide)) == BakeryNap.guideVersion
            else { throw PageStoreError.incompatiblePage }
        }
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
    private var previousBytes: Data?
    private var recoveryArchive: URL?
    private var unfinished = Set<UUID>()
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
        // Validate the identity without relying on the shape of the payload.
        // An unfamiliar envelope must not be replaced by a familiar backup.
        do {
            _ = try decoder.decode(Container.self, from: bytes)
        } catch let error as PageStoreError {
            throw error
        } catch {
            if (try? JSONSerialization.jsonObject(with: bytes, options: .fragmentsAllowed)) != nil {
                throw PageStoreError.incompatiblePage
            }
            return nil
        }
        guard let index = try? decoder.decode(Index.self, from: bytes) else { return nil }
        return index.valid ? index : nil
    }

    private func checkIndexes() throws {
        guard try read(current) == currentBytes, try read(previous) == previousBytes
        else { throw PageStoreError.changedOnDisk }
    }

    /// Verify the marks when accepting recovery or closing a book. Do not
    /// reread an entire document on each new brush stroke.
    func verifySavedPage() throws {
        try checkIndexes()
        for id in currentIDs {
            guard let entry = entries[id], let bytes = try read(markURL(id)),
                bytes.dappleChecksum == entry.checksum
            else { throw PageStoreError.changedOnDisk }
        }
    }

    private func readMark(_ url: URL) throws -> Data? {
        do { return try read(url) } catch {
            // A directory where a stroke belongs is one corrupt mark. Other
            // errors, such as temporarily inaccessible files, must still stop
            // the open so a protected mark cannot be silently omitted.
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return nil }
            throw error
        }
    }

    func open() throws -> OpenedPage {
        writable = false
        pendingRecovery = nil
        recoveryArchive = nil
        unfinished.removeAll()
        entries.removeAll()
        currentIDs.removeAll()
        previousIDs.removeAll()
        currentBytes = try read(current)
        lastValidBytes = nil
        previousBytes = try read(previous)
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
                let bytes = try readMark(markURL(entry.id)),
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
        try verifySavedPage()
        if let prior = recoveryArchive {
            let copy = prior.appendingPathComponent("marks")
            guard manager.fileExists(atPath: prior.path),
                (!manager.fileExists(atPath: marks.path) && !manager.fileExists(atPath: copy.path))
                    || manager.contentsEqual(atPath: marks.path, andPath: copy.path)
            else { throw PageStoreError.changedOnDisk }
        } else {
            let archive = root.appendingPathComponent("Recovery", isDirectory: true)
            try manager.createDirectory(at: archive, withIntermediateDirectories: true)
            let id = UUID().uuidString
            let staging = archive.appendingPathComponent(".\(id).partial")
            let complete = archive.appendingPathComponent(id)
            do {
                try manager.copyItem(at: directory, to: staging)
                try manager.moveItem(at: staging, to: complete)
                recoveryArchive = complete
            } catch {
                try? manager.removeItem(at: staging)
                throw error
            }
        }
        writable = true
        do {
            try verifySavedPage()
            try save(drawing)
            pendingRecovery = nil
            recoveryArchive = nil
        } catch {
            writable = false
            throw error
        }
    }

    private func updatePrevious(_ data: Data) throws {
        guard previousBytes != data else { return }
        try data.write(to: previous, options: .atomic)
        previousBytes = data
    }

    func save(_ drawing: Drawing) throws {
        guard writable else { throw PageStoreError.recoveryRequired }
        try checkIndexes()
        var list: [Entry] = []
        var newIDs = Set<UUID>()
        var pending: [(Entry, Data)] = []
        list.reserveCapacity(drawing.strokes.count)
        newIDs.reserveCapacity(drawing.strokes.count)
        for stroke in drawing.strokes {
            guard newIDs.insert(stroke.id).inserted else { throw PageStoreError.invalidMark }
            if let existing = entries[stroke.id] {
                list.append(existing)
                continue
            }
            guard stroke.valid(in: guide) else { throw PageStoreError.invalidMark }
            let bytes = try encoder.encode(stroke)
            let entry = Entry(id: stroke.id, checksum: bytes.dappleChecksum)
            pending.append((entry, bytes))
            list.append(entry)
        }
        let data = try encoder.encode(Index(entries: list, drawing: drawing))
        if data == currentBytes && lastValidBytes != nil && unfinished.isEmpty { return }
        try manager.createDirectory(at: marks, withIntermediateDirectories: true)
        if currentBytes == nil, pendingRecovery == nil {
            // An interrupted first save still has an ordered, checksummed
            // description of the intended page. Recovery skips unwritten marks.
            try updatePrevious(data)
        }
        for (entry, bytes) in pending {
            let url = markURL(entry.id)
            if let existing = try read(url) {
                guard bytes == existing else { throw PageStoreError.changedOnDisk }
            } else {
                try bytes.write(to: url, options: .atomic)
                unfinished.insert(entry.id)
            }
            entries[entry.id] = entry
        }
        try checkIndexes()
        try updatePrevious(lastValidBytes ?? data)
        try data.write(to: current, options: .atomic)

        // Collect only native files that fell out of both committed
        // generations, including abandoned marks from a failed attempt.
        let expired = previousIDs.union(unfinished).subtracting(currentIDs).subtracting(newIDs)
        unfinished.removeAll(keepingCapacity: true)
        previousIDs = lastValidBytes == nil ? newIDs : currentIDs
        currentIDs = newIDs
        currentBytes = data
        lastValidBytes = data
        for id in expired {
            guard let entry = entries.removeValue(forKey: id),
                let bytes = try? read(markURL(id)), bytes.dappleChecksum == entry.checksum
            else { continue }
            try? manager.removeItem(at: markURL(id))
        }
    }

    /// Use a unique temporary native book for a user-requested Files export.
    /// Nothing here shares paths or indexes with the live document.
    static func makeBackup(_ page: Drawing, kit: BrushKit, guide: RegionGuide) throws -> URL {
        let manager = FileManager.default
        let parent = manager.temporaryDirectory.appendingPathComponent("Dapple-copy-" + UUID().uuidString)
        let folder = parent.appendingPathComponent(BakeryNap.title, isDirectory: true)
        try manager.createDirectory(at: parent, withIntermediateDirectories: false)
        do {
            let copy = PageStore(root: folder, guide: guide)
            _ = try copy.open()
            try copy.save(page)
            try copy.saveKit(kit)
            try copy.verifySavedPage()
            return folder
        } catch {
            try? manager.removeItem(at: parent)
            throw error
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
