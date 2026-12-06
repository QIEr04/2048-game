import SwiftUI
import UIKit

@main
struct Game2048App: App {
    var body: some Scene { WindowGroup { GameView() } }
}

struct RenderTile: Identifiable {
    let id: UUID
    var index: Int
    var value: Int
    var scale: CGFloat = 1

    init(id: UUID = UUID(), index: Int, value: Int, scale: CGFloat = 1) {
        self.id = id; self.index = index; self.value = value; self.scale = scale
    }
}

@MainActor
final class GameStore: ObservableObject {
    @Published var game: GameEngine
    @Published var tiles: [RenderTile] = []
    @Published var isAnimating = false
    private var animationTask: Task<Void, Never>?
    private let key = "quiet2048.save.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(GameEngine.self, from: data),
           ([saved.position] + saved.history).allSatisfy({ state in
               state.cells.count == 16 && state.score >= 0 && state.cells.allSatisfy {
                   $0 == 0 || ($0 >= 2 && $0 <= (1 << 30) && ($0 & ($0 - 1)) == 0)
               }
           }) {
            game = saved
        } else { game = GameEngine() }
        syncTiles()
    }

    func save() {
        if let data = try? JSONEncoder().encode(game) { UserDefaults.standard.set(data, forKey: key) }
    }
    private func syncTiles() {
        tiles = game.position.cells.enumerated().compactMap { index, value in
            value == 0 ? nil : RenderTile(index: index, value: value)
        }
    }

    func move(_ direction: Direction, animated: Bool) {
        guard !isAnimating, !game.hasWon || game.position.continued else { return }
        let plan = game.plannedMove(direction)
        let oldTiles = tiles
        guard game.move(direction) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        save()
        guard animated else { syncTiles(); return }
        isAnimating = true
        // Keep each original tile's identity while it travels to its destination.
        withAnimation(.easeInOut(duration: 0.14)) {
            tiles = plan.motions.compactMap { motion in
                guard var tile = oldTiles.first(where: { $0.index == motion.source }) else { return nil }
                tile.index = motion.destination
                return tile
            }
        }
        animationTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 140_000_000)
                guard !Task.isCancelled else { return }
                var settled: [RenderTile] = []
                for index in 0..<16 where self.game.position.cells[index] != 0 {
                    let value = self.game.position.cells[index]
                    if let motion = plan.motions.first(where: { $0.destination == index }),
                       let old = oldTiles.first(where: { $0.index == motion.source }) {
                        settled.append(RenderTile(id: old.id, index: index, value: value,
                                                  scale: plan.mergedIndices.contains(index) ? 1.13 : 1))
                    } else {
                        settled.append(RenderTile(index: index, value: value, scale: 0.05))
                    }
                }
                // Merged numbers and the new tile appear after the slide finishes.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { self.tiles = settled }
                try await Task.sleep(nanoseconds: 16_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.18, dampingFraction: 0.65)) {
                    for index in self.tiles.indices { self.tiles[index].scale = 1 }
                }
                try await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
                self.isAnimating = false
            } catch { /* Undo/restart cancels the in-flight presentation. */ }
        }
    }
    private func cancelAnimation() {
        animationTask?.cancel()
        animationTask = nil
        isAnimating = false
    }
    func undo() { cancelAnimation(); game.undo(); syncTiles(); save() }
    func restart() { cancelAnimation(); game.newGame(); syncTiles(); save() }
    func keepPlaying() { game.position.continued = true; save() }
}

struct GameView: View {
    @StateObject private var store = GameStore()
    @State private var confirmRestart = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let ink = Color(red: 0.24, green: 0.26, blue: 0.22)
    private var showWin: Bool { store.game.hasWon && !store.game.position.continued }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("2048").font(.system(size: 54, weight: .heavy, design: .rounded))
                            Text("每一步，都有新可能").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        VStack(spacing: 8) {
                            scoreLabel("得分", store.game.position.score)
                            scoreLabel("最高分", store.game.best)
                        }
                    }
                    HStack(spacing: 12) {
                        Button(action: { store.undo() }) {
                            Label("回撤 \(store.game.history.count)", systemImage: "arrow.uturn.backward")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent).tint(ink)
                        .disabled(!store.game.canUndo)
                        .accessibilityLabel("回撤上一步")
                        .accessibilityHint("恢复上一回合的棋盘和得分，最多连续回撤一百步")
                        Button(action: { confirmRestart = true }) {
                            Label("新游戏", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.bordered).tint(ink)
                    }
                    board
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            directionButton(.left, "arrow.left", "向左")
                            directionButton(.up, "arrow.up", "向上")
                            directionButton(.down, "arrow.down", "向下")
                            directionButton(.right, "arrow.right", "向右")
                        }
                        Text("滑动棋盘，合并相同数字。\n走错了？随时回撤，慢慢来。")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }.frame(maxWidth: .infinity)
                }
                .padding(24)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollDisabled(geometry.size.height > 760)
        }
        .foregroundStyle(ink)
        .background(Color(red: 0.97, green: 0.96, blue: 0.93).ignoresSafeArea())
        .preferredColorScheme(.light)
        .alert("开始新游戏？", isPresented: $confirmRestart) {
            Button("取消", role: .cancel) {}
            Button("重新开始", role: .destructive) { store.restart() }
        } message: { Text("当前棋盘和回撤记录将清空，最高分会保留。") }
    }

    private var board: some View {
        GeometryReader { geometry in
            let cell = (geometry.size.width - 24) / 4
            ZStack(alignment: .topLeading) {
                ForEach(0..<16, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(tileColor(0))
                        .frame(width: cell, height: cell)
                        .position(x: CGFloat(index % 4) * (cell + 8) + cell / 2,
                                  y: CGFloat(index / 4) * (cell + 8) + cell / 2)
                        .accessibilityHidden(true)
                }
                ForEach(store.tiles) { tile in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(tileColor(tile.value))
                        .overlay {
                            Text("\(tile.value)")
                                .font(.system(size: tile.value >= 1024 ? 25 : 33, weight: .bold, design: .rounded))
                                .minimumScaleFactor(0.35).lineLimit(1).padding(4)
                                .foregroundStyle(tile.value >= 8 ? .white : ink)
                        }
                        .frame(width: cell, height: cell)
                        .scaleEffect(tile.scale)
                        .position(x: CGFloat(tile.index % 4) * (cell + 8) + cell / 2,
                                  y: CGFloat(tile.index / 4) * (cell + 8) + cell / 2)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("第\(tile.index / 4 + 1)行，第\(tile.index % 4 + 1)列，\(tile.value)")
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .padding(10)
        .background(Color(red: 0.76, green: 0.77, blue: 0.71), in: RoundedRectangle(cornerRadius: 20))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 20).onEnded { gesture in
            let x = gesture.translation.width
            let y = gesture.translation.height
            store.move(abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .down : .up), animated: !reduceMotion)
        })
        .overlay {
            if !store.isAnimating && (showWin || store.game.isOver) {
                VStack(spacing: 16) {
                    Text(showWin ? "合成 2048！" : "这局很精彩")
                        .font(.title2.bold())
                    Text(showWin ? "要继续挑战更大的数字吗？" : "回撤一步，试试另一个方向。")
                        .font(.subheadline).multilineTextAlignment(.center)
                    if showWin {
                        Button("继续挑战") { store.keepPlaying() }.buttonStyle(.borderedProminent).tint(ink)
                    } else if store.game.canUndo {
                        Button("回撤一步") { store.undo() }.buttonStyle(.borderedProminent).tint(ink)
                    }
                    Button("新游戏") { confirmRestart = true }.buttonStyle(.bordered).tint(ink)
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private func scoreLabel(_ label: String, _ value: Int) -> some View {
        HStack {
            Text(label).font(.caption)
            Spacer(minLength: 8)
            Text("\(value)").font(.system(.subheadline, design: .rounded, weight: .bold))
        }.padding(.horizontal, 10).padding(.vertical, 6)
            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
            .frame(width: 124)
    }

    private func directionButton(_ direction: Direction, _ icon: String, _ label: String) -> some View {
        Button(action: { store.move(direction, animated: !reduceMotion) }) {
            Image(systemName: icon).frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.bordered).tint(ink).accessibilityLabel(label)
    }

    private func tileColor(_ value: Int) -> Color {
        switch value {
        case 0: return Color.white.opacity(0.24)
        case 2: return Color(red: 0.92, green: 0.92, blue: 0.85)
        case 4: return Color(red: 0.86, green: 0.89, blue: 0.74)
        case 8: return Color(red: 0.53, green: 0.65, blue: 0.43)
        case 16: return Color(red: 0.38, green: 0.56, blue: 0.36)
        case 32: return Color(red: 0.27, green: 0.47, blue: 0.36)
        case 64: return Color(red: 0.17, green: 0.38, blue: 0.32)
        case 128: return Color(red: 0.74, green: 0.57, blue: 0.24)
        case 256: return Color(red: 0.71, green: 0.48, blue: 0.18)
        case 512: return Color(red: 0.69, green: 0.38, blue: 0.19)
        case 1024: return Color(red: 0.63, green: 0.30, blue: 0.19)
        default: return Color(red: 0.38, green: 0.28, blue: 0.24)
        }
    }
}
