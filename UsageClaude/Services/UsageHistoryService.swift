import Foundation

final class UsageHistoryService {
    private let directoryPath: String
    private var filePath: String { "\(directoryPath)/usage_history.json" }

    init(directoryPath: String = AppConstants.historyDirectoryPath) {
        self.directoryPath = directoryPath
    }

    func record(_ snapshot: DailyUsageSnapshot) {
        var history = loadHistory()
        if let idx = history.firstIndex(where: { $0.date == snapshot.date }) {
            history[idx] = snapshot
        } else {
            history.append(snapshot)
        }
        if history.count > AppConstants.maxHistoryDays {
            history = Array(history.suffix(AppConstants.maxHistoryDays))
        }
        save(history)
    }

    func loadHistory() -> [DailyUsageSnapshot] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        return (try? JSONDecoder().decode([DailyUsageSnapshot].self, from: data)) ?? []
    }

    func last7Days() -> [DailyUsageSnapshot] {
        Array(loadHistory().suffix(7))
    }

    private func save(_ history: [DailyUsageSnapshot]) {
        try? FileManager.default.createDirectory(atPath: directoryPath, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(history) {
            FileManager.default.createFile(atPath: filePath, contents: data)
        }
    }
}
