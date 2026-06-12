import Foundation
import CCUsageCore

enum Report {
    static func run() {
        let engine = AppPaths.makeEngine()
        let agg = engine.scan(calendar: Preferences.shared.calendar)
        let pricing = PricingStore.shared.table()
        let calc = PeriodCalculator(calendar: Preferences.shared.calendar, pricing: pricing)
        let periods = calc.compute(agg, now: Date())

        let order: [(Period, String)] = [
            (.today, "今日"), (.yesterday, "昨日"), (.week, "本周"),
            (.month, "本月"), (.year, "今年"), (.total, "总计"),
        ]

        func col(_ s: String, _ width: Int) -> String {
            s + String(repeating: " ", count: max(0, width - s.count))
        }

        print(col("时段", 6) + col("输入", 9) + col("输出", 9) + col("缓存读", 9) + col("缓存写", 9) + "成本")
        var anyUnpriced = Set<String>()
        for (p, label) in order {
            let s = periods[p] ?? PeriodStats()
            let write = s.totals.cacheWrite1h + s.totals.cacheWrite5m
            print(col(label, 6)
                + col(Formatting.tokens(s.totals.input), 9)
                + col(Formatting.tokens(s.totals.output), 9)
                + col(Formatting.tokens(s.totals.cacheRead), 9)
                + col(Formatting.tokens(write), 9)
                + Formatting.cost(s.cost))
            anyUnpriced.formUnion(s.unpricedModels)
        }
        if !anyUnpriced.isEmpty {
            print("⚠️ 未定价模型（成本未计入）: \(anyUnpriced.sorted().joined(separator: ", "))")
        }
    }
}
