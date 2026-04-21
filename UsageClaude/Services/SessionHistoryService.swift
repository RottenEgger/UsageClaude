import Foundation

/// Her 5-saatlik Current Session'ı ayrı ayrı kaydeder.
/// resetsAt değiştiğinde yeni session başladığını anlar;
/// aynı session içinde daima zirve (peak) kullanımı günceller.
final class SessionHistoryService {

    private let filePath = AppConstants.sessionHistoryPath
    private let dirPath  = AppConstants.historyDirectoryPath
    private let maxKeep  = 50   // ~10 günlük geçmiş (günde ~5 session)

    /// API'den gelen yeni veriyi kaydet.
    func record(percentage: Int, resetsAt: Date) {
        var sessions = load()
        let sid = String(Int(resetsAt.timeIntervalSince1970))

        if let idx = sessions.firstIndex(where: { $0.id == sid }) {
            // Aynı session — zirveyi güncelle
            if percentage > sessions[idx].peakUsage {
                sessions[idx].peakUsage = percentage
            }
        } else {
            // Yeni session başladı
            sessions.append(SessionRecord(
                id: sid,
                startedAt: Date(),
                peakUsage: percentage,
                resetsAt: resetsAt
            ))
        }

        if sessions.count > maxKeep {
            sessions = Array(sessions.suffix(maxKeep))
        }
        save(sessions)
    }

    /// Son `limit` session'ı döndür (en eskiden en yeniye).
    func recentSessions(limit: Int = 12) -> [SessionRecord] {
        Array(load().suffix(limit))
    }

    // MARK: - Private

    private func load() -> [SessionRecord] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        return (try? JSONDecoder().decode([SessionRecord].self, from: data)) ?? []
    }

    private func save(_ sessions: [SessionRecord]) {
        try? FileManager.default.createDirectory(atPath: dirPath, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(sessions) {
            FileManager.default.createFile(atPath: filePath, contents: data)
        }
    }
}
