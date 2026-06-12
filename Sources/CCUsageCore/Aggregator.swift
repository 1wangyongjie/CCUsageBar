import Foundation

public struct Aggregator {
    public let calendar: Calendar

    public init(calendar: Calendar = Calendar.current) {
        self.calendar = calendar
    }

    public func dayKey(for date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func aggregate(_ records: [UsageRecord]) -> Aggregate {
        var agg = Aggregate()
        for r in records {
            let day = dayKey(for: r.timestamp)
            let model = ModelNormalizer.normalize(r.model)
            agg.add(day: day, model: model, record: r)
        }
        return agg
    }
}
