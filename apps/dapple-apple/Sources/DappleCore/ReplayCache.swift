import Foundation

/// A single purgeable image per local book. The save itself never depends on
/// this file. Confirm the exact visible prefix and image before using either.
/// Replay the final strokes to rebuild fast undo on every launch.
struct ReplayCache {
    static let threshold = 64
    static let tailCount = 16
    private static let queue = DispatchQueue(label: "local.dapple.replay-cache", qos: .utility)
    let url: URL

    private func signature(_ document: Drawing, pixels: Data) throws -> Data {
        let prefix = document.strokes.prefix(document.cursor - Self.tailCount)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let marks = try encoder.encode(Array(prefix)).dappleChecksum
        let version = BakeryNap.guideVersion
        return Data("DPC1|\(version)|\(prefix.count)|\(marks)|\(pixels.dappleChecksum)\n".utf8)
    }

    func enqueue(_ pixels: Data, for document: Drawing) {
        Self.queue.async { try? self.store(pixels, for: document) }
    }

    func store(_ pixels: Data, for document: Drawing) throws {
        guard document.cursor >= Self.threshold,
            pixels.count == BakeryNap.width * BakeryNap.height * 4
        else { return }
        var file = pixels
        file.append(try signature(document, pixels: pixels))
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.write(to: url, options: .atomic)
    }

    @discardableResult
    func restore(_ document: Drawing, into surface: PaintSurface) -> Int {
        guard document.cursor >= Self.threshold, surface.guide.width == BakeryNap.width,
            surface.guide.height == BakeryNap.height,
            let file = try? Data(contentsOf: url, options: .mappedIfSafe),
            file.count > surface.byteCount, file.count <= surface.byteCount + 256
        else { return 0 }
        let image = file.prefix(surface.byteCount)
        guard let expected = try? signature(document, pixels: image),
            file.dropFirst(surface.byteCount).elementsEqual(expected),
            surface.restore(image)
        else { return 0 }
        return document.cursor - Self.tailCount
    }
}
