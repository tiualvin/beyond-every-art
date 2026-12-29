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
        try compareComposite(.bakeryNap)
    }

    func testVectorPrintAndThemedDeskMatchCPU() throws {
        try compareComposite(.moonriseCove)
    }

    private func compareComposite(_ artwork: Artwork) throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "This host has no Metal device")
        let (guide, art) = try ArtResources.load(artwork)
        let page = try Painting(guide: guide, document: Drawing(starter: artwork.initiallyColored))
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
            let pose = PaperPose(center: artwork.paper.center, scale: 1, angle: 0, sheet: artwork.paper)
            let scene = PaperGPU.Scene(
                size: artwork.paper.size, transform: pose,
                scale: CGFloat(guide.scale), dark: true, starter: starter,
                lineDrawing: art.isLineDrawing, deskColor: Appearance.dusk.deskColor)
            XCTAssertEqual(scene.sheet.y, Float(artwork.heightPoints))
            XCTAssertEqual(scene.desk.x, 69.0 / 255, accuracy: 0.0001)
            XCTAssertEqual(scene.pose.w, art.isLineDrawing ? 2 : (starter ? 1 : 0))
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
            for (x, y) in [(63, 36), (106, 36), (190, 205), (180, 357), (270, artwork.heightPoints - 55)] {
                let p = 4 * (y * guide.scale * width + x * guide.scale)
                for i in 0..<3 {
                    XCTAssertLessThanOrEqual(
                        abs(Int(pixels[p + 2 - i]) - Int(cpu[p + i])), 2, "Mismatch at \(x),\(y)")
                }
            }
            if art.isLineDrawing {
                // Include antialiased printed contours, which ordinary point
                // samples can miss. Exclude the paper's rounded outside edge.
                var compared = 0
                for y in stride(from: 48, to: height - 48, by: 3) {
                    for x in stride(from: 48, to: width - 48, by: 3) {
                        let p = 4 * (y * width + x)
                        guard art.rgba[p + 3] > 0 else { continue }
                        for i in 0..<3 {
                            let delta = abs(Int(pixels[p + 2 - i]) - Int(cpu[p + i]))
                            XCTAssertLessThanOrEqual(delta, 2, "Print mismatch at \(x),\(y)")
                        }
                        compared += 1
                    }
                }
                XCTAssertGreaterThan(compared, 120)
            }
        }
        try check()
        var kit = BrushKit()
        kit.insideLines = !art.isLineDrawing
        kit.color = 0x31244D
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit)
        try check()
        Fixture.draw(page, Sample(63, 36), Sample(106, 36), kit, erase: true)
        try check()
        _ = page.undo()
        try check(starter: false)
    }

    func testUprightFitRotationZoomAndEdgeToEdgeFill() throws {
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
        XCTAssertEqual(layout.fitted.angle, 0)
        let rotated = layout.fitted.transformed(
            anchor: layout.fitBounds.center, to: layout.fitBounds.center, factor: 1, turn: -.pi / 12)
        var staging: MTLBuffer?
        XCTAssertEqual(MemoryLayout<PaperGPU.Scene>.stride, 64)

        for density: CGFloat in [2, 3] {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: Int(layout.frame.width * density),
                height: Int(layout.frame.height * density), mipmapped: false)
            descriptor.storageMode = .shared
            descriptor.usage = .renderTarget
            let target = try XCTUnwrap(gpu.device.makeTexture(descriptor: descriptor))
            let threshold = 3 / (density * 1.25)
            var poses = [layout.fitted, rotated, layout.filled]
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
                    dark: true, starter: true)
                try gpu.encodeChanges(from: page.surface, command: command, staging: &staging)
                try gpu.encodePaper(scene: scene, pass: pass, command: command)
                page.surface.markClean()
                command.commit()
                command.waitUntilCompleted()
                XCTAssertEqual(command.status, .completed, command.error?.localizedDescription ?? "")
                func channel(_ x: Int, _ y: Int, _ index: Int) -> Int {
                    var pixel = [UInt8](repeating: 0, count: 4)
                    pixel.withUnsafeMutableBytes { buf in
                        target.getBytes(
                            buf.baseAddress!, bytesPerRow: 4,
                            from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
                    }
                    return Int(pixel[index])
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
                    XCTAssertLessThanOrEqual(abs(channel(x, y, 2) - expected), 4)
                }
                if pose == layout.filled {
                    // Both stripes and paper have bright green. The dark desk
                    // would reveal any lingering clip above or under the tools.
                    for x in [0, target.width / 2, target.width - 1] {
                        for y in [
                            0, Int((layout.quickTools.minY - 28) * density),
                            Int(layout.quickTools.midY * density), target.height - 1,
                        ] {
                            XCTAssertGreaterThan(channel(x, y, 1), 238, "Desk at \(x), \(y)")
                        }
                    }
                }
            }
        }
    }
}
