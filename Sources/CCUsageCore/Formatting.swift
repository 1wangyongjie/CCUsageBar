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
