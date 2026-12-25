import CPigment
import Metal
import MetalKit
import QuartzCore
import UIKit
import os

enum InkTrace {
    static let log = OSLog(subsystem: "local.dapple.apple", category: .pointsOfInterest)
}

/// Created during the background load so the first mark cannot compile a shader.
/// One queue orders uploads and draws, including a quick close and reopen.
final class PaperGPU {
    enum Failure: Error { case unavailable }
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let art: MTLTexture
    let paint: MTLTexture

    init(artwork: PrintLayer) throws {
        guard let gpu = MTLCreateSystemDefaultDevice(),
            let queue = gpu.makeCommandQueue(),
            let library = gpu.makeDefaultLibrary(),
            let vertex = library.makeFunction(name: "paperVertex"),
            let fragment = library.makeFunction(name: "paperFragment")
        else { throw Failure.unavailable }
        device = gpu
        self.queue = queue
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Dapple paper, paint and printed ink"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try gpu.makeRenderPipelineState(descriptor: descriptor)

        let width = artwork.artwork.pixelWidth, height = artwork.artwork.pixelHeight
        let texture = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: width, height: height, mipmapped: false)
        texture.usage = .shaderRead
        texture.storageMode = .shared
        guard let art = gpu.makeTexture(descriptor: texture) else { throw Failure.unavailable }
        art.label = "\(artwork.artwork.title) • printed artwork"
        artwork.rgba.withUnsafeBytes { bytes in
            if let base = bytes.baseAddress {
                art.replace(
                    region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                    withBytes: base, bytesPerRow: width * 4)
            }
        }
        self.art = art
        texture.storageMode = .private
        guard let paint = gpu.makeTexture(descriptor: texture) else { throw Failure.unavailable }
        paint.label = "Dapple • editable pigment"
        self.paint = paint
    }

    struct Scene {
        let viewport: SIMD4<Float>
        let pose: SIMD4<Float>
        let desk: SIMD4<Float>
        let sheet: SIMD4<Float>

        init(
            size: CGSize, transform: PaperPose, scale: CGFloat, dark: Bool, starter: Bool,
            lineDrawing: Bool = false, deskColor: UInt32? = nil
        ) {
            viewport = SIMD4(
                Float(size.width), Float(size.height), Float(transform.center.x), Float(transform.center.y))
            pose = SIMD4(
                Float(cos(transform.angle)), Float(sin(transform.angle)), Float(transform.scale),
                lineDrawing ? 2 : (starter ? 1 : 0))
            if let rgb = deskColor {
                desk = SIMD4(
                    Float((rgb >> 16) & 255) / 255, Float((rgb >> 8) & 255) / 255,
                    Float(rgb & 255) / 255, Float(scale))
            } else {
                desk = dark ? SIMD4(0.067, 0.067, 0.074, Float(scale)) : SIMD4(1, 1, 1, Float(scale))
            }
            sheet = SIMD4(
                Float(transform.sheet.width), Float(transform.sheet.height), Float(Artwork.scale),
                Float(Artwork.corner))
        }
    }

    func encodePaper(scene: Scene, pass: MTLRenderPassDescriptor, command: MTLCommandBuffer) throws {
        guard let render = command.makeRenderCommandEncoder(descriptor: pass) else { throw Failure.unavailable }
        var parameters = scene
        render.label = "Composite paper"
        render.setRenderPipelineState(pipeline)
        render.setFragmentTexture(art, index: 0)
        render.setFragmentTexture(paint, index: 1)
        render.setFragmentBytes(&parameters, length: MemoryLayout<Scene>.stride, index: 0)
        render.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        render.endEncoding()
    }

    private func strideBytes(_ rect: DPRect) -> Int { (Int(rect.width) * 4 + 255) & ~255 }

    /// Staging buffers are exclusively leased to one in-flight frame. Never
    /// write into a shared texture while the GPU may still be sampling it.
    @discardableResult
    func encodeChanges(from surface: PaintSurface, command: MTLCommandBuffer, staging: inout MTLBuffer?) throws
        -> Bool
    {
        let regions = surface.dirtyRegions()
        guard !regions.isEmpty else { return false }
        let total = regions.reduce(0) { $0 + strideBytes($1) * Int($1.height) }
        if (staging?.length ?? 0) < total {
            staging = device.makeBuffer(length: max(256 * 1024, total), options: .storageModeShared)
        }
        guard let staging, let encoder = command.makeBlitCommandEncoder() else { throw Failure.unavailable }
        encoder.label = "Upload changed paint tiles"
        let pixels = surface.pixels
        var offset = 0
        for r in regions {
            let rowBytes = strideBytes(r)
            let x = Int(r.x), y = Int(r.y), width = Int(r.width), height = Int(r.height)
            let destination = staging.contents().advanced(by: offset)
            for line in 0..<height {
                let source = pixels.advanced(by: 4 * ((y + line) * surface.guide.width + x))
                destination.advanced(by: rowBytes * line).copyMemory(from: source, byteCount: width * 4)
            }
            encoder.copy(
                from: staging, sourceOffset: offset, sourceBytesPerRow: rowBytes,
                sourceBytesPerImage: 0,
                sourceSize: MTLSize(width: width, height: height, depth: 1),
                to: paint, destinationSlice: 0, destinationLevel: 0,
                destinationOrigin: MTLOrigin(x: x, y: y, z: 0))
            offset += rowBytes * height
        }
        encoder.endEncoding()
        return true
    }
}

/// Draw only on a change. If all upload slots are in use, keep the newest
/// CPU state dirty and present it at the next completion instead of blocking.
@MainActor
final class MetalPresenter: NSObject, MTKViewDelegate {
    private let gpu: PaperGPU
    private var free = [2, 1, 0]
    private var buffers = [MTLBuffer?](repeating: nil, count: 3)
    private var pending = false
    private var drawableRetries = 0
    private var commandRetries = 0
    weak var host: PaperView?

    init(gpu: PaperGPU) { self.gpu = gpu }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        view.setNeedsDisplay()
    }

    func draw(in view: MTKView) {
        guard let host, host.displayActive, view.window != nil, view.bounds.width > 0, view.bounds.height > 0,
            view.drawableSize.width > 0, view.drawableSize.height > 0
        else { return }
        guard let slot = free.last else { pending = true; return }
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else {
            // During rotation and foregrounding the layer may briefly have
            // no drawable. Leave the dirty bytes intact for the next frame.
            guard host.displayActive else { return }
            drawableRetries += 1
            if drawableRetries <= 3 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak view] in
                    view?.setNeedsDisplay()
                }
            } else {
                host.useSoftwareDisplay()
            }
            return
        }
        drawableRetries = 0
        guard let command = gpu.queue.makeCommandBuffer() else {
            host.useSoftwareDisplay()
            return
        }
        let page = host.input.painting
        let scene = PaperGPU.Scene(
            size: view.bounds.size, transform: host.input.pose,
            scale: view.drawableSize.width / view.bounds.width, dark: host.dark,
            starter: page.document.starter, lineDrawing: page.surface.guide.artwork.kind == .drawing,
            deskColor: host.deskColor)
        let uploaded: Bool
        do {
            command.label = "Dapple • display paper"
            uploaded = try gpu.encodeChanges(from: page.surface, command: command, staging: &buffers[slot])
            try gpu.encodePaper(scene: scene, pass: pass, command: command)
        } catch {
            host.useSoftwareDisplay()
            return
        }
        _ = free.popLast()
        pending = false
        page.surface.markClean()
        command.addCompletedHandler { [weak self, weak view] completed in
            let failed = completed.status == .error
            DispatchQueue.main.async {
                guard let self else { return }
                self.free.append(slot)
                guard let host = self.host else { return }
                if failed {
                    // A failed upload may have left the private texture stale.
                    // Refresh from the authoritative layer on the next active frame.
                    host.input.painting.surface.invalidateAll()
                    guard host.displayActive else { return }
                    self.commandRetries += 1
                    if self.commandRetries > 2 { host.useSoftwareDisplay() } else { view?.setNeedsDisplay() }
                } else {
                    self.commandRetries = 0
                    host.completedPaperFrame()
                    if self.pending { view?.setNeedsDisplay() }
                }
            }
        }
        let inputTime = host.submittedTouchTime()
        let sample = uploaded ? inputTime : nil
        // Simulator can present the drawable but doesn't expose the display
        // timing callback. Never report GPU completion as a displayed frame.
        #if targetEnvironment(simulator)
            if sample != nil {
                os_signpost(.event, log: InkTrace.log, name: "Ink submitted")
            }
        #else
            drawable.addPresentedHandler { frame in
                let shown = frame.presentedTime
                guard shown > 0 else { return }
                if let sample, shown > sample {
                    let milliseconds = (shown - sample) * 1_000
                    os_signpost(
                        .event, log: InkTrace.log, name: "Ink presented",
                        "Oldest input age %{public}.2f ms", milliseconds)
                } else {
                    os_signpost(.event, log: InkTrace.log, name: "Paper presented")
                }
            }
        #endif
        command.present(drawable)
        os_signpost(.event, log: InkTrace.log, name: "Paper submitted")
        command.commit()
    }
}
