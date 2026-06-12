import Foundation
import CCUsageCore

public func runLiteLLMPricingTests(_ t: TestRunner) {
    t.test("parsesMappedModels") { t in
        // LiteLLM 单价是「每 token」；解析后应 ×1e6。
        let json = """
        {
          "claude-opus-4-8": {"input_cost_per_token": 0.000005, "output_cost_per_token": 0.000025},
          "claude-haiku-4-5": {"input_cost_per_token": 0.000001, "output_cost_per_token": 0.000005},
          "some-unmapped-model": {"input_cost_per_token": 0.1, "output_cost_per_token": 0.2}
        }
        """
        let prices = LiteLLMPricing.parse(data: Data(json.utf8))
        t.expectClose(prices["claude-opus-4-8"]?.inputPerMTok ?? 0, 5.0, accuracy: 1e-9)
        t.expectClose(prices["claude-opus-4-8"]?.outputPerMTok ?? 0, 25.0, accuracy: 1e-9)
        t.expectClose(prices["claude-haiku-4-5"]?.outputPerMTok ?? 0, 5.0, accuracy: 1e-9)
        t.expectNil(prices["some-unmapped-model"])
    }

    t.test("pricingStoreOverridesDefault") { t in
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-price-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let store = PricingStore(overrideURL: tmp)
        // 未写覆盖前 = 默认值
        t.expectClose(store.table().prices["claude-opus-4-8"]?.inputPerMTok ?? 0, 5.0, accuracy: 1e-9)

        try store.saveOverride(["claude-opus-4-8": ModelPrice(inputPerMTok: 99.0, outputPerMTok: 100.0)])
        let table = store.table()
        t.expectClose(table.prices["claude-opus-4-8"]?.inputPerMTok ?? 0, 99.0, accuracy: 1e-9)
        t.expectClose(table.prices["claude-haiku-4-5"]?.inputPerMTok ?? 0, 1.0, accuracy: 1e-9)
    }
}
