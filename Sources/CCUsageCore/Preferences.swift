import Foundation

public final class Preferences {
    public static let shared = Preferences()
    private let d: UserDefaults
    public init(defaults: UserDefaults = .standard) { self.d = defaults }

    public enum TitleMode: String { case cost, tokens }

    public var weekStartsMonday: Bool {
        get { d.object(forKey: "weekStartsMonday") as? Bool ?? true }
        set { d.set(newValue, forKey: "weekStartsMonday") }
    }
    public var titleMode: TitleMode {
        get { TitleMode(rawValue: d.string(forKey: "titleMode") ?? "cost") ?? .cost }
        set { d.set(newValue.rawValue, forKey: "titleMode") }
    }
    public var refreshURL: String {
        get { d.string(forKey: "refreshURL") ?? LiteLLMPricing.defaultURL }
        set { d.set(newValue, forKey: "refreshURL") }
    }
    public var calendar: Calendar {
        var c = Calendar.current
        c.firstWeekday = weekStartsMonday ? 2 : 1
        return c
    }
}
