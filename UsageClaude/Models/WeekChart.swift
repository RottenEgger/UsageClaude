import Foundation

/// Haftalık grafiğin tek bir ölçümü: o an genel haftalık kota yüzde kaç doluydu.
/// `resetsAt` hangi haftaya ait olduğunu söyler; hafta sıfırlanınca yeni haftanın
/// ölçümleri eskileriyle karışmaz.
struct WeeklySample: Codable, Equatable {
    let date: Date
    let percentage: Int
    let resetsAt: Date

    /// claude.ai sıfırlanma anını her cevapta mikro saniye farkla gönderebiliyor
    /// (ör. 09:00:00.125857 / 09:00:00.126024). Bir saatten az fark = aynı hafta.
    func belongs(toWindowEndingAt resets: Date) -> Bool {
        abs(resetsAt.timeIntervalSince(resets)) < 3600
    }
}

/// "Bu hafta + ideal çizgi" grafiğinin çizime hazır hâli. Hesap burada, çizim görünümde.
///
///   pencere      = [sıfırlanma − 7 gün, sıfırlanma]
///   ideal çizgi  = pencere başında %0'dan sonunda %100'e düz doğru (eşit hızla harcamak)
///   bu hafta     = pencere başında %0 + bu haftanın ölçümleri + şimdiki değer
///   fark         = şimdiki yüzde − idealin şu anki değeri (artı: idealin üstünde)
struct WeekChart: Equatable {
    struct Point: Equatable {
        let date: Date
        let percentage: Int
    }

    let windowStart: Date
    let windowEnd: Date
    let now: Date
    let points: [Point]
    let current: Int

    /// İdeal çizginin şu anki değeri (0–100).
    var idealNow: Double {
        let length = windowEnd.timeIntervalSince(windowStart)
        guard length > 0 else { return 0 }
        let fraction = now.timeIntervalSince(windowStart) / length
        return min(max(fraction, 0), 1) * 100
    }

    /// Kullanımın idealden kaç puan uzakta olduğu (artı: üstünde, eksi: altında).
    var delta: Int { current - Int(idealNow.rounded()) }

    static func make(samples: [WeeklySample], current: Int, resetsAt: Date, now: Date = Date(),
                     window: TimeInterval = Pace.weekLength) -> WeekChart? {
        let start = resetsAt.addingTimeInterval(-window)
        guard now > start, now <= resetsAt else { return nil }

        let thisWeek = samples
            .filter { $0.belongs(toWindowEndingAt: resetsAt) && $0.date > start && $0.date < now }
            .sorted { $0.date < $1.date }
            .map { Point(date: $0.date, percentage: $0.percentage) }

        // Hafta %0'dan başlar; bu tanım gereği doğru, ölçüm olmasa da çizgiye eklenir.
        let points = [Point(date: start, percentage: 0)] + thisWeek + [Point(date: now, percentage: current)]
        return WeekChart(windowStart: start, windowEnd: resetsAt, now: now, points: points, current: current)
    }
}
