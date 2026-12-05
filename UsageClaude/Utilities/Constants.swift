import SwiftUI

enum AppConstants {
    static let rateLimitsPath = "\(NSHomeDirectory())/.claude/usage-tracker/rate_limits.json"
    static let claudeProjectsPath = "\(NSHomeDirectory())/.claude/projects"
    static let historyDirectoryPath = "\(NSHomeDirectory())/Library/Application Support/UsageClaude"
    static let historyFilePath = "\(historyDirectoryPath)/usage_history.json"
    static let sessionHistoryPath = "\(historyDirectoryPath)/sessions.json"
    static let defaultRefreshInterval: TimeInterval = 300
    static let warningThreshold: Int = 80
    static let criticalThreshold: Int = 95
    /// Renk eşikleri (bildirim eşiklerinden ayrı): bu yüzdeden itibaren sarı / kırmızı.
    static let warningColorThreshold: Int = 50
    static let criticalColorThreshold: Int = 80
    /// Bu kadar süredir veri alınamadıysa menü çubuğu sayı yerine "–" gösterir.
    static let staleDataInterval: TimeInterval = 30 * 60
    static let maxHistoryDays: Int = 30
    static let defaultMonthlyPrice: Double = 100.0

    enum Colors {
        static let claudeBlue = Color(red: 0.42, green: 0.54, blue: 0.93)
        static let green = Color(red: 0.29, green: 0.87, blue: 0.50)
        static let yellow = Color(red: 0.98, green: 0.80, blue: 0.08)
        static let red = Color(red: 0.97, green: 0.44, blue: 0.44)
        static let amber = Color(red: 0.83, green: 0.65, blue: 0.45)
        static let secondaryText = Color(red: 0.53, green: 0.53, blue: 0.53)

        static func forPercentage(_ pct: Int) -> Color {
            if pct >= criticalColorThreshold { return red }
            if pct >= warningColorThreshold { return yellow }
            return green
        }
    }
}

enum SettingsKeys {
    static let selectedQuota = "selectedQuota"
    static let monthlyPrice = "monthlyPrice"
    static let alertsEnabled = "alertsEnabled"
    static let warningThreshold = "warningThreshold"
    static let criticalThreshold = "criticalThreshold"
    static let refreshInterval = "refreshInterval"
    static let launchAtLogin = "launchAtLogin"
}
