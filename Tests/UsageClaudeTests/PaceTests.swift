import XCTest
@testable import UsageClaude

final class PaceTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let day: TimeInterval = 86_400

    func testTooEarlyInWeekGivesNothing() {
        // Haftanın yalnız %5'i geçti.
        let resets = now.addingTimeInterval(7 * day * 0.95)
        XCTAssertNil(Pace.compute(percentage: 20, resetsAt: resets, now: now))
    }

    func testOnTrackDoesNotRunOut() throws {
        // Haftanın yarısı geçti, %40 kullanıldı → hafta sonunda %80.
        let pace = try XCTUnwrap(Pace.compute(percentage: 40, resetsAt: now.addingTimeInterval(3.5 * day), now: now))
        XCTAssertEqual(pace.elapsedFraction, 0.5, accuracy: 0.0001)
        XCTAssertEqual(pace.projectedPercentage, 80)
        XCTAssertNil(pace.runsOutAt)
    }

    func testFastPaceRunsOutBeforeReset() throws {
        // Haftanın yarısı geçti (3,5 gün), %70 kullanıldı → %100'e 5 günde varılır,
        // yani şimdiden 1,5 gün sonra; sıfırlanma 3,5 gün sonra.
        let pace = try XCTUnwrap(Pace.compute(percentage: 70, resetsAt: now.addingTimeInterval(3.5 * day), now: now))
        XCTAssertEqual(pace.projectedPercentage, 140)
        let runsOut = try XCTUnwrap(pace.runsOutAt)
        XCTAssertEqual(runsOut.timeIntervalSince(now), 1.5 * day, accuracy: 1)
    }

    func testZeroUsageShowsMarkerOnly() throws {
        let pace = try XCTUnwrap(Pace.compute(percentage: 0, resetsAt: now.addingTimeInterval(2 * day), now: now))
        XCTAssertEqual(pace.projectedPercentage, 0)
        XCTAssertNil(pace.runsOutAt)
    }

    func testFullLimitRunsOutNow() throws {
        let pace = try XCTUnwrap(Pace.compute(percentage: 100, resetsAt: now.addingTimeInterval(day), now: now))
        XCTAssertEqual(pace.runsOutAt, now)
    }

    func testResetInPastOrTooFarGivesNothing() {
        XCTAssertNil(Pace.compute(percentage: 50, resetsAt: now.addingTimeInterval(-60), now: now))
        XCTAssertNil(Pace.compute(percentage: 50, resetsAt: now.addingTimeInterval(8 * day), now: now))
    }
}
