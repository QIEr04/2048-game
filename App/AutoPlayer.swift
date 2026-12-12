import Foundation

// Expectimax. Only copies of the board are explored; spawning, undo history
// and scoring in the live game are still handled by GameEngine.move.
enum AutoPlayer {
    private static let loss = -1_000_000.0

    // Keep CPU work off the main actor and inherit cancellation from the session.
    static func choose(in game: GameEngine) async -> Direction? {
        let spaces = game.position.cells.filter { $0 == 0 }.count
        let depth = spaces <= 2 ? 4 : (spaces <= 6 ? 3 : 2)
        var search = Search()
        return search.bestMove(game, depth: depth, probability: 1).direction
    }

    private struct Search {
        var evaluations = [[Int]: Double]()

        mutating func bestMove(_ game: GameEngine, depth: Int, probability: Double)
            -> (direction: Direction?, score: Double) {
            var choice: Direction?
            var best = -Double.infinity
            for direction in Direction.allCases {
                if Task.isCancelled { return (nil, loss) }
                let after = game.shifted(direction)
                guard after.cells != game.position.cells else { continue }
                var next = game
                next.position = after
                let score = depth == 1 || probability < 0.0005
                    ? evaluate(after.cells)
                    : expected(next, depth: depth - 1, probability: probability)
                if score > best {
                    best = score
                    choice = direction
                }
            }
            return (choice, choice == nil ? loss : best)
        }

        private mutating func expected(_ game: GameEngine, depth: Int, probability: Double) -> Double {
            let empty = game.position.cells.indices.filter { game.position.cells[$0] == 0 }
            guard !empty.isEmpty else { return loss }
            var total = 0.0
            var next = game
            for index in empty {
                if Task.isCancelled { return loss }
                for (value, weight) in [(2, 0.8), (4, 0.2)] {
                    next.position.cells[index] = value
                    let chance = weight / Double(empty.count)
                    let result = bestMove(next, depth: depth, probability: probability * chance)
                    total += chance * result.score
                }
                next.position.cells[index] = 0
            }
            return total
        }

        private mutating func evaluate(_ cells: [Int]) -> Double {
            if let cached = evaluations[cells] { return cached }
            let ranks = cells.map { $0 == 0 ? 0 : $0.trailingZeroBitCount }
            let largest = ranks.max() ?? 0
            var score = 0.0
            for rank in ranks where rank == 0 { score += 280 }
            // A large tile in any corner is useful. Never force a particular
            // corner when taking over a game that is already in progress.
            if ranks[0] != largest && ranks[3] != largest &&
               ranks[12] != largest && ranks[15] != largest {
                score -= Double(largest * largest * 12)
            }

            for line in 0..<8 {
                var increasing = 0, decreasing = 0
                var adjacent = 0, lastOccupied = 0
                for offset in 0..<4 {
                    let index = line < 4 ? line * 4 + offset : offset * 4 + line - 4
                    let rank = ranks[index]
                    if offset > 0 {
                        // Changes of direction around high tiles are expensive.
                        let delta = rank * rank * rank - adjacent * adjacent * adjacent
                        if delta > 0 { increasing += delta } else { decreasing -= delta }
                    }
                    adjacent = rank
                    if rank == 0 { continue }
                    if rank == lastOccupied { score += 90 }
                    if lastOccupied != 0 { score -= Double(abs(rank - lastOccupied) * 12) }
                    lastOccupied = rank
                }
                score -= 3.0 * Double(min(increasing, decreasing))
            }
            evaluations[cells] = score
            return score
        }
    }
}
