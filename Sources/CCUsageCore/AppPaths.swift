import Foundation

public enum AppPaths {
    public static var supportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("CCUsageBar", isDirectory: true)
    }
    public static var indexURL: URL { supportDir.appendingPathComponent("index.json") }
    public static var pricingOverrideURL: URL { supportDir.appendingPathComponent("pricing-override.json") }
    public static var projectsDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects", isDirectory: true)
    }
    public static func makeEngine() -> UsageEngine {
        UsageEngine(projectsDir: projectsDir, indexURL: indexURL)
    }
}
