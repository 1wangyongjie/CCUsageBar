import SwiftUI
import AppKit

/// 面板色调偏好。
enum PanelAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 用 AppKit 全局应用明暗（`.preferredColorScheme` 在 MenuBarExtra 弹窗里不生效）。
enum AppearanceApplier {
    static func apply() {
        let raw = UserDefaults.standard.string(forKey: "panelAppearance")
            ?? PanelAppearance.dark.rawValue
        switch PanelAppearance(rawValue: raw) ?? .dark {
        case .system: NSApp.appearance = nil
        case .light:  NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:   NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

/// 仅当设置了自定义背景色时，整窗铺色（含安全区，尽量盖住系统材质）。
struct WindowBackground: ViewModifier {
    let color: Color?
    func body(content: Content) -> some View {
        if let color {
            content.background(color, ignoresSafeAreaEdges: .all)
        } else {
            content
        }
    }
}

extension Color {
    /// 从 `#RRGGBB`（或不带 #）解析。
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { return nil }
        self = Color(red: Double((v >> 16) & 0xFF) / 255.0,
                     green: Double((v >> 8) & 0xFF) / 255.0,
                     blue: Double(v & 0xFF) / 255.0)
    }

    /// 转 `#RRGGBB`（sRGB）。
    func toHex() -> String? {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let r = Int(round(c.redComponent * 255))
        let g = Int(round(c.greenComponent * 255))
        let b = Int(round(c.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
