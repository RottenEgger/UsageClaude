import XCTest
@testable import UsageClaude

final class NotificationServiceTests: XCTestCase {
    var defaults: UserDefaults!
    var sent: [String] = []
    var service: NotificationService!
    let reset = Date(timeIntervalSince1970: 1_800_000_000)
    let day: TimeInterval = 86_400
    /// Tempo hesabının dışında kalan sabit an: eşik testleri tempo uyarısına karışmasın.
    var outsideWindow: Date { reset.addingTimeInterval(-30 * day) }
    /// Haftanın yarısı geçmiş an (sıfırlanmaya 3,5 gün var).
    var midweek: Date { reset.addingTimeInterval(-3.5 * day) }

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
        service.check(snapshot(85), now: outsideWindow)
        service.check(snapshot(88), now: outsideWindow)
        XCTAssertEqual(sent, ["Limit uyarısı: Bu hafta"])
    }

    func testCriticalAfterWarning() {
        service.check(snapshot(85), now: outsideWindow)
        service.check(snapshot(96), now: outsideWindow)
        XCTAssertEqual(sent.count, 2)
        XCTAssertEqual(sent.last, "Limit kritik: Bu hafta")
    }

    func testNewWindowWarnsAgain() {
        service.check(snapshot(85), now: outsideWindow)
        service.check(snapshot(85, resetsAt: reset.addingTimeInterval(7 * 86_400)), now: outsideWindow)
        XCTAssertEqual(sent.count, 2)
    }

    func testSurvivesRestart() {
        service.check(snapshot(85), now: outsideWindow)
        let restarted = NotificationService(defaults: defaults) { [unowned self] title, _, _ in sent.append(title) }
        restarted.check(snapshot(85), now: outsideWindow)
        XCTAssertEqual(sent.count, 1, "uygulama yeniden açılınca aynı uyarı tekrar ötmemeli")
    }

    func testIsActiveFalseStillWarns() {
        // is_active "kapalı" demek değil; bildirim yine gelmeli.
        service.check(snapshot(85, active: false), now: outsideWindow)
        XCTAssertEqual(sent.count, 1)
    }

    func testDisabledAlertsAreSilent() {
        defaults.set(false, forKey: SettingsKeys.alertsEnabled)
        service.check(snapshot(99), now: outsideWindow)
        XCTAssertTrue(sent.isEmpty)
    }

    func testCreditsAlert() {
        service.check(snapshot(10, credits: CreditsInfo(isEnabled: true, usedMinor: 0, limitMinor: 9000, currency: "USD")), now: outsideWindow)
        XCTAssertEqual(sent, ["Ek kullanım kredisi"])
    }

    // MARK: - Tempo uyarısı

    func testPaceAlertWhenRunningOutEarly() {
        // Yarı hafta, %60 → %100'e 5,83. günde varılır; sıfırlanmadan ~1,2 gün önce.
        service.check(snapshot(60), now: midweek)
        XCTAssertEqual(sent, ["Tempo uyarısı: Bu hafta"])
    }

    func testPaceAlertOncePerWindow() {
        service.check(snapshot(60), now: midweek)
        service.check(snapshot(62), now: midweek.addingTimeInterval(3600))
        XCTAssertEqual(sent.count, 1)
    }

    func testNoPaceAlertWhenOnTrack() {
        service.check(snapshot(45), now: midweek)  // hafta sonunda %90
        XCTAssertTrue(sent.isEmpty)
    }

    func testNoPaceAlertTooEarlyInWeek() {
        // Haftanın yalnız %20'si geçti; %30 çok hızlı ama erken tahmin oynak.
        service.check(snapshot(30), now: reset.addingTimeInterval(-7 * day * 0.8))
        XCTAssertTrue(sent.isEmpty)
    }

    func testNoPaceAlertWhenRunOutIsJustBeforeReset() {
        // Yarı hafta, %52 → sıfırlanmadan yalnız ~6,5 saat önce dolar: uyarmaya değmez.
        service.check(snapshot(52), now: midweek)
        XCTAssertTrue(sent.isEmpty)
    }

    func testThresholdAlertReplacesPaceAlert() {
        // Eşik zaten aşıldıysa eşik uyarısı yeter; tempo uyarısı ayrıca ötmez.
        service.check(snapshot(85), now: midweek)
        XCTAssertEqual(sent, ["Limit uyarısı: Bu hafta"])
    }

    func testPaceAlertCanBeTurnedOff() {
        defaults.set(false, forKey: SettingsKeys.paceAlertEnabled)
        service.check(snapshot(60), now: midweek)
        XCTAssertTrue(sent.isEmpty)
    }

    func testResetJitterDoesNotRepeatAlert() {
        // claude.ai sıfırlanma anını küçük farklarla gönderebiliyor; aynı hafta sayılmalı.
        service.check(snapshot(85, resetsAt: reset.addingTimeInterval(-0.4)), now: outsideWindow)
        service.check(snapshot(86, resetsAt: reset.addingTimeInterval(0.3)), now: outsideWindow)
        XCTAssertEqual(sent.count, 1)
    }

    func testPaceMessageText() throws {
        let limit = UsageLimit(id: "weekly_all", title: "Bu hafta", percentage: 60, resetsAt: reset,
                               group: .weekly, note: nil, isActive: false)
        let message = try XCTUnwrap(NotificationService.paceMessage(for: limit, now: midweek))
        XCTAssertTrue(message.hasPrefix("Bu hızla "), message)
        XCTAssertTrue(message.contains("Şu an %60"), message)
    }

    // MARK: - Tempo uyarısı: yeniden kurulma (histerezis) ve günde en çok bir

    /// Haftanın başından `days` gün sonrası.
    private func dayOfWeek(_ days: Double) -> Date { reset.addingTimeInterval((days - 7) * day) }

    func testContinuousDangerAlertsOnlyOnce() {
        // Hep hızlı gidiyor, güvenli bölgeye hiç dönmüyor: tek uyarı, bir gün geçse bile.
        service.check(snapshot(60), now: dayOfWeek(3.5))
        service.check(snapshot(75), now: dayOfWeek(4.5))
        XCTAssertEqual(sent.count, 1)
    }

    func testRearmsAfterReturningOnTrack() {
        service.check(snapshot(40), now: dayOfWeek(2))    // bu hızla 5. günde biter → uyarı
        service.check(snapshot(40), now: dayOfWeek(3.5))  // yavaşladı: hafta sonunda %80 → yeniden kurulur
        service.check(snapshot(70), now: dayOfWeek(4.5))  // yine hızlandı → ikinci uyarı
        XCTAssertEqual(sent, ["Tempo uyarısı: Bu hafta", "Tempo uyarısı: Bu hafta"])
    }

    func testRearmedAlertWaitsADay() {
        service.check(snapshot(40), now: dayOfWeek(2))    // uyarı
        service.check(snapshot(40), now: dayOfWeek(2.9))  // güvenli bölge → yeniden kurulur
        service.check(snapshot(55), now: dayOfWeek(2.95)) // tehlike ama 24 saat dolmadı → sessiz
        XCTAssertEqual(sent.count, 1)
        service.check(snapshot(58), now: dayOfWeek(3.1))  // 24 saat doldu → öter
        XCTAssertEqual(sent.count, 2)
    }

    func testBorderlineZoneNeitherAlertsNorRearms() {
        // Sıfırlanmadan az önce dolacak bölge: uyarı sınırının altında ama "güvenli" de değil.
        service.check(snapshot(40), now: dayOfWeek(2))    // uyarı
        service.check(snapshot(52), now: dayOfWeek(3.5))  // ~6,5 saat önce dolar: arada → kurulmaz
        service.check(snapshot(70), now: dayOfWeek(4.5))  // tehlike, ama kurulmadığı için sessiz
        XCTAssertEqual(sent.count, 1)
    }

    func testRearmSurvivesRestart() {
        service.check(snapshot(40), now: dayOfWeek(2))
        let restarted = NotificationService(defaults: defaults) { [unowned self] title, _, _ in sent.append(title) }
        restarted.check(snapshot(45), now: dayOfWeek(2.5))  // hâlâ tehlikede, yeniden açıldı → sessiz
        XCTAssertEqual(sent.count, 1)
    }
}
