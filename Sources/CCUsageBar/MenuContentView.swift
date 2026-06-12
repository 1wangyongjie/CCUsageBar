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
