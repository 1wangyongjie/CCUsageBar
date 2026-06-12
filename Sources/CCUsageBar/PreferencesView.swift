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
