import Foundation
import XCTest
#if SWIFT_PACKAGE
    @testable import DappleCore
#else
    @testable import Dapple
#endif

final class RewardTests: XCTestCase {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("DappleReward-\(UUID())")
    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    func testSkipDismissFailureBackgroundReplayAndTwoIndependentRewards() throws {
        let storage = LibraryStorage(root: root)
        let disk = storage.receipts
        var flow = RewardSimulation(reward: .moonriseCove)
        XCTAssertEqual(storage.load().available, Artwork.free)
        XCTAssertThrowsError(try storage.authorize(.moonriseCove))
        for theme in [Appearance.pastel, .system, .light, .dark] { XCTAssertTrue(storage.load().permits(theme)) }
        for result in [RewardSimulation.Outcome.skip, .error] {
            let token = try XCTUnwrap(flow.start())
            XCTAssertFalse(flow.finish(result, attempt: token, active: true, receipts: disk))
            XCTAssertFalse(flow.finish(.complete, attempt: token, active: true, receipts: disk))
        }
        let dismissed = try XCTUnwrap(flow.start())
        flow.cancel()
        let background = try XCTUnwrap(flow.start())
        XCTAssertFalse(flow.finish(.complete, attempt: background, active: false, receipts: disk))
        let current = try XCTUnwrap(flow.start())
        XCTAssertNil(flow.start())
        XCTAssertFalse(flow.finish(.complete, attempt: dismissed, active: true, receipts: disk))
        XCTAssertFalse(flow.finish(.complete, attempt: background, active: true, receipts: disk))
        XCTAssertTrue(disk.unlocked.isEmpty)
        XCTAssertTrue(flow.finish(.complete, attempt: current, active: true, receipts: disk))
        XCTAssertFalse(flow.finish(.complete, attempt: current, active: true, receipts: disk))
        XCTAssertNil(flow.start())
        let first = LibraryStorage(root: root).load()
        XCTAssertEqual(first.available.count, 13)
        XCTAssertFalse(first.permits(.dawn))
        XCTAssertFalse(first.permits(.dusk))
        XCTAssertNoThrow(try storage.authorize(.moonriseCove))
        var themes = RewardSimulation(reward: .dawnAndDusk)
        let next = try XCTUnwrap(themes.start())
        XCTAssertTrue(themes.finish(.complete, attempt: next, active: true, receipts: disk))
        var kit = BrushKit()
        kit.appearance = .dusk
        try storage.preferences.save(kit)
        let loaded = LibraryStorage(root: root).load()
        XCTAssertTrue(loaded.permits(.dawn))
        XCTAssertTrue(loaded.permits(.dusk))
        XCTAssertEqual(loaded.kit.appearance, .dusk)
        try Data("bad settings".utf8).write(to: root.appendingPathComponent("tools-v1.json"))
        XCTAssertEqual(storage.load().unlocked, [.moonriseCove, .dawnAndDusk])
    }

    func testThemeOnlyNeverUnlocksBonusOrRecolorsArt() throws {
        let store = LibraryStorage(root: root)
        var kit = BrushKit()
        kit.appearance = .dawn
        try store.preferences.save(kit)
        XCTAssertEqual(store.load().kit.appearance, .system)
        var flow = RewardSimulation(reward: .dawnAndDusk)
        let id = try XCTUnwrap(flow.start())
        XCTAssertTrue(flow.finish(.complete, attempt: id, active: true, receipts: store.receipts))
        XCTAssertEqual(store.load().available.count, 12)
        XCTAssertThrowsError(try store.authorize(.moonriseCove))
        XCTAssertEqual(store.load().kit.color, BrushKit().color)
        XCTAssertEqual(store.load().kit.appearance, .dawn)
        let folder = root.appendingPathComponent("TestRewards-v1")
        let file = folder.appendingPathComponent("dawn-and-dusk.receipt")
        try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("moonrise-cove.receipt"))
        XCTAssertFalse(store.receipts.contains(.moonriseCove))
        try Data("truncated".utf8).write(to: file)
        XCTAssertEqual(store.load().unlocked, [])
    }

    func testRewardStaysBoundToSelectedPrintAndCannotGrantPremium() throws {
        let storage = LibraryStorage(root: root)
        var flow = RewardSimulation(reward: .daybreakPeaks)
        let id = try XCTUnwrap(flow.start())
        XCTAssertTrue(flow.finish(.complete, attempt: id, active: true, receipts: storage.receipts))
        XCTAssertEqual(storage.load().unlocked, [.daybreakPeaks])
        XCTAssertNoThrow(try storage.authorize(.daybreakPeaks))
        XCTAssertThrowsError(try storage.authorize(.moonriseCove, access: CreativeAccess(premium: true)))
        for page in [Artwork.starGarden, .aboveTheClouds] {
            XCTAssertThrowsError(try storage.authorize(page))
            XCTAssertNoThrow(try storage.authorize(page, access: CreativeAccess(premium: true)))
            XCTAssertFalse(storage.load().permits(page))
        }
    }

    func testCannotGrantOnWriteFailure() throws {
        let store = LibraryStorage(root: root)
        try Data("obstacle".utf8).write(to: root)
        var flow = RewardSimulation(reward: .moonriseCove)
        let attempt = try XCTUnwrap(flow.start())
        XCTAssertFalse(flow.finish(.complete, attempt: attempt, active: true, receipts: store.receipts))
        XCTAssertEqual(flow.phase, .storageError)
        XCTAssertTrue(store.load().unlocked.isEmpty)
    }

    func testInvalidAutomationCannotOpenPersonalBook() throws {
        XCTAssertThrowsError(try LibraryStorage.device(arguments: ["-DappleTestBook", "../../"], base: root))
        #if DEBUG
            let name = UUID().uuidString
            let isolated = try LibraryStorage.device(arguments: ["-DappleTestBook", name], base: root)
            XCTAssertEqual(isolated.root.lastPathComponent, name)
            XCTAssertNotEqual(isolated.root, try LibraryStorage.device(arguments: [], base: root).root)
        #endif
    }
}
