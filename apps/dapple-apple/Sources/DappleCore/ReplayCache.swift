import Foundation

/// A single purgeable image per local book. The save itself never depends on
/// this file. Confirm the exact visible prefix and image before using either.
/// Replay the final strokes to rebuild fast undo on every launch.
struct ReplayCache {
    static let threshold = 64
    static let tailCount = 16
    private static let queue = DispatchQueue(label: "local.dapple.replay-cache", qos: .utility)
    let url: URL
    let artwork: Artwork

    init(url: URL, artwork: Artwork = .bakeryNap) {
        self.url = url
        self.artwork = artwork
    }

    /// Stream identities and every render input into a fixed-size digest.
    /// A second JSON representation of a long drawing can exceed the entire
    /// painting's memory budget. Changing the kernel requires a new cache tag.
    private func signature(_ document: Drawing, count: Int, pixels: Data) -> Data {
        var hash: UInt64 = 14_695_981_039_346_656_037
        func mix(_ word: UInt64) { hash = (hash ^ word) &* 1_099_511_628_211 }
        for mark in document.strokes.prefix(count) {
            withUnsafeBytes(of: mark.id.uuid) { bytes in
                for byte in bytes { mix(UInt64(byte)) }
            }
            let style = mark.style
            for byte in style.brush.rawValue.utf8 { mix(UInt64(byte)) }
            mix(UInt64(style.settings.size))
            mix(UInt64(style.settings.opacity))
            mix(UInt64(style.color))
            mix(style.erase ? 1 : 0)
            mix(UInt64(style.region ?? 0))
            mix(UInt64(mark.points.count))
            for point in mark.points {
                mix(UInt64(point.x.bitPattern))
                mix(UInt64(point.y.bitPattern))
                mix(UInt64(point.pressure.bitPattern))
            }
        }
        return Data("DPC2|\(count)|\(artwork.guideVersion)|\(hash)|\(pixels.dappleChecksum)\n".utf8)
    }

    func enqueue(_ pixels: Data, for document: Drawing, skippingLast tail: Int) {
        Self.queue.async { try? self.store(pixels, for: document, skippingLast: tail) }
    }

    func store(_ pixels: Data, for document: Drawing, skippingLast tail: Int = Self.tailCount) throws {
        guard document.cursor >= Self.threshold, (0...Self.tailCount).contains(tail),
            pixels.count == artwork.pixelWidth * artwork.pixelHeight * 4
        else { return }
        var file = pixels
        file.append(signature(document, count: document.cursor - tail, pixels: pixels))
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.write(to: url, options: .atomic)
    }

    @discardableResult
    func restore(_ document: Drawing, into surface: PaintSurface) -> Int {
        guard document.cursor >= Self.threshold - Self.tailCount, surface.guide.artwork == artwork,
            surface.guide.width == artwork.pixelWidth,
            surface.guide.height == artwork.pixelHeight,
            let handle = try? FileHandle(forReadingFrom: url)
        else { return 0 }
        defer { try? handle.close() }
        // Read at most the image, a bounded signature and one overflow byte.
        guard let file = try? handle.read(upToCount: surface.byteCount + 257),
            file.count > surface.byteCount, file.count <= surface.byteCount + 256
        else { return 0 }
        let trailer = file.dropFirst(surface.byteCount)
        let fields = String(decoding: trailer, as: UTF8.self).split(separator: "|")
        guard fields.count == 5, fields[0] == "DPC2", let count = Int(fields[1]),
            count >= Self.threshold - Self.tailCount, count <= document.cursor
        else { return 0 }
        let image = file.prefix(surface.byteCount)
        guard trailer.elementsEqual(signature(document, count: count, pixels: image)),
            surface.restore(image)
        else { return 0 }
        return count
    }
}
