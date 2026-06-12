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
