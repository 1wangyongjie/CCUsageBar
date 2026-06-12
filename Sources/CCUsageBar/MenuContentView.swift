import SwiftUI
import CCUsageCore

/// 配色：参考「AI Coding Monitor」看板 —— 蓝/绿/橙亮色点缀 + 克制灰阶 + 通透卡片。
enum Theme {
    static let blue   = Color(red: 0.180, green: 0.486, blue: 0.965) // #2E7CF6
    static let green  = Color(red: 0.161, green: 0.710, blue: 0.490) // #29B57D
    static let orange = Color(red: 0.898, green: 0.533, blue: 0.239) // #E5883D
    static let teal   = Color(red: 0.102, green: 0.651, blue: 0.722) // #1AA6B8
    static let accent = blue
    static let card = Color.primary.opacity(0.045)
    static let cardStroke = Color.primary.opacity(0.08)
}

struct MenuContentView: View {
    @ObservedObject var model: UsageViewModel
    @State private var selected: Period = .today
    @Environment(\.openWindow) private var openWindow

    // 自定义背景色（@AppStorage：偏好里改动即时生效）。明暗由 NSApp.appearance 全局控制。
    @AppStorage("panelBackgroundHex") private var backgroundHex: String = ""

    private var customBackground: Color? { backgroundHex.isEmpty ? nil : Color(hex: backgroundHex) }

    private let tabs: [(Period, String)] = [
        (.today, "今日"), (.yesterday, "昨日"), (.week, "本周"),
        (.month, "本月"), (.year, "今年"), (.total, "总计"),
    ]

    private var stats: PeriodStats { model.periods[selected] ?? PeriodStats() }
    private var selectedLabel: String { tabs.first { $0.0 == selected }?.1 ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Picker("", selection: $selected) {
                ForEach(tabs, id: \.0) { period, label in
                    Text(label).tag(period)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            detailCard
            footerNotes
            Divider()
            actionBar
        }
        .padding(14)
        .frame(width: 420)
        .tint(Theme.accent)
        .modifier(WindowBackground(color: customBackground))
        .onAppear {
            AppearanceApplier.apply()
            model.refresh()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.blue)
            Text("Claude Code 用量与成本")
                .font(.system(size: 14, weight: .semibold))
                .kerning(0.2)
            Spacer()
            Button { model.refresh() } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("立即重新扫描")
        }
    }

    // MARK: - Detail card for the selected period

    private var detailCard: some View {
        VStack(spacing: 0) {
            // Hero: cost + total tokens
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(selectedLabel)成本")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(Formatting.cost(stats.cost))
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Theme.blue)
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text("总 token")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(Formatting.tokens(stats.totals.grandTotal))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.green)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 14)

            Divider().overlay(Theme.cardStroke)

            // Token breakdown — 每项一种点缀色，呼应看板
            VStack(spacing: 2) {
                metricRow("输入", stats.totals.input, "arrow.down.circle", Theme.blue)
                metricRow("输出", stats.totals.output, "arrow.up.circle", Theme.green)
                metricRow("缓存读", stats.totals.cacheRead, "bolt.circle", Theme.orange)
                metricRow("缓存写", stats.totals.cacheWrite1h + stats.totals.cacheWrite5m,
                          "tray.and.arrow.down", Theme.teal)
            }
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity)
        // 有自定义背景色时：卡片透明、无描边，数字直接坐在背景上，避免「卡片框」分层感。
        .background(customBackground == nil ? Theme.card : Color.clear,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if customBackground == nil {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.cardStroke, lineWidth: 1)
            }
        }
    }

    private func metricRow(_ name: String, _ value: Int, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(color)
                .frame(width: 18)
            Text(name)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Spacer()
            Text(Formatting.tokens(value))
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    // MARK: - Notes (unpriced + status)

    @ViewBuilder private var footerNotes: some View {
        if !stats.unpricedModels.isEmpty {
            Label("未定价模型（成本未计入）：\(stats.unpricedModels.joined(separator: ", "))",
                  systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
        if !model.statusMessage.isEmpty {
            Label(model.statusMessage, systemImage: "info.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Actions

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button { model.refreshPricing() } label: {
                Label("刷新成本表", systemImage: "dollarsign.arrow.circlepath")
            }
            Spacer()
            Button {
                openWindow(id: "preferences")
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("偏好", systemImage: "gearshape")
            }
            Button { NSApplication.shared.terminate(nil) } label: {
                Label("退出", systemImage: "power")
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
