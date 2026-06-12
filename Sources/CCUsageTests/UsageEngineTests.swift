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

    t.test("cross-file dedup") { t in
        let projects = tmpDir()
        defer { try? FileManager.default.removeItem(at: projects) }
        let sub = projects.appendingPathComponent("proj-dup", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        // 同一条消息 (m1|r1, input=100) 写入两个不同文件
        let sameLine = """
        {"type":"assistant","requestId":"r1","timestamp":"2026-06-12T05:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":0}}}
        """
        _ = try writeJSONL(projects, "dup1.jsonl", sameLine)
        _ = try writeJSONL(sub, "dup2.jsonl", sameLine)

        let indexDir = tmpDir()
        defer { try? FileManager.default.removeItem(at: indexDir) }
        let indexURL = indexDir.appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let agg = engine.scan(calendar: cal)
        // 全局去重后应只计一次，input == 100，而非 200
        t.expectEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 100)
    }

    t.test("deleted file drops out") { t in
        let projects = tmpDir()
        defer { try? FileManager.default.removeItem(at: projects) }
        let f1 = try writeJSONL(projects, "f1.jsonl", """
        {"type":"assistant","requestId":"ra","timestamp":"2026-06-12T06:00:00.000Z","message":{"id":"ma","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":0}}}
        """)
        _ = try writeJSONL(projects, "f2.jsonl", """
        {"type":"assistant","requestId":"rb","timestamp":"2026-06-12T06:01:00.000Z","message":{"id":"mb","model":"claude-opus-4-8","usage":{"input_tokens":50,"output_tokens":0}}}
        """)

        let indexDir = tmpDir()
        defer { try? FileManager.default.removeItem(at: indexDir) }
        let indexURL = indexDir.appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!

        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let first = engine.scan(calendar: cal)
        t.expectEqual(first.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 150)

        // 删除 f1（input=100），用新引擎读同一索引再扫描
        try FileManager.default.removeItem(at: f1)
        let engine2 = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let second = engine2.scan(calendar: cal)
        t.expectEqual(second.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input ?? -1, 50)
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
