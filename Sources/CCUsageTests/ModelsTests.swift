import Foundation
import CCUsageCore

func runModelsTests(_ t: TestRunner) {
    func rec(_ i: Int, _ o: Int, _ cr: Int = 0, _ w1: Int = 0, _ w5: Int = 0) -> UsageRecord {
        UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "m",
                    input: i, output: o, cacheRead: cr, cacheWrite1h: w1, cacheWrite5m: w5)
    }
    t.test("TokenTotals.add") { t in
        var tt = TokenTotals()
        tt.add(rec(10, 5, 3, 2, 1))
        tt.add(rec(1, 1, 1, 1, 1))
        t.expectEqual(tt.input, 11)
        t.expectEqual(tt.output, 6)
        t.expectEqual(tt.cacheRead, 4)
        t.expectEqual(tt.cacheWrite1h, 3)
        t.expectEqual(tt.cacheWrite5m, 2)
    }
    t.test("Aggregate add+merge") { t in
        var a = Aggregate()
        a.add(day: "2026-06-12", model: "opus", record: rec(10, 5))
        a.add(day: "2026-06-12", model: "opus", record: rec(2, 1))
        a.add(day: "2026-06-11", model: "sonnet", record: rec(7, 0))
        var b = Aggregate()
        b.add(day: "2026-06-12", model: "opus", record: rec(1, 1))
        a.merge(b)
        t.expectEqual(a.byDayModel["2026-06-12"]?["opus"]?.input ?? -1, 13)
        t.expectEqual(a.byDayModel["2026-06-12"]?["opus"]?.output ?? -1, 7)
        t.expectEqual(a.byDayModel["2026-06-11"]?["sonnet"]?.input ?? -1, 7)
    }
}
