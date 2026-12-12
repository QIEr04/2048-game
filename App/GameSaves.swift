import Foundation

enum SaveError: LocalizedError {
    case invalid, writeFailed

    var errorDescription: String? {
        switch self {
        case .invalid: return "无法读取这份存档。请选择完整的 2048 存档文件。"
        case .writeFailed: return "备份失败，当前棋局已保留。请检查可用空间后重试。"
        }
    }
}

extension GameEngine {
    static let fileLimit = 256 * 1024

    static func decodeSave(_ data: Data) throws -> GameEngine {
        guard data.count <= fileLimit,
              let game = try? JSONDecoder().decode(Self.self, from: data) else { throw SaveError.invalid }
        return try game.validated()
    }

    func validated() throws -> GameEngine {
        guard history.count <= 100, best >= 0 else { throw SaveError.invalid }
        var game = self
        for state in [game.position] + game.history {
            guard state.cells.count == 16, state.cells.contains(where: { $0 > 0 }),
                  (0...Int.max / 2).contains(state.score),
                  state.cells.allSatisfy({ $0 == 0 || ((2...(1 << 30)).contains($0) && $0.nonzeroBitCount == 1) })
            else { throw SaveError.invalid }
            game.best = max(game.best, state.score)
        }
        return game
    }

    var largest: Int { position.cells.max() ?? 0 }
}

enum SaveSlot: String, CaseIterable {
    case first, second, third, previous, upgrade, beforeAuto

    var title: String {
        switch self {
        case .first: return "存档一"
        case .second: return "存档二"
        case .third: return "存档三"
        case .previous: return "切换前的棋局"
        case .upgrade: return "升级前的棋局"
        case .beforeAuto: return "托管前的棋局"
        }
    }

    var manual: Bool { self == .first || self == .second || self == .third }
}

struct Snapshot: Codable {
    let date: Date
    let game: GameEngine
}

// Keep the in-progress game readable by the original app. Independent files
// allow one slot to be replaced without rewriting the rest of the library.
struct SaveLibrary {
    static let activeKey = "quiet2048.save.v1"
    let defaults: UserDefaults
    let directory: URL

    init(defaults: UserDefaults = .standard,
         directory: URL = URL.applicationSupportDirectory.appendingPathComponent("Quiet2048")) {
        self.defaults = defaults
        self.directory = directory
    }

    func launch() -> (game: GameEngine, warning: String?) {
        let marker = "quiet2048.upgrade.v1_2"
        let data = defaults.data(forKey: Self.activeKey)
        let saved = data.flatMap { try? GameEngine.decodeSave($0) }
        var warning: String?
        if let data, saved == nil {
            defaults.set(data, forKey: "quiet2048.unreadable." + UUID().uuidString)
            warning = "上次的进度无法读取，已保留原始数据。可在「存档」中恢复备份。"
        }
        if !defaults.bool(forKey: marker) {
            if let saved, !exists(.upgrade) {
                do { try write(saved, to: .upgrade) }
                catch {
                    defaults.set(data, forKey: "quiet2048.upgrade.raw")
                    warning = "升级备份暂不可用，请在「存档」中导出当前棋局。"
                }
            }
            defaults.set(true, forKey: marker)
        }
        return (saved ?? GameEngine(), warning)
    }

    func saveActive(_ game: GameEngine) {
        // GameEngine contains only Codable integers, booleans and arrays.
        if let data = try? JSONEncoder().encode(game) {
            defaults.set(data, forKey: Self.activeKey)
        }
    }

    private func url(_ slot: SaveSlot) -> URL {
        directory.appendingPathComponent(slot.rawValue + ".json")
    }

    func exists(_ slot: SaveSlot) -> Bool {
        FileManager.default.fileExists(atPath: url(slot).path)
    }

    func read(_ slot: SaveSlot) -> Snapshot? {
        guard let data = try? Data(contentsOf: url(slot)), data.count <= GameEngine.fileLimit,
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data),
              let game = try? snapshot.game.validated() else { return nil }
        return Snapshot(date: snapshot.date, game: game)
    }

    func write(_ game: GameEngine, to slot: SaveSlot) throws {
        do {
            let data = try JSONEncoder().encode(Snapshot(date: Date(), game: game))
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url(slot), options: .atomic)
        } catch { throw SaveError.writeFailed }
    }
}

enum RestartStep: Int {
    case review = 1, backup, finalCheck

    var next: RestartStep? { RestartStep(rawValue: rawValue + 1) }
}
