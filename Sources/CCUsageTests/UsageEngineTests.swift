import Foundation
import CCUsageCore

public func runUsageEngineTests(_ t: TestRunner) {
    func tmpDir() -> URL {
        let d = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-engine-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func writeJSONL(_ dir: URL, _ name: String, _ body: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try body.data(using: .utf8)!.write(to: url)
        return url
    }

    t.test("scanAggregatesAcrossFilesAndSubdirs") { t in
        let projects = tmpDir()
        defer { try? FileManager.default.removeItem(at: projects) }
        let sub = projects.appendingPathComponent("proj-a", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        _ = try writeJSONL(sub, "s1.jsonl", """
        {"type":"assistant","requestId":"r1","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":10}}}
        """)
        _ = try writeJSONL(projects, "s2.jsonl", """
        {"type":"assistant","requestId":"r2","timestamp":"2026-06-12T02:00:00.000Z","message":{"id":"m2","model":"claude-opus-4-8","usage":{"input_tokens":50,"output_tokens":5}}}
        """)

        let indexDir = tmpDir()
        defer { try? FileManager.default.removeItem(at: indexDir) }
        let indexURL = indexDir.appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let agg = engine.scan(calendar: cal)
        t.expectEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 150)
        t.expectTrue(FileManager.default.fileExists(atPath: indexURL.path))
    }

    t.test("incrementalReusesUnchangedFiles") { t in
        let projects = tmpDir()
        defer { try? FileManager.default.removeItem(at: projects) }
        let f = try writeJSONL(projects, "s.jsonl", """
        {"type":"assistant","requestId":"r1","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":0}}}
        """)
        let indexDir = tmpDir()
        defer { try? FileManager.default.removeItem(at: indexDir) }
        let indexURL = indexDir.appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!

        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        _ = engine.scan(calendar: cal)

        // 第二次扫描（文件未变）应复用缓存，结果一致。
        let again = engine.scan(calendar: cal)
        t.expectEqual(again.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 100)

        // 追加新内容后，新建引擎（读旧索引）应识别变化并重算。
        let handle = try FileHandle(forWritingTo: f)
        handle.seekToEndOfFile()
        handle.write(Data("""
        \n{"type":"assistant","requestId":"r2","timestamp":"2026-06-12T03:00:00.000Z","message":{"id":"m2","model":"claude-opus-4-8","usage":{"input_tokens":25,"output_tokens":0}}}
        """.utf8))
        try handle.close()

        let engine2 = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let updated = engine2.scan(calendar: cal)
        t.expectEqual(updated.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 125)
    }
}
