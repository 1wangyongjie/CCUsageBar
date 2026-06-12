import Foundation
import CCUsageCore

public func runFormattingTests(_ t: TestRunner) {
    t.test("tokens") { t in
        t.expectEqual(Formatting.tokens(950), "950")
        t.expectEqual(Formatting.tokens(1_500), "2K")
        t.expectEqual(Formatting.tokens(1_300_000), "1.3M")
    }

    t.test("cost") { t in
        t.expectEqual(Formatting.cost(2.345), "$2.35")
        t.expectEqual(Formatting.cost(0), "$0.00")
    }
}
