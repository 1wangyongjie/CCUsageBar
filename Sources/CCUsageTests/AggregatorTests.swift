import Foundation
import CCUsageCore

public func runAggregatorTests(_ t: TestRunner) {
    func utcCalendar() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    t.test("dayKeyUsesCalendarTimeZone") { t in
        let agr = Aggregator(calendar: utcCalendar())
        let d = TranscriptParser.parseDate("2026-06-12T01:32:25.051Z")!
        t.expectEqual(agr.dayKey(for: d), "2026-06-12")
    }

    t.test("aggregateBucketsByDayAndNormalizedModel") { t in
        let agr = Aggregator(calendar: utcCalendar())
        let r1 = UsageRecord(timestamp: TranscriptParser.parseDate("2026-06-12T10:00:00.000Z")!,
                             model: "claude-opus-4-8[1m]", input: 10, output: 5,
                             cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        let r2 = UsageRecord(timestamp: TranscriptParser.parseDate("2026-06-12T11:00:00.000Z")!,
                             model: "claude-opus-4-8", input: 2, output: 1,
                             cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        let agg = agr.aggregate([r1, r2])
        // [1m] 后缀归一后与无后缀合并到同一模型键
        t.expectEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 12)
        t.expectEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.output ?? -1, 6)
    }
}
