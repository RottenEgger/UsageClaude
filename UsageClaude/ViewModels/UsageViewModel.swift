import SwiftUI
import Combine

@Observable
final class UsageViewModel {
    var rateLimits: RateLimitsData?
    var isConnected: Bool = false
    var lastUpdated: Date?
    var showCostPanel: Bool = false
    var selectedQuota: QuotaType

    private var rateLimitService: RateLimitFileService?
    private var pollingTimer: Timer?
    private let refreshInterval: TimeInterval

    init() {
        let stored = UserDefaults.standard.string(forKey: SettingsKeys.selectedQuota)
        self.selectedQuota = QuotaType(rawValue: stored ?? "") ?? .currentSession
        self.refreshInterval = UserDefaults.standard.double(forKey: SettingsKeys.refreshInterval).nonZero
            ?? AppConstants.defaultRefreshInterval
    }

    func start() {
        let service = RateLimitFileService()
        service.onUpdate = { [weak self] data in
            self?.rateLimits = data
            self?.isConnected = true
            self?.lastUpdated = Date()
        }
        service.start()
        self.rateLimitService = service

        pollingTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            if let data = self?.rateLimitService?.readFile() {
                self?.rateLimits = data
                self?.lastUpdated = Date()
            }
        }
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
}

private extension Double {
    var nonZero: Double? {
        self > 0 ? self : nil
    }
}
