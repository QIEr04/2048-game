import Foundation

enum Direction: CaseIterable { case left, right, up, down }

struct TileMotion {
    let source: Int
    let destination: Int
    let value: Int
}

struct MovePlan {
    var position: Position
    var motions: [TileMotion] = []
    var mergedIndices: Set<Int> = []
}

struct Position: Codable, Equatable {
    var cells: [Int] = Array(repeating: 0, count: 16)
    var score = 0
    var continued = false
}

struct GameEngine: Codable {
    var position = Position()
    var history: [Position] = []
    var best = 0
    var hasWon: Bool { position.cells.contains { $0 >= 2048 } }
    var canUndo: Bool { !history.isEmpty }
    var isOver: Bool {
        !Direction.allCases.contains { shifted($0).cells != position.cells }
    }

    init() { newGame() }

    mutating func newGame() {
        position = Position()
        history = []
        spawn()
        spawn()
    }

    mutating func spawn() {
        let empty = position.cells.indices.filter { position.cells[$0] == 0 }
        guard let index = empty.randomElement() else { return }
        position.cells[index] = Self.spawnValue(for: Int.random(in: 0..<10))
    }

    static func spawnValue(for roll: Int) -> Int { roll < 8 ? 2 : 4 }

    func shifted(_ direction: Direction) -> Position {
        plannedMove(direction).position
    }

    func plannedMove(_ direction: Direction) -> MovePlan {
        var result = MovePlan(position: position)
        for line in 0..<4 {
            let indices = (0..<4).map { offset -> Int in
                switch direction {
                case .left: return line * 4 + offset
                case .right: return line * 4 + 3 - offset
                case .up: return offset * 4 + line
                case .down: return (3 - offset) * 4 + line
                }
            }
            let sources = indices.filter { position.cells[$0] != 0 }
            var merged: [Int] = []
            var cursor = 0
            while cursor < sources.count {
                let source = sources[cursor]
                let destination = indices[merged.count]
                let oldValue = position.cells[source]
                result.motions.append(TileMotion(source: source, destination: destination, value: oldValue))
                if cursor + 1 < sources.count && oldValue == position.cells[sources[cursor + 1]] {
                    let value = oldValue * 2
                    result.motions.append(TileMotion(source: sources[cursor + 1], destination: destination, value: oldValue))
                    result.mergedIndices.insert(destination)
                    merged.append(value)
                    result.position.score += value
                    cursor += 2
                } else {
                    merged.append(oldValue)
                    cursor += 1
                }
            }
            merged += Array(repeating: 0, count: 4 - merged.count)
            for (index, value) in zip(indices, merged) { result.position.cells[index] = value }
        }
        return result
    }

    @discardableResult
    mutating func move(_ direction: Direction) -> Bool {
        let next = shifted(direction)
        guard next.cells != position.cells else { return false }
        history.append(position)
        if history.count > 100 { history.removeFirst() }
        position = next
        spawn()
        best = max(best, position.score)
        return true
    }

    mutating func undo() {
        guard let previous = history.popLast() else { return }
        position = previous
    }
}
