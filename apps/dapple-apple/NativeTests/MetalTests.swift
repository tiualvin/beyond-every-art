import Metal
import XCTest
@testable import Dapple

/// Executes the actual bundled shader on a simulator or device. Reading pixels
/// back and waiting for completion is restricted to this offscreen test.
final class MetalTests: XCTestCase {
    func testDecodedArtHasTheAwningAboveTheBread() throws {
        let (guide, art) = try ArtResources.load()
        let red = (36 * guide.scale * guide.width + 106 * guide.scale) * 4
        let bread = (480 * guide.scale * guide.width + 270 * guide.scale) * 4
        XCTAssertGreaterThan(Int(art.rgba[red]) - Int(art.rgba[red + 1]), 55)
        XCTAssertGreaterThan(Int(art.rgba[bread + 1]), 220)
    }

    func testCompositeMatchesCPUAfterDirtyUploadEraseAndUndo() throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "This host has no Metal device")
        let (guide, art) = try ArtResources.load()
        let page = try Painting(guide: guide)
        let gpu = try PaperGPU(artwork: art)
        let width = guide.width, height = guide.height
        let config = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width,
            height: height, mipmapped: false)
        config.storageMode = .shared
        config.usage = .renderTarget
        let destination = try XCTUnwrap(gpu.device.makeTexture(descriptor: config))
        var staging: MTLBuffer?
        func check(starter: Bool = true) throws {
            let command = try XCTUnwrap(gpu.queue.makeCommandBuffer())
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = destination
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            let pose = PaperPose(center: BakeryNap.paper.center, scale: 1, angle: 0)
            let scene = PaperGPU.Scene(
                size: BakeryNap.paper.size, transform: pose,
                scale: CGFloat(guide.scale), dark: true, starter: starter)
            try gpu.encodeChanges(from: page.surface, command: command, staging: &staging)
            try gpu.encodePaper(scene: scene, pass: pass, command: command)
            page.surface.markClean()
            command.commit()
            command.waitUntilCompleted()
            XCTAssertEqual(command.status, .completed, command.error?.localizedDescription ?? "")
            let cpu = page.surface.composite(with: art, starter: starter)
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            pixels.withUnsafeMutableBytes { bytes in
                destination.getBytes(
                    bytes.baseAddress!, bytesPerRow: width * 4,
                    from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            }
            for (x, y) in [(63, 36), (106, 36), (190, 205), (180, 357), (270, 480)] {
                let p = 4 * (y * guide.scale * width + x * guide.scale)
                for i in 0..<3 {
                    XCTAssertLessThanOrEqual(
                        abs(Int(pixels[p + 2 - i]) - Int(cpu[p + i])), 2, "Mismatch at \(x),\(y)")
                }
            }
        }
        try check()
        var kit = BrushKit()
        kit.insideLines = true
        kit.color = 0x31244D
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit)
        try check()
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit, erase: true)
        try check()
        _ = page.undo()
        try check(starter: false)
    }

    func testTiltedFitAndZoomUseContinuousSubpixelSamplingAndAStableWorkspace() throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "This host has no Metal device")
        let guide = Fixture.guide
        // Single-texel colored stripes make replacing the four rotated taps
        // with one center sample observable. Both colors have zero ink alpha.
        var stripes = [UInt8](repeating: 255, count: guide.labels.count * 4)
        for i in stride(from: 0, to: stripes.count, by: 8) { stripes[i] = 0 }
        let art = PrintLayer(pixels: stripes, guide: guide)
        let gpu = try PaperGPU(artwork: art)
        let page = try Painting(guide: guide)
        let layout = EditorLayout(size: CGSize(width: 375, height: 647))
        var staging: MTLBuffer?
        XCTAssertEqual(MemoryLayout<PaperGPU.Scene>.stride, 80)

        for density: CGFloat in [2, 3] {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: Int(layout.frame.width * density),
                height: Int(layout.frame.height * density), mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = .renderTarget
            let target = try XCTUnwrap(gpu.device.makeTexture(descriptor: descriptor))
            let threshold = 3 / (density * 1.25)
            var poses = [layout.fitted]
            for offset: CGFloat in [-0.00001, 0.00001] {
                poses.append(PaperPose(center: CGPoint(x: 168, y: 297), scale: threshold + offset, angle: 0.39))
            }
            for pose in poses {
                let command = try XCTUnwrap(gpu.queue.makeCommandBuffer())
                let pass = MTLRenderPassDescriptor()
                pass.colorAttachments[0].texture = target
                pass.colorAttachments[0].loadAction = .dontCare
                pass.colorAttachments[0].storeAction = .store
                let scene = PaperGPU.Scene(
                    size: layout.frame.size, transform: pose, scale: density,
                    dark: false, starter: true, workspace: layout.workspace)
                try gpu.encodeChanges(from: page.surface, command: command, staging: &staging)
                try gpu.encodePaper(scene: scene, pass: pass, command: command)
                page.surface.markClean()
                command.commit()
                command.waitUntilCompleted()
                XCTAssertEqual(command.status, .completed, command.error?.localizedDescription ?? "")
                func red(_ x: Int, _ y: Int) -> Int {
                    var pixel = [UInt8](repeating: 0, count: 4)
                    pixel.withUnsafeMutableBytes { buf in
                        target.getBytes(
                            buf.baseAddress!, bytesPerRow: 4,
                            from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
                    }
                    return Int(pixel[2])
                }
                let t = min(1, max(0, (3 / (pose.scale * density) - 1.1) / 0.3))
                let delta = 0.25 * t * t * (3 - 2 * t) / density
                for i in 0..<12 {
                    let x = Int(170 * density) + 3 * i
                    let y = Int(243 * density) + 2 * i
                    var total: CGFloat = 0
                    for dx in [-delta, delta] {
                        for dy in [-delta, delta] {
                            let screen = CGPoint(
                                x: (CGFloat(x) + 0.5) / density + dx,
                                y: (CGFloat(y) + 0.5) / density + dy)
                            let texel = pose.paper(screen).x * 3 - 0.5
                            let mix = texel - floor(texel)
                            total += Int(floor(texel)).isMultiple(of: 2) ? mix : 1 - mix
                        }
                    }
                    let expected = Int((255 * total / 4).rounded())
                    XCTAssertLessThanOrEqual(abs(red(x, y) - expected), 4)
                }
                let tray = layout.tray
                for i in 0..<8 {
                    XCTAssertEqual(red(Int(tray.midX * density) + i, Int((tray.minY + 1) * density)), 255)
                }
            }
        }
    }
}
