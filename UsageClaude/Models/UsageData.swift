import Foundation

/// Tek bir kullanım limiti: "Bu hafta (tüm modeller)", "Fable (haftalık)", "5 saatlik oturum"…
/// claude.ai hangi limitleri gönderirse o kadar satır olur; arayüz yalnız bu listeyi çizer.
struct UsageLimit: Identifiable, Equatable {
    enum Group: Int, Comparable {
        case session = 0, weekly = 1, other = 2
        static func < (a: Group, b: Group) -> Bool { a.rawValue < b.rawValue }
    }

    /// Kalıcı kimlik (ayar ve geçmiş için): ör. "weekly_all", "weekly_scoped:Fable", "five_hour".
    let id: String
    let title: String
    /// 0–100 arası kullanılan yüzde.
    let percentage: Int
    let resetsAt: Date?
    let group: Group
    /// Ek açıklama, ör. "haftalık limitten payı: en çok %50".
    let note: String?
    /// claude.ai'nin `is_active` alanı. Anlamı kesin değil: "kapalı" demek değil, büyük ihtimalle
    /// o an seni sınırlayan limiti gösteriyor (2026-12-05'te Fable true, genel haftalık false).
    /// Bu yüzden arayüzde ve bildirimlerde kullanılmıyor.
    let isActive: Bool

    static let weeklyAllID = "weekly_all"
}

/// Plan limiti dolunca devreye giren ücretli "ek kullanım kredisi".
struct CreditsInfo: Equatable {
    let isEnabled: Bool
    /// Kuruş cinsinden (ör. 9000 = $90,00).
    let usedMinor: Int
    let limitMinor: Int?
    let currency: String

    /// Barış'ın kuralı: krediler kapalı kalmalı. Açıldıysa ya da harcandıysa dikkat.
    var needsAttention: Bool { isEnabled || usedMinor > 0 }
}

/// Bir yenilemede claude.ai'den gelen her şey.
struct UsageSnapshot: Equatable {
    let limits: [UsageLimit]
    let credits: CreditsInfo?

    func limit(id: String) -> UsageLimit? { limits.first { $0.id == id } }
    var weeklyAll: UsageLimit? { limit(id: UsageLimit.weeklyAllID) }
    var session: UsageLimit? { limits.first { $0.group == .session } }
}

/// Haftalık geçmiş grafiği için günün en yüksek değeri.
struct WeeklyHistoryEntry: Codable, Equatable {
    let date: String  // "yyyy-MM-dd"
    let percentage: Int
}
