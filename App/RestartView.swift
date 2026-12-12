import SwiftUI

struct RestartView: View {
    @ObservedObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var step = RestartStep.review
    @State private var locked = false
    @State private var failure: String?

    private var copy: (symbol: String, title: String, detail: String, action: String) {
        switch step {
        case .review:
            return ("arrow.clockwise", "结束这局游戏？",
                    "本局得分 \(store.game.position.score.formatted())，最大方块 \(store.game.largest.formatted())。新游戏会从 0 分开始。",
                    "确认结束本局")
        case .backup:
            let detail = store.library.exists(.previous)
                ? "本局会替换「切换前的棋局」。想保留之前的备份，请先取消并把它另存到手动档位。"
                : "本局和撤回记录会保存在「存档」的「切换前的棋局」中。下次切换会替换它。"
            return ("tray.full", "保留当前棋局", detail, "确认备份方式")
        case .finalCheck:
            return ("checkerboard.rectangle", "确定开始新游戏？",
                    "最高分和手动存档都会保留。确认后将备份本局，重新生成棋盘。",
                    "备份并开始新游戏")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("新游戏 · 第 \(step.rawValue) 步，共 3 步")
                    .font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Image(systemName: copy.symbol).font(.largeTitle)
                Text(copy.title).font(.title2.bold())
                Text(copy.detail).foregroundStyle(.secondary)
                if let failure { Text(failure).foregroundStyle(.red) }
                Button(action: confirm) {
                    Text(copy.action).bold().foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(rgb: step == .finalCheck ? 0xA33432 : 0x304E3B))
                .disabled(locked)
                Button("取消，继续本局", role: .cancel) { dismiss() }
                    .frame(minHeight: 44)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.vertical, 30)
        }
    }

    private func confirm() {
        guard !locked else { return }
        locked = true
        if let next = step.next {
            step = next
            // Ignore an accidental double tap on the previous step.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                locked = false
            }
        } else {
            do {
                try store.restart()
                dismiss()
            } catch {
                failure = error.localizedDescription
                locked = false
            }
        }
    }
}
