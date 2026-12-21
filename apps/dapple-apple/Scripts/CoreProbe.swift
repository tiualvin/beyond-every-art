import Dispatch
import Foundation

/// Deterministic, unscheduled contacts. No display, Apple hardware or Metal
/// timing is involved. This is a regression probe for the portable work.
@main
enum CoreProbe {
    static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }
    static func ms(_ start: UInt64) -> Double { Double(now() - start) / 1_000_000 }

    static func describe(_ name: String, _ values: [Double], unit: String = "ms") {
        let ordered = values.sorted()
        func percentile(_ p: Double) -> String {
            String(format: "%.3f", ordered[Int(ceil(p * Double(ordered.count))) - 1])
        }
        print(
            "\(name) (\(ordered.count)) · median \(percentile(0.5)) · p95 \(percentile(0.95)) · max \(percentile(1)) \(unit)"
        )
    }

    static func main() throws {
        let guide = try RegionGuide(
            bakery: Data(contentsOf: URL(fileURLWithPath: "App/Resources/bakery-nap.regions")))
        print("Synthetic CPU work only · \(guide.width) × \(guide.height) pixels")
        for layout in [CGSize(width: 375, height: 647), CGSize(width: 1194, height: 790)] {
            try trial(layout: EditorLayout(size: layout), guide: guide)
        }
        try pressureMatrix(guide: guide)
        try coldRedo(guide: guide)
    }

    static func pressureMatrix(guide: RegionGuide) throws {
        print("56 pt Wash · identical path across the Bakery Nap awning")
        let layout = EditorLayout(size: CGSize(width: 375, height: 647))
        let modes: [(String, Float?)] = [("Finger", nil), ("Pencil 0.50", 0.5), ("Pencil 1.00", 1)]
        for clipped in [false, true] {
            for (name, force) in modes {
                let page = try Painting(guide: guide)
                let input = CanvasInput(painting: page, layout: layout)
                var kit = BrushKit()
                kit.brush = .wash
                kit.settings.size = 56
                kit.insideLines = clipped
                var batches: [Double] = []
                for i in 0..<16 {
                    kit.color = Palette.all[i % 3].colors[i % 7]
                    func point(_ j: Int) -> Contact {
                        let t = Double(j) / 32
                        let paper = CGPoint(x: 63 + t * 84, y: 36 + 5 * sin(.pi * 2 * t))
                        return Contact(
                            id: i, point: input.pose.screen(paper), time: Double(i) + Double(j) / 240,
                            pencil: force != nil, force: force, diameter: force == nil ? 10 : nil)
                    }
                    input.begin(point(0), tools: ToolState(), kit: kit)
                    for j in stride(from: 1, through: 32, by: 4) {
                        let start = now()
                        for k in j..<(j + 4) { input.move(point(k)) }
                        batches.append(ms(start))
                        page.surface.markClean()
                    }
                    guard case .committed? = input.end(point(32)) else { fatalError("Missing Wash stroke") }
                }
                describe("\(name), \(clipped ? "clipped" : "freehand"), four moves", batches)
                let reopened = try Painting(guide: guide, document: page.document)
                precondition(page.surface.copyPixels() == reopened.surface.copyPixels())
            }
        }
    }

    static func coldRedo(guide: RegionGuide) throws {
        var kit = BrushKit()
        kit.brush = .wash
        kit.settings.size = 56
        var document = Drawing()
        var mark = Stroke(style: StrokeStyle(kit: kit, erase: false, region: nil), start: Sample(40, 250))
        for i in 1...240 {
            let t = Float(i) / 240
            _ = mark.append(Sample(40 + t * 260, 250 + 30 * sin(t * 8 * Float.pi), pressure: 0.72))
        }
        document.record(mark)
        document.undo()
        let page = try Painting(guide: guide, document: document)
        guard let job = page.uncachedRedo() else { fatalError("Expected uncached redo") }
        let render = now()
        let patch = try job.render()
        let preparation = ms(render)
        let publish = now()
        precondition(page.apply(patch))
        let publication = ms(publish)
        let expected = try Painting(guide: guide, document: page.document)
        precondition(expected.surface.copyPixels() == page.surface.copyPixels())
        print(
            String(
                format: "241-sample cold Wash redo · prepare %.3f ms · publish %.3f ms · exact pixel match",
                preparation, publication))
    }

    static func trial(layout: EditorLayout, guide: RegionGuide) throws {
        print("Safe area \(Int(layout.frame.width)) × \(Int(layout.frame.height)) pt")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("DappleProbe-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let page = try Painting(guide: guide)
        page.surface.markClean()
        let store = PageStore(root: folder, guide: guide)
        _ = try store.open()
        let input = CanvasInput(painting: page, layout: layout)
        var kit = BrushKit()
        var batch: [Double] = [], wide: [Double] = [], dirty: [Double] = []
        var starts: [Double] = [], commits: [Double] = [], writes: [Double] = []
        var undo: [Double] = [], redo: [Double] = []
        let count = 200
        for i in 0..<count {
            let pencil = i.isMultiple(of: 2), clipped = i.isMultiple(of: 4)
            let heavy = i % 10 == 9
            kit.brush = Brush.allCases[i % 5]
            kit.settings = kit.brush.initial
            if heavy { kit.settings.size = 56 }
            kit.color = Palette.all[i % 3].colors[i % 7]
            kit.insideLines = clipped
            let x = clipped ? 63.0 : Double(44 + i * 19 % 162)
            let y = clipped ? 36.0 : Double(54 + i * 29 % 405)
            func point(_ j: Int) -> Contact {
                let t = Double(j) / 32
                let paper = CGPoint(x: x + t * 84, y: y + (clipped ? 5 : 14) * sin(.pi * 2 * t))
                let force: Float? = pencil ? Float(0.22 + 0.66 * sin(.pi * t)) : nil
                return Contact(
                    id: i, point: input.pose.screen(paper), time: Double(i) + Double(j) / 240,
                    pencil: pencil, force: force, diameter: pencil ? nil : 10)
            }
            let begin = now()
            input.begin(point(0), tools: ToolState(), kit: kit)
            starts.append(ms(begin))
            for j in stride(from: 1, through: 32, by: 4) {
                let start = now()
                for k in j..<(j + 4) { input.move(point(k)) }
                let elapsed = ms(start)
                if heavy { wide.append(elapsed) } else { batch.append(elapsed) }
                let pixels = page.surface.dirtyRegions().reduce(0) { $0 + Int($1.width * $1.height) }
                dirty.append(Double(pixels) * 100 / Double(guide.labels.count))
                page.surface.markClean()
            }
            let finish = now()
            guard case .committed? = input.end(point(32)) else { fatalError("Contact did not commit") }
            commits.append(ms(finish))
            let save = now()
            try store.save(page.document)
            writes.append(ms(save))
        }
        let original = page.surface.copyPixels()
        for _ in 0..<20 {
            let start = now()
            guard case .restored = page.undo() else { fatalError("Recent undo patch unavailable") }
            undo.append(ms(start))
        }
        for _ in 0..<20 {
            let start = now()
            precondition(page.redo())
            redo.append(ms(start))
        }
        precondition(original == page.surface.copyPixels())
        let beginRead = now()
        let reopened = try PageStore(root: folder, guide: guide).open()
        let read = ms(beginRead)
        let replay = now()
        let restored = try Painting(guide: guide, document: reopened.drawing)
        let render = ms(replay)
        precondition(reopened.recovery == nil && reopened.drawing.cursor == count)
        precondition(original == restored.surface.copyPixels())
        let cache = ReplayCache(url: folder.appendingPathComponent("probe.pigment"))
        let capture = now()
        guard let tail = page.checkpointTail(), let prefix = page.surface.copyPixels(before: tail) else {
            fatalError("Missing recent patches")
        }
        let copy = ms(capture)
        try cache.store(prefix, for: page.document, skippingLast: tail.count)
        let cachedStart = now()
        let cached = try Painting(guide: guide, document: reopened.drawing, replayCache: cache)
        let cachedTime = ms(cachedStart)
        precondition(original == cached.surface.copyPixels())
        describe("First contact + dab", starts)
        describe("Four moves, default sizes", batch)
        describe("Four moves, 56 pt wash", wide)
        describe("Dirty area per batch", dirty, unit: "%")
        describe("Commit + undo patch", commits)
        describe("Sequential disk write (isolated)", writes)
        describe("Recent undo", undo)
        describe("Recent redo", redo)
        print(String(format: "Cold read %.3f ms · replay %.3f ms · exact pixel match", read, render))
        print(String(format: "Cache capture %.3f ms · cached replay %.3f ms · exact pixel match", copy, cachedTime))
    }
}
