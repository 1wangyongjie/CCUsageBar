import Foundation
import CCUsageCore

public func runTranscriptParserTests(_ t: TestRunner) {
    t.test("parsesUsageAndCacheSplit") { t in
        let line = """
        {"type":"assistant","requestId":"req1","timestamp":"2026-06-12T01:32:25.051Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":20,"cache_read_input_tokens":50,"cache_creation_input_tokens":30,"cache_creation":{"ephemeral_1h_input_tokens":30,"ephemeral_5m_input_tokens":0}}}}
        """
        let recs = TranscriptParser.parse(data: Data(line.utf8))
        t.expectEqual(recs.count, 1)
        t.expectEqual(recs[0].model, "claude-opus-4-8")
        t.expectEqual(recs[0].input, 100)
        t.expectEqual(recs[0].output, 20)
        t.expectEqual(recs[0].cacheRead, 50)
        t.expectEqual(recs[0].cacheWrite1h, 30)
        t.expectEqual(recs[0].cacheWrite5m, 0)
    }

    t.test("dedupBySameMessageAndRequestId") { t in
        let dup = """
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        """
        let recs = TranscriptParser.parse(data: Data(dup.utf8))
        t.expectEqual(recs.count, 1)
    }

    t.test("skipsNonAssistantAndUsageless") { t in
        let mixed = """
        {"type":"user","message":{"content":"hi"}}
        {"type":"assistant","message":{"id":"x","model":"m","content":"no usage here"}}
        {"type":"assistant","requestId":"r2","timestamp":"2026-06-12T02:00:00.000Z","message":{"id":"m2","model":"claude-haiku-4-5","usage":{"input_tokens":1,"output_tokens":1}}}
        """
        let recs = TranscriptParser.parse(data: Data(mixed.utf8))
        t.expectEqual(recs.count, 1)
        t.expectEqual(recs[0].model, "claude-haiku-4-5")
    }

    t.test("empty id and requestId not deduped") { t in
        // 两条消息均无 message.id 也无 requestId（空键），不应被去重，应返回 2 条记录
        let data = """
        {"type":"assistant","timestamp":"2026-06-12T04:00:00.000Z","message":{"model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":0}}}
        {"type":"assistant","timestamp":"2026-06-12T04:01:00.000Z","message":{"model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":0}}}
        """
        let recs = TranscriptParser.parse(data: Data(data.utf8))
        t.expectEqual(recs.count, 2)
        t.expectEqual(recs[0].dedupKey, "")
    }

    t.test("cacheCreationFallbackWhenNoSplit") { t in
        let line = """
        {"type":"assistant","requestId":"r3","timestamp":"2026-06-12T03:00:00.000Z","message":{"id":"m3","model":"claude-opus-4-8","usage":{"input_tokens":0,"output_tokens":0,"cache_creation_input_tokens":40}}}
        """
        let recs = TranscriptParser.parse(data: Data(line.utf8))
        t.expectEqual(recs[0].cacheWrite5m, 40)
        t.expectEqual(recs[0].cacheWrite1h, 0)
    }
}
