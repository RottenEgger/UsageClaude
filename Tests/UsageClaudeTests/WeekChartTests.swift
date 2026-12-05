import XCTest
@testable import UsageClaude

final class WeekChartTests: XCTestCase {
    let day: TimeInterval = 86_400
    let resets = Date(timeIntervalSince1970: 1_800_000_000)
    var start: Date { resets.addingTimeInterval(-7 * day) }

    func testIdealAndDeltaAtMidweek() throws {
        // Haftanın yarısı geçti → ideal %50; %38 kullanıldı → idealin 12 puan altında.
        let now = start.addingTimeInterval(3.5 * day)
        let chart = try XCTUnwrap(WeekChart.make(samples: [], current: 38, resetsAt: resets, now: now))
        XCTAssertEqual(chart.idealNow, 50, accuracy: 0.001)
        XCTAssertEqual(chart.delta, -12)
    }

    func testPointsStartAtZeroAndEndAtNow() throws {
        let now = start.addingTimeInterval(2 * day)
        let samples = [
            WeeklySample(date: start.addingTimeInterval(1 * day), percentage: 20, resetsAt: resets),
            WeeklySample(date: start.addingTimeInterval(0.5 * day), percentage: 10, resetsAt: resets),
        ]
        let chart = try XCTUnwrap(WeekChart.make(samples: samples, current: 31, resetsAt: resets, now: now))
        XCTAssertEqual(chart.points.map(\.percentage), [0, 10, 20, 31])
        XCTAssertEqual(chart.points.first?.date, start)
        XCTAssertEqual(chart.points.last?.date, now)
    }

    func testPreviousWeekSamplesAreIgnored() throws {
        // Geçen haftanın %97'si bu haftanın çizgisine girmemeli (hafta sıfırlandı).
        let now = start.addingTimeInterval(1 * day)
        let lastWeek = WeeklySample(date: start.addingTimeInterval(-1 * day), percentage: 97,
                                    resetsAt: resets.addingTimeInterval(-7 * day))
        let chart = try XCTUnwrap(WeekChart.make(samples: [lastWeek], current: 3, resetsAt: resets, now: now))
        XCTAssertEqual(chart.points.map(\.percentage), [0, 3])
    }

    func testResetTimeJitterCountsAsSameWeek() throws {
        // claude.ai sıfırlanma anını mikro saniye farkla gönderebiliyor.
        let now = start.addingTimeInterval(2 * day)
        let sample = WeeklySample(date: start.addingTimeInterval(1 * day), percentage: 15,
                                  resetsAt: resets.addingTimeInterval(0.0002))
        let chart = try XCTUnwrap(WeekChart.make(samples: [sample], current: 20, resetsAt: resets, now: now))
        XCTAssertEqual(chart.points.map(\.percentage), [0, 15, 20])
    }

    func testOutsideWindowGivesNothing() {
        XCTAssertNil(WeekChart.make(samples: [], current: 10, resetsAt: resets, now: resets.addingTimeInterval(60)))
        XCTAssertNil(WeekChart.make(samples: [], current: 10, resetsAt: resets, now: start.addingTimeInterval(-60)))
    }
}

final class WeeklySampleStoreTests: XCTestCase {
    var path: String!
    let resets = Date(timeIntervalSince1970: 1_800_000_000)
    let t0 = Date(timeIntervalSince1970: 1_799_700_000)

    override func setUp() {
        path = NSTemporaryDirectory() + "samples-\(UUID().uuidString).json"
    }

    override func tearDown() {
        try? FileManager.default.removeItem(atPath: path)
    }

    func testSameValueWithinAnHourIsSkipped() {
        let store = WeeklySampleStore(filePath: path)
        store.record(percentage: 10, resetsAt: resets, now: t0)
        store.record(percentage: 10, resetsAt: resets, now: t0.addingTimeInterval(120))
        XCTAssertEqual(store.load().count, 1)
    }

    func testChangedValueOrHourlyIsRecorded() {
        let store = WeeklySampleStore(filePath: path)
        store.record(percentage: 10, resetsAt: resets, now: t0)
        store.record(percentage: 11, resetsAt: resets, now: t0.addingTimeInterval(120))
        store.record(percentage: 11, resetsAt: resets, now: t0.addingTimeInterval(120 + 3600))
        XCTAssertEqual(store.load().map(\.percentage), [10, 11, 11])
    }

    func testNewWeekIsRecordedEvenWithSameValue() {
        let store = WeeklySampleStore(filePath: path)
        store.record(percentage: 0, resetsAt: resets, now: t0)
        store.record(percentage: 0, resetsAt: resets.addingTimeInterval(7 * 86_400), now: t0.addingTimeInterval(60))
        XCTAssertEqual(store.load().count, 2)
    }

    func testOldSamplesArePruned() {
        let store = WeeklySampleStore(filePath: path)
        store.record(percentage: 5, resetsAt: resets, now: t0)
        store.record(percentage: 6, resetsAt: resets, now: t0.addingTimeInterval(15 * 86_400))
        XCTAssertEqual(store.load().map(\.percentage), [6])
    }
}
