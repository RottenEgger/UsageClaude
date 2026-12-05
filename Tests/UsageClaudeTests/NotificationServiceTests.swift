import XCTest
@testable import UsageClaude

final class NotificationServiceTests: XCTestCase {
    var defaults: UserDefaults!
    var sent: [String] = []
    var service: NotificationService!
    let reset = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        defaults = UserDefaults(suiteName: "NotificationServiceTests-\(UUID().uuidString)")
        sent = []
        service = NotificationService(defaults: defaults) { [unowned self] title, _, _ in sent.append(title) }
    }

    private func snapshot(_ pct: Int, active: Bool = true, resetsAt: Date? = nil, credits: CreditsInfo? = nil) -> UsageSnapshot {
        UsageSnapshot(limits: [UsageLimit(id: "weekly_all", title: "Bu hafta", percentage: pct, resetsAt: resetsAt ?? reset,
                                          group: .weekly, note: nil, isActive: active)],
                      credits: credits)
    }

    func testWarningSentOncePerWindow() {
        service.check(snapshot(85))
        service.check(snapshot(88))
        XCTAssertEqual(sent, ["Limit uyarısı: Bu hafta"])
    }

    func testCriticalAfterWarning() {
        service.check(snapshot(85))
        service.check(snapshot(96))
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(sent.last, "Limit kritik: Bu hafta")
    }

    func testNewWindowWarnsAgain() {
        service.check(snapshot(85))
        service.check(snapshot(85, resetsAt: reset.addingTimeInterval(7 * 86_400)))
        XCTAssertEqual(sent.count, 2)
    }

    func testSurvivesRestart() {
        service.check(snapshot(85))
        let restarted = NotificationService(defaults: defaults) { [unowned self] title, _, _ in sent.append(title) }
        restarted.check(snapshot(85))
        XCTAssertEqual(sent.count, 1, "uygulama yeniden açılınca aynı uyarı tekrar ötmemeli")
    }

    func testIsActiveFalseStillWarns() {
        // is_active "kapalı" demek değil; bildirim yine gelmeli.
        service.check(snapshot(85, active: false))
        XCTAssertEqual(sent.count, 1)
    }

    func testDisabledAlertsAreSilent() {
        defaults.set(false, forKey: SettingsKeys.alertsEnabled)
        service.check(snapshot(99))
        XCTAssertTrue(sent.isEmpty)
    }

    func testCreditsAlert() {
        service.check(snapshot(10, credits: CreditsInfo(isEnabled: true, usedMinor: 0, limitMinor: 9000, currency: "USD")))
        XCTAssertEqual(sent, ["Ek kullanım kredisi"])
    }
}
