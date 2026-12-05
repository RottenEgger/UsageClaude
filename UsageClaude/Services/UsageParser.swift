import Foundation

/// claude.ai'nin `/usage` cevabını `UsageSnapshot`'a çevirir.
///
/// Bu adres resmî değil; alanlar habersiz değişebiliyor (2026-12'de `five_hour` ve
/// `seven_day_sonnet` kayboldu, yerine `limits` listesi geldi). Bu yüzden çözme hoşgörülü:
/// her alan isteğe bağlı, bozuk bir öğe yalnız kendisini düşürür, tanınmayan bir limit
/// türü atılmaz, genel bir başlıkla gösterilir. Ayrıntı: docs/karar-kaydi.md.
enum UsageParser {
    enum ParseError: Error { case notJSONObject }

    static func parse(_ data: Data) throws -> UsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ParseError.notJSONObject
        }

        var limits = parseLimitsList(root)
        if limits.isEmpty {
            limits = parseLegacyFields(root)
        } else if !limits.contains(where: { $0.group == .session }),
                  let session = legacyBucket(root["five_hour"], id: "five_hour", title: "5 saatlik oturum", group: .session) {
            // Yeni listede oturum limiti yoksa ama eski alan doluysa onu da göster.
            limits.append(session)
        }

        limits.sort { ($0.group, $0.id == UsageLimit.weeklyAllID ? 0 : 1, $0.title) < ($1.group, $1.id == UsageLimit.weeklyAllID ? 0 : 1, $1.title) }
        return UsageSnapshot(limits: limits, credits: parseCredits(root))
    }

    // MARK: - Yeni biçim: `limits` listesi

    private static func parseLimitsList(_ root: [String: Any]) -> [UsageLimit] {
        guard let items = root["limits"] as? [Any] else { return [] }

        // weekly_scoped_shares: hangi limitin haftalığın en çok yüzde kaçını kullanabileceği.
        // limit_index yalnız bu cevap içinde geçerli; diske yazılmaz.
        var allowanceByIndex: [Int: Int] = [:]
        for case let share as [String: Any] in (root["weekly_scoped_shares"] as? [Any]) ?? [] {
            if let index = intValue(share["limit_index"]), let allowance = intValue(share["allowance_percent_of_weekly"]) {
                allowanceByIndex[index] = allowance
            }
        }

        var result: [UsageLimit] = []
        for (index, item) in items.enumerated() {
            guard let dict = item as? [String: Any],
                  let percent = percentValue(dict["percent"]) ?? percentValue(dict["percent_precise"]) else { continue }

            let kind = dict["kind"] as? String ?? "limit"
            let groupName = dict["group"] as? String
            let scopeName = (dict["scope"] as? [String: Any])
                .flatMap { ($0["model"] as? [String: Any])?["display_name"] as? String ?? ($0["surface"] as? [String: Any])?["display_name"] as? String }

            let group: UsageLimit.Group = switch groupName {
            case "weekly": .weekly
            case "session", "five_hour": .session
            default: kind.contains("session") || kind.contains("five_hour") ? .session : .other
            }

            let id = scopeName.map { "\(kind):\($0)" } ?? kind
            let note = allowanceByIndex[index].map { "haftalık limitten payı: en çok %\($0)" }

            result.append(UsageLimit(
                id: id,
                title: title(kind: kind, group: group, scopeName: scopeName),
                percentage: percent,
                resetsAt: date(dict["resets_at"]),
                group: group,
                note: note,
                isActive: dict["is_active"] as? Bool ?? true
            ))
        }
        return result
    }

    private static func title(kind: String, group: UsageLimit.Group, scopeName: String?) -> String {
        if kind == UsageLimit.weeklyAllID { return "Bu hafta (tüm modeller)" }
        let period = switch group {
        case .weekly: "haftalık"
        case .session: "oturum"
        case .other: "limit"
        }
        if let scopeName { return "\(scopeName) (\(period))" }
        if group == .session { return "5 saatlik oturum" }
        return "\(kind) (\(period))"
    }

    // MARK: - Eski biçim: sabit alanlar

    private static func parseLegacyFields(_ root: [String: Any]) -> [UsageLimit] {
        [
            legacyBucket(root["five_hour"], id: "five_hour", title: "5 saatlik oturum", group: .session),
            legacyBucket(root["seven_day"], id: UsageLimit.weeklyAllID, title: "Bu hafta (tüm modeller)", group: .weekly),
            legacyBucket(root["seven_day_sonnet"], id: "weekly_scoped:Sonnet", title: "Sonnet (haftalık)", group: .weekly),
            legacyBucket(root["seven_day_opus"], id: "weekly_scoped:Opus", title: "Opus (haftalık)", group: .weekly),
        ].compactMap { $0 }
    }

    /// `{utilization: 93.0, resets_at: "…"}` biçimindeki eski alan. null ise satır yok.
    private static func legacyBucket(_ value: Any?, id: String, title: String, group: UsageLimit.Group) -> UsageLimit? {
        guard let dict = value as? [String: Any],
              let percent = percentValue(dict["utilization"]) ?? percentValue(dict["utilization_precise"]) else { return nil }
        return UsageLimit(id: id, title: title, percentage: percent, resetsAt: date(dict["resets_at"]),
                          group: group, note: nil, isActive: true)
    }

    // MARK: - Kredi

    private static func parseCredits(_ root: [String: Any]) -> CreditsInfo? {
        if let spend = root["spend"] as? [String: Any] {
            let used = (spend["used"] as? [String: Any]).flatMap { intValue($0["amount_minor"]) } ?? 0
            let limit = (spend["limit"] as? [String: Any]).flatMap { intValue($0["amount_minor"]) }
            let currency = (spend["used"] as? [String: Any])?["currency"] as? String ?? "USD"
            return CreditsInfo(isEnabled: spend["enabled"] as? Bool ?? false, usedMinor: used, limitMinor: limit, currency: currency)
        }
        if let extra = root["extra_usage"] as? [String: Any] {
            // Eski alan: monthly_limit kuruş cinsinden (9000 = $90), used_credits dolar cinsinden.
            let used = (extra["used_credits"] as? Double).map { Int(($0 * 100).rounded()) } ?? 0
            return CreditsInfo(isEnabled: extra["is_enabled"] as? Bool ?? false, usedMinor: used,
                               limitMinor: intValue(extra["monthly_limit"]), currency: extra["currency"] as? String ?? "USD")
        }
        return nil
    }

    // MARK: - Yardımcılar

    /// Yüzdeyi 0–100 tamsayıya çevirir. claude.ai yüzdeleri 0–100 ölçeğinde gönderiyor
    /// (doğrulandı 2026-12-05: seven_day.utilization 1.0 ↔ limits.percent 1). Tamsayı alanı
    /// (`percent`, `utilization`) claude.ai'nin kendi ekranında gösterdiği yukarı yuvarlanmış
    /// değer; ince alan (`*_precise`) yalnız o yoksa kullanılır.
    private static func percentValue(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber else { return nil }
        return min(max(Int(number.doubleValue.rounded()), 0), 100)
    }

    private static func intValue(_ value: Any?) -> Int? {
        (value as? NSNumber)?.intValue
    }

    private static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}
