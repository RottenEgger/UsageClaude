import XCTest
@testable import UsageClaude

final class CostCalculationTests: XCTestCase {

    func testSubscriptionValueCalculation() {
        let result = CostCalculator.subscriptionValue(
            usedPercentage: 50,
            monthlyPrice: 100.0
        )
        XCTAssertEqual(result.usedValue, 50.0, accuracy: 0.01)
        XCTAssertEqual(result.totalValue, 100.0, accuracy: 0.01)
    }

    func testAPIEquivalentCost_OpusOnly() {
        let summary = TokenUsageSummary(
            opusInputTokens: 1_000_000,
            opusOutputTokens: 100_000,
            opusCacheReadTokens: 0,
            opusCacheCreationTokens: 0,
            sonnetInputTokens: 0,
            sonnetOutputTokens: 0,
            sonnetCacheReadTokens: 0,
            sonnetCacheCreationTokens: 0
        )
        let cost = CostCalculator.apiEquivalentCost(summary: summary)
        // 1M * 15/1M + 0.1M * 75/1M = 15 + 7.5 = 22.5
        XCTAssertEqual(cost, 22.5, accuracy: 0.01)
    }

    func testAPIEquivalentCost_WithCache() {
        let summary = TokenUsageSummary(
            opusInputTokens: 0,
            opusOutputTokens: 0,
            opusCacheReadTokens: 1_000_000,
            opusCacheCreationTokens: 1_000_000,
            sonnetInputTokens: 0,
            sonnetOutputTokens: 0,
            sonnetCacheReadTokens: 0,
            sonnetCacheCreationTokens: 0
        )
        let cost = CostCalculator.apiEquivalentCost(summary: summary)
        // Cache read: 1M * 15 * 0.1 / 1M = 1.5
        // Cache creation: 1M * 15 * 1.25 / 1M = 18.75
        XCTAssertEqual(cost, 20.25, accuracy: 0.01)
    }
}
