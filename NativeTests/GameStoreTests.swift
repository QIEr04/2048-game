import XCTest
@testable import Quiet2048

@MainActor
final class GameStoreTests: XCTestCase {
    private func store() -> GameStore {
        let store = GameStore()
        store.game.position = Position(cells: [0, 2, 2, 0] + Array(repeating: 0, count: 12))
        store.game.history = []
        store.undo() // Synchronize presentation with the fixture.
        return store
    }

    func testSlideThenMergeAndSpawn() async throws {
        let store = store()
        let ids = Set(store.tiles.map(\.id))
        store.move(.left, animated: true)
        XCTAssertTrue(store.isAnimating)
        XCTAssertEqual(Set(store.tiles.map(\.id)), ids)
        XCTAssertEqual(store.tiles.map(\.index), [0, 0])
        XCTAssertEqual(store.tiles.map(\.value), [2, 2])
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertFalse(store.isAnimating)
        XCTAssertEqual(store.tiles.first(where: { $0.index == 0 })?.value, 4)
        XCTAssertEqual(store.tiles.count, 2)
        XCTAssertEqual(store.tiles.filter { !ids.contains($0.id) }.count, 1)
        XCTAssertTrue(store.tiles.allSatisfy { $0.scale == 1 })
    }

    func testUndoCancelsInFlightAnimation() async throws {
        let store = store()
        let before = store.game.position
        store.move(.left, animated: true)
        store.undo()
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(store.game.position, before)
        XCTAssertFalse(store.isAnimating)
        XCTAssertEqual(store.tiles.map(\.index), [1, 2])
        XCTAssertEqual(store.tiles.map(\.value), [2, 2])
    }

    func testRestartCancelsOldAnimation() async throws {
        let store = store()
        store.move(.left, animated: true)
        store.restart()
        let restarted = store.game.position
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(store.game.position, restarted)
        XCTAssertFalse(store.isAnimating)
        XCTAssertEqual(store.tiles.count, 2)
        XCTAssertEqual(store.game.position.score, 0)
    }

    func testReduceMotionUpdatesImmediately() {
        let store = store()
        store.move(.left, animated: false)
        XCTAssertFalse(store.isAnimating)
        XCTAssertEqual(store.tiles.first(where: { $0.index == 0 })?.value, 4)
        XCTAssertEqual(store.tiles.count, 2)
    }
}
