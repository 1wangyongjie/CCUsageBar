import SwiftUI
import CCUsageCore
import ServiceManagement

/// 偏好设置（独立窗口）。所有项即时生效，符合 macOS 设置惯例。
struct PreferencesView: View {
    @ObservedObject var model: UsageViewModel

    @AppStorage("titleMode") private var titleModeRaw: String = "cost"
    @AppStorage("weekStartsMonday") private var weekStartsMonday: Bool = true
    @AppStorage("refreshURL") private var refreshURL: String = LiteLLMPricing.defaultURL
    @AppStorage("panelAppearance") private var appearanceRaw: String = PanelAppearance.dark.rawValue
    @AppStorage("panelBackgroundHex") private var backgroundHex: String = ""
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    private var customBgEnabled: Binding<Bool> {
        Binding(get: { !backgroundHex.isEmpty },
                set: { on in backgroundHex = on ? (backgroundHex.isEmpty ? "#1E1E1E" : backgroundHex) : "" })
    }
    private var bgBinding: Binding<Color> {
        Binding(get: { Color(hex: backgroundHex) ?? .black },
                set: { backgroundHex = $0.toHex() ?? "" })
    }

    var body: some View {
        Form {
            Section("菜单栏") {
                Picker("标题显示", selection: $titleModeRaw) {
                    Text("今日成本").tag("cost")
                    Text("今日 token").tag("tokens")
                }
            }

            Section("外观") {
                Picker("色调", selection: $appearanceRaw) {
                    ForEach(PanelAppearance.allCases) { a in
                        Text(a.label).tag(a.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Toggle("自定义面板背景色", isOn: customBgEnabled)
                if !backgroundHex.isEmpty {
                    ColorPicker("背景色", selection: bgBinding, supportsOpacity: false)
                    HStack(spacing: 8) {
                        Button("深空灰") { backgroundHex = "#1E1E1E" }
                        Button("午夜蓝") { backgroundHex = "#0D1B2A" }
                        Button("石板黑") { backgroundHex = "#161A20" }
                    }
                    .controlSize(.small)
                }
            }

            Section("统计") {
                Toggle("周起始为周一（关闭 = 周日）", isOn: $weekStartsMonday)
            }

            Section("成本表") {
                TextField("刷新 URL（留空 = 仅用内置表）", text: $refreshURL)
                Button("恢复默认 URL") { refreshURL = LiteLLMPricing.defaultURL }
            }

            Section("启动") {
                Toggle("开机自启", isOn: $launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 540)
        .onChange(of: appearanceRaw) { _, _ in AppearanceApplier.apply() }
        .onChange(of: weekStartsMonday) { _, _ in model.refresh() }
        .onChange(of: titleModeRaw) { _, _ in model.updateTitle() }
        .onChange(of: launchAtLogin) { _, newValue in applyLaunchAtLogin(newValue) }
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
