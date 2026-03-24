import Foundation

enum QuotaType: String, CaseIterable, Codable {
    case currentSession = "current_session"
    case allModels = "all_models"
    case sonnetOnly = "sonnet_only"

    var displayName: String {
        switch self {
        case .currentSession: return "Current Session"
        case .allModels: return "All Models"
        case .sonnetOnly: return "Sonnet Only"
        }
    }

    var label: String {
        switch self {
        case .currentSession: return "5-hour"
        case .allModels: return "Weekly"
        case .sonnetOnly: return "Weekly"
        }
    }
}

struct QuotaInfo: Codable, Equatable {
    let usedPercentage: Int
    let resetsAt: String
    let resetsAtEpoch: TimeInterval

    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
        case resetsAtEpoch = "resets_at_epoch"
    }

    var resetDate: Date? {
        guard resetsAtEpoch > 0 else { return nil }
        return Date(timeIntervalSince1970: resetsAtEpoch)
    }
}

struct RateLimitsData: Codable, Equatable {
    let currentSession: QuotaInfo
    let allModels: QuotaInfo
    let sonnetOnly: QuotaInfo
    let updatedAt: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case currentSession = "current_session"
        case allModels = "all_models"
        case sonnetOnly = "sonnet_only"
        case updatedAt = "updated_at"
    }

    func quota(for type: QuotaType) -> QuotaInfo {
        switch type {
        case .currentSession: return currentSession
        case .allModels: return allModels
        case .sonnetOnly: return sonnetOnly
        }
    }

    var lastUpdated: Date? {
        guard let ts = updatedAt, ts > 0 else { return nil }
        return Date(timeIntervalSince1970: ts)
    }
}

struct DailyUsageSnapshot: Codable {
    let date: String
    let currentSession: Int
    let allModels: Int
    let sonnetOnly: Int

    enum CodingKeys: String, CodingKey {
        case date
        case currentSession = "current_session"
        case allModels = "all_models"
        case sonnetOnly = "sonnet_only"
    }
}
