import XCTest
@testable import Quiet2048

@MainActor
final class GameStoreTests: XCTestCase {
    private func library() -> SaveLibrary {
        let name = UUID().uuidString
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock {
            UserDefaults(suiteName: name)?.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        return SaveLibrary(defaults: defaults, directory: directory)
    }

    private func store() -> GameStore {
        let store = GameStore(library: library())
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
        try store.restart()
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

    func testV1UpgradeAndUndo() async throws {
        let saves = library()
        let legacy = """
        {"position":{"cells":[4096,0,2,0,0,0,0,0,0,0,0,0,0,0,0,0],"score":48000,"continued":true},
         "history":[{"cells":[2048,2048,0,0,0,0,0,0,0,0,0,0,0,0,0,0],"score":43904,"continued":true}],
         "best":50000}
        """
        saves.defaults.set(Data(legacy.utf8), forKey: "quiet2048.save.v1")
        let first = GameStore(library: saves)
        XCTAssertEqual(first.game.largest, 4096)
        XCTAssertTrue(first.game.position.continued)
        XCTAssertEqual(first.game.history.count, 1)
        first.undo()
        let launch = GameStore(library: saves)
        XCTAssertEqual(launch.game.position.score, 43904)
        XCTAssertEqual(launch.game.best, 50000)
        XCTAssertEqual(saves.read(.upgrade)?.game.largest, 4096)
        XCTAssertEqual(saves.read(.upgrade)?.game.history.count, 1)
    }

    func testSlotsRoundTripAndRestartBackup() async throws {
        let store = store()
        let saves = store.library
        try saves.write(store.game, to: .first)
        store.move(.left, animated: false)
        let before = store.game
        try saves.write(before, to: .second)
        try saves.write(before, to: .third)
        try store.restart()
        XCTAssertEqual(store.game.best, before.best)
        XCTAssertEqual(saves.read(.previous)?.game.history, before.history)
        XCTAssertEqual(saves.read(.first)?.game.position.score, 0)
        XCTAssertEqual(saves.read(.second)?.game.position, before.position)
        let restored = GameStore(library: saves)
        let fresh = restored.game.position
        try restored.switchGame(to: XCTUnwrap(saves.read(.previous)).game)
        XCTAssertEqual(saves.read(.previous)?.game.position, fresh)
        XCTAssertEqual(restored.game.position, before.position)
        XCTAssertEqual(restored.game.history, before.history)
        try restored.switchGame(to: XCTUnwrap(saves.read(.first)).game)
        XCTAssertEqual(restored.game.best, before.best)
        XCTAssertEqual(saves.read(.third)?.game.history, before.history)
    }

    func testInvalidImportsLeaveBoardAlone() async throws {
        let store = store()
        let initial = store.game
        var bad = initial
        bad.position.cells[0] = 3
        XCTAssertThrowsError(try store.switchGame(to: bad))
        bad = initial
        bad.history = Array(repeating: initial.position, count: 101)
        XCTAssertThrowsError(try GameEngine.decodeSave(JSONEncoder().encode(bad)))
        bad.history = [Position(cells: [2])]
        XCTAssertThrowsError(try store.switchGame(to: bad))
        XCTAssertThrowsError(try GameEngine.decodeSave(Data("{}".utf8)))
        XCTAssertEqual(store.game.position, initial.position)
        XCTAssertFalse(store.library.exists(.previous))
    }

    func testBlockedBackupStopsRestart() async throws {
        let store = store()
        let before = store.game.position
        try Data([1]).write(to: store.library.directory)
        XCTAssertThrowsError(try store.restart())
        XCTAssertEqual(store.game.position, before)
    }

    func testExportRestoresFullHistoryAndCancelsAnimation() async throws {
        let store = store()
        var game = store.game
        game.position.cells[0] = 8192
        game.position.continued = true
        game.history = Array(repeating: store.game.position, count: 100)
        game.best = 100000
        let exported = try JSONEncoder().encode(game)
        let imported = try GameEngine.decodeSave(exported)
        store.move(.right, animated: true)
        try store.switchGame(to: imported)
        try await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertFalse(store.isAnimating)
        XCTAssertEqual(store.tiles.map(\.value), [8192, 2, 2])
        XCTAssertEqual(store.game.best, game.best)
        XCTAssertEqual(store.game.history, game.history)
        XCTAssertEqual(GameStore(library: store.library).game.position, game.position)
    }

    func testRestartStepsAndTileMilestones() async throws {
        XCTAssertEqual(RestartStep.review.next, .backup)
        XCTAssertEqual(RestartStep.backup.next, .finalCheck)
        XCTAssertNil(RestartStep.finalCheck.next)
        XCTAssertEqual(Set(GameStyle.colors.dropFirst(10)).count, 20)
        let store = store()
        store.game.position = Position(cells: [2048,2048] + Array(repeating: 0, count: 14), continued: true)
        store.undo()
        store.move(.left, animated: false)
        XCTAssertEqual(store.milestone, 4096)
        store.undo()
        XCTAssertNil(store.milestone)
    }
}
