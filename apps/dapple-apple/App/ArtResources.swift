import CoreGraphics
import Foundation
import ImageIO

enum ArtResources {
    enum Failure: Error { case assetMissing, decoding }

    static func guide(for artwork: Artwork, bundle: Bundle = .main) throws -> RegionGuide {
        guard let regions = bundle.url(forResource: artwork.id, withExtension: "regions") else {
            throw Failure.assetMissing
        }
        return try RegionGuide(artwork: artwork, data: Data(contentsOf: regions))
    }

    static func load(_ artwork: Artwork = .bakeryNap, bundle: Bundle = .main) throws -> (RegionGuide, PrintLayer) {
        let guide = try guide(for: artwork, bundle: bundle)
        guard let url = bundle.url(forResource: artwork.id, withExtension: artwork.imageExtension) else {
            throw Failure.assetMissing
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw Failure.decoding }
        var pixels = [UInt8](repeating: 0, count: guide.width * guide.height * 4)
        try pixels.withUnsafeMutableBytes { bytes in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: guide.width, height: guide.height,
                    bitsPerComponent: 8, bytesPerRow: guide.width * 4,
                    space: colorSpace, bitmapInfo: bitmap.rawValue)
            else {
                throw Failure.decoding
            }
            let scale = CGFloat(guide.scale)
            context.scaleBy(x: scale, y: scale)
            context.interpolationQuality = .high
            context.draw(image, in: artwork.illustration)
        }
        return (guide, PrintLayer(pixels: pixels, guide: guide))
    }

    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private static let bitmap = CGBitmapInfo.byteOrder32Big.union(
        CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue))

    static func image(_ data: Data, width: Int = BakeryNap.width, height: Int = BakeryNap.height) -> CGImage? {
        guard data.count == width * height * 4, let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: colorSpace, bitmapInfo: bitmap, provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }

    static func cover(_ page: Painting, printLayer: PrintLayer) throws -> CGImage {
        let data = page.surface.composite(with: printLayer, starter: page.document.starter)
        guard let image = image(data, width: page.surface.guide.width, height: page.surface.guide.height) else {
            throw Failure.decoding
        }
        return image
    }
}
