import Foundation
import CCUsageCore

public func runFileIndexTests(_ t: TestRunner) {
    t.test("roundTripSaveLoad") { t in
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        var idx = FileIndex()
        var agg = Aggregate()
        agg.add(day: "2026-06-12", model: "claude-opus-4-8",
                record: UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "m",
                                    input: 5, output: 0, cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0))
        idx.entries["/path/a.jsonl"] = FileEntry(size: 123, mtime: 456.0, aggregate: agg)
        try idx.save(to: tmp)

        let loaded = FileIndex.load(from: tmp)
        t.expectEqual(loaded.entries["/path/a.jsonl"]?.size ?? -1, 123)
        t.expectEqual(loaded.entries["/path/a.jsonl"]?.aggregate.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 5)
    }

    t.test("loadMissingReturnsEmpty") { t in
        let missing = URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).json")
        t.expectTrue(FileIndex.load(from: missing).entries.isEmpty)
    }
}
