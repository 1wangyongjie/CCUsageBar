import Foundation

/// 默认表 + 覆盖表（联网刷新结果）合并；覆盖表落在 Application Support。
public final class PricingStore {
    public static let shared = PricingStore(overrideURL: AppPaths.pricingOverrideURL)

    private let overrideURL: URL

    public init(overrideURL: URL) {
        self.overrideURL = overrideURL
    }

    public func table() -> PricingTable {
        var t = DefaultPricing.table()
        if let override = loadOverride() {
            for (k, v) in override { t.prices[k] = v }
        }
        return t
    }

    public func loadOverride() -> [String: ModelPrice]? {
        guard let data = try? Data(contentsOf: overrideURL) else { return nil }
        return try? JSONDecoder().decode([String: ModelPrice].self, from: data)
    }

    public func saveOverride(_ prices: [String: ModelPrice]) throws {
        try FileManager.default.createDirectory(
            at: overrideURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(prices)
        try data.write(to: overrideURL, options: .atomic)
    }
}
