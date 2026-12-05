import Foundation

/// Genel haftalık kullanımın günlük en yüksek değerini saklar (grafik için).
final class UsageHistoryService {
    private let filePath: String

    init(filePath: String = AppConstants.weeklyHistoryPath) {
        self.filePath = filePath
    }

    /// Eski `usage_history.json` dosyasındaki "all_models" (genel haftalık) değerlerini bu
    /// geçmişe katar. Aynı gün iki dosyada da varsa büyük olan kalır, bu yüzden tekrar
    /// çalışması zararsızdır. Eski dosya okunur, değiştirilmez.
    func importLegacyHistory(from legacyPath: String) {
        guard let data = FileManager.default.contents(atPath: legacyPath),
              let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }

        var byDate = Dictionary(loadHistory().map { ($0.date, $0.percentage) }, uniquingKeysWith: max)
        for item in items {
            guard let date = item["date"] as? String, let pct = (item["all_models"] as? NSNumber)?.intValue else { continue }
            byDate[date] = max(byDate[date] ?? 0, pct)
        }
        let merged = byDate.map { WeeklyHistoryEntry(date: $0.key, percentage: $0.value) }.sorted { $0.date < $1.date }
        save(Array(merged.suffix(AppConstants.maxHistoryDays)))
    }

    /// Bugünün kaydını günceller; gün içinde görülen en yüksek değer kalır.
    /// Hafta sıfırlanınca değer düşer; o gün için yine de tepe değeri tutarız.
    func record(percentage: Int, on date: String) {
        var history = loadHistory()
        if let idx = history.firstIndex(where: { $0.date == date }) {
            history[idx] = WeeklyHistoryEntry(date: date, percentage: max(history[idx].percentage, percentage))
        } else {
            history.append(WeeklyHistoryEntry(date: date, percentage: percentage))
        }
        save(Array(history.suffix(AppConstants.maxHistoryDays)))
    }

    func loadHistory() -> [WeeklyHistoryEntry] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        return (try? JSONDecoder().decode([WeeklyHistoryEntry].self, from: data)) ?? []
    }

    func last7Days() -> [WeeklyHistoryEntry] {
        Array(loadHistory().suffix(7))
    }

    private func save(_ history: [WeeklyHistoryEntry]) {
        let directory = (filePath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(history) {
            FileManager.default.createFile(atPath: filePath, contents: data)
        }
    }
}
