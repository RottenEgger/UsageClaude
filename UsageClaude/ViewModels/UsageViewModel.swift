import SwiftUI
import Combine

@MainActor @Observable
final class UsageViewModel {
    var rateLimits: RateLimitsData?
    var isConnected: Bool = false
    var lastUpdated: Date?
    var showCostPanel: Bool = false
    var selectedQuota: QuotaType
    var usageHistory: [DailyUsageSnapshot] = []
    var sessionHistory: [SessionRecord] = []
    var tokenSummary: TokenUsageSummary?

    var lastError: String? = nil

    private var apiService: ClaudeAPIService?
    private var refreshTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private let refreshInterval: TimeInterval
    private var historyService = UsageHistoryService()
    private var sessionHistoryService = SessionHistoryService()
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
        start()
    }

    func start() {
        notificationService.requestPermission()
        apiService = ClaudeAPIService()

        // Initial fetch
        fetchFromAPI()

        // Periodic refresh — Task-based loop, immune to RunLoop mode changes
        refreshTask?.cancel()
        let interval = refreshInterval
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard let self, !Task.isCancelled else { return }
                self.fetchFromAPI()
            }
        }

        usageHistory = historyService.last7Days()
        sessionHistory = sessionHistoryService.recentSessions()
    }

    func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        retryTask?.cancel()
        retryTask = nil
    }

    func refresh() {
        fetchFromAPI()
    }

    private func fetchFromAPI() {
        guard let api = apiService else {
            isConnected = false
            return
        }

        let service = api
        Task {
            do {
                let data = try await service.fetchUsage()
                self.rateLimits = data
                self.isConnected = true
                self.lastUpdated = Date()

                let snapshot = DailyUsageSnapshot(
                    date: Self.todayString(),
                    currentSession: data.currentSession.usedPercentage,
                    allModels: data.allModels.usedPercentage,
                    sonnetOnly: data.sonnetOnly.usedPercentage
                )
                self.historyService.record(snapshot)
                self.usageHistory = self.historyService.last7Days()

                // Session geçmişi — her fetch'te current session kaydedilir
                if let resetsAt = data.currentSession.resetDate {
                    self.sessionHistoryService.record(
                        percentage: data.currentSession.usedPercentage,
                        resetsAt: resetsAt
                    )
                    self.sessionHistory = self.sessionHistoryService.recentSessions()
                }

                self.lastError = nil
                self.notificationService.checkThresholds(for: data)
            } catch {
                self.isConnected = false
                self.lastError = error.localizedDescription

                // 401/403 → oturum süresi dolmuş; cache temizlenmiş durumda, taze instance oluştur
                if case ClaudeAPIService.APIError.httpError(let code) = error,
                   code == 401 || code == 403 {
                    self.apiService = ClaudeAPIService()
                }

                let noData = self.rateLimits == nil
                let noRetry = self.retryTask == nil || self.retryTask!.isCancelled
                if noData && noRetry {
                    self.startRetryLoop()
                }
            }
        }
    }

    /// Açılışta bağlantı kurulamazsa giderek artan aralıklarla yeniden dener.
    /// İlk başarılı bağlantıda durur. Tek seferlik — çığ etkisi önlenir.
    private func startRetryLoop() {
        retryTask = Task { [weak self] in
            for delay in [10.0, 20.0, 30.0, 60.0, 120.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard let self, !self.isConnected else { return }
                self.fetchFromAPI()
            }
            self?.retryTask = nil
        }
    }

    /// Menü çubuğundaki veri hâlâ güvenilir mi? Hiç veri yoksa ya da uzun süredir
    /// güncellenemediyse eski sayıyı taze gibi göstermeyiz.
    private var hasFreshData: Bool {
        guard rateLimits != nil, let updated = lastUpdated else { return false }
        return Date().timeIntervalSince(updated) < AppConstants.staleDataInterval
    }

    /// Menü çubuğundaki sayı (seçili kota). Veri yoksa `nil` → "–".
    var menuBarPercentage: Int? {
        guard hasFreshData else { return nil }
        return rateLimits?.quota(for: selectedQuota).usedPercentage
    }

    /// Menü çubuğundaki kutu: her zaman genel haftalık kota.
    var menuBarWeeklyPercentage: Int? {
        guard hasFreshData else { return nil }
        return rateLimits?.allModels.usedPercentage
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
