import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

private actor ControlledDisk: PageWriting {
    nonisolated let first = XCTestExpectation(description: "first immutable snapshot")
    private var pausedWrite: CheckedContinuation<Void, Never>?
    var writes: [Drawing] = []
    var kits: [BrushKit] = []
    private var reject = false

    func setRejection(_ enabled: Bool) { reject = enabled }

    func releaseFirstWrite() {
        pausedWrite?.resume()
        pausedWrite = nil
    }

    func save(_ drawing: Drawing) async throws {
        writes.append(drawing)
        if writes.count == 1 {
            // Hold a real in-flight request without blocking a worker thread.
            await withCheckedContinuation { continuation in
                pausedWrite = continuation
                first.fulfill()
            }
        }
        if reject { throw PageStoreError.changedOnDisk }
    }

    func saveKit(_ kit: BrushKit) throws { kits.append(kit) }
    var verifications = 0
    func verifySavedPage() throws {
        verifications += 1
        if reject { throw PageStoreError.changedOnDisk }
    }
}

final class SaveQueueTests: XCTestCase {
    func testWriterRetainsRecoveryGateAndAcceptsSubsequentEdits() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent("Dapple-Writer-\(UUID())")
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: root) }
        let store = PageStore(root: root, guide: Fixture.guide)
        var drawing = try store.open().drawing
        drawing.record(Stroke(style: Fixture.style, start: Fixture.sample))
        try store.save(drawing)
        let first = drawing
        drawing.record(Stroke(style: Fixture.style, start: Sample(111, 346)))
        try store.save(drawing)

        let index = root.appendingPathComponent(BakeryNap.id).appendingPathComponent("page.json")
        let damaged = Data("{".utf8)
        try damaged.write(to: index)
        let opened = try store.open()
        XCTAssertEqual(opened.drawing, first)
        XCTAssertNotNil(opened.recovery)

        let writer = PageWriter(store)
        do {
            try await writer.save(drawing)
            XCTFail("Unaccepted recovery must remain read-only")
        } catch PageStoreError.recoveryRequired {}
        XCTAssertEqual(try Data(contentsOf: index), damaged)
        try await writer.keepRecoveredCopy()
        try await writer.verifySavedPage()
        XCTAssertEqual(try PageStore(root: root, guide: Fixture.guide).open().drawing, first)

        try await writer.save(drawing)
        try await writer.verifySavedPage()
        XCTAssertEqual(try PageStore(root: root, guide: Fixture.guide).open().drawing, drawing)
    }

    func testRapidMarksBoundBacklogAndDrainNewestValueOnClose() async {
        let disk = ControlledDisk()
        let queue = await SaveQueue(store: disk)
        let complete = expectation(description: "drained on close")
        await MainActor.run {
            queue.changed = { state in
                if !state.busy && !state.pageFailed { complete.fulfill() }
            }
        }
        var page = Drawing()
        var kit = BrushKit()
        page.record(Stroke(style: Fixture.style, start: Fixture.sample))
        await queue.enqueue(page: page)
        await fulfillment(of: [disk.first], timeout: 5)
        for i in 1...500 {
            page.record(Stroke(style: Fixture.style, start: Sample(Float(i % 100) + 20, 300)))
            kit.color = UInt32(i)
            await queue.enqueue(page: page, kit: kit)
        }
        page.undo()
        await queue.enqueue(page: page)
        await queue.flush(verify: true)
        await disk.releaseFirstWrite()
        await fulfillment(of: [complete], timeout: 5)
        let writes = await disk.writes
        let kits = await disk.kits
        let verifications = await disk.verifications
        XCTAssertEqual(writes.count, 2)
        XCTAssertEqual(writes.first?.strokes.count, 1)
        XCTAssertEqual(writes.last, page)
        XCTAssertEqual(writes.last?.cursor, 500)
        XCTAssertEqual(kits, [kit])
        XCTAssertEqual(verifications, 1)
        let status = await queue.status
        XCTAssertEqual(status, .init())
    }

    func testChangedOnDiskDuringCloseRequiresSuccessfulVerification() async {
        let disk = ControlledDisk()
        let queue = await SaveQueue(store: disk)
        let blocked = expectation(description: "changed file")
        let clear = expectation(description: "verification succeeded")
        await MainActor.run {
            queue.changed = { state in
                guard !state.busy else { return }
                if state.conflict { blocked.fulfill() } else { clear.fulfill() }
            }
        }
        await disk.setRejection(true)
        await queue.flush(verify: true)
        await fulfillment(of: [blocked], timeout: 5)
        let failureState = await queue.status
        XCTAssertTrue(failureState.pageFailed)
        XCTAssertTrue(failureState.conflict)
        await disk.setRejection(false)
        await queue.retry()
        await fulfillment(of: [clear], timeout: 5)
        let status = await queue.status
        XCTAssertEqual(status, .init())
        let verifications = await disk.verifications
        let writes = await disk.writes
        XCTAssertEqual(verifications, 2)
        XCTAssertTrue(writes.isEmpty)
    }

    func testFailedSaveRemainsRetriableAndCannotReportSaved() async {
        let disk = ControlledDisk()
        let queue = await SaveQueue(store: disk)
        let failure = expectation(description: "failed write")
        let recovered = expectation(description: "retried")
        await disk.setRejection(true)
        await MainActor.run {
            queue.changed = { state in
                if !state.busy && state.pageFailed { failure.fulfill() } else if !state.busy { recovered.fulfill() }
            }
        }
        let page = Drawing(starter: false)
        await queue.enqueue(page: page)
        await fulfillment(of: [disk.first], timeout: 5)
        await disk.releaseFirstWrite()
        await fulfillment(of: [failure], timeout: 5)
        let failureState = await queue.status
        XCTAssertTrue(failureState.pageFailed)
        await disk.setRejection(false)
        await queue.retry()
        await fulfillment(of: [recovered], timeout: 5)
        let writes = await disk.writes
        XCTAssertEqual(writes, [page, page])
        let status = await queue.status
        XCTAssertEqual(status, .init())
    }
}
