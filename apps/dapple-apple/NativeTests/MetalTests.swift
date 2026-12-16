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
        let config = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width,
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
            let scene = PaperGPU.Scene(size: BakeryNap.paper.size, transform: pose,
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
                destination.getBytes(bytes.baseAddress!, bytesPerRow: width * 4,
                                     from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            }
            for (x, y) in [(63, 36), (106, 36), (190, 205), (180, 357), (270, 480)] {
                let p = 4 * (y * guide.scale * width + x * guide.scale)
                for i in 0..<3 {
                    XCTAssertLessThanOrEqual(abs(Int(pixels[p + 2 - i]) - Int(cpu[p + i])), 2, "Mismatch at \(x),\(y)")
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
}
