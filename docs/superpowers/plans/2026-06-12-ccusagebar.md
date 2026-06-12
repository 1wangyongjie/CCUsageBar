# CCUsageBar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建一个 macOS 菜单栏工具，本地统计 Claude Code 的 token 用量与成本（今日/昨日/本周/本月/今年/总计），数据不上报，成本表内置且可联网刷新。

**Architecture:** Swift Package Manager 工程，分两层：`CCUsageCore`（库，纯逻辑，可单测：解析 jsonl、去重、按本地日聚合、成本计算、增量扫描、成本表）+ `CCUsageBar`（可执行：SwiftUI `MenuBarExtra` App + 隐藏 `--report` CLI，二者共用同一核心引擎）。本地索引用 JSON 缓存「每文件聚合」，靠 size+mtime 判失效实现增量；唯一出网为成本表只读刷新（默认 LiteLLM JSON）。

**Tech Stack:** Swift 5.9 / SwiftUI MenuBarExtra（macOS 13+，实测环境 macOS 14）/ Foundation / XCTest / SMAppService（开机自启）。无第三方依赖。

---

## 测试约定（重要：本机无 Xcode/XCTest）

实测环境只有 Command Line Tools，`swift test`（XCTest）无法运行。改用**零依赖自建测试运行器**：

- 测试是一个**可执行 target `CCUsageTests`**（非 `.testTarget`），用 `swift run CCUsageTests` 运行，退出码非 0 表示有失败。
- `Sources/CCUsageTests/TestRunner.swift` 提供断言：`expectEqual / expectTrue / expectNil / expectNotNil / expectClose(accuracy:)`，以及 `test("名称") { t in … }` 包装。
- 每个测试文件导出 `func runXxxTests(_ t: TestRunner)`（普通 `import CCUsageCore`，被测类型均为 `public`，**不用 `@testable`**）。
- `Sources/CCUsageTests/main.swift` 依次调用各 `runXxxTests(t)`，结尾 `t.finish()`。每新增一个测试文件，在 main.swift 加一行调用。

**因此**：下文各 Task 中写成 XCTest 风格的测试块，实现时一律转换为本约定——
`XCTestCase` 子类 → `func runXxxTests(_ t: TestRunner)`；`XCTAssertEqual(a,b)` → `t.expectEqual(a,b)`；`XCTAssertEqual(a,b,accuracy:x)` → `t.expectClose(a,b,accuracy:x)`；`XCTAssertNil` → `t.expectNil`；`XCTAssertTrue` → `t.expectTrue`；每个 `func testFoo()` → `t.test("foo") { t in … }`。运行命令 `swift test --filter X` → `swift run CCUsageTests`。

## File Structure

```
CCUsageBar/
├── Package.swift
├── Sources/
│   ├── CCUsageCore/                  # 库（可单测）
│   │   ├── Models.swift              # TokenTotals / UsageRecord / Aggregate
│   │   ├── ModelNormalizer.swift     # 模型名归一（剥 [1m]/日期后缀）
│   │   ├── Pricing.swift             # ModelPrice / PricingTable / cost 公式
│   │   ├── DefaultPricing.swift      # 内嵌默认价格表
│   │   ├── LiteLLMPricing.swift      # LiteLLM JSON 解析 + 默认 URL + key 映射
│   │   ├── PricingStore.swift        # 默认表 + 覆盖表（刷新结果）合并
│   │   ├── TranscriptParser.swift    # 解析单个 jsonl + 文件内去重
│   │   ├── Aggregator.swift          # records → Aggregate（本地日 + 归一模型）
│   │   ├── PeriodCalculator.swift    # Aggregate + pricing → 各时段 PeriodStats
│   │   ├── FileIndex.swift           # 每文件聚合缓存（Codable JSON）
│   │   ├── UsageEngine.swift         # 增量扫描编排
│   │   ├── AppPaths.swift            # 路径（projects 目录 / 索引 / 覆盖表）
│   │   ├── Preferences.swift         # UserDefaults 偏好
│   │   └── Formatting.swift          # token K/M、成本 $ 格式化
│   └── CCUsageBar/                   # 可执行
│       ├── main.swift               # 入口：--report 走 CLI，否则启动 GUI
│       ├── Report.swift             # CLI 文本报表
│       ├── App.swift                # CCUsageBarApp + AppDelegate
│       ├── UsageViewModel.swift     # ObservableObject：扫描/刷新/标题
│       ├── MenuContentView.swift    # 下拉面板表格
│       └── PreferencesView.swift    # 偏好设置 UI + 刷新动作
├── Tests/
│   └── CCUsageCoreTests/
│       ├── ModelsTests.swift
│       ├── ModelNormalizerTests.swift
│       ├── PricingTests.swift
│       ├── TranscriptParserTests.swift
│       ├── AggregatorTests.swift
│       ├── PeriodCalculatorTests.swift
│       ├── FileIndexTests.swift
│       ├── UsageEngineTests.swift
│       └── LiteLLMPricingTests.swift
└── scripts/
    └── make-app.sh                   # 封装二进制为 .app（LSUIElement）
```

---

### Task 1: SPM 工程脚手架

**Files:**
- Create: `Package.swift`
- Create: `Sources/CCUsageCore/Placeholder.swift`
- Create: `Sources/CCUsageBar/main.swift`
- Create: `Tests/CCUsageCoreTests/SmokeTests.swift`

- [ ] **Step 1: 写 Package.swift**

```swift
// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CCUsageBar",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "CCUsageCore"),
        .executableTarget(name: "CCUsageBar", dependencies: ["CCUsageCore"]),
        .testTarget(name: "CCUsageCoreTests", dependencies: ["CCUsageCore"]),
    ]
)
```

- [ ] **Step 2: 写占位源文件**

`Sources/CCUsageCore/Placeholder.swift`:

```swift
// Intentionally minimal — replaced by real types in later tasks.
public enum CCUsageCore {
    public static let version = "1.0"
}
```

`Sources/CCUsageBar/main.swift`:

```swift
import Foundation
import CCUsageCore

print("CCUsageBar \(CCUsageCore.version)")
```

- [ ] **Step 3: 写冒烟测试**

`Tests/CCUsageCoreTests/SmokeTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class SmokeTests: XCTestCase {
    func testVersion() {
        XCTAssertEqual(CCUsageCore.version, "1.0")
    }
}
```

- [ ] **Step 4: 验证工具链可构建可测**

Run: `cd /Users/huayang/developer/CCUsageBar && swift test`
Expected: 编译通过，`testVersion` PASS。

- [ ] **Step 5: Commit**

```bash
cd /Users/huayang/developer/CCUsageBar
git init 2>/dev/null || true
printf '.build/\nCCUsageBar.app/\n.DS_Store\n' > .gitignore
git add .
git commit -m "chore: SPM 工程脚手架"
```

---

### Task 2: 核心数据类型（TokenTotals / UsageRecord / Aggregate）

**Files:**
- Create: `Sources/CCUsageCore/Models.swift`
- Test: `Tests/CCUsageCoreTests/ModelsTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/ModelsTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class ModelsTests: XCTestCase {
    private func rec(_ i: Int, _ o: Int, _ cr: Int = 0, _ w1: Int = 0, _ w5: Int = 0) -> UsageRecord {
        UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "m",
                    input: i, output: o, cacheRead: cr, cacheWrite1h: w1, cacheWrite5m: w5)
    }

    func testTokenTotalsAdd() {
        var t = TokenTotals()
        t.add(rec(10, 5, 3, 2, 1))
        t.add(rec(1, 1, 1, 1, 1))
        XCTAssertEqual(t.input, 11)
        XCTAssertEqual(t.output, 6)
        XCTAssertEqual(t.cacheRead, 4)
        XCTAssertEqual(t.cacheWrite1h, 3)
        XCTAssertEqual(t.cacheWrite5m, 2)
    }

    func testAggregateAddAndMerge() {
        var a = Aggregate()
        a.add(day: "2026-06-12", model: "opus", record: rec(10, 5))
        a.add(day: "2026-06-12", model: "opus", record: rec(2, 1))
        a.add(day: "2026-06-11", model: "sonnet", record: rec(7, 0))

        var b = Aggregate()
        b.add(day: "2026-06-12", model: "opus", record: rec(1, 1))
        a.merge(b)

        XCTAssertEqual(a.byDayModel["2026-06-12"]?["opus"]?.input, 13)
        XCTAssertEqual(a.byDayModel["2026-06-12"]?["opus"]?.output, 7)
        XCTAssertEqual(a.byDayModel["2026-06-11"]?["sonnet"]?.input, 7)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter ModelsTests`
Expected: FAIL（`UsageRecord` / `TokenTotals` / `Aggregate` 未定义）。

- [ ] **Step 3: 实现 Models.swift**

`Sources/CCUsageCore/Models.swift`:

```swift
import Foundation

/// 一条去重后的 assistant 用量记录。
public struct UsageRecord: Equatable {
    public let timestamp: Date
    public let model: String          // 原始 model 字符串（未归一）
    public let input: Int
    public let output: Int
    public let cacheRead: Int
    public let cacheWrite1h: Int
    public let cacheWrite5m: Int

    public init(timestamp: Date, model: String, input: Int, output: Int,
                cacheRead: Int, cacheWrite1h: Int, cacheWrite5m: Int) {
        self.timestamp = timestamp
        self.model = model
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheWrite1h = cacheWrite1h
        self.cacheWrite5m = cacheWrite5m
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
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter ModelsTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/Models.swift Tests/CCUsageCoreTests/ModelsTests.swift
git commit -m "feat(core): 核心数据类型 TokenTotals/UsageRecord/Aggregate"
```

---

### Task 3: 模型名归一

**Files:**
- Create: `Sources/CCUsageCore/ModelNormalizer.swift`
- Test: `Tests/CCUsageCoreTests/ModelNormalizerTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/ModelNormalizerTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class ModelNormalizerTests: XCTestCase {
    func testStripsBracketSuffix() {
        XCTAssertEqual(ModelNormalizer.normalize("claude-opus-4-8[1m]"), "claude-opus-4-8")
    }
    func testStripsDateSuffix() {
        XCTAssertEqual(ModelNormalizer.normalize("claude-haiku-4-5-20251001"), "claude-haiku-4-5")
    }
    func testStripsBoth() {
        XCTAssertEqual(ModelNormalizer.normalize("claude-opus-4-8-20251101[1m]"), "claude-opus-4-8")
    }
    func testLeavesPlainUnchanged() {
        XCTAssertEqual(ModelNormalizer.normalize("claude-sonnet-4-6"), "claude-sonnet-4-6")
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter ModelNormalizerTests`
Expected: FAIL（`ModelNormalizer` 未定义）。

- [ ] **Step 3: 实现 ModelNormalizer.swift**

`Sources/CCUsageCore/ModelNormalizer.swift`:

```swift
import Foundation

public enum ModelNormalizer {
    /// 剥离 `[...]` 变体后缀与结尾 `-YYYYMMDD` 日期后缀，得到价格表可查的稳定模型 id。
    public static func normalize(_ raw: String) -> String {
        var s = raw
        if let r = s.range(of: "\\[[^\\]]*\\]", options: .regularExpression) {
            s.removeSubrange(r)
        }
        if let r = s.range(of: "-[0-9]{8}$", options: .regularExpression) {
            s.removeSubrange(r)
        }
        return s
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter ModelNormalizerTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/ModelNormalizer.swift Tests/CCUsageCoreTests/ModelNormalizerTests.swift
git commit -m "feat(core): 模型名归一"
```

---

### Task 4: 成本计算（PricingTable + 内置默认表）

**Files:**
- Create: `Sources/CCUsageCore/Pricing.swift`
- Create: `Sources/CCUsageCore/DefaultPricing.swift`
- Test: `Tests/CCUsageCoreTests/PricingTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/PricingTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class PricingTests: XCTestCase {
    func testInputOutputCost() {
        let table = PricingTable(prices: ["m": ModelPrice(inputPerMTok: 5.0, outputPerMTok: 25.0)])
        var t = TokenTotals()
        t.input = 1_000_000      // -> $5
        t.output = 1_000_000     // -> $25
        let c = table.cost(normalizedModel: "m", totals: t)
        XCTAssertEqual(c!, 30.0, accuracy: 1e-9)
    }

    func testCacheMultipliers() {
        let table = PricingTable(prices: ["m": ModelPrice(inputPerMTok: 5.0, outputPerMTok: 25.0)])
        var t = TokenTotals()
        t.cacheWrite1h = 1_000_000   // 5 * 2.0   = 10
        t.cacheWrite5m = 1_000_000   // 5 * 1.25  = 6.25
        t.cacheRead    = 1_000_000   // 5 * 0.1   = 0.5
        let c = table.cost(normalizedModel: "m", totals: t)
        XCTAssertEqual(c!, 16.75, accuracy: 1e-9)
    }

    func testUnknownModelReturnsNil() {
        let table = PricingTable(prices: [:])
        XCTAssertNil(table.cost(normalizedModel: "ghost", totals: TokenTotals()))
    }

    func testDefaultTableHasCurrentModels() {
        let table = DefaultPricing.table()
        XCTAssertEqual(table.prices["claude-opus-4-8"]?.inputPerMTok, 5.0)
        XCTAssertEqual(table.prices["claude-opus-4-8"]?.outputPerMTok, 25.0)
        XCTAssertEqual(table.prices["claude-fable-5"]?.outputPerMTok, 50.0)
        XCTAssertEqual(table.prices["claude-sonnet-4-6"]?.inputPerMTok, 3.0)
        XCTAssertEqual(table.prices["claude-haiku-4-5"]?.outputPerMTok, 5.0)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter PricingTests`
Expected: FAIL（`PricingTable` / `ModelPrice` / `DefaultPricing` 未定义）。

- [ ] **Step 3: 实现 Pricing.swift**

`Sources/CCUsageCore/Pricing.swift`:

```swift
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
```

- [ ] **Step 4: 实现 DefaultPricing.swift**

`Sources/CCUsageCore/DefaultPricing.swift`:

```swift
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
```

- [ ] **Step 5: 运行测试确认通过**

Run: `swift test --filter PricingTests`
Expected: PASS。

- [ ] **Step 6: Commit**

```bash
git add Sources/CCUsageCore/Pricing.swift Sources/CCUsageCore/DefaultPricing.swift Tests/CCUsageCoreTests/PricingTests.swift
git commit -m "feat(core): 成本计算与内置默认价格表"
```

---

### Task 5: jsonl 解析 + 文件内去重

**Files:**
- Create: `Sources/CCUsageCore/TranscriptParser.swift`
- Test: `Tests/CCUsageCoreTests/TranscriptParserTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/TranscriptParserTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class TranscriptParserTests: XCTestCase {
    func testParsesUsageAndCacheSplit() {
        let line = """
        {"type":"assistant","requestId":"req1","timestamp":"2026-06-12T01:32:25.051Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":20,"cache_read_input_tokens":50,"cache_creation_input_tokens":30,"cache_creation":{"ephemeral_1h_input_tokens":30,"ephemeral_5m_input_tokens":0}}}}
        """
        let recs = TranscriptParser.parse(data: Data(line.utf8))
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].model, "claude-opus-4-8")
        XCTAssertEqual(recs[0].input, 100)
        XCTAssertEqual(recs[0].output, 20)
        XCTAssertEqual(recs[0].cacheRead, 50)
        XCTAssertEqual(recs[0].cacheWrite1h, 30)
        XCTAssertEqual(recs[0].cacheWrite5m, 0)
    }

    func testDedupBySameMessageAndRequestId() {
        let dup = """
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        {"type":"assistant","requestId":"r","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":10,"output_tokens":5}}}
        """
        let recs = TranscriptParser.parse(data: Data(dup.utf8))
        XCTAssertEqual(recs.count, 1, "同一 message.id+requestId 只计一次")
    }

    func testSkipsNonAssistantAndUsageless() {
        let mixed = """
        {"type":"user","message":{"content":"hi"}}
        {"type":"assistant","message":{"id":"x","model":"m","content":"no usage here"}}
        {"type":"assistant","requestId":"r2","timestamp":"2026-06-12T02:00:00.000Z","message":{"id":"m2","model":"claude-haiku-4-5","usage":{"input_tokens":1,"output_tokens":1}}}
        """
        let recs = TranscriptParser.parse(data: Data(mixed.utf8))
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].model, "claude-haiku-4-5")
    }

    func testCacheCreationFallbackWhenNoSplit() {
        let line = """
        {"type":"assistant","requestId":"r3","timestamp":"2026-06-12T03:00:00.000Z","message":{"id":"m3","model":"claude-opus-4-8","usage":{"input_tokens":0,"output_tokens":0,"cache_creation_input_tokens":40}}}
        """
        let recs = TranscriptParser.parse(data: Data(line.utf8))
        XCTAssertEqual(recs[0].cacheWrite5m, 40, "无 1h/5m 拆分时回退记为 5m 档")
        XCTAssertEqual(recs[0].cacheWrite1h, 0)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter TranscriptParserTests`
Expected: FAIL（`TranscriptParser` 未定义）。

- [ ] **Step 3: 实现 TranscriptParser.swift**

`Sources/CCUsageCore/TranscriptParser.swift`:

```swift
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
            if !id.isEmpty || !requestId.isEmpty {
                let key = id + "|" + requestId
                if seen.contains(key) { return }
                seen.insert(key)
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
                cacheWrite5m: w5m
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
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter TranscriptParserTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/TranscriptParser.swift Tests/CCUsageCoreTests/TranscriptParserTests.swift
git commit -m "feat(core): jsonl 解析与文件内去重"
```

---

### Task 6: 聚合器（本地日 + 归一模型）

**Files:**
- Create: `Sources/CCUsageCore/Aggregator.swift`
- Test: `Tests/CCUsageCoreTests/AggregatorTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/AggregatorTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class AggregatorTests: XCTestCase {
    private func utcCalendar() -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    func testDayKeyUsesCalendarTimeZone() {
        let agr = Aggregator(calendar: utcCalendar())
        let d = TranscriptParser.parseDate("2026-06-12T01:32:25.051Z")!
        XCTAssertEqual(agr.dayKey(for: d), "2026-06-12")
    }

    func testAggregateBucketsByDayAndNormalizedModel() {
        let agr = Aggregator(calendar: utcCalendar())
        let r1 = UsageRecord(timestamp: TranscriptParser.parseDate("2026-06-12T10:00:00.000Z")!,
                             model: "claude-opus-4-8[1m]", input: 10, output: 5,
                             cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        let r2 = UsageRecord(timestamp: TranscriptParser.parseDate("2026-06-12T11:00:00.000Z")!,
                             model: "claude-opus-4-8", input: 2, output: 1,
                             cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        let agg = agr.aggregate([r1, r2])
        // [1m] 后缀归一后与无后缀合并到同一模型键
        XCTAssertEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input, 12)
        XCTAssertEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.output, 6)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter AggregatorTests`
Expected: FAIL（`Aggregator` 未定义）。

- [ ] **Step 3: 实现 Aggregator.swift**

`Sources/CCUsageCore/Aggregator.swift`:

```swift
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
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter AggregatorTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/Aggregator.swift Tests/CCUsageCoreTests/AggregatorTests.swift
git commit -m "feat(core): 聚合器（本地日+归一模型）"
```

---

### Task 7: 时段计算（Period / PeriodStats / PeriodCalculator）

**Files:**
- Create: `Sources/CCUsageCore/PeriodCalculator.swift`
- Test: `Tests/CCUsageCoreTests/PeriodCalculatorTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/PeriodCalculatorTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class PeriodCalculatorTests: XCTestCase {
    private func cal(firstWeekday: Int) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = firstWeekday
        return c
    }

    /// 构造一个含若干天数据的聚合（每个 day 放 input=1 的 opus 记录）。
    private func aggWithDays(_ days: [String]) -> Aggregate {
        var a = Aggregate()
        let r = UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "claude-opus-4-8",
                            input: 1, output: 0, cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0)
        for d in days { a.add(day: d, model: "claude-opus-4-8", record: r) }
        return a
    }

    func testTodayYesterdayTotal() {
        // now = 2026-06-12 (周五)
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-12", "2026-06-11", "2026-06-01"])
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)

        XCTAssertEqual(p[.today]?.totals.input, 1)
        XCTAssertEqual(p[.yesterday]?.totals.input, 1)
        XCTAssertEqual(p[.total]?.totals.input, 3)
    }

    func testWeekStartsMonday() {
        // 2026-06-12 是周五；周一起始 → 本周从 2026-06-08 起
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-08", "2026-06-07", "2026-06-12"]) // 周一/周日/周五
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)
        XCTAssertEqual(p[.week]?.totals.input, 2, "06-08 与 06-12 计入；06-07(上周日) 不计")
    }

    func testMonthAndYear() {
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        let agg = aggWithDays(["2026-06-01", "2026-05-31", "2026-01-01"])
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(agg, now: now)
        XCTAssertEqual(p[.month]?.totals.input, 1, "仅 06-01")
        XCTAssertEqual(p[.year]?.totals.input, 3, "全在 2026 年内")
    }

    func testCostAndUnpriced() {
        let now = TranscriptParser.parseDate("2026-06-12T12:00:00.000Z")!
        var a = Aggregate()
        var known = TokenTotals(); known.input = 1_000_000
        a.byDayModel["2026-06-12"] = ["claude-opus-4-8": known, "ghost-model": known]
        let calc = PeriodCalculator(calendar: cal(firstWeekday: 2), pricing: DefaultPricing.table())
        let p = calc.compute(a, now: now)
        XCTAssertEqual(p[.today]?.cost ?? 0, 5.0, accuracy: 1e-9, "仅 opus 计入成本")
        XCTAssertEqual(p[.today]?.unpricedModels, ["ghost-model"])
        XCTAssertTrue(p[.today]?.hasUnpriced ?? false)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter PeriodCalculatorTests`
Expected: FAIL（`Period` / `PeriodStats` / `PeriodCalculator` 未定义）。

- [ ] **Step 3: 实现 PeriodCalculator.swift**

`Sources/CCUsageCore/PeriodCalculator.swift`:

```swift
import Foundation

public enum Period: String, CaseIterable {
    case today, yesterday, week, month, year, total
}

public struct PeriodStats: Equatable {
    public var totals: TokenTotals = TokenTotals()
    public var perModel: [String: TokenTotals] = [:]
    public var cost: Double = 0
    public var unpricedModels: [String] = []

    public init() {}
    public var hasUnpriced: Bool { !unpricedModels.isEmpty }
}

public struct PeriodCalculator {
    public let calendar: Calendar
    public let pricing: PricingTable

    public init(calendar: Calendar, pricing: PricingTable) {
        self.calendar = calendar
        self.pricing = pricing
    }

    public func compute(_ agg: Aggregate, now: Date) -> [Period: PeriodStats] {
        let agr = Aggregator(calendar: calendar)
        let todayKey = agr.dayKey(for: now)
        let yesterdayKey = agr.dayKey(for: calendar.date(byAdding: .day, value: -1, to: now) ?? now)
        let weekKey = agr.dayKey(for: startOfWeek(now))
        let monthKey = agr.dayKey(for: startOfMonth(now))
        let yearKey = agr.dayKey(for: startOfYear(now))

        // yyyy-MM-dd 字典序 == 时间序，可直接字符串比较。
        func inPeriod(_ day: String, _ period: Period) -> Bool {
            switch period {
            case .today: return day == todayKey
            case .yesterday: return day == yesterdayKey
            case .week: return day >= weekKey && day <= todayKey
            case .month: return day >= monthKey && day <= todayKey
            case .year: return day >= yearKey && day <= todayKey
            case .total: return true
            }
        }

        var result: [Period: PeriodStats] = [:]
        for period in Period.allCases {
            var stats = PeriodStats()
            var unpriced = Set<String>()
            for (day, models) in agg.byDayModel where inPeriod(day, period) {
                for (model, totals) in models {
                    stats.totals.merge(totals)
                    var pm = stats.perModel[model] ?? TokenTotals()
                    pm.merge(totals)
                    stats.perModel[model] = pm
                    if let c = pricing.cost(normalizedModel: model, totals: totals) {
                        stats.cost += c
                    } else {
                        unpriced.insert(model)
                    }
                }
            }
            stats.unpricedModels = unpriced.sorted()
            result[period] = stats
        }
        return result
    }

    private func startOfWeek(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: comps) ?? date
    }
    private func startOfMonth(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? date
    }
    private func startOfYear(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year], from: date)
        return calendar.date(from: comps) ?? date
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter PeriodCalculatorTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/PeriodCalculator.swift Tests/CCUsageCoreTests/PeriodCalculatorTests.swift
git commit -m "feat(core): 时段计算与成本/未定价汇总"
```

---

### Task 8: 文件索引（每文件聚合缓存，Codable JSON）

**Files:**
- Create: `Sources/CCUsageCore/FileIndex.swift`
- Test: `Tests/CCUsageCoreTests/FileIndexTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/FileIndexTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class FileIndexTests: XCTestCase {
    func testRoundTripSaveLoad() throws {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        var idx = FileIndex()
        var agg = Aggregate()
        agg.add(day: "2026-06-12", model: "claude-opus-4-8",
                record: UsageRecord(timestamp: Date(timeIntervalSince1970: 0), model: "m",
                                    input: 5, output: 0, cacheRead: 0, cacheWrite1h: 0, cacheWrite5m: 0))
        idx.entries["/path/a.jsonl"] = FileEntry(size: 123, mtime: 456.0, aggregate: agg)
        try idx.save(to: tmp)

        let loaded = FileIndex.load(from: tmp)
        XCTAssertEqual(loaded.entries["/path/a.jsonl"]?.size, 123)
        XCTAssertEqual(loaded.entries["/path/a.jsonl"]?.aggregate.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input, 5)
    }

    func testLoadMissingReturnsEmpty() {
        let missing = URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).json")
        XCTAssertTrue(FileIndex.load(from: missing).entries.isEmpty)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter FileIndexTests`
Expected: FAIL（`FileIndex` / `FileEntry` 未定义）。

- [ ] **Step 3: 实现 FileIndex.swift**

`Sources/CCUsageCore/FileIndex.swift`:

```swift
import Foundation

public struct FileEntry: Codable, Equatable {
    public var size: Int
    public var mtime: Double          // timeIntervalSince1970
    public var aggregate: Aggregate

    public init(size: Int, mtime: Double, aggregate: Aggregate) {
        self.size = size
        self.mtime = mtime
        self.aggregate = aggregate
    }
}

public struct FileIndex: Codable, Equatable {
    public var entries: [String: FileEntry] = [:]   // key = 绝对路径

    public init() {}

    public static func load(from url: URL) -> FileIndex {
        guard let data = try? Data(contentsOf: url),
              let idx = try? JSONDecoder().decode(FileIndex.self, from: data)
        else { return FileIndex() }
        return idx
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: url, options: .atomic)
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter FileIndexTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/FileIndex.swift Tests/CCUsageCoreTests/FileIndexTests.swift
git commit -m "feat(core): 文件索引（每文件聚合缓存）"
```

---

### Task 9: 扫描引擎（增量编排）

**Files:**
- Create: `Sources/CCUsageCore/UsageEngine.swift`
- Test: `Tests/CCUsageCoreTests/UsageEngineTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/UsageEngineTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class UsageEngineTests: XCTestCase {
    private func tmpDir() -> URL {
        let d = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-engine-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private func writeJSONL(_ dir: URL, _ name: String, _ body: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try body.data(using: .utf8)!.write(to: url)
        return url
    }

    func testScanAggregatesAcrossFilesAndSubdirs() throws {
        let projects = tmpDir()
        let sub = projects.appendingPathComponent("proj-a", isDirectory: true)
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        _ = try writeJSONL(sub, "s1.jsonl", """
        {"type":"assistant","requestId":"r1","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":10}}}
        """)
        _ = try writeJSONL(projects, "s2.jsonl", """
        {"type":"assistant","requestId":"r2","timestamp":"2026-06-12T02:00:00.000Z","message":{"id":"m2","model":"claude-opus-4-8","usage":{"input_tokens":50,"output_tokens":5}}}
        """)

        let indexURL = tmpDir().appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let agg = engine.scan(calendar: cal)
        XCTAssertEqual(agg.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input, 150)
        XCTAssertTrue(FileManager.default.fileExists(atPath: indexURL.path), "应写出索引")
    }

    func testIncrementalReusesUnchangedFiles() throws {
        let projects = tmpDir()
        let f = try writeJSONL(projects, "s.jsonl", """
        {"type":"assistant","requestId":"r1","timestamp":"2026-06-12T01:00:00.000Z","message":{"id":"m1","model":"claude-opus-4-8","usage":{"input_tokens":100,"output_tokens":0}}}
        """)
        let indexURL = tmpDir().appendingPathComponent("index.json")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!

        let engine = UsageEngine(projectsDir: projects, indexURL: indexURL)
        _ = engine.scan(calendar: cal)

        // 第二次扫描（文件未变）应复用缓存，结果一致。
        let again = engine.scan(calendar: cal)
        XCTAssertEqual(again.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input, 100)

        // 追加新内容后，新建引擎（读旧索引）应识别变化并重算。
        let handle = try FileHandle(forWritingTo: f)
        handle.seekToEndOfFile()
        handle.write(Data("""
        \n{"type":"assistant","requestId":"r2","timestamp":"2026-06-12T03:00:00.000Z","message":{"id":"m2","model":"claude-opus-4-8","usage":{"input_tokens":25,"output_tokens":0}}}
        """.utf8))
        try handle.close()

        let engine2 = UsageEngine(projectsDir: projects, indexURL: indexURL)
        let updated = engine2.scan(calendar: cal)
        XCTAssertEqual(updated.byDayModel["2026-06-12"]?["claude-opus-4-8"]?.input, 125)
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter UsageEngineTests`
Expected: FAIL（`UsageEngine` 未定义）。

- [ ] **Step 3: 实现 UsageEngine.swift**

`Sources/CCUsageCore/UsageEngine.swift`:

```swift
import Foundation

public final class UsageEngine {
    public let projectsDir: URL
    public let indexURL: URL
    private var index: FileIndex

    public init(projectsDir: URL, indexURL: URL) {
        self.projectsDir = projectsDir
        self.indexURL = indexURL
        self.index = FileIndex.load(from: indexURL)
    }

    /// 全量遍历 *.jsonl；size+mtime 未变则复用缓存的每文件聚合，否则重解析。
    public func scan(calendar: Calendar = Calendar.current) -> Aggregate {
        let fm = FileManager.default
        let aggregator = Aggregator(calendar: calendar)
        var newIndex = FileIndex()
        var total = Aggregate()

        guard let en = fm.enumerator(
            at: projectsDir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return total
        }

        for case let url as URL in en where url.pathExtension == "jsonl" {
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? Int) ?? -1
            let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
            let path = url.path

            let fileAgg: Aggregate
            if let cached = index.entries[path], cached.size == size, cached.mtime == mtime {
                fileAgg = cached.aggregate
            } else {
                let records = (try? TranscriptParser.parse(contentsOf: url)) ?? []
                fileAgg = aggregator.aggregate(records)
            }
            newIndex.entries[path] = FileEntry(size: size, mtime: mtime, aggregate: fileAgg)
            total.merge(fileAgg)
        }

        index = newIndex
        try? index.save(to: indexURL)
        return total
    }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `swift test --filter UsageEngineTests`
Expected: PASS。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageCore/UsageEngine.swift Tests/CCUsageCoreTests/UsageEngineTests.swift
git commit -m "feat(core): 增量扫描引擎"
```

---

### Task 10: LiteLLM 价格解析 + PricingStore（默认+覆盖）

**Files:**
- Create: `Sources/CCUsageCore/LiteLLMPricing.swift`
- Create: `Sources/CCUsageCore/PricingStore.swift`
- Test: `Tests/CCUsageCoreTests/LiteLLMPricingTests.swift`

- [ ] **Step 1: 写失败测试**

`Tests/CCUsageCoreTests/LiteLLMPricingTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class LiteLLMPricingTests: XCTestCase {
    func testParsesMappedModels() {
        // LiteLLM 单价是「每 token」；解析后应 ×1e6。
        let json = """
        {
          "claude-opus-4-8": {"input_cost_per_token": 0.000005, "output_cost_per_token": 0.000025},
          "claude-haiku-4-5": {"input_cost_per_token": 0.000001, "output_cost_per_token": 0.000005},
          "some-unmapped-model": {"input_cost_per_token": 0.1, "output_cost_per_token": 0.2}
        }
        """
        let prices = LiteLLMPricing.parse(data: Data(json.utf8))
        XCTAssertEqual(prices["claude-opus-4-8"]?.inputPerMTok ?? 0, 5.0, accuracy: 1e-9)
        XCTAssertEqual(prices["claude-opus-4-8"]?.outputPerMTok ?? 0, 25.0, accuracy: 1e-9)
        XCTAssertEqual(prices["claude-haiku-4-5"]?.outputPerMTok ?? 0, 5.0, accuracy: 1e-9)
        XCTAssertNil(prices["some-unmapped-model"], "未映射模型应忽略")
    }

    func testPricingStoreOverridesDefault() throws {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("ccusage-price-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let store = PricingStore(overrideURL: tmp)
        // 未写覆盖前 = 默认值
        XCTAssertEqual(store.table().prices["claude-opus-4-8"]?.inputPerMTok, 5.0)

        try store.saveOverride(["claude-opus-4-8": ModelPrice(inputPerMTok: 99.0, outputPerMTok: 100.0)])
        let t = store.table()
        XCTAssertEqual(t.prices["claude-opus-4-8"]?.inputPerMTok, 99.0, "覆盖生效")
        XCTAssertEqual(t.prices["claude-haiku-4-5"]?.inputPerMTok, 1.0, "未覆盖项保留默认")
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter LiteLLMPricingTests`
Expected: FAIL（`LiteLLMPricing` / `PricingStore` 未定义）。

- [ ] **Step 3: 实现 LiteLLMPricing.swift**

`Sources/CCUsageCore/LiteLLMPricing.swift`:

```swift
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
```

- [ ] **Step 4: 实现 PricingStore.swift**

`Sources/CCUsageCore/PricingStore.swift`:

```swift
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
```

> 注：`PricingStore.shared` 依赖 `AppPaths`（Task 11 创建）。本任务测试只用显式 `init(overrideURL:)`，不触碰 `.shared`，故可独立通过；`.shared` 在 Task 11 之后才会被 App/CLI 使用。若本任务先于 Task 11 编译报错（找不到 `AppPaths`），先完成 Task 11 再回填本行 `.shared`——但更简单的做法是**先做 Task 11 再做本任务的 Step 4**。为避免顺序耦合，下一步已将 Task 11 的 AppPaths 提到本步之前可选执行。

- [ ] **Step 5: 运行测试确认通过**

（若报 `AppPaths` 未定义，先执行 Task 11 Step 3 创建 `AppPaths.swift` 再回到这里。）

Run: `swift test --filter LiteLLMPricingTests`
Expected: PASS。

- [ ] **Step 6: Commit**

```bash
git add Sources/CCUsageCore/LiteLLMPricing.swift Sources/CCUsageCore/PricingStore.swift Tests/CCUsageCoreTests/LiteLLMPricingTests.swift
git commit -m "feat(core): LiteLLM 价格解析与 PricingStore"
```

---

### Task 11: 路径、偏好、格式化（共享工具）

**Files:**
- Create: `Sources/CCUsageCore/AppPaths.swift`
- Create: `Sources/CCUsageCore/Preferences.swift`
- Create: `Sources/CCUsageCore/Formatting.swift`
- Test: `Tests/CCUsageCoreTests/FormattingTests.swift`

- [ ] **Step 1: 写失败测试（仅 Formatting，纯函数易测）**

`Tests/CCUsageCoreTests/FormattingTests.swift`:

```swift
import XCTest
@testable import CCUsageCore

final class FormattingTests: XCTestCase {
    func testTokens() {
        XCTAssertEqual(Formatting.tokens(950), "950")
        XCTAssertEqual(Formatting.tokens(1_500), "2K")        // 四舍五入到整 K
        XCTAssertEqual(Formatting.tokens(1_250_000), "1.3M")
    }
    func testCost() {
        XCTAssertEqual(Formatting.cost(2.345), "$2.35")
        XCTAssertEqual(Formatting.cost(0), "$0.00")
    }
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `swift test --filter FormattingTests`
Expected: FAIL（`Formatting` 未定义）。

- [ ] **Step 3: 实现 AppPaths.swift**

`Sources/CCUsageCore/AppPaths.swift`:

```swift
import Foundation

public enum AppPaths {
    public static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("CCUsageBar", isDirectory: true)
    }
    public static var indexURL: URL { supportDir.appendingPathComponent("index.json") }
    public static var pricingOverrideURL: URL { supportDir.appendingPathComponent("pricing-override.json") }
    public static var projectsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects", isDirectory: true)
    }
    public static func makeEngine() -> UsageEngine {
        UsageEngine(projectsDir: projectsDir, indexURL: indexURL)
    }
}
```

- [ ] **Step 4: 实现 Preferences.swift**

`Sources/CCUsageCore/Preferences.swift`:

```swift
import Foundation

public final class Preferences {
    public static let shared = Preferences()
    private let d: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.d = defaults }

    public enum TitleMode: String { case cost, tokens }

    public var weekStartsMonday: Bool {
        get { d.object(forKey: "weekStartsMonday") as? Bool ?? true }
        set { d.set(newValue, forKey: "weekStartsMonday") }
    }
    public var titleMode: TitleMode {
        get { TitleMode(rawValue: d.string(forKey: "titleMode") ?? "cost") ?? .cost }
        set { d.set(newValue.rawValue, forKey: "titleMode") }
    }
    public var refreshURL: String {
        get { d.string(forKey: "refreshURL") ?? LiteLLMPricing.defaultURL }
        set { d.set(newValue, forKey: "refreshURL") }
    }
    public var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = weekStartsMonday ? 2 : 1
        return c
    }
}
```

- [ ] **Step 5: 实现 Formatting.swift**

`Sources/CCUsageCore/Formatting.swift`:

```swift
import Foundation

public enum Formatting {
    public static func tokens(_ n: Int) -> String {
        let d = Double(n)
        if d >= 1_000_000 { return String(format: "%.1fM", d / 1_000_000) }
        if d >= 1_000 { return String(format: "%.0fK", d / 1_000) }
        return String(n)
    }
    public static func cost(_ c: Double) -> String { String(format: "$%.2f", c) }
}
```

- [ ] **Step 6: 运行测试确认通过 + 全量回归**

Run: `swift test`
Expected: 全部 PASS（含此前所有测试 + Task 10 的 PricingStore `.shared` 现在也能编译）。

- [ ] **Step 7: Commit**

```bash
git add Sources/CCUsageCore/AppPaths.swift Sources/CCUsageCore/Preferences.swift Sources/CCUsageCore/Formatting.swift Tests/CCUsageCoreTests/FormattingTests.swift
git commit -m "feat(core): 路径/偏好/格式化共享工具"
```

---

### Task 12: CLI 报表（`--report`，可验证集计）

**Files:**
- Modify: `Sources/CCUsageBar/main.swift`（替换 Task 1 的占位）
- Create: `Sources/CCUsageBar/Report.swift`

- [ ] **Step 1: 实现 Report.swift**

`Sources/CCUsageBar/Report.swift`:

```swift
import Foundation
import CCUsageCore

enum Report {
    static func run() {
        let engine = AppPaths.makeEngine()
        let agg = engine.scan(calendar: Preferences.shared.calendar)
        let pricing = PricingStore.shared.table()
        let calc = PeriodCalculator(calendar: Preferences.shared.calendar, pricing: pricing)
        let periods = calc.compute(agg, now: Date())

        let order: [(Period, String)] = [
            (.today, "今日"), (.yesterday, "昨日"), (.week, "本周"),
            (.month, "本月"), (.year, "今年"), (.total, "总计"),
        ]
        print(String(format: "%-6@ %-9@ %-9@ %-9@ %-9@ %@" as NSString,
                     "时段" as NSString, "输入" as NSString, "输出" as NSString,
                     "缓存读" as NSString, "缓存写" as NSString, "成本" as NSString))
        var anyUnpriced = Set<String>()
        for (p, label) in order {
            let s = periods[p] ?? PeriodStats()
            let write = s.totals.cacheWrite1h + s.totals.cacheWrite5m
            print(String(format: "%-6@ %-9@ %-9@ %-9@ %-9@ %@" as NSString,
                         label as NSString,
                         Formatting.tokens(s.totals.input) as NSString,
                         Formatting.tokens(s.totals.output) as NSString,
                         Formatting.tokens(s.totals.cacheRead) as NSString,
                         Formatting.tokens(write) as NSString,
                         Formatting.cost(s.cost) as NSString))
            anyUnpriced.formUnion(s.unpricedModels)
        }
        if !anyUnpriced.isEmpty {
            print("⚠️ 未定价模型（成本未计入）: \(anyUnpriced.sorted().joined(separator: ", "))")
        }
    }
}
```

- [ ] **Step 2: 替换 main.swift**

`Sources/CCUsageBar/main.swift`:

```swift
import Foundation

if CommandLine.arguments.contains("--report") {
    Report.run()
    exit(0)
}

// 非 --report：启动菜单栏 GUI（App.swift 提供 CCUsageBarApp）。
CCUsageBarApp.main()
```

> 注：此时 `CCUsageBarApp` 尚未定义（Task 13 创建）。本任务先验证 CLI 路径——临时把最后一行注释掉以单独验证 `--report`，Task 13 完成后再取消注释。

- [ ] **Step 3: 临时注释 GUI 行并构建运行 CLI**

把 `main.swift` 最后一行临时改为：

```swift
// CCUsageBarApp.main()   // Task 13 启用
fatalError("GUI 尚未实现；当前仅支持 --report")
```

Run: `swift run CCUsageBar --report`
Expected: 打印 6 行时段表（数值来自你真实 `~/.claude/projects`），无崩溃；若有未定价模型则末尾有 ⚠️ 行。

- [ ] **Step 4: 人工核对**

肉眼检查「今日/总计」量级是否合理（如与你印象中的用量一致）。如装有 `npx ccusage`，可粗略对账当日总成本量级。

- [ ] **Step 5: Commit**

```bash
git add Sources/CCUsageBar/main.swift Sources/CCUsageBar/Report.swift
git commit -m "feat(cli): --report 文本报表（验证集计）"
```

---

### Task 13: 菜单栏 App 与扫描视图模型

**Files:**
- Create: `Sources/CCUsageBar/App.swift`
- Create: `Sources/CCUsageBar/UsageViewModel.swift`
- Create: `Sources/CCUsageBar/MenuContentView.swift`
- Modify: `Sources/CCUsageBar/main.swift`（恢复 `CCUsageBarApp.main()`）

- [ ] **Step 1: 实现 UsageViewModel.swift**

`Sources/CCUsageBar/UsageViewModel.swift`:

```swift
import Foundation
import CCUsageCore
import Combine

@MainActor
final class UsageViewModel: ObservableObject {
    @Published var periods: [Period: PeriodStats] = [:]
    @Published var titleText: String = "…"
    @Published var statusMessage: String = ""

    private let scanQueue = DispatchQueue(label: "com.huayang.ccusagebar.scan")
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    /// 后台串行扫描，结果回主线程。无共享可变状态。
    func refresh() {
        let calendar = Preferences.shared.calendar
        scanQueue.async {
            let engine = AppPaths.makeEngine()
            let agg = engine.scan(calendar: calendar)
            let pricing = PricingStore.shared.table()
            let calc = PeriodCalculator(calendar: calendar, pricing: pricing)
            let result = calc.compute(agg, now: Date())
            Task { @MainActor [weak self] in
                self?.periods = result
                self?.updateTitle()
            }
        }
    }

    func updateTitle() {
        let today = periods[.today] ?? PeriodStats()
        switch Preferences.shared.titleMode {
        case .cost:
            titleText = Formatting.cost(today.cost)
        case .tokens:
            titleText = Formatting.tokens(today.totals.grandTotal)
        }
    }

    /// 联网刷新成本表（只读、不上报）。
    func refreshPricing() {
        let urlString = Preferences.shared.refreshURL
        guard !urlString.isEmpty, let url = URL(string: urlString) else {
            statusMessage = "未配置刷新 URL，仅用内置表"
            return
        }
        statusMessage = "正在刷新成本表…"
        Task {
            do {
                let (data, resp) = try await URLSession.shared.data(from: url)
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                    await MainActor.run { self.statusMessage = "刷新失败：HTTP 错误，保留旧值" }
                    return
                }
                let prices = LiteLLMPricing.parse(data: data)
                guard !prices.isEmpty else {
                    await MainActor.run { self.statusMessage = "刷新失败：未解析到匹配模型，保留旧值" }
                    return
                }
                try PricingStore.shared.saveOverride(prices)
                let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
                await MainActor.run {
                    self.statusMessage = "已刷新（来源 LiteLLM，\(stamp)）"
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.statusMessage = "刷新失败：\(error.localizedDescription)，保留旧值" }
            }
        }
    }
}
```

- [ ] **Step 2: 实现 MenuContentView.swift**

`Sources/CCUsageBar/MenuContentView.swift`:

```swift
import SwiftUI
import CCUsageCore

struct MenuContentView: View {
    @ObservedObject var model: UsageViewModel
    @State private var showingPrefs = false

    private let rows: [(Period, String)] = [
        (.today, "今日"), (.yesterday, "昨日"), (.week, "本周"),
        (.month, "本月"), (.year, "今年"), (.total, "总计"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Claude Code 用量与成本").font(.headline)

            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 4) {
                GridRow {
                    Text("时段").gridColumnAlignment(.leading)
                    Text("输入"); Text("输出"); Text("缓存读"); Text("缓存写"); Text("成本")
                }
                .font(.caption).foregroundStyle(.secondary)

                ForEach(rows, id: \.0) { period, label in
                    let s = model.periods[period] ?? PeriodStats()
                    GridRow {
                        Text(label).gridColumnAlignment(.leading)
                        Text(Formatting.tokens(s.totals.input))
                        Text(Formatting.tokens(s.totals.output))
                        Text(Formatting.tokens(s.totals.cacheRead))
                        Text(Formatting.tokens(s.totals.cacheWrite1h + s.totals.cacheWrite5m))
                        Text(Formatting.cost(s.cost)).bold()
                    }
                    .font(.system(.body, design: .monospaced))
                }
            }

            if let unpriced = model.periods[.total]?.unpricedModels, !unpriced.isEmpty {
                Text("⚠️ 未定价模型（成本未计入）: \(unpriced.joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.orange)
            }
            if !model.statusMessage.isEmpty {
                Text(model.statusMessage).font(.caption).foregroundStyle(.secondary)
            }

            Divider()
            HStack {
                Button("刷新成本表") { model.refreshPricing() }
                Button("偏好设置…") { showingPrefs = true }
                Spacer()
                Button("退出") { NSApplication.shared.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 380)
        .onAppear { model.refresh() }
        .sheet(isPresented: $showingPrefs) {
            PreferencesView(model: model, isPresented: $showingPrefs)
        }
    }
}
```

- [ ] **Step 3: 实现 App.swift**

`Sources/CCUsageBar/App.swift`:

```swift
import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 纯菜单栏：无 Dock 图标（与 Info.plist 的 LSUIElement 双保险）。
        NSApp.setActivationPolicy(.accessory)
    }
}

struct CCUsageBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            Text(model.titleText)
        }
        .menuBarExtraStyle(.window)
    }
}
```

- [ ] **Step 4: 恢复 main.swift 的 GUI 入口**

`Sources/CCUsageBar/main.swift`:

```swift
import Foundation

if CommandLine.arguments.contains("--report") {
    Report.run()
    exit(0)
}

CCUsageBarApp.main()
```

- [ ] **Step 5: 构建 + CLI 回归（确保 GUI 代码不破坏 --report）**

Run: `swift build && swift run CCUsageBar --report`
Expected: 构建成功；`--report` 仍正常打印（注意：直接 `swift run` 启动 GUI 在无窗口环境可能不可见菜单栏，GUI 验证留到 Task 15 用 .app）。

- [ ] **Step 6: Commit**

```bash
git add Sources/CCUsageBar/App.swift Sources/CCUsageBar/UsageViewModel.swift Sources/CCUsageBar/MenuContentView.swift Sources/CCUsageBar/main.swift
git commit -m "feat(app): 菜单栏 App + 扫描视图模型 + 面板"
```

---

### Task 14: 偏好设置 UI（含刷新 URL、周起始、标题模式、开机自启）

**Files:**
- Create: `Sources/CCUsageBar/PreferencesView.swift`

- [ ] **Step 1: 实现 PreferencesView.swift**

`Sources/CCUsageBar/PreferencesView.swift`:

```swift
import SwiftUI
import CCUsageCore
import ServiceManagement

struct PreferencesView: View {
    @ObservedObject var model: UsageViewModel
    @Binding var isPresented: Bool

    @State private var titleMode: Preferences.TitleMode = Preferences.shared.titleMode
    @State private var weekStartsMonday: Bool = Preferences.shared.weekStartsMonday
    @State private var refreshURL: String = Preferences.shared.refreshURL
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("偏好设置").font(.headline)

            Picker("菜单栏显示", selection: $titleMode) {
                Text("今日成本").tag(Preferences.TitleMode.cost)
                Text("今日 token").tag(Preferences.TitleMode.tokens)
            }.pickerStyle(.segmented)

            Toggle("周起始为周一（关闭=周日）", isOn: $weekStartsMonday)
            Toggle("开机自启", isOn: $launchAtLogin)

            VStack(alignment: .leading, spacing: 4) {
                Text("成本表刷新 URL（留空=仅用内置表）").font(.caption)
                TextField("LiteLLM JSON URL", text: $refreshURL)
                    .textFieldStyle(.roundedBorder)
                Button("恢复默认 URL") { refreshURL = LiteLLMPricing.defaultURL }
                    .font(.caption)
            }

            Divider()
            HStack {
                Spacer()
                Button("取消") { isPresented = false }
                Button("保存") { save() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 420)
    }

    private func save() {
        Preferences.shared.titleMode = titleMode
        Preferences.shared.weekStartsMonday = weekStartsMonday
        Preferences.shared.refreshURL = refreshURL.trimmingCharacters(in: .whitespaces)
        applyLaunchAtLogin(launchAtLogin)
        model.refresh()         // 周起始/标题模式变化后重算
        isPresented = false
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            model.statusMessage = "开机自启设置失败：\(error.localizedDescription)"
        }
    }
}
```

- [ ] **Step 2: 构建验证**

Run: `swift build`
Expected: 构建成功（无编译错误）。

> 注：`SMAppService.mainApp` 的注册/注销需要 App 以打包好的 `.app` 运行（见 Task 15）；`swift run` 裸二进制下注册可能失败，但不影响其他偏好项保存。

- [ ] **Step 3: Commit**

```bash
git add Sources/CCUsageBar/PreferencesView.swift
git commit -m "feat(app): 偏好设置 UI（刷新URL/周起始/标题/开机自启）"
```

---

### Task 15: 打包为 .app 并人工验证

**Files:**
- Create: `scripts/make-app.sh`

- [ ] **Step 1: 写打包脚本**

`scripts/make-app.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP="CCUsageBar.app"
BIN=".build/release/CCUsageBar"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/CCUsageBar"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>CCUsageBar</string>
  <key>CFBundleDisplayName</key><string>CCUsageBar</string>
  <key>CFBundleIdentifier</key><string>com.huayang.ccusagebar</string>
  <key>CFBundleExecutable</key><string>CCUsageBar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

echo "已生成 $APP"
echo "运行：open ./$APP   或   ./$APP/Contents/MacOS/CCUsageBar"
```

- [ ] **Step 2: 赋权并构建 .app**

Run:
```bash
chmod +x scripts/make-app.sh && ./scripts/make-app.sh
```
Expected: 输出「已生成 CCUsageBar.app」。

- [ ] **Step 3: 启动并人工验证（GUI）**

Run: `open ./CCUsageBar.app`
Expected 人工核对清单：
- [ ] 菜单栏右上出现标题（默认显示今日成本 `$x.xx`），Dock 无图标。
- [ ] 点开下拉面板，6 行时段表数值合理，与 `swift run CCUsageBar --report` 一致。
- [ ] 「刷新成本表」点击后状态行显示「已刷新（来源 LiteLLM，时间）」或合理的失败提示（断网时应提示保留旧值且不崩溃）。
- [ ] 偏好设置：切换「今日成本/今日 token」后标题随之变化；切换周起始后「本周」数值合理变化。
- [ ] 「退出」可正常退出。

- [ ] **Step 4: Commit**

```bash
git add scripts/make-app.sh
git commit -m "build: 打包脚本 make-app.sh（LSUIElement 纯菜单栏 .app）"
```

---

## 自检（Self-Review）记录

- **Spec 覆盖**：①历史累计六时段→Task 7/13；②输入/输出/缓存读写明细→Models+UI；③完全精确成本(含缓存倍率/长上下文溢价字段)→Task 4；④去重→Task 5；⑤增量扫描→Task 8/9；⑥本地时区边界+周起始→Task 7/11；⑦内置表+联网刷新(LiteLLM)→Task 4/10/13/14；⑧不上报/仅本地→全程；⑨偏好(标题/周起始/URL/自启)→Task 11/14；⑩验证(CLI+单测)→Task 12 + 各测试。均有对应任务。
- **占位符扫描**：无 TBD/TODO；每个代码步骤含完整代码。
- **类型一致性**：`TokenTotals/UsageRecord/Aggregate`（Task 2）、`PricingTable.cost(normalizedModel:totals:)`（Task 4）、`Aggregator.dayKey/aggregate`（Task 6）、`Period/PeriodStats/PeriodCalculator.compute(_:now:)`（Task 7）、`FileIndex/FileEntry`（Task 8）、`UsageEngine.scan(calendar:)`（Task 9）、`PricingStore`（Task 10）、`AppPaths/Preferences/Formatting`（Task 11）在后续任务中签名一致。
- **已知顺序耦合**：Task 10 的 `PricingStore.shared` 依赖 Task 11 的 `AppPaths`——已在 Task 10 Step 4/5 注明：若先做 Task 10，遇到 `AppPaths` 未定义就先做 Task 11 Step 3。执行时按 1→2→…→11→10 的微调顺序更顺（或先建 AppPaths.swift）。
