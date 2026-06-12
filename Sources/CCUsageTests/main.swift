// 测试入口：注册并运行所有测试套件，最后按失败数设置退出码。
// 每个 task 在此追加一行 runXxxTests(t)。
let t = TestRunner()

runSmokeTests(t)
runModelsTests(t)
runModelNormalizerTests(t)
runPricingTests(t)
runTranscriptParserTests(t)
runAggregatorTests(t)
runPeriodCalculatorTests(t)
runFileIndexTests(t)
runUsageEngineTests(t)
runLiteLLMPricingTests(t)
runFormattingTests(t)

t.finish()
