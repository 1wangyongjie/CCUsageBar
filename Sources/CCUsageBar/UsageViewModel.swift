import Foundation
import CCUsageCore
import Combine

@MainActor
final class UsageViewModel: ObservableObject {
    @Published var periods: [Period: PeriodStats] = [:]
    @Published var titleText: String = "…"
    @Published var statusMessage: String = ""

    private let scanQueue = DispatchQueue(label: "com.huayang.ccusagebar.scan")
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh()
            }
        }
    }

    /// 后台串行扫描，结果回主线程。无共享可变状态。
    func refresh() {
        let calendar = Preferences.shared.calendar
        scanQueue.async {
            let engine = AppPaths.makeEngine()
            let agg = engine.scan(calendar: calendar)
            let pricing = PricingStore.shared.table()
            let calc = PeriodCalculator(calendar: calendar, pricing: pricing)
            let result = calc.compute(agg, now: Date())
            Task { @MainActor [weak self] in
                self?.periods = result
                self?.updateTitle()
            }
        }
    }

    func updateTitle() {
        let today = periods[.today] ?? PeriodStats()
        switch Preferences.shared.titleMode {
        case .cost:
            titleText = Formatting.cost(today.cost)
        case .tokens:
            titleText = Formatting.tokens(today.totals.grandTotal)
        }
    }

    /// 联网刷新成本表（只读、不上报）。
    func refreshPricing() {
        let urlString = Preferences.shared.refreshURL
        guard !urlString.isEmpty, let url = URL(string: urlString) else {
            statusMessage = "未配置刷新 URL，仅用内置表"
            return
        }
        statusMessage = "正在刷新成本表…"
        Task {
            do {
                let (data, resp) = try await URLSession.shared.data(from: url)
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                    await MainActor.run { self.statusMessage = "刷新失败：HTTP 错误，保留旧值" }
                    return
                }
                let prices = LiteLLMPricing.parse(data: data)
                guard !prices.isEmpty else {
                    await MainActor.run { self.statusMessage = "刷新失败：未解析到匹配模型，保留旧值" }
                    return
                }
                try PricingStore.shared.saveOverride(prices)
                let stamp = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .short)
                await MainActor.run {
                    self.statusMessage = "已刷新（来源 LiteLLM，\(stamp)）"
                    self.refresh()
                }
            } catch {
                await MainActor.run { self.statusMessage = "刷新失败：\(error.localizedDescription)，保留旧值" }
            }
        }
    }
}
