import XCTest
@testable import UsageClaude

final class UsageHistoryServiceTests: XCTestCase {
    var service: UsageHistoryService!
    var tempDir: URL!

    override func setUp() {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        service = UsageHistoryService(filePath: tempDir.appendingPathComponent("weekly.json").path)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testRecordAndLoad() {
        service.record(percentage: 25, on: "2026-12-05")
        XCTAssertEqual(service.loadHistory(), [WeeklyHistoryEntry(date: "2026-12-05", percentage: 25)])
    }

    func testSameDayKeepsPeak() {
        service.record(percentage: 60, on: "2026-12-05")
        service.record(percentage: 10, on: "2026-12-05")  // hafta sıfırlandı
        XCTAssertEqual(service.loadHistory().first?.percentage, 60)
    }

    func testTrimOldEntries() {
        for i in 1...40 {
            service.record(percentage: i, on: String(format: "2026-%02d-%02d", (i - 1) / 28 + 1, (i - 1) % 28 + 1))
        }
        XCTAssertEqual(service.loadHistory().count, AppConstants.maxHistoryDays)
        XCTAssertEqual(service.last7Days().count, 7)
    }

    func testImportLegacyHistoryKeepsMax() throws {
        let legacy = tempDir.appendingPathComponent("usage_history.json")
        let json = #"[{"date":"2026-12-04","current_session":10,"all_models":80,"sonnet_only":5},{"date":"2026-12-05","current_session":0,"all_models":0,"sonnet_only":0}]"#
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: legacy)
        service.record(percentage: 97, on: "2026-12-05")

        service.importLegacyHistory(from: legacy.path)
        service.importLegacyHistory(from: legacy.path)  // ikinci kez çalışması zararsız

        XCTAssertEqual(service.loadHistory(), [
            WeeklyHistoryEntry(date: "2026-12-04", percentage: 80),
            WeeklyHistoryEntry(date: "2026-12-05", percentage: 97),
        ])
    }

    func testImportMissingLegacyFileDoesNothing() {
        service.importLegacyHistory(from: tempDir.appendingPathComponent("yok.json").path)
        XCTAssertTrue(service.loadHistory().isEmpty)
    }
}
