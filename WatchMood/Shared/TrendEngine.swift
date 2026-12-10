import Foundation

struct Reading: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

enum TrendEngine {
    static func median(_ values: [Double]) -> Double? {
        let values = values.filter { $0.isFinite && $0 > 0 }.sorted()
        guard !values.isEmpty else { return nil }
        let n = values.count
        return n % 2 == 0 ? (values[n / 2 - 1] + values[n / 2]) / 2 : values[n / 2]
    }
    static func daily(_ readings: [Reading], calendar: Calendar = .current) -> [Reading] {
        Dictionary(grouping: readings) { calendar.startOfDay(for: $0.date) }
            .compactMap { day, samples in
                median(samples.map(\.value)).map { Reading(date: day, value: $0) }
            }.sorted { $0.date < $1.date }
    }
    static func baseline(_ readings: [Reading], now: Date, calendar: Calendar = .current) -> Double? {
        let history = readings.filter {
            $0.date < calendar.startOfDay(for: now) && $0.date >= now.addingTimeInterval(-29 * 86400)
        }
        let days = daily(history, calendar: calendar)
        guard days.count >= 7 else { return nil }
        return median(days.map(\.value))
    }
    static func trend(_ readings: [Reading], now: Date = Date()) -> String {
        guard let latest = readings.filter({ $0.value.isFinite && $0.value > 0 && $0.date <= now }).max(by: { $0.date < $1.date }) else { return "等待 HRV 数据" }
        guard now.timeIntervalSince(latest.date) < 6 * 3600 else { return "HRV 数据已过时" }
        guard let reference = baseline(readings, now: now) else { return "建立基线中：需要至少 7 个历史日" }
        let ratio = latest.value / reference
        if ratio < 0.8 { return "HRV 低于近期个人基线" }
        if ratio > 1.2 { return "HRV 高于近期个人基线" }
        return "HRV 接近近期个人基线"
    }
}
