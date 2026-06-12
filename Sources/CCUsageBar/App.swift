import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 纯菜单栏：无 Dock 图标（与 Info.plist 的 LSUIElement 双保险）。
        NSApp.setActivationPolicy(.accessory)
        AppearanceApplier.apply()   // 启动即应用用户选定的明暗
    }
}

struct CCUsageBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(model: model)
        } label: {
            Image(systemName: "chart.bar.xaxis")
            Text(model.titleText)
        }
        .menuBarExtraStyle(.window)

        // 独立偏好窗口（避免在 MenuBarExtra 弹窗里用 .sheet 导致的闪退）。
        Window("偏好设置", id: "preferences") {
            PreferencesView(model: model)
        }
        .windowResizability(.contentSize)
    }
}
