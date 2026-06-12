import CCUsageCore

func runModelNormalizerTests(_ t: TestRunner) {
    t.test("strip bracket suffix") { t in
        t.expectEqual(ModelNormalizer.normalize("claude-opus-4-8[1m]"), "claude-opus-4-8")
    }
    t.test("strip date suffix") { t in
        t.expectEqual(ModelNormalizer.normalize("claude-haiku-4-5-20251001"), "claude-haiku-4-5")
    }
    t.test("strip both") { t in
        t.expectEqual(ModelNormalizer.normalize("claude-opus-4-8-20251101[1m]"), "claude-opus-4-8")
    }
    t.test("leaves plain unchanged") { t in
        t.expectEqual(ModelNormalizer.normalize("claude-sonnet-4-6"), "claude-sonnet-4-6")
    }
}
