# CCUsageBar 设计文档

> macOS 菜单栏工具：本地统计 Claude Code 的 token 用量与成本。
> 数据永不出本地，唯一出网动作为「成本表联网刷新」（只读、不上报任何使用数据）。

- 日期：2026-06-12
- 平台：macOS（darwin 23.4.0 实测环境）
- 实现技术：Swift 原生（SwiftUI `MenuBarExtra` + `LSUIElement` 纯菜单栏 App，无 Dock 图标）

---

## 1. 目标与范围

### 目标
- 在 macOS 菜单栏常驻，累计统计 Claude Code 的 token 用量与成本。
- 时段维度：**今日 / 昨日 / 本周 / 本月 / 今年 / 总计**（按本地时区自然边界）。
- 每个时段展示：输入、输出、缓存读、缓存写 token 明细 + 成本（美元）。
- 成本按 Anthropic API 定价精确估算（输入/输出/缓存写 1h×2 / 缓存写 5m×1.25 / 缓存读×0.1）。
- 内置默认成本表；支持联网刷新覆盖。

### 不做（YAGNI）
- 不展示「当前会话实时信息」（current directory / mode / 当前会话 token）——这些 Claude Code 状态栏已有，且与历史累计性质不同。（用户已确认：只做历史累计。）
- 不做任何数据上报 / 云同步 / 账号体系。
- 不做图表（首版只做表格；后续可加）。

---

## 2. 架构

```
CCUsageBar.app  (Swift, LSUIElement 纯菜单栏)
├── UsageEngine         集计核心：调度扫描 → 聚合 → 算成本（与 UI 解耦，可单测 / CLI 调用）
├── TranscriptScanner   增量扫描 ~/.claude/projects/**/*.jsonl
├── PricingStore        成本表：内置 pricing.json + 可联网刷新覆盖
├── MenuBarController    SwiftUI MenuBarExtra UI
└── Preferences         偏好设置（UserDefaults）

数据源（只读）：~/.claude/projects/**/*.jsonl
成本表：bundle 内置 pricing.json （+ Application Support 覆盖）
本地状态：~/Library/Application Support/CCUsageBar/（索引 + 覆盖成本表 + 偏好）
```

**分层原则**：`UsageEngine` 不依赖任何 UI；提供隐藏 CLI 子命令 `CCUsageBar --report`，在终端直接打印各时段统计，作为集计正确性的验证手段。

---

## 3. 数据来源与扫描（性能关键）

### 数据形态（实测）
每个 jsonl 行（`type=="assistant"`）的 `message.usage` 含：
- `input_tokens`、`output_tokens`
- `cache_read_input_tokens`
- `cache_creation_input_tokens`，且细分 `cache_creation.ephemeral_1h_input_tokens` / `ephemeral_5m_input_tokens`
- 顶层 `timestamp`（ISO8601 UTC）、`message.model`

### 去重（正确性关键）
同一条消息会重复出现：**①同一文件内**（实测同一 usage 连写 3 行）；**②跨文件**——同一 `message.id+requestId` 会出现在多个 jsonl（会话 resume/fork 拷贝、subagent 转写）。**按 `message.id` + 顶层 `requestId` 组合键全局去重**（跨所有文件），每条唯一消息只计一次，避免成本虚高。两者皆空时不参与去重（无法区分，全部保留）。

### 增量扫描（避免每次全量重读 500+ 文件，且保证跨文件去重）
- 本地索引 `Application Support/CCUsageBar/index.json`，记录每个文件的 `path / mtime / size` + **该文件「文件内去重后的记录列表」**（`{dedupKey, ts, model, 各分量 token}`）。
- 刷新时：对每个文件比较 `mtime/size`；未变则复用缓存记录列表，变更则重解析该文件。
- 汇总：收集所有文件的记录 → **跨文件按 dedupKey 全局去重（首次出现胜出）** → 按本地自然日 + 归一模型聚合 → 算各时段。
- 首次启动：全量建库，带进度态。
- 文件被轮转/截断（新 size ≠ 记录 size）时：该文件重解析。

> 设计演进：曾设想「每文件缓存聚合结果」，但终审在真实数据上发现跨文件重复消息，那种缓存无法做跨文件去重，故改为「每文件缓存去重后的记录列表 + 扫描时全局去重」。

### 归一化记录
`{ tsLocal, model, input, output, cacheRead, cacheWrite1h, cacheWrite5m }`，按本地自然日累加进每日聚合表。各时段统计由每日聚合表按边界求和得到。

### 刷新时机
- 菜单打开时增量刷新一次；
- 菜单打开期间每 60s 增量刷新。
- 扫描在后台串行 `DispatchQueue` 执行，结果回主线程更新 UI（无共享可变状态、无锁竞争）。

---

## 4. 成本计算（完全精确）

单条记录成本：

```
cost =  input        × P_in
      + output       × P_out
      + cacheWrite1h × P_in × 2.0
      + cacheWrite5m × P_in × 1.25
      + cacheRead    × P_in × 0.1
      + longContextPremium(model)        // 见下
```

- `P_in` / `P_out` 来自 `PricingStore`，单位美元/百万 token（实现按 token 折算）。
- **长上下文溢价**：每模型一个可选字段。当前 `claude-opus-4-8` / `claude-opus-4-7` / `claude-fable-5` 等为 **「无溢价」**（官方文档：1M 上下文标准定价，无 long-context premium）。数据结构保留该字段以便未来某些模型/联网刷新填充。
- **模型名归一**：`claude-opus-4-8[1m]`、带日期后缀等变体，先剥离 `[...]` 后缀 / 日期后缀再查表。
- **未知模型**：不静默按 0 计。该模型的 tokens 照常累计并在 UI 单列，成本显示 `?`，并提示「该模型未在成本表中，无法计价」。

### 内置默认成本表（美元/百万 token，权威来源：claude-api skill / platform.claude.com，缓存日期 2026-05-26）

| 模型族 | 输入 | 输出 | 长上下文溢价 |
|--------|------|------|--------------|
| `claude-fable-5` | 10.00 | 50.00 | 无 |
| `claude-opus-4-8` / `-4-7` / `-4-6` / `-4-5` / `-4-1` / `-4-0` | 5.00 | 25.00 | 无 |
| `claude-sonnet-4-6` / `-4-5` / `-4-0` | 3.00 | 15.00 | 无（注：旧 Sonnet 历史上有 >200K 溢价，首版按无；如需精确以联网刷新为准） |
| `claude-haiku-4-5` | 1.00 | 5.00 | 无 |

缓存倍率（相对输入基价）：写 1h = 2.0，写 5m = 1.25，读 = 0.1。

---

## 5. 菜单栏 UI

- **菜单栏标题**：紧凑显示今日成本，如 `$2.34`（偏好可切换为显示今日总 token）。
- **下拉面板**：一张表

```
时段     输入      输出     缓存读    缓存写     成本
今日     1.2M      45K      8.3M      210K      $2.34
昨日     …                                       $1.80
本周     …                                       $9.12
本月     …                                       $38.40
今年     …                                       $210.55
总计     …                                       $402.10
──────────────────────────────────────────────
[刷新成本表]   [偏好设置…]   [退出]
```

- 时段边界用**本地时区**：今日=今天 00:00 起；昨日=昨天整日；本周=本周起始日（默认周一）00:00 起；本月=本月 1 日起；今年=1 月 1 日起；总计=全部。
- token 用 K/M 缩写；成本两位小数（美元）。
- 若存在「未定价模型」，面板底部加一行提示。

---

## 6. 成本表：内置 + 联网刷新

- **内置**：`pricing.json` 随 app 打包，离线即用、永久兜底。
- **联网刷新**：点「刷新成本表」从可配置 URL 拉取并覆盖到 Application Support。
  - 默认源：**LiteLLM** `model_prices_and_context_window.json`（GitHub 托管，社区事实标准，含各模型输入/输出/缓存价格）。
  - 需一层 **model 名映射**：把 LiteLLM 的键（如 `claude-opus-4-8`、`anthropic/...`）映射到本工具内部模型族；映射表内置，未匹配项保留内置价并提示。
  - URL 留空 → 仅用内置表（用户可在偏好里清空）。
  - 刷新**只读、不发送任何使用数据**；成功后记录「数据来源 + 拉取时间」并在 UI 可见；失败保留旧值并提示。

---

## 7. 偏好设置（最小集，存 UserDefaults）

- 菜单栏标题显示：今日成本 / 今日 token（默认成本）。
- 周起始日：周一（默认）/ 周日。
- 成本表刷新 URL（默认 LiteLLM JSON；可清空）。
- 开机自启（`SMAppService` 登录项）。

---

## 8. 安全 / 隐私

- 仅读取本机 `~/.claude/projects/**/*.jsonl`；不解析、不存储对话正文，只取 `usage` 数值字段与时间戳/模型名。
- 本地状态仅落 `~/Library/Application Support/CCUsageBar/`。
- 唯一出网：成本表刷新（GET 只读）。不做任何遥测 / 崩溃上报。

---

## 9. 验证策略

- `UsageEngine` 纯逻辑单测：去重、时段边界、成本公式、模型名归一、未知模型处理。
- `CCUsageBar --report` CLI 与 UI 共用同一引擎，便于人工核对数值。
- 与 `ccusage` 等既有工具交叉对账（同一时段总成本量级一致即认为集计正确；缓存细分口径可能略有差异）。

---

## 10. 已决决策摘要

| 决策点 | 结论 |
|--------|------|
| 实现技术 | Swift 原生（MenuBarExtra + LSUIElement） |
| 信息范围 | 仅历史累计，不做实时会话信息 |
| 成本精度 | 完全精确（输入/输出/缓存写1h/写5m/读分别计价；长上下文溢价字段当前为无） |
| 默认刷新源 | LiteLLM 社区 JSON（带 model 名映射；URL 可留空 = 仅内置表） |
| 数据隐私 | 不上报，仅本地；唯一出网为成本表只读刷新 |
