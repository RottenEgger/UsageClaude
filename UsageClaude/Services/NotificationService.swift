import Foundation
import UserNotifications

/// Eşik aşılınca macOS bildirimi gönderir.
/// Her uyarı her sıfırlanma penceresinde bir kez öter: anahtar = limit + eşik + `resets_at`.
/// Böylece plan değişimi ya da uygulamanın yeniden açılması sahte alarm üretmez.
final class NotificationService {
    private let defaults: UserDefaults
    private let send: (_ title: String, _ body: String, _ identifier: String) -> Void

    init(defaults: UserDefaults = .standard,
         send: ((String, String, String) -> Void)? = nil) {
        self.defaults = defaults
        self.send = send ?? NotificationService.deliver
    }

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func check(_ snapshot: UsageSnapshot) {
        // Ayar hiç değiştirilmediyse bildirimler açık sayılır.
        guard defaults.object(forKey: SettingsKeys.alertsEnabled) as? Bool ?? true else { return }
        let warning = positive(defaults.integer(forKey: SettingsKeys.warningThreshold)) ?? AppConstants.warningThreshold
        let critical = positive(defaults.integer(forKey: SettingsKeys.criticalThreshold)) ?? AppConstants.criticalThreshold

        var sent = Set(defaults.stringArray(forKey: SettingsKeys.sentNotifications) ?? [])

        for limit in snapshot.limits {
            let window = limit.resetsAt.map { String(Int($0.timeIntervalSince1970)) } ?? "?"
            if limit.percentage >= critical {
                let key = "\(limit.id)|critical|\(window)"
                if sent.insert(key).inserted {
                    send("Limit kritik: \(limit.title)", "%\(limit.percentage) kullanıldı. Yavaşlamak iyi olabilir.", key)
                }
            } else if limit.percentage >= warning {
                let key = "\(limit.id)|warning|\(window)"
                if sent.insert(key).inserted {
                    send("Limit uyarısı: \(limit.title)", "%\(limit.percentage) kullanıldı.", key)
                }
            }
        }

        if let credits = snapshot.credits, credits.needsAttention {
            let key = "credits|\(credits.isEnabled)|\(credits.usedMinor > 0)"
            if sent.insert(key).inserted {
                send("Ek kullanım kredisi", credits.isEnabled ? "Ek kullanım kredisi açık." : "Ek kullanım kredisinden harcama yapıldı.", key)
            }
        }

        // Liste sonsuza büyümesin.
        defaults.set(Array(sent.sorted().suffix(200)), forKey: SettingsKeys.sentNotifications)
    }

    private func positive(_ value: Int) -> Int? { value > 0 ? value : nil }

    private static func deliver(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }
}
