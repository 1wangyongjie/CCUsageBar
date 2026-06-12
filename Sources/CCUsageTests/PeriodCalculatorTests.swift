import Foundation
import CCUsageCore

public func runPeriodCalculatorTests(_ t: TestRunner) {
    func cal(firstWeekday: Int) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = firstWeekday
        return c
    }

    /// 构造一个含若干天数据的聚合（每个 day 放 input=1 的 opus 记录）。
    func aggWithDays(_ days: [String]) -> Aggregate {
        var a = Aggregate()
        let r = UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "claude-opus-4-8",
                            input: 1, output: 0, cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        for d in days { a.add(day: d, model: "claude-opus-4-8", record: r) }
        return a
    }

    t.test("todayYesterdayTotal") { t in
        // now = 2026-06-12 (周五)
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-12", "2026-06-11", "2026-06-01"])
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)

        t.expectEqual(p[.today]?.totals.input ?? -1, 1)
        t.expectEqual(p[.yesterday]?.totals.input ?? -1, 1)
        t.expectEqual(p[.total]?.totals.input ?? -1, 3)
    }

    t.test("weekStartsMonday") { t in
        // 2026-06-12 是周五；周一起始 → 本周从 2026-06-08 起
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-08", "2026-06-07", "2026-06-12"]) // 周一/周日/周五
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)
        t.expectEqual(p[.week]?.totals.input ?? -1, 2)
    }

    t.test("monthAndYear") { t in
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-01", "2026-05-31", "2026-01-01"])
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)
        t.expectEqual(p[.month]?.totals.input ?? -1, 1)
        t.expectEqual(p[.year]?.totals.input ?? -1, 3)
    }

    t.test("costAndUnpriced") { t in
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        var a = Aggregate()
        var known = TokenTotals(); known.input = 1_000_000
        a.byDayModel["2026-06-12"] = ["claude-opus-4-8": known, "ghost-model": known]
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(a, now: now)
        t.expectClose(p[.today]?.cost ?? -1.0, 5.0, accuracy: 1e-9)
        t.expectEqual(p[.today]?.unpricedModels ?? [], ["ghost-model"])
        t.expectTrue(p[.today]?.hasUnpriced ?? false)
    }
}
