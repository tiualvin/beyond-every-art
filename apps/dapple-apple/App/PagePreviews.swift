import CoreGraphics
import Foundation
import ImageIO

/// Limit peak memory to one replay at a time. This actor only serves the
/// gallery. The live editor owns a different painting, guide and GPU texture.
actor PagePreviews {
    let library: LibraryStorage
    private let images = NSCache<NSString, CGImage>()
    private static let limit = 900

    init(library: LibraryStorage) {
        self.library = library
        images.totalCostLimit = 24 * 1024 * 1024
        images.countLimit = 16
    }

    private func key(_ page: Artwork, _ summary: PageSummary) -> NSString {
        "\(page.id)-\(summary.revision)-\(summary.needsReview)" as NSString
    }

    func clear() { images.removeAllObjects() }

    func thumbnail(
        for page: Artwork, summary: PageSummary, access: CreativeAccess = CreativeAccess()
    ) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        // Never show cached personal marks on a locked Premium teaser.
        if page.access == .premium && !access.premium { return Self.example(page) }
        let name = key(page, summary)
        if let image = images.object(forKey: name) { return image }
        let rendered = autoreleasepool { () -> CGImage? in
            // Moonlit Story is an illustrated example only until first edit.
            if !summary.personal
                && (summary.starter || !page.hasStarter
                    || (page == .moonlitStory && summary.revision == 0))
            {
                return Self.example(page)
            }
            do {
                try library.authorize(page, access: access)
                let (guide, layer) = try ArtResources.load(page)
                let opened = try PageStore(root: library.root, guide: guide).open()
                try Task.checkCancellation()
                let painting = try Painting(
                    guide: guide, document: opened.drawing, cacheLimit: 0,
                    replayCache: opened.recovery == nil ? library.replayCache(page) : nil)
                return Self.resize(try ArtResources.cover(painting, printLayer: layer), for: page)
            } catch { return nil }
        }
        if let rendered { remember(rendered, name: name) }
        return rendered
    }

    /// Reuse the verified pixels from the closing editor instead of replaying
    /// a long drawing just to update the visible cover.
    func refresh(_ page: Artwork, summary: PageSummary, cover: CGImage) {
        guard summary.revision != 0, !summary.needsReview, let resized = Self.resize(cover, for: page) else {
            return
        }
        remember(resized, name: key(page, summary))
    }

    private func remember(_ image: CGImage, name: NSString) {
        images.setObject(image, forKey: name, cost: image.bytesPerRow * image.height)
    }

    private static func example(_ page: Artwork) -> CGImage? {
        guard let url = Bundle.main.url(forResource: page.id, withExtension: page.imageExtension),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func resize(_ cover: CGImage, for page: Artwork) -> CGImage? {
        let area = page.illustration.applying(
            CGAffineTransform(scaleX: CGFloat(Artwork.scale), y: CGFloat(Artwork.scale)))
        guard let image = cover.cropping(to: area) else { return nil }
        let scale = min(1, CGFloat(limit) / max(area.width, area.height))
        let width = Int((area.width * scale).rounded())
        let height = Int((area.height * scale).rounded())
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}

extension PagePreviews {
    /// Work on the preview actor, never the editor surface or its input queue.
    func palette(for page: Artwork, summary: PageSummary, access: CreativeAccess) -> [UInt32] {
        guard summary.finished, !summary.needsReview,
            let image = thumbnail(for: page, summary: summary, access: access),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return [] }
        let side = 80
        var bytes = Array(repeating: UInt8(255), count: side * side * 4)
        return bytes.withUnsafeMutableBytes { (data: UnsafeMutableRawBufferPointer) -> [UInt32] in
            let bitmap = CGBitmapInfo.byteOrder32Big.union(
                CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))
            guard let buffer = data.baseAddress,
                let context = CGContext(
                    data: buffer, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                    space: space, bitmapInfo: bitmap.rawValue)
            else { return [] }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            let pixels: [UInt32] = stride(from: 0, to: data.count, by: 4).map { i in
                let red = UInt32(data[i]) << 16
                let green = UInt32(data[i + 1]) << 8
                return red | green | UInt32(data[i + 2])
            }
            return PaletteWorkshop.extract(pixels)
        }
    }
}
