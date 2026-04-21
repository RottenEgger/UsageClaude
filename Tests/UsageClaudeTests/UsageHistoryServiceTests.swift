import XCTest
@testable import UsageClaude

final class UsageHistoryServiceTests: XCTestCase {
    var service: UsageHistoryService!
    var tempDir: URL!

    override func setUp() {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        service = UsageHistoryService(directoryPath: tempDir.path)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
    }

    func testRecordAndLoad() {
        let snapshot = DailyUsageSnapshot(date: "2026-03-24", currentSession: 42, allModels: 25, sonnetOnly: 14)
        service.record(snapshot)
        let history = service.loadHistory()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.allModels, 25)
    }

    func testDuplicateDateOverwrites() {
        service.record(DailyUsageSnapshot(date: "2026-03-24", currentSession: 10, allModels: 20, sonnetOnly: 5))
        service.record(DailyUsageSnapshot(date: "2026-03-24", currentSession: 50, allModels: 60, sonnetOnly: 30))
        let history = service.loadHistory()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.allModels, 60)
    }

    func testTrimOldEntries() {
        for i in 1...40 {
            service.record(DailyUsageSnapshot(date: "2026-01-\(String(format: "%02d", min(i, 31)))", currentSession: i, allModels: i, sonnetOnly: i))
        }
        let history = service.loadHistory()
        XCTAssertLessThanOrEqual(history.count, 30)
    }
}
