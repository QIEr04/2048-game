import Foundation

var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ name: String) {
    precondition(condition(), "FAILED: \(name)")
    checks += 1
}
func fixture(_ cells: [Int], score: Int = 0) -> GameEngine {
    var game = GameEngine()
    game.position = Position(cells: cells, score: score)
    game.history = []
    return game
}

let blank = Array(repeating: 0, count: 12)
expect((0..<10).map { GameEngine.spawnValue(for: $0) }.filter { $0 == 2 }.count == 8, "80 percent probability of 2")
expect((0..<10).map { GameEngine.spawnValue(for: $0) }.filter { $0 == 4 }.count == 2, "20 percent probability of 4")
let initial = GameEngine()
expect(initial.position.cells.filter { $0 > 0 }.count == 2, "two starting tiles")
expect(!initial.canUndo, "no initial undo")
var game = fixture([2, 2, 2, 2] + blank)
expect(Array(game.shifted(.left).cells.prefix(4)) == [4, 4, 0, 0], "merge each tile once")
expect(game.shifted(.left).score == 8, "merge score")
let plan = game.plannedMove(.left)
expect(plan.motions.map { $0.source } == [0,1,2,3], "each original tile has a slide")
expect(plan.motions.map { $0.destination } == [0,0,1,1], "merge partners slide to same destination")
expect(plan.mergedIndices == Set([0,1]), "merge pop targets")
expect(Array(game.shifted(.right).cells.prefix(4)) == [0, 0, 4, 4], "right order")
game = fixture([2, 2, 4, 0] + blank)
expect(Array(game.shifted(.left).cells.prefix(4)) == [4, 4, 0, 0], "no chain merge")
game = fixture([2, 0, 2, 2] + blank)
expect(Array(game.shifted(.left).cells.prefix(4)) == [4, 2, 0, 0], "compress before merging")
game = fixture([2,0,0,0, 2,0,0,0, 4,0,0,0, 4,0,0,0])
expect([0,4,8,12].map { game.shifted(.up).cells[$0] } == [4,8,0,0], "up")
expect([0,4,8,12].map { game.shifted(.down).cells[$0] } == [0,0,4,8], "down")
game = fixture([2, 2, 0, 0] + blank, score: 16)
let before = game.position
expect(game.move(.left), "valid move")
expect(game.position.cells.filter { $0 > 0 }.count == 2, "one new tile after merge")
expect(game.position.score == 20 && game.best == 20, "score and record")
let encoded = try JSONEncoder().encode(game)
var restored = try JSONDecoder().decode(GameEngine.self, from: encoded)
restored.undo()
expect(restored.position == before, "save preserves undo")
game.undo()
expect(game.position == before, "undo restores exact board and score")
expect(game.best == 20, "undo preserves record")
game.undo()
expect(game.position == before, "empty undo safe")
game = fixture([2, 0, 0, 0] + blank)
let unchanged = game.position
expect(!game.move(.left), "invalid move ignored")
expect(game.position == unchanged && !game.canUndo, "invalid move does not spawn or consume undo")
game = fixture([2,4,2,4, 4,2,4,2, 2,4,2,4, 4,2,4,2])
expect(game.isOver, "dead board")
game.position.cells[0] = 4
expect(!game.isOver, "full board with merge still playable")
game.position.cells[0] = 2048
expect(game.hasWon, "2048 win")
game.best = 1200
game.newGame()
expect(game.best == 1200 && game.position.score == 0 && !game.canUndo, "restart preserves best only")

// Direction symmetry and undo across many generated, reachable games.
for _ in 0..<30 {
    var randomGame = GameEngine()
    for _ in 0..<100 {
        let old = randomGame.position
        let direction = Direction.allCases.randomElement()!
        let shifted = randomGame.shifted(direction)
        let motionPlan = randomGame.plannedMove(direction)
        expect(Set(motionPlan.motions.map { $0.source }) == Set(old.cells.indices.filter { old.cells[$0] != 0 }), "animation covers every source once")
        expect(motionPlan.motions.count == old.cells.filter { $0 != 0 }.count, "animation has no duplicate source")
        var animatedCells = Array(repeating: 0, count: 16)
        for motion in motionPlan.motions { animatedCells[motion.destination] += motion.value }
        expect(animatedCells == shifted.cells, "animation destinations match rules in every direction")
        expect(shifted.cells.reduce(0,+) == old.cells.reduce(0,+), "move conserves tile sum")
        if randomGame.move(direction) {
            let sumDelta = randomGame.position.cells.reduce(0,+) - old.cells.reduce(0,+)
            expect(sumDelta == 2 || sumDelta == 4, "exactly one tile spawns")
            var copy = randomGame
            copy.undo()
            expect(copy.position == old, "random undo exact restoration")
        }
    }
}
game = fixture([2, 2, 0, 0] + blank)
game.history = Array(repeating: Position(), count: 100)
game.move(.left)
expect(game.history.count == 100, "history capped at 100")
print("PASS: \(checks) game rule, persistence and undo checks")
