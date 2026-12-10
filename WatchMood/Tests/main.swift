import Foundation

func check(_ condition: Bool, _ message: String) {
    if !condition { fatalError(message) }
}
let now = Date(timeIntervalSince1970: 1800000000)
let history = (1...8).map { Reading(date: now.addingTimeInterval(-Double($0) * 86400), value: 50) }
check(TrendEngine.median([]) == nil, "Empty data is missing")
check(TrendEngine.median([10, 20, 30, 40]) == 25, "Even median")
check(TrendEngine.median([.nan, -2, 0, 50]) == 50, "Reject invalid data")
check(TrendEngine.baseline(Array(history.prefix(6)), now: now) == nil, "Require seven days")
check(TrendEngine.baseline(history + [Reading(date: now, value: 500)], now: now) == 50, "Exclude today")
check(TrendEngine.trend(history + [Reading(date: now, value: 20)], now: now).contains("低于"), "Lower HRV")
check(TrendEngine.trend(history + [Reading(date: now, value: 90)], now: now).contains("高于"), "Higher HRV")
check(TrendEngine.trend(history + [Reading(date: now, value: 50)], now: now).contains("接近"), "Normal HRV")
check(TrendEngine.trend(history, now: now).contains("过时"), "Stale data must not imply current state")
let crowdedDay = (0..<100).map { _ in Reading(date: history[0].date, value: 100) }
check(TrendEngine.baseline(history + crowdedDay, now: now) == 50, "Sampling frequency must not dominate baseline")
print("10 trend checks passed")
