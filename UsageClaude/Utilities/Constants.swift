import SwiftUI

enum AppConstants {
    static let historyDirectoryPath = "\(NSHomeDirectory())/Library/Application Support/UsageClaude"
    /// Haftalık geçmiş (günün en yüksek genel haftalık yüzdesi).
    static let weeklyHistoryPath = "\(historyDirectoryPath)/weekly_history.json"
    /// Bu haftanın zaman damgalı ölçümleri ("bu hafta + ideal çizgi" grafiği).
    static let weeklySamplesPath = "\(historyDirectoryPath)/weekly_samples.json"
    /// Eski geçmiş dosyası: açılışta bir kez yeni dosyaya katılır.
    static let legacyHistoryPath = "\(historyDirectoryPath)/usage_history.json"
    /// claude.ai'nin son ham cevabı (teşhis için).
    static let lastResponsePath = "\(historyDirectoryPath)/last_response.json"

    static let defaultRefreshInterval: TimeInterval = 120
    static let refreshIntervals: [TimeInterval] = [60, 120, 300, 600]
    /// Panel açılınca, son veri bundan eskiyse hemen yenilenir.
    static let refreshOnOpenAfter: TimeInterval = 30
    /// Bildirim eşikleri (ayarlardan değiştirilebilir).
    static let warningThreshold: Int = 80
    static let criticalThreshold: Int = 95
    /// Tempo uyarısı: haftanın en az bu kadarı geçmeden ötmez (erken tahmin oynak).
    static let paceAlertMinimumElapsed: Double = 0.25
    /// Tempo uyarısı: limit sıfırlanmadan en az bu kadar önce dolacaksa öter.
    static let paceAlertMinimumMargin: TimeInterval = 12 * 3600
    /// Tempo uyarısı yeniden kurulsa bile iki uyarı arasında en az bu kadar geçer.
    static let paceAlertMinimumGap: TimeInterval = 24 * 3600
    /// Renk eşikleri (bildirim eşiklerinden ayrı): bu yüzdeden itibaren sarı / kırmızı.
    static let warningColorThreshold: Int = 50
    static let criticalColorThreshold: Int = 80
    /// Bu kadar süredir veri alınamadıysa menü çubuğu sayı yerine "–" gösterir.
    static let staleDataInterval: TimeInterval = 30 * 60
    static let maxHistoryDays: Int = 30

    enum Colors {
        static let claudeBlue = Color(red: 0.42, green: 0.54, blue: 0.93)
        static let green = Color(red: 0.29, green: 0.87, blue: 0.50)
        static let yellow = Color(red: 0.98, green: 0.80, blue: 0.08)
        static let red = Color(red: 0.97, green: 0.44, blue: 0.44)
        static let amber = Color(red: 0.83, green: 0.65, blue: 0.45)

        static func forPercentage(_ pct: Int) -> Color {
            if pct >= criticalColorThreshold { return red }
            if pct >= warningColorThreshold { return yellow }
            return green
        }
    }
}

enum SettingsKeys {
    /// Menü çubuğundaki sayı: "auto" ya da bir limitin kimliği (ör. "weekly_scoped:Fable").
    static let menuBarLimit = "menuBarLimit"
    static let alertsEnabled = "alertsEnabled"
    /// "Bu hızla limit sıfırlanmadan önce dolacak" uyarısı (varsayılan açık).
    static let paceAlertEnabled = "paceAlertEnabled"
    /// Tempo uyarısının son öttüğü an (anahtar: limit + hafta).
    static let paceAlertLastSent = "paceAlertLastSent"
    /// Öttükten sonra henüz yeniden kurulmamış tempo uyarıları (tempo güvenli bölgeye dönünce kurulur).
    static let paceAlertDisarmed = "paceAlertDisarmed"
    static let warningThreshold = "warningThreshold"
    static let criticalThreshold = "criticalThreshold"
    static let refreshInterval = "refreshInterval"
    static let launchAtLogin = "launchAtLogin"
    /// Hangi uyarının hangi sıfırlanma penceresinde gönderildiği (tekrar ötmesin diye).
    static let sentNotifications = "sentNotifications"
    /// Eski geçmiş dosyası yeni dosyaya katıldı mı?
    static let legacyHistoryImported = "legacyHistoryImported"
}

/// Menü çubuğunda "Otomatik" seçeneğinin kimliği.
let autoMenuBarLimit = "auto"
