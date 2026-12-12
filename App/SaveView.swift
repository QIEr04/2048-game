import SwiftUI
import UniformTypeIdentifiers

private struct GameDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let game: GameEngine

    init(game: GameEngine) { self.game = game }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw SaveError.invalid }
        game = try GameEngine.decodeSave(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: try JSONEncoder().encode(game))
    }
}

private enum SaveAction: Identifiable {
    case replace(SaveSlot, GameEngine)
    case load(String, GameEngine)
    case failure(String)

    var id: String {
        switch self {
        case .replace(let slot, _): return slot.rawValue
        case .load(let source, _): return source
        case .failure(let text): return text
        }
    }
}

struct SaveView: View {
    @ObservedObject var store: GameStore
    @Environment(\.dismiss) private var dismiss
    @State private var snapshots: [SaveSlot: Snapshot] = [:]
    @State private var pending: SaveAction?
    @State private var importing = false
    @State private var exporting = false
    @State private var status = ""
    private let backups: [SaveSlot] = [.beforeAuto, .previous, .upgrade]
    private let manual = SaveSlot.allCases.filter(\.manual)

    var body: some View {
        NavigationStack {
            List {
                Section {
                    summary(store.game)
                    Button { exporting = true } label: {
                        Label("导出当前棋局", systemImage: "square.and.arrow.up")
                    }
                    Button { importing = true } label: {
                        Label("从文件导入", systemImage: "square.and.arrow.down")
                    }
                } header: { Text("当前棋局") }
                  footer: { Text("每步自动保存。换机或重新安装前，可将当前棋局和撤回记录导出到「文件」。") }

                Section("手动存档") {
                    ForEach(manual, id: \.self) { row($0) }
                }
                if backups.contains(where: { store.library.exists($0) }) {
                    Section {
                        ForEach(backups, id: \.self) { slot in
                            if store.library.exists(slot) { row(slot) }
                        }
                    } header: { Text("自动备份") }
                      footer: { Text("每次启动 AI 会替换「托管前的棋局」。读档、导入或开始新游戏时会替换「切换前的棋局」。升级备份始终保留。") }
                }
            }
            .navigationTitle("存档")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                if !status.isEmpty {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.bold()).padding(12)
                        .frame(maxWidth: .infinity).background(.regularMaterial)
                }
            }
            .onAppear { refresh() }
            .alert(item: $pending, content: alert)
            .fileExporter(isPresented: $exporting, document: GameDocument(game: store.game),
                          contentType: .json, defaultFilename: "2048-\(store.game.position.score)") { result in
                switch result {
                case .success: status = "已导出当前棋局"
                case .failure(let error): pending = .failure(error.localizedDescription)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: GameEngine.fileLimit + 1) ?? Data()
                    pending = .load("文件", try GameEngine.decodeSave(data))
                } catch { pending = .failure(error.localizedDescription) }
            }
        }
    }

    private func summary(_ game: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(game.position.score) 分").font(.headline.monospacedDigit())
            Text("最大方块 \(game.largest) · 可撤回 \(game.history.count) 步")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func row(_ slot: SaveSlot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(slot.title).font(.subheadline.bold())
            if let snapshot = snapshots[slot] {
                summary(snapshot.game)
                Text(snapshot.date.formatted(date: .numeric, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(store.library.exists(slot) ? "存档无法读取" : "空档位")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 20) {
                if slot.manual {
                    Button(snapshots[slot] == nil && !store.library.exists(slot) ? "保存本局" : "覆盖存档") {
                        save(store.game, in: slot)
                    }.frame(minHeight: 44)
                }
                if let snapshot = snapshots[slot] {
                    Button("读档") { pending = .load(slot.title, snapshot.game) }.frame(minHeight: 44)
                    if !slot.manual {
                        Menu("另存为") {
                            ForEach(manual, id: \.self) { target in
                                Button(target.title) { save(snapshot.game, in: target) }
                            }
                        }.frame(minHeight: 44)
                    }
                }
            }.buttonStyle(.borderless)
        }.padding(.top, 6)
    }

    private func refresh() {
        var current: [SaveSlot: Snapshot] = [:]
        for slot in SaveSlot.allCases { current[slot] = store.library.read(slot) }
        snapshots = current
    }

    private func save(_ game: GameEngine, in slot: SaveSlot) {
        if store.library.exists(slot) { pending = .replace(slot, game) }
        else { write(game, to: slot) }
    }

    private func write(_ game: GameEngine, to slot: SaveSlot) {
        do {
            try store.library.write(game, to: slot)
            refresh()
            status = "已保存到「\(slot.title)」"
        } catch { pending = .failure(error.localizedDescription) }
    }

    private func alert(_ action: SaveAction) -> Alert {
        switch action {
        case .replace(let slot, let game):
            return Alert(title: Text("覆盖「\(slot.title)」？"),
                         message: Text("该档位原来的棋局将被替换，无法撤销。"),
                         primaryButton: .destructive(Text("覆盖")) { write(game, to: slot) },
                         secondaryButton: .cancel(Text("取消")))
        case .load(let source, let game):
            let details = "得分 \(game.position.score.formatted())，最大方块 \(game.largest.formatted())。当前棋局会替换「切换前的棋局」，最高分保留较高值。"
            return Alert(title: Text("从「\(source)」恢复？"), message: Text(details),
                         primaryButton: .default(Text("恢复棋局")) {
                             do {
                                 try store.switchGame(to: game)
                                 dismiss()
                             } catch { pending = .failure(error.localizedDescription) }
                         }, secondaryButton: .cancel(Text("取消")))
        case .failure(let message):
            return Alert(title: Text("操作未完成"), message: Text(message),
                         dismissButton: .default(Text("知道了")))
        }
    }
}
