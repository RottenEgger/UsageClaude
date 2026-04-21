import Foundation

final class RateLimitFileService {
    private var fileWatcher: FileWatcher?
    private let filePath: String

    var onUpdate: ((RateLimitsData) -> Void)?

    init(filePath: String = AppConstants.rateLimitsPath) {
        self.filePath = filePath
    }

    func start() {
        if let data = readFile() {
            onUpdate?(data)
        }
        fileWatcher = FileWatcher(path: filePath) { [weak self] in
            if let data = self?.readFile() {
                self?.onUpdate?(data)
            }
        }
        fileWatcher?.start()
    }

    func stop() {
        fileWatcher?.stop()
        fileWatcher = nil
    }

    func readFile() -> RateLimitsData? {
        guard let data = FileManager.default.contents(atPath: filePath) else {
            return nil
        }
        return try? Self.parse(data: data)
    }

    static func parse(data: Data) throws -> RateLimitsData {
        let decoder = JSONDecoder()
        if let result = try? decoder.decode(RateLimitsData.self, from: data) {
            return result
        }
        let legacy = try decoder.decode(LegacyRateLimitsData.self, from: data)
        return legacy.toRateLimitsData()
    }
}

private struct LegacyQuotaInfo: Codable {
    let usedPercentage: Int
    let resetsAt: String
    enum CodingKeys: String, CodingKey {
        case usedPercentage = "used_percentage"
        case resetsAt = "resets_at"
    }
    func toQuotaInfo() -> QuotaInfo {
        QuotaInfo(usedPercentage: usedPercentage, resetsAt: resetsAt, resetsAtEpoch: 0)
    }
}

private struct LegacyRateLimitsData: Codable {
    let currentSession: LegacyQuotaInfo
    let allModels: LegacyQuotaInfo
    enum CodingKeys: String, CodingKey {
        case currentSession = "current_session"
        case allModels = "all_models"
    }
    func toRateLimitsData() -> RateLimitsData {
        RateLimitsData(
            currentSession: currentSession.toQuotaInfo(),
            allModels: allModels.toQuotaInfo(),
            sonnetOnly: allModels.toQuotaInfo(),
            updatedAt: nil
        )
    }
}
