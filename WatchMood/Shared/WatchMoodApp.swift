import SwiftUI
import HealthKit

@main
struct WatchMoodApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}

struct Reading: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

@MainActor
final class HealthModel: ObservableObject {
    @Published var samples: [Reading] = []
    @Published var message = "点击读取健康数据。数据仅在设备内处理。"
    @Published var busy = false
    private let store = HKHealthStore()

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        samples = []
        guard HKHealthStore.isHealthDataAvailable() else {
            message = "此设备不支持健康数据，请使用真机。"; return
        }
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        do {
            try await store.requestAuthorization(toShare: [], read: [type])
            let end = Date()
            let start = end.addingTimeInterval(-29 * 86400)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let values: [HKQuantitySample] = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                          limit: HKObjectQueryNoLimit,
                                          sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, result, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: result as? [HKQuantitySample] ?? []) }
                }
                store.execute(query)
            }
            samples = values.filter { $0.metadata?[HKMetadataKeyWasUserEntered] as? Bool != true }
                .map { Reading(date: $0.endDate, value: $0.quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))) }
                .filter { $0.value.isFinite && $0.value > 0 }
            message = samples.isEmpty ? "没有可读取的 HRV 数据。可能尚无记录或未获读取权限，请检查健康 App。" : "已读取 HRV；这不是实时情绪测量。"
        } catch { message = "读取失败：\(error.localizedDescription)" }
    }

    var trend: String {
        guard let latest = samples.first else { return "等待数据" }
        guard Date().timeIntervalSince(latest.date) < 6 * 3600 else { return "数据已过时，请稍后刷新" }
        let calendar = Calendar.current
        let history = samples.filter { !calendar.isDate($0.date, inSameDayAs: latest.date) }
        let days = Dictionary(grouping: history) { calendar.startOfDay(for: $0.date) }
        guard days.count >= 7 else { return "建立个人基线中（需要至少 7 个历史日）" }
        let daily = days.values.map { median($0.map(\.value)) }
        let baseline = median(daily)
        let ratio = latest.value / baseline
        if ratio < 0.8 { return "HRV 低于个人近期基线" }
        if ratio > 1.2 { return "HRV 高于个人近期基线" }
        return "HRV 接近个人近期基线"
    }
    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted(); let n = sorted.count
        guard n > 0 else { return 0 }
        return n % 2 == 0 ? (sorted[n/2-1] + sorted[n/2]) / 2 : sorted[n/2]
    }
}

struct MoodEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let mood: String
}

struct Dashboard: View {
    @StateObject private var health = HealthModel()
    @AppStorage("moodEntries") private var saved = Data()
    @State private var storageError = ""
    @State private var confirmDelete = false
    private let moods = ["开心", "平静", "紧张", "难过", "生气"]
    private var entries: [MoodEntry] { (try? JSONDecoder().decode([MoodEntry].self, from: saved)) ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("心绪 · WatchMood", systemImage: "heart.text.square")
                        .font(.headline).foregroundStyle(.mint)
                    Text(health.trend).font(.title3.bold())
                    if let latest = health.samples.first {
                        Text("HRV \(latest.value, specifier: "%.0f") ms")
                        Text(latest.date, style: .date)
                        Text(latest.date, style: .time).font(.caption)
                    }
                    Text(health.message).font(.caption).foregroundStyle(.secondary)
                    Button(health.busy ? "读取中…" : "读取 / 刷新健康数据") {
                        Task { await health.refresh() }
                    }.disabled(health.busy).buttonStyle(.borderedProminent)
                    Divider()
                    Text("此刻，你感觉如何？").font(.headline)
                    ForEach(moods, id: \.self) { mood in
                        Button(mood) { record(mood) }.buttonStyle(.bordered)
                    }
                    if !storageError.isEmpty { Text(storageError).foregroundStyle(.red) }
                    Text("最近记录（仅存于本设备）").font(.headline)
                    ForEach(entries.prefix(10)) { entry in
                        HStack { Text(entry.mood); Spacer(); Text(entry.date, style: .time) }
                        Text(entry.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                    if !entries.isEmpty {
                        Button("删除全部情绪记录", role: .destructive) { confirmDelete = true }
                    }
                    Text("HRV 会受运动、睡眠、疾病等影响，不能据此判断具体情绪。本版显示生理趋势，情绪来自你的主动记录。±20% 为原型展示阈值，未经过临床验证。")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding()
            }.navigationTitle("心绪")
                .confirmationDialog("删除本设备上的全部情绪记录？", isPresented: $confirmDelete) {
                    Button("全部删除", role: .destructive) { saved = Data() }
                }
        }
    }
    private func record(_ mood: String) {
        do {
            saved = try JSONEncoder().encode(Array(([MoodEntry(mood: mood)] + entries).prefix(1000)))
            storageError = ""
        } catch { storageError = "记录保存失败，请重试。" }
    }
}
