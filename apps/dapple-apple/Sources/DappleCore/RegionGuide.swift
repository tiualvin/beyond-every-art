import Foundation

/// Built once by Scripts/bake-regions.mjs. The same texel is used for a
/// contact, a replay and an eraser. Zero is outside, 255 is printed linework.
struct RegionGuide {
    static let line: UInt8 = 255
    let width: Int
    let height: Int
    let scale: Int
    let labels: [UInt8]
    let count: Int

    enum Error: Swift.Error { case invalidGuide }

    init(bakery data: Data) throws {
        // Pin the *raster* too. A different guide must never silently change
        // which part of a saved drawing may receive paint.
        let bytes = Array(data)
        guard bytes.count == 139_395,
              bytes.prefix(4).elementsEqual("DPR1".utf8),
              bytes.reduce(UInt64(14_695_981_039_346_656_037), { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }) == 0xb350e5d8afa88f77
        else { throw Error.invalidGuide }
        width = Int(bytes[4]) + 256 * Int(bytes[5])
        height = Int(bytes[6]) + 256 * Int(bytes[7])
        scale = Int(bytes[8])
        count = Int(bytes[9])
        let source = bytes[10..<42].map { String(format: "%02x", $0) }.joined()
        guard width == BakeryNap.width, height == BakeryNap.height,
              scale == BakeryNap.scale, count == 214,
              source == BakeryNap.guideVersion else { throw Error.invalidGuide }
        var grid: [UInt8] = []
        grid.reserveCapacity(width * height)
        for i in stride(from: 42, to: bytes.count, by: 3) {
            let length = Int(bytes[i]) + 256 * Int(bytes[i + 1])
            let tag = bytes[i + 2]
            guard length > 0, length <= width * height - grid.count,
                  tag == Self.line || tag <= count else { throw Error.invalidGuide }
            grid.append(contentsOf: repeatElement(tag, count: length))
        }
        guard grid.count == width * height else { throw Error.invalidGuide }
        labels = grid
    }

    /// A small unprinted page for rendering a brush sample with the real nib.
    init(previewWidth: Int, height: Int, scale: Int) {
        precondition(previewWidth > 0 && height > 0 && scale > 0)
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
