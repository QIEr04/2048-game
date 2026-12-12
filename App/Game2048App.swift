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
    @Published private(set) var isAutoPlaying = false
    @Published private(set) var autoSteps = 0
    private var autoTask: Task<Void, Never>?
    private var animationTask: Task<Void, Never>?
    let library: SaveLibrary
    @Published var warning: String?
    @Published private(set) var milestone: Int?
    private var milestoneTask: Task<Void, Never>?

    init(library: SaveLibrary = SaveLibrary()) {
        self.library = library
        let launch = library.launch()
        game = launch.game
        warning = launch.warning
        syncTiles()
    }

    func save() { library.saveActive(game) }

    private func celebrate(_ value: Int) {
        milestoneTask?.cancel()
        milestone = value
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        milestoneTask = Task { @MainActor in
            do { try await Task.sleep(nanoseconds: 2_500_000_000) }
            catch { return }
            self.milestone = nil
        }
    }

    private func syncTiles() {
        tiles = game.position.cells.enumerated().compactMap { index, value in
            value == 0 ? nil : RenderTile(index: index, value: value)
        }
    }

    func startAutoPlay(animated: Bool) throws {
        guard !isAutoPlaying, !game.isOver else { return }
        try library.write(game, to: .beforeAuto)
        autoSteps = 0
        isAutoPlaying = true
        autoTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                // Wait for the previous slide to settle before planning the next one.
                do { try await Task.sleep(nanoseconds: 410_000_000) }
                catch { return }
                guard let snapshot = self?.game else { return }
                if self?.isAnimating == true { continue }
                let direction = await AutoPlayer.choose(in: snapshot)
                guard !Task.isCancelled, let store = self, store.isAutoPlaying else { return }
                guard let direction, store.game.position == snapshot.position else {
                    store.stopAutoPlay()
                    return
                }
                store.play(direction, animated: animated, automatic: true)
                if store.game.position.cells == snapshot.position.cells || store.game.isOver {
                    store.stopAutoPlay()
                    return
                }
            }
        }
    }

    func stopAutoPlay() {
        autoTask?.cancel()
        autoTask = nil
        isAutoPlaying = false
    }

    func move(_ direction: Direction, animated: Bool) {
        if isAutoPlaying {
            stopAutoPlay()
            if isAnimating { cancelAnimation(); syncTiles() }
        }
        play(direction, animated: animated, automatic: false)
    }

    private func play(_ direction: Direction, animated: Bool, automatic: Bool) {
        guard !isAnimating, automatic || !game.hasWon || game.position.continued else { return }
        let plan = game.plannedMove(direction)
        let oldTiles = tiles
        guard game.move(direction) else { return }
        if automatic {
            autoSteps += 1
            if game.hasWon { game.position.continued = true }
        }
        if game.largest >= 2048 && game.largest > (oldTiles.map(\.value).max() ?? 0) {
            celebrate(game.largest)
        } else if !automatic {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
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
        milestoneTask?.cancel()
        milestone = nil
        animationTask?.cancel()
        animationTask = nil
        isAnimating = false
    }
    func undo() { stopAutoPlay(); cancelAnimation(); game.undo(); syncTiles(); save() }
    func restart() throws {
        var fresh = game
        fresh.newGame()
        try switchGame(to: fresh)
    }

    func switchGame(to candidate: GameEngine) throws {
        stopAutoPlay()
        var target = try candidate.validated()
        target.best = max(game.best, target.best)
        try library.write(game, to: .previous)
        cancelAnimation()
        game = target
        syncTiles()
        save()
    }
    func keepPlaying() { game.position.continued = true; save() }
}

struct GameView: View {
    @StateObject private var store = GameStore()
    @Environment(\.scenePhase) private var phase
    @State private var backupFailed = false
    @State private var showRestart = false
    @State private var showSaves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    private var style: GameStyle { GameStyle(dark: scheme == .dark) }
    private var showWin: Bool { !store.isAutoPlaying && store.game.hasWon && !store.game.position.continued }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 700
            ScrollView {
                VStack(spacing: compact ? 14 : 21) {
                    header
                    actions
                    board
                    HStack(spacing: 10) {
                        directionButton(.left, "arrow.left", "向左")
                        directionButton(.up, "arrow.up", "向上")
                        directionButton(.down, "arrow.down", "向下")
                        directionButton(.right, "arrow.right", "向右")
                    }
                    autoControls
                    if let warning = store.warning {
                        Text(warning).font(.footnote)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, compact ? 12 : 20)
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollDisabled(geometry.size.height >= geometry.size.width + 338
                            && typeSize <= .large && store.warning == nil)
        }
        .background(style.paper.ignoresSafeArea())
        .onChange(of: phase) { state in
            if state != .active { store.stopAutoPlay() }
        }
        .onChange(of: store.isAutoPlaying) { active in
            UIApplication.shared.isIdleTimerDisabled = active
        }
        .onDisappear {
            store.stopAutoPlay()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .alert("未能开始托管", isPresented: $backupFailed) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("托管前备份失败，当前棋局未变。请检查可用空间后重试。")
        }
        .sheet(isPresented: $showRestart) {
            RestartView(store: store)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSaves) { SaveView(store: store) }
    }

    private var autoControls: some View {
        let active = store.isAutoPlaying
        let over = store.game.isOver
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button {
                if active {
                    store.stopAutoPlay()
                } else {
                    do { try store.startAutoPlay(animated: !reduceMotion) }
                    catch { backupFailed = true }
                }
            } label: {
                Label(active ? "停止托管" : "AI 托管", systemImage: active ? "stop.fill" : "play.fill")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 16).frame(minHeight: 46)
                    .foregroundStyle(active ? style.onPrimary : style.primary)
                    .background(active ? style.primary : style.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(over && !active)
            .opacity(over && !active ? 0.55 : 1)
            .accessibilityHint(active ? "停止自动移动，保留当前局" : "自动备份当前局，托管时屏幕保持常亮")
            Group {
                if active {
                    Text("已走 \(store.autoSteps) 步 · 屏幕常亮")
                } else if over {
                    Text("无路可走，托管已停")
                } else {
                    Text("开始前自动备份棋局")
                }
            }
            .font(.subheadline).foregroundStyle(style.ink.opacity(0.82))
            .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .center : .trailing)
        }
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text("2048")
                    .font(.system(size: 50, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.7)
                Group {
                    if let value = store.milestone {
                        Label("新纪录 \(value)", systemImage: "sparkles")
                    } else if store.game.largest >= 2048 {
                        Label("目标 \(store.game.largest * 2)", systemImage: "flag.fill")
                    } else {
                        Text("每一步，都有新可能")
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(style.ink.opacity(0.83))
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 6) {
                scoreLabel("得分", store.game.position.score)
                scoreLabel("最高分", store.game.best)
            }.frame(maxWidth: .infinity)
        }
        .foregroundStyle(style.ink)
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button { store.undo() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.uturn.backward")
                    Text("撤回")
                    Text(String(store.game.history.count))
                        .font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(style.onPrimary.opacity(0.16), in: Capsule())
                }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(style.onPrimary)
                .background(style.primary, in: RoundedRectangle(cornerRadius: 13))
            }
            .disabled(!store.game.canUndo)
            .opacity(store.game.canUndo ? 1 : 0.62)
            .accessibilityLabel("撤回上一步")
            .accessibilityValue("可撤回 \(store.game.history.count) 步")
            .accessibilityHint("恢复上一回合的棋盘和得分")
            actionButton("存档", "tray.full", action: { store.stopAutoPlay(); showSaves = true })
            actionButton("新游戏", "arrow.clockwise", action: { store.stopAutoPlay(); showRestart = true })
        }
        .font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
        .buttonStyle(.plain)
    }

    private func actionButton(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) { Image(systemName: icon); Text(title) }
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(style.ink)
                .background(style.surface, in: RoundedRectangle(cornerRadius: 13))
        }
    }

    private var board: some View {
        GeometryReader { geometry in
            let cell = (geometry.size.width - 24) / 4
            ZStack(alignment: .topLeading) {
                ForEach(0..<16, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 12)
                        .fill(GameStyle.tile(0))
                        .frame(width: cell, height: cell)
                        .position(x: CGFloat(index % 4) * (cell + 8) + cell / 2,
                                  y: CGFloat(index / 4) * (cell + 8) + cell / 2)
                        .accessibilityHidden(true)
                }
                ForEach(store.tiles) { tile in
                    TileFace(value: tile.value, side: cell)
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
        .background(style.board, in: RoundedRectangle(cornerRadius: 20))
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
                    Text(showWin ? "要继续挑战更大的数字吗？" : "撤回一步，试试另一个方向。")
                        .font(.subheadline).multilineTextAlignment(.center)
                    if showWin {
                        Button("继续挑战") { store.keepPlaying() }.foregroundStyle(.white).buttonStyle(.borderedProminent).tint(Color(rgb: 0x304E3B))
                    } else if store.game.canUndo {
                        Button("撤回一步") { store.undo() }.foregroundStyle(.white).buttonStyle(.borderedProminent).tint(Color(rgb: 0x304E3B))
                    }
                    Button("新游戏") { store.stopAutoPlay(); showRestart = true }.buttonStyle(.bordered).tint(style.ink)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            }
        }
    }

    private func scoreLabel(_ label: String, _ value: Int) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption).fixedSize()
            Spacer(minLength: 0)
            Text(value.formatted())
                .font(.system(.headline, design: .rounded, weight: .bold))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(style.surface, in: RoundedRectangle(cornerRadius: 10))
    }

    private func directionButton(_ direction: Direction, _ icon: String, _ label: String) -> some View {
        Button(action: { store.move(direction, animated: !reduceMotion) }) {
            Image(systemName: icon)
                .font(.title3.weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(style.ink)
                .background(style.surface, in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}
