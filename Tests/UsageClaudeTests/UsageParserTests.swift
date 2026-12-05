import XCTest
@testable import UsageClaude

/// Ayrıştırıcıyı claude.ai'nin gerçek cevaplarıyla sınar (kimlik bilgisi içermez).
/// claude.ai biçimi bir gün yine değişirse yeni cevabı buraya örnek olarak ekle.
final class UsageParserTests: XCTestCase {

    /// 2026-12-05, plan yükseltmesinden sonra: five_hour null, yeni "limits" listesi.
    static let december2026 = #"""
{"five_hour":null,"seven_day":{"utilization":0.0,"utilization_precise":0.0,"resets_at":"2026-12-06T08:59:59.964384+00:00","limit_dollars":null,"used_dollars":null,"remaining_dollars":null,"locked_reason":null},"seven_day_oauth_apps":null,"seven_day_opus":null,"seven_day_sonnet":null,"seven_day_cowork":null,"seven_day_omelette":null,"tangelo":null,"iguana_necktie":null,"omelette_promotional":null,"nimbus_quill":null,"cinder_cove":null,"copper_kite":null,"brass_thimble":null,"harbor_lantern":null,"maple_sundial":null,"wattle_ember":null,"promo_credits":null,"amber_ladder":null,"granite_teacup":null,"amber_cistern":null,"amber_cistern_offer":null,"juniper_tide":null,"cedar_ember":null,"starry_waterfall":null,"amber_gauge":null,"pace":null,"indicator":null,"message_limit":null,"usage_scopes":null,"extra_usage":{"is_enabled":false,"monthly_limit":9000,"used_credits":0.0,"utilization":0.0,"currency":"USD","decimal_places":2,"disabled_reason":"out_of_credits","user_disabled":false,"spend_limit_reached":false,"credits_can_pay":"no","credits_ever_enabled":true,"daily":null,"weekly":null},"limits":[{"kind":"weekly_all","group":"weekly","percent":0,"severity":"normal","resets_at":"2026-12-06T08:59:59.964384+00:00","scope":null,"is_active":true,"percent_precise":0.0},{"kind":"weekly_scoped","group":"weekly","percent":0,"severity":"normal","resets_at":"2026-12-06T08:59:59.964524+00:00","scope":{"model":{"id":null,"display_name":"Fable"},"surface":null},"is_active":false,"percent_precise":0.0}],"spend":{"used":{"amount_minor":0,"currency":"USD","exponent":2},"limit":{"amount_minor":9000,"currency":"USD","exponent":2},"percent":0,"severity":"normal","enabled":false,"disabled_reason":"out_of_credits","cap":{"money":null,"credits":{"amount_minor":9000,"exponent":2}},"balance":null,"auto_reload":null,"disclaimer":"Usage credits cover you when you hit your plan limits. [Learn more](https://support.claude.com/articles/12429409)","can_purchase_credits":true,"can_toggle":true},"member_dashboard_available":false,"usage_credits_settings_path":"/settings/usage","seven_day_breakdown":null,"weekly_scoped_shares":[{"limit_index":1,"used_percent_of_weekly":0,"allowance_percent_of_weekly":50}]}
"""#

    /// 2026-03-24: eski biçim, sabit alanlar (five_hour, seven_day, seven_day_sonnet).
    static let march2026 = #"""
{"five_hour":{"utilization":93.0,"resets_at":"2026-03-24T19:00:00.729427+00:00"},"seven_day":{"utilization":31.0,"resets_at":"2026-03-25T12:00:00.729447+00:00"},"seven_day_oauth_apps":null,"seven_day_opus":null,"seven_day_sonnet":{"utilization":17.0,"resets_at":"2026-03-25T12:00:00.729455+00:00"},"seven_day_cowork":null,"iguana_necktie":null,"extra_usage":{"is_enabled":false,"monthly_limit":null,"used_credits":null,"utilization":null}}
"""#

    private func parse(_ text: String) throws -> UsageSnapshot {
        try UsageParser.parse(Data(text.utf8))
    }

    func testNewFormatUsesLimitsList() throws {
        let snapshot = try parse(Self.december2026)
        XCTAssertEqual(snapshot.limits.map(\.id), ["weekly_all", "weekly_scoped:Fable"])
        XCTAssertNil(snapshot.session, "five_hour null ise oturum satırı olmamalı (0 değil)")

        let weekly = try XCTUnwrap(snapshot.weeklyAll)
        XCTAssertEqual(weekly.title, "Bu hafta (tüm modeller)")
        XCTAssertEqual(weekly.percentage, 0)
        XCTAssertTrue(weekly.isActive)
        XCTAssertNotNil(weekly.resetsAt)

        let fable = try XCTUnwrap(snapshot.limit(id: "weekly_scoped:Fable"))
        XCTAssertEqual(fable.title, "Fable (haftalık)")
        XCTAssertFalse(fable.isActive)
        XCTAssertEqual(fable.note, "haftalık limitten payı: en çok %50")
    }

    func testNewFormatCredits() throws {
        let credits = try XCTUnwrap(try parse(Self.december2026).credits)
        XCTAssertFalse(credits.isEnabled)
        XCTAssertEqual(credits.usedMinor, 0)
        XCTAssertEqual(credits.limitMinor, 9000)
        XCTAssertFalse(credits.needsAttention)
    }

    func testOldFormatFallsBackToFixedFields() throws {
        let snapshot = try parse(Self.march2026)
        XCTAssertEqual(snapshot.limits.map(\.id), ["five_hour", "weekly_all", "weekly_scoped:Sonnet"])
        XCTAssertEqual(snapshot.session?.percentage, 93)
        XCTAssertEqual(snapshot.weeklyAll?.percentage, 31)
        XCTAssertEqual(snapshot.limit(id: "weekly_scoped:Sonnet")?.percentage, 17)
    }

    func testNullSonnetIsHiddenNotCopied() throws {
        let json = #"{"five_hour":null,"seven_day":{"utilization":40.0,"resets_at":"2026-12-06T09:00:00+00:00"},"seven_day_sonnet":null}"#
        let snapshot = try parse(json)
        XCTAssertEqual(snapshot.limits.map(\.id), ["weekly_all"])
    }

    func testBrokenItemDoesNotDropTheRest() throws {
        let json = #"{"limits":[{"kind":"weekly_all","group":"weekly","percent":"bozuk"},{"kind":"weekly_all","group":"weekly","percent":62,"is_active":true}]}"#
        XCTAssertEqual(try parse(json).weeklyAll?.percentage, 62)
    }

    func testUnknownKindIsShownWithGenericTitle() throws {
        let json = #"{"limits":[{"kind":"daily_magic","group":"daily","percent":12}]}"#
        let limit = try XCTUnwrap(try parse(json).limits.first)
        XCTAssertEqual(limit.id, "daily_magic")
        XCTAssertEqual(limit.group, .other)
        XCTAssertEqual(limit.percentage, 12)
    }

    func testSessionFromLegacyFieldIsAddedToNewList() throws {
        let json = #"{"five_hour":{"utilization":45.0},"limits":[{"kind":"weekly_all","group":"weekly","percent":97}]}"#
        let snapshot = try parse(json)
        XCTAssertEqual(snapshot.limits.map(\.id), ["five_hour", "weekly_all"])
    }

    func testNoLimitsAtAllGivesEmptyListNotZero() throws {
        let snapshot = try parse(#"{"something_new":{"x":1}}"#)
        XCTAssertTrue(snapshot.limits.isEmpty)
    }

    func testPercentIsClampedToRange() throws {
        let json = #"{"limits":[{"kind":"weekly_all","group":"weekly","percent":130}]}"#
        XCTAssertEqual(try parse(json).weeklyAll?.percentage, 100)
    }

    func testCreditsNeedAttentionWhenEnabledOrSpent() {
        XCTAssertTrue(CreditsInfo(isEnabled: true, usedMinor: 0, limitMinor: 9000, currency: "USD").needsAttention)
        XCTAssertTrue(CreditsInfo(isEnabled: false, usedMinor: 150, limitMinor: 9000, currency: "USD").needsAttention)
        XCTAssertFalse(CreditsInfo(isEnabled: false, usedMinor: 0, limitMinor: 9000, currency: "USD").needsAttention)
    }

    func testRoundedPercentPreferredLikeClaudeUI() throws {
        // claude.ai ekranı tamsayı alanını (yukarı yuvarlanmış) gösteriyor: 1.1 → 2.
        let json = #"{"limits":[{"kind":"weekly_scoped","group":"weekly","percent":2,"percent_precise":1.1,"scope":{"model":{"display_name":"Fable"}}}]}"#
        XCTAssertEqual(try parse(json).limit(id: "weekly_scoped:Fable")?.percentage, 2)
    }

    func testNotJSONObjectThrows() {
        XCTAssertThrowsError(try parse("[1,2,3]"))
    }
}
