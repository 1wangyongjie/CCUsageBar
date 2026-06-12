import Foundation
import CCUsageCore

public func runPricingTests(_ t: TestRunner) {
    t.test("inputOutputCost") { t in
        let table = PricingTable(prices: ["m": ModelPrice(inputPerMTok: 5.0, outputPerMTok: 25.0)])
        var totals = TokenTotals()
        totals.input = 1_000_000      // -> $5
        totals.output = 1_000_000     // -> $25
        let c = table.cost(normalizedModel: "m", totals: totals)
        t.expectClose(c ?? -1.0, 30.0, accuracy: 1e-9)
    }

    t.test("cacheMultipliers") { t in
        let table = PricingTable(prices: ["m": ModelPrice(inputPerMTok: 5.0, outputPerMTok: 25.0)])
        var totals = TokenTotals()
        totals.cacheWrite1h = 1_000_000   // 5 * 2.0   = 10
        totals.cacheWrite5m = 1_000_000   // 5 * 1.25  = 6.25
        totals.cacheRead    = 1_000_000   // 5 * 0.1   = 0.5
        let c = table.cost(normalizedModel: "m", totals: totals)
        t.expectClose(c ?? -1.0, 16.75, accuracy: 1e-9)
    }

    t.test("unknownModelReturnsNil") { t in
        let table = PricingTable(prices: [:])
        t.expectNil(table.cost(normalizedModel: "ghost", totals: TokenTotals()))
    }

    t.test("defaultTableHasCurrentModels") { t in
        let table = DefaultPricing.table()
        t.expectEqual(table.prices["claude-opus-4-8"]?.inputPerMTok ?? -1.0, 5.0)
        t.expectEqual(table.prices["claude-opus-4-8"]?.outputPerMTok ?? -1.0, 25.0)
        t.expectEqual(table.prices["claude-fable-5"]?.outputPerMTok ?? -1.0, 50.0)
        t.expectEqual(table.prices["claude-sonnet-4-6"]?.inputPerMTok ?? -1.0, 3.0)
        t.expectEqual(table.prices["claude-haiku-4-5"]?.outputPerMTok ?? -1.0, 5.0)
    }
}
