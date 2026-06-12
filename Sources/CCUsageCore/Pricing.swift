import Foundation

public struct ModelPrice: Equatable, Codable {
    public let inputPerMTok: Double
    public let outputPerMTok: Double
    /// 长上下文溢价（绝对美元增量）。当前所有内置模型均为 nil（无溢价）。
    public var longContextPremium: Double?

    public init(inputPerMTok: Double, outputPerMTok: Double, longContextPremium: Double? = nil) {
        self.inputPerMTok = inputPerMTok
        self.outputPerMTok = outputPerMTok
        self.longContextPremium = longContextPremium
    }
}

public struct PricingTable: Equatable {
    public var prices: [String: ModelPrice]
    public let cacheWrite1hMultiplier: Double = 2.0
    public let cacheWrite5mMultiplier: Double = 1.25
    public let cacheReadMultiplier: Double = 0.1

    public init(prices: [String: ModelPrice]) { self.prices = prices }

    /// 返回该模型用量的成本（美元）；未知模型返回 nil（不静默按 0）。
    public func cost(normalizedModel: String, totals: TokenTotals) -> Double? {
        guard let p = prices[normalizedModel] else { return nil }
        let pin = p.inputPerMTok / 1_000_000
        let pout = p.outputPerMTok / 1_000_000
        return Double(totals.input) * pin
             + Double(totals.output) * pout
             + Double(totals.cacheWrite1h) * pin * cacheWrite1hMultiplier
             + Double(totals.cacheWrite5m) * pin * cacheWrite5mMultiplier
             + Double(totals.cacheRead) * pin * cacheReadMultiplier
    }
}
