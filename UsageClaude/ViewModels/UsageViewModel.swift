import SwiftUI
import Combine

@Observable
final class UsageViewModel {
    var rateLimits: RateLimitsData?
    var isConnected: Bool = false
    var lastUpdated: Date?
    var showCostPanel: Bool = false
    var selectedQuota: QuotaType
    var usageHistory: [DailyUsageSnapshot] = []
    var tokenSummary: TokenUsageSummary?

    private var rateLimitService: RateLimitFileService?
    private var pollingTimer: Timer?
    private let refreshInterval: TimeInterval
    private var historyService = UsageHistoryService()
    private var notificationService = NotificationService()
    private var tokenService = TokenUsageService()

    var monthlyPrice: Double {
        let stored = UserDefaults.standard.double(forKey: SettingsKeys.monthlyPrice)
        return stored > 0 ? stored : AppConstants.defaultMonthlyPrice
    }

    init() {
        let stored = UserDefaults.standard.string(forKey: SettingsKeys.selectedQuota)
        self.selectedQuota = QuotaType(rawValue: stored ?? "") ?? .currentSession
        self.refreshInterval = UserDefaults.standard.double(forKey: SettingsKeys.refreshInterval).nonZero
            ?? AppConstants.defaultRefreshInterval
    }

    func start() {
        notificationService.requestPermission()

        let service = RateLimitFileService()
        service.onUpdate = { [weak self] data in
            self?.rateLimits = data
            self?.isConnected = true
            self?.lastUpdated = Date()

            let dateStr = Self.todayString()
            let snapshot = DailyUsageSnapshot(
                date: dateStr,
                currentSession: data.currentSession.usedPercentage,
                allModels: data.allModels.usedPercentage,
                sonnetOnly: data.sonnetOnly.usedPercentage
            )
            self?.historyService.record(snapshot)
            self?.usageHistory = self?.historyService.last7Days() ?? []

            self?.notificationService.checkThresholds(for: data)
        }
        service.start()
        self.rateLimitService = service

        pollingTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            if let data = self?.rateLimitService?.readFile() {
                self?.rateLimits = data
                self?.lastUpdated = Date()
            }
        }

        usageHistory = historyService.last7Days()
    }

    func stop() {
        rateLimitService?.stop()
        pollingTimer?.invalidate()
    }

    var menuBarPercentage: Int {
        rateLimits?.quota(for: selectedQuota).usedPercentage ?? 0
    }

    var isDanger: Bool {
        menuBarPercentage >= AppConstants.warningThreshold
    }

    func setSelectedQuota(_ type: QuotaType) {
        selectedQuota = type
        UserDefaults.standard.set(type.rawValue, forKey: SettingsKeys.selectedQuota)
    }

    func loadCostData() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let summary = self?.tokenService.calculateUsageSummary()
            DispatchQueue.main.async {
                self?.tokenSummary = summary
            }
        }
    }

    static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

private extension Double {
    var nonZero: Double? {
        self > 0 ? self : nil
    }
}
