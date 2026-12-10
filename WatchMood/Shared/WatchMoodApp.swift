import SwiftUI
import HealthKit
import Charts

@main
struct WatchMoodApp: App {
    var body: some Scene { WindowGroup { Dashboard() } }
}

@MainActor
final class HealthModel: ObservableObject {
    @Published var samples: [Reading] = []
    @Published var message = "点击读取健康数据。数据仅在设备内处理。"
    @Published var busy = false
    @Published var heartRate: Reading?
    @Published var restingRate: Reading?
    @Published var steps: Double?
    @Published var context = "尚无活动背景"
    private let store = HKHealthStore()

    func refresh() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        samples = []
        heartRate = nil; restingRate = nil; steps = nil
        context = "尚无活动背景"
        guard HKHealthStore.isHealthDataAvailable() else {
            message = "此设备不支持健康数据，请使用真机。"; return
        }
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        do {
            try await store.requestAuthorization(toShare: [], read: [type, HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate), HKQuantityType(.stepCount)])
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
            do {
                heartRate = try await latest(.heartRate, unit: HKUnit.count().unitDivided(by: .minute()), since: end.addingTimeInterval(-86400))
                restingRate = try await latest(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), since: end.addingTimeInterval(-7 * 86400))
                if let sample = samples.first, end.timeIntervalSince(sample.date) < 6 * 3600 {
                    steps = try await stepCount(around: sample.date)
                    if let steps {
                        context = steps > 20 ? "HRV 采样前 10 分钟有步行活动，暂不解读压力。" : "采样前 10 分钟已记录步数较少；不能排除其他运动或睡眠影响。"
                    } else { context = "采样附近没有可读取的步数，活动背景不完整。" }
                }
            } catch { context = "辅助数据读取失败：\(error.localizedDescription)" }
        } catch { message = "读取失败：\(error.localizedDescription)" }
    }

    private func latest(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, since start: Date) async throws -> Reading? {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: HKQuantityType(identifier), predicate: HKQuery.predicateForSamples(withStart: start, end: Date(), options: .strictStartDate), limit: 1, sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, results, error in
                if let error { continuation.resume(throwing: error); return }
                let result = (results?.first as? HKQuantitySample).map { Reading(date: $0.endDate, value: $0.quantity.doubleValue(for: unit)) }
                continuation.resume(returning: result)
            }
            store.execute(query)
        }
    }

    private func stepCount(around date: Date) async throws -> Double? {
        try await withCheckedThrowingContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: date.addingTimeInterval(-600), end: date, options: [.strictStartDate, .strictEndDate])
            let query = HKStatisticsQuery(quantityType: HKQuantityType(.stepCount), quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: result?.sumQuantity()?.doubleValue(for: .count())) }
            }
            store.execute(query)
        }
    }

    var trend: String {
        TrendEngine.trend(samples)
    }
}

struct MoodEntry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let mood: String
    var intensity: Int? = nil
    var hrv: Double? = nil
}

struct Dashboard: View {
    @StateObject private var health = HealthModel()
    @AppStorage("moodEntries") private var saved = Data()
    @State private var storageError = ""
    @State private var confirmDelete = false
    @State private var intensity = 3
    @State private var breathingStart: Date?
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
                    Text(health.context).font(.caption).foregroundStyle(.secondary)
                    if let rate = health.heartRate {
                        Text("最近心率 \(rate.value, specifier: "%.0f") 次/分")
                        Text(rate.date, style: .time).font(.caption)
                    }
                    if let rate = health.restingRate {
                        Text("静息心率 \(rate.value, specifier: "%.0f") 次/分")
                        Text(rate.date, style: .date).font(.caption)
                    }
                    if !health.samples.isEmpty {
                        Text("近 7 天 HRV 日中位数").font(.headline)
                        Chart(TrendEngine.daily(health.samples).filter { $0.date >= Calendar.current.startOfDay(for: Date()).addingTimeInterval(-6 * 86400) }) { sample in
                            LineMark(x: .value("日期", sample.date), y: .value("HRV ms", sample.value))
                            PointMark(x: .value("日期", sample.date), y: .value("HRV ms", sample.value))
                        }.frame(height: 120).accessibilityLabel("HRV 日中位数趋势图，单位毫秒")
                    }
                    Button(health.busy ? "读取中…" : "读取 / 刷新健康数据") {
                        Task { await health.refresh() }
                    }.disabled(health.busy).buttonStyle(.borderedProminent)
                    Divider()
                    Text("此刻，你感觉如何？").font(.headline)
                    Stepper("强度 \(intensity)/5", value: $intensity, in: 1...5)
                    ForEach(moods, id: \.self) { mood in
                        Button(mood) { record(mood) }.buttonStyle(.bordered)
                    }
                    if !storageError.isEmpty { Text(storageError).foregroundStyle(.red) }
                    Text("最近记录（仅存于本设备）").font(.headline)
                    ForEach(entries.prefix(30)) { entry in
                        HStack { Text(entry.mood); Spacer(); Text(entry.date, style: .time) }
                        if let level = entry.intensity { Text("强度 \(level)/5").font(.caption) }
                        Text(entry.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    }
                    #if os(iOS)
                    if !entries.isEmpty {
                        ShareLink("导出情绪记录 CSV", item: csv)
                    }
                    #endif
                    if !entries.isEmpty {
                        Button("删除全部情绪记录", role: .destructive) { confirmDelete = true }
                    }
                    Divider()
                    Text("一分钟呼吸放松").font(.headline)
                    if let start = breathingStart {
                        TimelineView(.periodic(from: start, by: 1)) { timeline in
                            let seconds = max(0, Int(timeline.date.timeIntervalSince(start)))
                            Text(seconds >= 60 ? "练习完成" : "\(seconds % 10 < 4 ? "轻轻吸气" : "缓慢呼气") · 剩余 \(60-seconds) 秒")
                        }
                        Button("结束练习") { breathingStart = nil }
                    } else {
                        Button("开始呼吸练习") { breathingStart = Date() }
                    }
                    Text("自然呼吸，感到不适就停止。仅为屏幕引导，不记录训练或持续测量心率。 ").font(.caption)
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
            let latest = health.samples.first
            let freshHRV = latest.flatMap { Date().timeIntervalSince($0.date) < 6 * 3600 ? $0.value : nil }
            saved = try JSONEncoder().encode(Array(([MoodEntry(mood: mood, intensity: intensity, hrv: freshHRV)] + entries).prefix(1000)))
            storageError = ""
        } catch { storageError = "记录保存失败，请重试。" }
    }
    private var csv: String {
        let formatter = ISO8601DateFormatter()
        return "date,mood,intensity,hrv_ms\n" + entries.map { entry in
            "\(formatter.string(from: entry.date)),\(entry.mood),\(entry.intensity.map(String.init) ?? ""),\(entry.hrv.map { String($0) } ?? "")"
        }.joined(separator: "\n")
    }
}
