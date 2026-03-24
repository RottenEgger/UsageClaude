import Foundation
import UserNotifications

final class NotificationService {
    private var lastNotifiedWarning: Set<QuotaType> = []
    private var lastNotifiedCritical: Set<QuotaType> = []

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func checkThresholds(for data: RateLimitsData) {
        guard UserDefaults.standard.bool(forKey: SettingsKeys.alertsEnabled) else { return }
        let warningThreshold = UserDefaults.standard.integer(forKey: SettingsKeys.warningThreshold).nonZero ?? AppConstants.warningThreshold
        let criticalThreshold = UserDefaults.standard.integer(forKey: SettingsKeys.criticalThreshold).nonZero ?? AppConstants.criticalThreshold

        for type in QuotaType.allCases {
            let pct = data.quota(for: type).usedPercentage
            if pct >= criticalThreshold && !lastNotifiedCritical.contains(type) {
                sendNotification(title: "Usage Critical: \(type.displayName)", body: "\(pct)% used. Consider slowing down.", identifier: "critical-\(type.rawValue)")
                lastNotifiedCritical.insert(type)
            } else if pct >= warningThreshold && !lastNotifiedWarning.contains(type) {
                sendNotification(title: "Usage Warning: \(type.displayName)", body: "\(pct)% used. Approaching limit.", identifier: "warning-\(type.rawValue)")
                lastNotifiedWarning.insert(type)
            }
            if pct < warningThreshold {
                lastNotifiedWarning.remove(type)
                lastNotifiedCritical.remove(type)
            }
        }
    }

    private func sendNotification(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

private extension Int {
    var nonZero: Int? {
        self > 0 ? self : nil
    }
}
