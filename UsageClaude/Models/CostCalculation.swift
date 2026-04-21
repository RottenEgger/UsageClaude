import Foundation

struct TokenUsageSummary {
    var opusInputTokens: Int = 0
    var opusOutputTokens: Int = 0
    var opusCacheReadTokens: Int = 0
    var opusCacheCreationTokens: Int = 0
    var sonnetInputTokens: Int = 0
    var sonnetOutputTokens: Int = 0
    var sonnetCacheReadTokens: Int = 0
    var sonnetCacheCreationTokens: Int = 0

    var totalTokens: Int {
        opusInputTokens + opusOutputTokens + opusCacheReadTokens + opusCacheCreationTokens +
        sonnetInputTokens + sonnetOutputTokens + sonnetCacheReadTokens + sonnetCacheCreationTokens
    }
}

struct SubscriptionValue {
    let usedValue: Double
    let totalValue: Double
    let remainingDays: Int
    let remainingValue: Double
}

enum CostCalculator {
    static let opusInputPrice: Double = 15.0
    static let opusOutputPrice: Double = 75.0
    static let sonnetInputPrice: Double = 3.0
    static let sonnetOutputPrice: Double = 15.0
    static let cacheReadDiscount: Double = 0.10
    static let cacheCreationMarkup: Double = 1.25

    static func subscriptionValue(
        usedPercentage: Int,
        monthlyPrice: Double
    ) -> SubscriptionValue {
        let pct = Double(usedPercentage) / 100.0
        let usedValue = pct * monthlyPrice
        let calendar = Calendar.current
        let now = Date()
        let range = calendar.range(of: .day, in: .month, for: now)!
        let totalDays = range.count
        let currentDay = calendar.component(.day, from: now)
        let remainingDays = totalDays - currentDay
        let dailyRate = monthlyPrice / Double(totalDays)
        let remainingValue = dailyRate * Double(remainingDays)
        return SubscriptionValue(
            usedValue: usedValue,
            totalValue: monthlyPrice,
            remainingDays: remainingDays,
            remainingValue: remainingValue
        )
    }

    static func apiEquivalentCost(summary: TokenUsageSummary) -> Double {
        let opusInput = Double(summary.opusInputTokens) * opusInputPrice / 1_000_000
        let opusOutput = Double(summary.opusOutputTokens) * opusOutputPrice / 1_000_000
        let opusCacheRead = Double(summary.opusCacheReadTokens) * opusInputPrice * cacheReadDiscount / 1_000_000
        let opusCacheCreate = Double(summary.opusCacheCreationTokens) * opusInputPrice * cacheCreationMarkup / 1_000_000
        let sonnetInput = Double(summary.sonnetInputTokens) * sonnetInputPrice / 1_000_000
        let sonnetOutput = Double(summary.sonnetOutputTokens) * sonnetOutputPrice / 1_000_000
        let sonnetCacheRead = Double(summary.sonnetCacheReadTokens) * sonnetInputPrice * cacheReadDiscount / 1_000_000
        let sonnetCacheCreate = Double(summary.sonnetCacheCreationTokens) * sonnetInputPrice * cacheCreationMarkup / 1_000_000
        return opusInput + opusOutput + opusCacheRead + opusCacheCreate +
               sonnetInput + sonnetOutput + sonnetCacheRead + sonnetCacheCreate
    }
}
