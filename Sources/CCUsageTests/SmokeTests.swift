import CCUsageCore

func runSmokeTests(_ t: TestRunner) {
    t.test("smoke: version") { t in
        t.expectEqual(CCUsageCore.version, "1.0")
    }
}
