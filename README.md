# CCUsageBar

macOS 菜单栏工具，**本地**统计 Claude Code 的 token 用量与成本。数据不上报，仅本地读取与统计；唯一的出网动作是「成本表联网刷新」（只读，不上传任何使用数据）。

## 功能

- 菜单栏常驻（纯菜单栏 App，无 Dock 图标），下拉面板展示六个时段的用量与成本：
  **今日 / 昨日 / 本周 / 本月 / 今年 / 总计**（按本地时区自然边界）。
- 每个时段含 输入 / 输出 / 缓存读 / 缓存写 的 token 明细 + 成本（美元）。
- 成本按 Anthropic API 定价精确估算：输入、输出、缓存写 1h（×2）、缓存写 5m（×1.25）、缓存读（×0.1）分别计价。
- 内置默认价格表，离线即用；支持联网刷新（默认数据源 [LiteLLM](https://github.com/BerriAI/litellm) 的 `model_prices_and_context_window.json`，URL 可在偏好里改或留空）。
- 非内置价格表中的模型（如非 Anthropic 模型）标为「未定价」，其 token 照常统计但成本不计入、不按 0 误算。

## 数据来源

读取 `~/.claude/projects/**/*.jsonl` 转写文件里每条 assistant 消息的 `usage` 字段与时间戳、模型名。
**只取数值字段，不读取对话正文。** 按 `message.id + requestId` 跨文件全局去重，避免会话 resume/fork/subagent 转写造成的重复计数。

本地状态（索引、刷新后的价格覆盖表、偏好）落在 `~/Library/Application Support/CCUsageBar/`。

## 构建与运行

需要 macOS 13+ 与 Swift 工具链（Command Line Tools 即可，无需完整 Xcode）。

```bash
# 跑测试（零依赖自建测试运行器，因 Command Line Tools 无 XCTest）
swift run CCUsageTests

# 命令行报表（终端直接看各时段统计，便于核对）
swift run CCUsageBar --report

# 打包成 .app（纯菜单栏，LSUIElement）
./scripts/make-app.sh
open ./CCUsageBar.app
```

## 项目结构

- `Sources/CCUsageCore/` — 纯逻辑库（解析 / 去重 / 聚合 / 时段 / 成本 / 增量扫描 / 价格表），与 UI 解耦、可单测。
- `Sources/CCUsageBar/` — 可执行：SwiftUI `MenuBarExtra` App + `--report` CLI（共用同一核心引擎）。
- `Sources/CCUsageTests/` — 零依赖测试运行器与测试用例。
- `docs/superpowers/` — 设计文档（spec）与实施计划（plan）。

## 隐私

不做任何遥测 / 崩溃上报 / 云同步。仅本地读取 `~/.claude` 与本地状态目录；价格刷新为只读 GET。
