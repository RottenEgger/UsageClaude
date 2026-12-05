import Foundation
import UserNotifications

/// Eşik aşılınca ya da tempo limiti erken bitirecekse macOS bildirimi gönderir.
/// Eşik uyarıları her sıfırlanma penceresinde bir kez öter: anahtar = limit + tür + `resets_at` (saate yuvarlanmış).
/// Tempo uyarısı tempo güvenli bölgeye dönünce yeniden kurulur, en çok günde bir öter.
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

    func check(_ snapshot: UsageSnapshot, now: Date = Date()) {
        // Ayar hiç değiştirilmediyse bildirimler açık sayılır.
        guard defaults.object(forKey: SettingsKeys.alertsEnabled) as? Bool ?? true else { return }
        let warning = positive(defaults.integer(forKey: SettingsKeys.warningThreshold)) ?? AppConstants.warningThreshold
        let critical = positive(defaults.integer(forKey: SettingsKeys.criticalThreshold)) ?? AppConstants.criticalThreshold

        var sent = Set(defaults.stringArray(forKey: SettingsKeys.sentNotifications) ?? [])
        var paceLastSent = defaults.dictionary(forKey: SettingsKeys.paceAlertLastSent) as? [String: Double] ?? [:]
        var paceDisarmed = Set(defaults.stringArray(forKey: SettingsKeys.paceAlertDisarmed) ?? [])

        for limit in snapshot.limits {
            let window = limit.resetsAt.map(Self.windowKey) ?? "?"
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
            } else if paceAlertEnabled {
                // Eşik henüz aşılmadı; tempo uyarısı. Histerezis: öttükten sonra susar, tempo güvenli
                // bölgeye (bu hızla hafta sonunda %100'ün altı) dönünce yeniden kurulur. Kurulsa bile
                // en çok günde bir öter. Hafta değişince her şey baştan (anahtarda hafta var).
                let key = "\(limit.id)|pace|\(window)"
                if let message = Self.paceMessage(for: limit, now: now) {
                    let tooSoon = paceLastSent[key].map { now.timeIntervalSince1970 - $0 < AppConstants.paceAlertMinimumGap } ?? false
                    if !paceDisarmed.contains(key) && !tooSoon {
                        send("Tempo uyarısı: \(limit.title)", message, key)
                        paceLastSent[key] = now.timeIntervalSince1970
                        paceDisarmed.insert(key)
                    }
                } else if Self.isOnTrack(limit, now: now) {
                    paceDisarmed.remove(key)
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
        paceLastSent = paceLastSent.filter { now.timeIntervalSince1970 - $0.value < 14 * 86_400 }
        defaults.set(paceLastSent, forKey: SettingsKeys.paceAlertLastSent)
        defaults.set(paceDisarmed.filter { paceLastSent[$0] != nil }.sorted(), forKey: SettingsKeys.paceAlertDisarmed)
    }

    private func positive(_ value: Int) -> Int? { value > 0 ? value : nil }

    private var paceAlertEnabled: Bool {
        defaults.object(forKey: SettingsKeys.paceAlertEnabled) as? Bool ?? true
    }

    /// claude.ai sıfırlanma anını her cevapta mikro saniye farkla gönderebiliyor; saniyesi
    /// kullanılırsa aynı hafta iki farklı anahtar alıp uyarı iki kez öterdi. En yakın saate yuvarla.
    static func windowKey(_ resetsAt: Date) -> String {
        String(Int((resetsAt.timeIntervalSince1970 / 3600).rounded()))
    }

    /// Tempo uyarısının metni; uyarı gerekmiyorsa `nil`.
    /// Yalnız haftalık limitler, haftanın çeyreği geçtiyse ve limit sıfırlanmadan
    /// en az 12 saat önce dolacaksa. Gereksiz uyarı, gerçek uyarıyı da körleştirir.
    static func paceMessage(for limit: UsageLimit, now: Date) -> String? {
        guard limit.group == .weekly, let resetsAt = limit.resetsAt,
              let pace = Pace.compute(percentage: limit.percentage, resetsAt: resetsAt, now: now),
              pace.elapsedFraction >= AppConstants.paceAlertMinimumElapsed,
              let runsOut = pace.runsOutAt,
              resetsAt.timeIntervalSince(runsOut) >= AppConstants.paceAlertMinimumMargin else { return nil }
        return "Bu hızla \(dayAndTime(runsOut)) civarında dolacak. Şu an %\(limit.percentage); sıfırlanma \(dayAndTime(resetsAt))."
    }

    /// Tempo güvenli bölgede mi: bu hızla hafta sonunda %100'e varılmıyor.
    /// Uyarı sınırından (sıfırlanmadan 12+ saat önce dolmak) ayrı, daha sıkı bir koşul;
    /// arada kalan bölgede uyarı ne öter ne yeniden kurulur, sınırda gidip gelmez.
    static func isOnTrack(_ limit: UsageLimit, now: Date) -> Bool {
        guard limit.group == .weekly, let resetsAt = limit.resetsAt,
              let pace = Pace.compute(percentage: limit.percentage, resetsAt: resetsAt, now: now) else { return false }
        return pace.runsOutAt == nil
    }

    /// "Perşembe 14:00"
    static func dayAndTime(_ date: Date) -> String {
        date.formatted(Date.FormatStyle().weekday(.wide).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
            .locale(Locale(identifier: "tr_TR")))
    }

    private static func deliver(title: String, body: String, identifier: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }
}
