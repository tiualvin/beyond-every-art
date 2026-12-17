import Foundation
import CPigment

private extension Brush {
    var nib: DPNib {
        switch self {
        case .pencil: return DPPencil
        case .ink: return DPInk
        case .marker: return DPMarker
        case .pastel: return DPPastel
        case .wash: return DPWash
        }
    }
}

struct PrintLayer {
    let rgba: [UInt8]
    let artwork: Artwork
    var isLineDrawing: Bool { artwork.kind == .drawing }

    init(pixels: [UInt8], guide: RegionGuide) {
        precondition(pixels.count == guide.labels.count * 4)
        artwork = guide.artwork
        // Original line art is a transparent, premultiplied print. Only
        // illustrated pages need the luminance separation from the JPEG.
        if artwork.kind == .drawing {
            rgba = pixels
        } else {
            var result = pixels
            dpPreparePrint(&result, guide.labels, guide.labels.count)
            rgba = result
        }
    }
}

final class Patch {
    fileprivate let handle: OpaquePointer
    let cost: Int

    fileprivate init(_ handle: OpaquePointer) {
        self.handle = handle
        cost = dpPatchCost(handle)
    }

    deinit { dpDestroyPatch(handle) }
}

/// Single-owner working layer. The renderer copies dirty bytes immediately,
/// never retaining a pointer to memory that can change under an in-flight GPU.
final class PaintSurface {
    enum Failure: Error { case allocation, invalidStroke }

    let guide: RegionGuide
    private let handle: OpaquePointer
    private var regions: [DPRect]
    private var size = 0
    private var beginning: UInt64 = 0
    var inkRevision: UInt64 { dpInkRevision(handle) }
    var hasNewInk: Bool { inkRevision != beginning }

    init(guide: RegionGuide) throws {
        self.guide = guide
        guard let surface = dpCreate(Int32(guide.width), Int32(guide.height), Int32(guide.scale), guide.labels)
        else {
            throw Failure.allocation
        }
        handle = surface
        regions = Array(repeating: DPRect(), count: Int(dpMaxRegions(surface)))
    }

    deinit { dpDestroy(handle) }

    var pixels: UnsafePointer<UInt8> { dpPixels(handle) }
    var byteCount: Int { guide.width * guide.height * 4 }

    func dirtyRegions() -> ArraySlice<DPRect> {
        let n = Int(dpDirtyRegions(handle, &regions))
        return regions.prefix(n)
    }

    func invalidateAll() { dpInvalidate(handle) }
    func markClean() { dpMarkClean(handle) }

    func begin(_ style: StrokeStyle) {
        beginning = inkRevision
        size = style.settings.size
        let parameters = DPStyle(
            nib: style.brush.nib, rgb: style.color,
            opacity: Float(style.settings.opacity) / 100,
            region: style.region ?? 0, erase: style.erase)
        dpBegin(handle, parameters)
    }

    func sweep(_ a: Sample, _ b: Sample) {
        dpSweep(
            handle,
            DPTip(x: a.x, y: a.y, radius: a.radius(size: size)),
            DPTip(x: b.x, y: b.y, radius: b.radius(size: size)))
    }

    func cancel() { dpCancel(handle) }

    func finish() -> Patch? { dpFinish(handle).map(Patch.init) }

    func swap(_ patch: Patch) { dpSwap(handle, patch.handle) }

    func replay(_ stroke: Stroke, keepingPatch: Bool = true) -> Patch? {
        guard let first = stroke.points.first else { return nil }
        begin(stroke.style)
        sweep(first, first)
        var previous = first
        for next in stroke.points.dropFirst() {
            sweep(previous, next)
            previous = next
        }
        if keepingPatch { return finish() }
        dpCommitWithoutPatch(handle)
        return nil
    }

    /// The host prevents editing while the source is borrowed read-only.
    /// Rasterize into a private layer, then turn its undo patch into a forward
    /// patch. Publishing touches only the changed tiles of the original layer.
    func prepareForwardPatch(_ stroke: Stroke) throws -> Patch {
        guard stroke.valid(in: guide) else { throw Failure.invalidStroke }
        let scratch = try PaintSurface(guide: guide)
        guard dpRestorePixels(scratch.handle, pixels, byteCount),
            let patch = scratch.replay(stroke)
        else { throw Failure.allocation }
        scratch.swap(patch)
        return patch
    }

    func composite(with art: PrintLayer, starter: Bool) -> Data {
        precondition(art.rgba.count == byteCount)
        var data = Data(count: byteCount)
        data.withUnsafeMutableBytes { raw in
            dpComposite(
                raw.bindMemory(to: UInt8.self).baseAddress, art.rgba,
                pixels, byteCount / 4, starter, art.isLineDrawing)
        }
        return data
    }

    /// Reuse the previous software image. A changed starter or replacement
    /// surface requires a full pass. Presenter owns the dirty-set lifetime.
    func updateComposite(_ image: inout Data, with art: PrintLayer, starter: Bool, rebuild: Bool) {
        precondition(art.rgba.count == byteCount)
        if rebuild || image.count != byteCount {
            image = composite(with: art, starter: starter)
            return
        }
        let changes = dirtyRegions()
        guard !changes.isEmpty else { return }
        image.withUnsafeMutableBytes { destination in
            guard let out = destination.bindMemory(to: UInt8.self).baseAddress else { return }
            art.rgba.withUnsafeBufferPointer { artwork in
                guard let source = artwork.baseAddress else { return }
                let paint = pixels
                for rect in changes {
                    let width = Int(rect.width)
                    for row in Int(rect.y)..<Int(rect.y + rect.height) {
                        let offset = 4 * (row * guide.width + Int(rect.x))
                        dpComposite(
                            out + offset, source + offset, paint + offset, width, starter, art.isLineDrawing)
                    }
                }
            }
        }
    }

    func copyPixels() -> Data { Data(bytes: pixels, count: byteCount) }

    /// Apply undo patches in reverse to a private image. The page stays
    /// visible and unchanged throughout a save and close.
    func copyPixels(before tail: [Patch]) -> Data? {
        var image = copyPixels()
        let success = image.withUnsafeMutableBytes { bytes in
            tail.allSatisfy { patch in
                dpCopyBefore(bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, patch.handle)
            }
        }
        return success ? image : nil
    }

    func restore(_ image: Data) -> Bool {
        image.withUnsafeBytes { bytes in
            dpRestorePixels(handle, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count)
        }
    }
}

extension Data {
    var dappleChecksum: UInt64 {
        withUnsafeBytes { raw in dpChecksum(raw.bindMemory(to: UInt8.self).baseAddress, raw.count) }
    }
}
