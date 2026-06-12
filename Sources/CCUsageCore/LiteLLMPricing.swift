import Foundation

public enum LiteLLMPricing {
    public static let defaultURL =
        "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json"

    /// LiteLLM 键 → 本工具归一模型 id 的映射（含常见前缀变体）。
    public static let keyMap: [String: String] = [
        "claude-fable-5": "claude-fable-5",
        "anthropic/claude-fable-5": "claude-fable-5",
        "claude-opus-4-8": "claude-opus-4-8",
        "anthropic/claude-opus-4-8": "claude-opus-4-8",
        "claude-opus-4-7": "claude-opus-4-7",
        "anthropic/claude-opus-4-7": "claude-opus-4-7",
        "claude-opus-4-6": "claude-opus-4-6",
        "anthropic/claude-opus-4-6": "claude-opus-4-6",
        "claude-opus-4-5": "claude-opus-4-5",
        "anthropic/claude-opus-4-5": "claude-opus-4-5",
        "claude-sonnet-4-6": "claude-sonnet-4-6",
        "anthropic/claude-sonnet-4-6": "claude-sonnet-4-6",
        "claude-sonnet-4-5": "claude-sonnet-4-5",
        "anthropic/claude-sonnet-4-5": "claude-sonnet-4-5",
        "claude-haiku-4-5": "claude-haiku-4-5",
        "anthropic/claude-haiku-4-5": "claude-haiku-4-5",
    ]

    /// 解析 LiteLLM 价格 JSON，仅取映射表内模型。单价由「每 token」换算为「每百万 token」。
    public static func parse(data: Data) -> [String: ModelPrice] {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return [:]
        }
        var out: [String: ModelPrice] = [:]
        for (rawKey, value) in obj {
            guard let normalized = keyMap[rawKey],
                  let entry = value as? [String: Any],
                  let inCost = dbl(entry["input_cost_per_token"]),
                  let outCost = dbl(entry["output_cost_per_token"])
            else { continue }
            // 已存在（多个 raw key 映射到同一 normalized）则保留先到的；都相同无所谓。
            if out[normalized] == nil {
                out[normalized] = ModelPrice(inputPerMTok: inCost * 1_000_000,
                                             outputPerMTok: outCost * 1_000_000)
            }
        }
        return out
    }

    private static func dbl(_ v: Any?) -> Double? {
        if let d = v as? Double { return d }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) }
        return nil
    }
}
