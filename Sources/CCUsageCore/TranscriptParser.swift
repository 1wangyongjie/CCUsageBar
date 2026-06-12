import Foundation

public enum TranscriptParser {
    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    public static func parseDate(_ s: String) -> Date? {
        isoFrac.date(from: s) ?? isoPlain.date(from: s)
    }

    public static func parse(contentsOf url: URL) throws -> [UsageRecord] {
        parse(data: try Data(contentsOf: url))
    }

    /// 解析一个 jsonl 文件内容；按 message.id+requestId 去重；返回文件内顺序的记录。
    public static func parse(data: Data) -> [UsageRecord] {
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        var seen = Set<String>()
        var out: [UsageRecord] = []
        text.enumerateLines { line, _ in
            guard !line.isEmpty,
                  let lineData = line.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: lineData)) as? [String: Any]
            else { return }
            guard (obj["type"] as? String) == "assistant",
                  let message = obj["message"] as? [String: Any],
                  let usage = message["usage"] as? [String: Any]
            else { return }

            let id = (message["id"] as? String) ?? ""
            let requestId = (obj["requestId"] as? String) ?? ""
            let dedupKey = (id.isEmpty && requestId.isEmpty) ? "" : id + "|" + requestId
            if !dedupKey.isEmpty {
                if seen.contains(dedupKey) { return }
                seen.insert(dedupKey)
            }

            let model = (message["model"] as? String) ?? "unknown"
            let ts = (obj["timestamp"] as? String).flatMap(parseDate) ?? Date(timeIntervalSince1970: 0)

            let w1h: Int
            let w5m: Int
            if let cc = usage["cache_creation"] as? [String: Any] {
                w1h = intVal(cc["ephemeral_1h_input_tokens"])
                w5m = intVal(cc["ephemeral_5m_input_tokens"])
            } else {
                // 旧格式无拆分：把全部 cache_creation 记为 5m 档（1.25×，标准 ephemeral 默认）。
                w1h = 0
                w5m = intVal(usage["cache_creation_input_tokens"])
            }

            out.append(UsageRecord(
                timestamp: ts,
                model: model,
                input: intVal(usage["input_tokens"]),
                output: intVal(usage["output_tokens"]),
                cacheRead: intVal(usage["cache_read_input_tokens"]),
                cacheWrite1h: w1h,
                cacheWrite5m: w5m,
                dedupKey: dedupKey
            ))
        }
        return out
    }

    private static func intVal(_ v: Any?) -> Int {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        if let d = v as? Double { return Int(d) }
        return 0
    }
}
