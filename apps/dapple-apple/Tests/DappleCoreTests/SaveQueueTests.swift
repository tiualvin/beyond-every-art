import Foundation
import XCTest
#if SWIFT_PACKAGE
@testable import DappleCore
#else
@testable import Dapple
#endif

private final class ControlledDisk: PageWriting {
    let first = XCTestExpectation(description: "first immutable snapshot")
    let release = DispatchSemaphore(value: 0)
    var writes: [Drawing] = []
    var kits: [BrushKit] = []
    var reject = false

    func save(_ drawing: Drawing) throws {
        writes.append(drawing)
        if writes.count == 1 {
            first.fulfill()
            if release.wait(timeout: .now() + 5) == .timedOut { throw PageStoreError.unreadable }
        }
        if reject { throw PageStoreError.changedOnDisk }
    }

    func saveKit(_ kit: BrushKit) throws { kits.append(kit) }
}

final class SaveQueueTests: XCTestCase {
    @MainActor
    func testRapidMarksBoundBacklogAndDrainNewestValueOnClose() async {
        let disk = ControlledDisk()
        let queue = SaveQueue(store: disk)
        let complete = expectation(description: "drained on close")
        queue.changed = { state in
            if !state.busy && !state.pageFailed { complete.fulfill() }
        }
        var page = Drawing()
        var kit = BrushKit()
        page.record(Stroke(style: Fixture.style, start: Fixture.sample))
        queue.enqueue(page: page)
        await fulfillment(of: [disk.first], timeout: 5)
        for i in 1...500 {
            page.record(Stroke(style: Fixture.style, start: Sample(Float(i % 100) + 20, 300)))
            kit.color = UInt32(i)
            queue.enqueue(page: page, kit: kit)
        }
        page.undo()
        queue.enqueue(page: page)
        queue.flush()
        disk.release.signal()
        await fulfillment(of: [complete], timeout: 5)
        XCTAssertEqual(disk.writes.count, 2)
        XCTAssertEqual(disk.writes.first?.strokes.count, 1)
        XCTAssertEqual(disk.writes.last, page)
        XCTAssertEqual(disk.writes.last?.cursor, 500)
        XCTAssertEqual(disk.kits, [kit])
        XCTAssertEqual(queue.status, .init())
    }

    @MainActor
    func testFailedSaveRemainsRetriableAndCannotReportSaved() async {
        let disk = ControlledDisk()
        let queue = SaveQueue(store: disk)
        let failure = expectation(description: "failed write")
        let recovered = expectation(description: "retried")
        disk.reject = true
        queue.changed = { state in
            if !state.busy && state.pageFailed { failure.fulfill() }
            else if !state.busy { recovered.fulfill() }
        }
        let page = Drawing(starter: false)
        queue.enqueue(page: page)
        await fulfillment(of: [disk.first], timeout: 5)
        disk.release.signal()
        await fulfillment(of: [failure], timeout: 5)
        XCTAssertTrue(queue.status.pageFailed)
        disk.reject = false
        queue.retry()
        await fulfillment(of: [recovered], timeout: 5)
        XCTAssertEqual(disk.writes, [page, page])
        XCTAssertEqual(queue.status, .init())
    }
}
