import Foundation

/// 内嵌默认价格表（美元/百万 token）。权威来源：claude-api skill / platform.claude.com（缓存 2026-05-26）。
public enum DefaultPricing {
    public static func table() -> PricingTable {
        let opus = ModelPrice(inputPerMTok: 5.0, outputPerMTok: 25.0)
        let sonnet = ModelPrice(inputPerMTok: 3.0, outputPerMTok: 15.0)
        let prices: [String: ModelPrice] = [
            "claude-fable-5": ModelPrice(inputPerMTok: 10.0, outputPerMTok: 50.0),
            "claude-opus-4-8": opus,
            "claude-opus-4-7": opus,
            "claude-opus-4-6": opus,
            "claude-opus-4-5": opus,
            "claude-opus-4-1": opus,
            "claude-opus-4-0": opus,
            "claude-sonnet-4-6": sonnet,
            "claude-sonnet-4-5": sonnet,
            "claude-sonnet-4-0": sonnet,
            "claude-haiku-4-5": ModelPrice(inputPerMTok: 1.0, outputPerMTok: 5.0),
        ]
        return PricingTable(prices: prices)
    }
}
