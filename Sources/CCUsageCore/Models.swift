import Foundation

/// 一条去重后的 assistant 用量记录。
public struct UsageRecord: Equatable, Codable {
    public let timestamp: Date
    public let model: String          // 原始 model 字符串（未归一）
    public let input: Int
    public let output: Int
    public let cacheRead: Int
    public let cacheWrite1h: Int
    public let cacheWrite5m: Int
    /// 跨文件全局去重键（message.id + "|" + requestId）；空串表示无法去重。
    public let dedupKey: String

    public init(timestamp: Date, model: String, input: Int, output: Int,
                cacheRead: Int, cacheWrite1h: Int, cacheWrite5m: Int,
                dedupKey: String = "") {
        self.timestamp = timestamp
        self.model = model
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite1h = cacheWrite1h
        self.cacheWrite5m = cacheWrite5m
        self.dedupKey = dedupKey
    }
}

/// 各 token 分量小计。
public struct TokenTotals: Equatable, Codable {
    public var input: Int = 0
    public var output: Int = 0
    public var cacheRead: Int = 0
    public var cacheWrite1h: Int = 0
    public var cacheWrite5m: Int = 0

    public init() {}

    public var grandTotal: Int { input + output + cacheRead + cacheWrite1h + cacheWrite5m }

    public mutating func add(_ r: UsageRecord) {
        input += r.input
        output += r.output
        cacheRead += r.cacheRead
        cacheWrite1h += r.cacheWrite1h
        cacheWrite5m += r.cacheWrite5m
    }

    public mutating func merge(_ o: TokenTotals) {
        input += o.input
        output += o.output
        cacheRead += o.cacheRead
        cacheWrite1h += o.cacheWrite1h
        cacheWrite5m += o.cacheWrite5m
    }
}

/// 聚合：本地日 -> 归一模型 -> 小计。
public struct Aggregate: Equatable, Codable {
    public var byDayModel: [String: [String: TokenTotals]] = [:]

    public init() {}

    public mutating func add(day: String, model: String, record: UsageRecord) {
        var models = byDayModel[day] ?? [:]
        var t = models[model] ?? TokenTotals()
        t.add(record)
        models[model] = t
        byDayModel[day] = models
    }

    public mutating func merge(_ other: Aggregate) {
        for (day, models) in other.byDayModel {
            var existing = byDayModel[day] ?? [:]
            for (m, t) in models {
                var cur = existing[m] ?? TokenTotals()
                cur.merge(t)
                existing[m] = cur
            }
            byDayModel[day] = existing
        }
    }
}
