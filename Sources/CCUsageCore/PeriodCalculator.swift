import Foundation

public enum Period: String, CaseIterable {
    case today, yesterday, week, month, year, total
}

public struct PeriodStats: Equatable {
    public var totals: TokenTotals = TokenTotals()
    public var perModel: [String: TokenTotals] = [:]
    public var cost: Double = 0
    public var unpricedModels: [String] = []

    public init() {}
    public var hasUnpriced: Bool { !unpricedModels.isEmpty }
}

public struct PeriodCalculator {
    public let calendar: Calendar
    public let pricing: PricingTable

    public init(calendar: Calendar, pricing: PricingTable) {
        self.calendar = calendar
        self.pricing = pricing
    }

    public func compute(_ agg: Aggregate, now: Date) -> [Period: PeriodStats] {
        let agr = Aggregator(calendar: calendar)
        let todayKey = agr.dayKey(for: now)
        let yesterdayKey = agr.dayKey(for: calendar.date(byAdding: .day, value: -1, to: now) ?? now)
        let weekKey = agr.dayKey(for: startOfWeek(now))
        let monthKey = agr.dayKey(for: startOfMonth(now))
        let yearKey = agr.dayKey(for: startOfYear(now))

        // yyyy-MM-dd 字典序 == 时间序，可直接字符串比较。
        func inPeriod(_ day: String, _ period: Period) -> Bool {
            switch period {
            case .today: return day == todayKey
            case .yesterday: return day == yesterdayKey
            case .week: return day >= weekKey && day <= todayKey
            case .month: return day >= monthKey && day <= todayKey
            case .year: return day >= yearKey && day <= todayKey
            case .total: return true
            }
        }

        var result: [Period: PeriodStats] = [:]
        for period in Period.allCases {
            var stats = PeriodStats()
            var unpriced = Set<String>()
            for (day, models) in agg.byDayModel where inPeriod(day, period) {
                for (model, totals) in models {
                    stats.totals.merge(totals)
                    var pm = stats.perModel[model] ?? TokenTotals()
                    pm.merge(totals)
                    stats.perModel[model] = pm
                    if let c = pricing.cost(normalizedModel: model, totals: totals) {
                        stats.cost += c
                    } else {
                        unpriced.insert(model)
                    }
                }
            }
            stats.unpricedModels = unpriced.sorted()
            result[period] = stats
        }
        return result
    }

    private func startOfWeek(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: comps) ?? date
    }
    private func startOfMonth(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? date
    }
    private func startOfYear(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year], from: date)
        return calendar.date(from: comps) ?? date
    }
}
