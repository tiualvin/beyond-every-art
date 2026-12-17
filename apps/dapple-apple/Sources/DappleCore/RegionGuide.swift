import Foundation

/// Built once by Scripts/bake-regions.mjs. The same texel is used for a
/// contact, a replay and an eraser. Zero is outside, 255 is printed linework.
struct RegionGuide {
    static let line: UInt8 = 255
    let artwork: Artwork
    let width: Int
    let height: Int
    let scale: Int
    let labels: [UInt8]
    let count: Int

    enum Error: Swift.Error { case invalidGuide }

    init(bakery data: Data) throws {
        try self.init(artwork: .bakeryNap, data: data)
    }

    init(artwork: Artwork, data: Data) throws {
        self.artwork = artwork
        // A mismatched raster must never change the boundary of a saved mark.
        guard data.count > 42, (data.count - 42).isMultiple(of: 3),
            data.prefix(4).elementsEqual("DPR1".utf8),
            data.dappleChecksum == artwork.rasterChecksum
        else { throw Error.invalidGuide }
        let bytes = Array(data)
        width = Int(bytes[4]) + 256 * Int(bytes[5])
        height = Int(bytes[6]) + 256 * Int(bytes[7])
        scale = Int(bytes[8])
        let sourceCount = Int(bytes[9])
        let source = bytes[10..<42].map { String(format: "%02x", $0) }.joined()
        guard width == artwork.pixelWidth, height == artwork.pixelHeight,
            scale == Artwork.scale, sourceCount == artwork.sourceRegions,
            source == artwork.guideHash
        else { throw Error.invalidGuide }
        var grid: [UInt8] = []
        grid.reserveCapacity(width * height)
        for i in stride(from: 42, to: bytes.count, by: 3) {
            let length = Int(bytes[i]) + 256 * Int(bytes[i + 1])
            let tag = bytes[i + 2]
            guard length > 0, length <= width * height - grid.count,
                tag == Self.line || tag <= sourceCount
            else { throw Error.invalidGuide }
            grid.append(contentsOf: repeatElement(tag, count: length))
        }
        guard grid.count == width * height else { throw Error.invalidGuide }
        guard artwork == .bakeryNap else {
            count = sourceCount
            labels = grid
            return
        }
        // The short break at the top of the right doughnut joins its hole to
        // the icing in source component 170. For this exact raster, take only
        // the interior run between the two ink edges on each enclosed row.
        // Keep every printed texel, the JPEG and the source guide unchanged.
        let hole = UInt8(sourceCount + 1)
        var changed = 0
        for y in 1298...1314 {
            let row = y * width
            var left = 631, right = 631
            while left > 600, grid[row + left - 1] == 170 { left -= 1 }
            while right < 665, grid[row + right + 1] == 170 { right += 1 }
            guard grid[row + 631] == 170, grid[row + left - 1] == Self.line,
                grid[row + right + 1] == Self.line
            else { throw Error.invalidGuide }
            for x in left...right { grid[row + x] = hole }
            changed += right - left + 1
        }
        guard changed == 598 else { throw Error.invalidGuide }
        count = sourceCount + 1
        labels = grid
    }

    /// A small unprinted page for rendering a brush sample with the real nib.
    init(previewWidth: Int, height: Int, scale: Int) {
        precondition(previewWidth > 0 && height > 0 && scale > 0)
        artwork = .bakeryNap  // Preview surfaces are never persisted.
        width = previewWidth * scale
        self.height = height * scale
        self.scale = scale
        count = 1
        labels = [UInt8](repeating: 1, count: width * self.height)
    }

    private func label(x: Float, y: Float) -> UInt8 {
        let u = x * Float(scale), v = y * Float(scale)
        guard u >= 0, v >= 0, u < Float(width), v < Float(height) else { return 0 }
        return labels[Int(v) * width + Int(u)]
    }

    func region(x: Float, y: Float) -> UInt8? {
        let value = label(x: x, y: y)
        return value == 0 || value == Self.line ? nil : value
    }

    func onPaper(x: Float, y: Float) -> Bool { label(x: x, y: y) != 0 }
}
