import Foundation

/// Tempo: "bu hızla giderse haftalık limit sıfırlanmadan önce biter mi?"
///
/// Hesap düz bir doğru varsayar: şimdiye kadarki ortalama hızla devam edersen.
///   geçen pay  = 1 − (sıfırlanmaya kalan süre / pencere uzunluğu)
///   tahmin     = yüzde / geçen pay           (hafta sonunda varılacak yüzde)
///   bitiş anı  = pencere başı + geçen süre × (100 / yüzde)
/// Pencerenin %10'u geçmeden gösterilmez; çok erken tahmin aşırı oynak olur.
struct Pace: Equatable {
    /// Pencerenin ne kadarı geçti (0–1). Çubuktaki "bugün olman gereken yer" işareti.
    let elapsedFraction: Double
    /// Bu hızla hafta sonunda varılacak yüzde.
    let projectedPercentage: Int
    /// Bu hızla limit sıfırlanmadan önce dolacaksa dolacağı an; dolmayacaksa `nil`.
    let runsOutAt: Date?

    static let weekLength: TimeInterval = 7 * 86_400
    static let minimumElapsedFraction = 0.10

    static func compute(percentage: Int, resetsAt: Date, now: Date = Date(), window: TimeInterval = weekLength) -> Pace? {
        let remaining = resetsAt.timeIntervalSince(now)
        guard remaining > 0, remaining <= window else { return nil }

        let elapsed = window - remaining
        let fraction = elapsed / window
        guard fraction >= minimumElapsedFraction else { return nil }

        guard percentage > 0 else {
            return Pace(elapsedFraction: fraction, projectedPercentage: 0, runsOutAt: nil)
        }

        let projected = Double(percentage) / fraction
        var runsOut: Date? = nil
        if percentage >= 100 {
            runsOut = now
        } else if projected > 100 {
            let windowStart = resetsAt.addingTimeInterval(-window)
            runsOut = windowStart.addingTimeInterval(elapsed * 100 / Double(percentage))
        }
        return Pace(elapsedFraction: fraction, projectedPercentage: Int(projected.rounded()), runsOutAt: runsOut)
    }
}
