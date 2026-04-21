import Foundation

struct TokenEntry {
    let model: String
    let inputTokens: Int
    let outputTokens: Int
    let cacheCreationTokens: Int
    let cacheReadTokens: Int
    let timestamp: Date
}

final class TokenUsageService {
    private let projectsPath: String

    init(projectsPath: String = AppConstants.claudeProjectsPath) {
        self.projectsPath = projectsPath
    }

    func calculateUsageSummary(since: Date? = nil) -> TokenUsageSummary {
        let cutoff = since ?? Calendar.current.date(byAdding: .day, value: -30, to: Date())!
        let entries = scanAllProjects(since: cutoff)
        return Self.aggregate(entries)
    }

    private func scanAllProjects(since cutoff: Date) -> [TokenEntry] {
        var entries: [TokenEntry] = []
        let fm = FileManager.default
        guard let projectDirs = try? fm.contentsOfDirectory(atPath: projectsPath) else { return entries }
        for dir in projectDirs {
            let projectPath = "\(projectsPath)/\(dir)"
            guard let files = try? fm.contentsOfDirectory(atPath: projectPath) else { continue }
            for file in files where file.hasSuffix(".jsonl") {
                let filePath = "\(projectPath)/\(file)"
                entries.append(contentsOf: parseJSONLFile(at: filePath, since: cutoff))
            }
        }
        return entries
    }

    private func parseJSONLFile(at path: String, since cutoff: Date) -> [TokenEntry] {
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return content.split(separator: "\n").compactMap { line in
            guard let entry = Self.parseLine(String(line)) else { return nil }
            return entry.timestamp >= cutoff ? entry : nil
        }
    }

    static func parseLine(_ line: String) -> TokenEntry? {
        guard let data = line.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["type"] as? String == "assistant",
              let message = json["message"] as? [String: Any],
              let model = message["model"] as? String,
              let usage = message["usage"] as? [String: Any] else {
            return nil
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = (json["timestamp"] as? String).flatMap { formatter.date(from: $0) } ?? Date()
        return TokenEntry(
            model: model,
            inputTokens: usage["input_tokens"] as? Int ?? 0,
            outputTokens: usage["output_tokens"] as? Int ?? 0,
            cacheCreationTokens: usage["cache_creation_input_tokens"] as? Int ?? 0,
            cacheReadTokens: usage["cache_read_input_tokens"] as? Int ?? 0,
            timestamp: timestamp
        )
    }

    static func aggregate(_ entries: [TokenEntry]) -> TokenUsageSummary {
        var summary = TokenUsageSummary()
        for entry in entries {
            let isOpus = entry.model.contains("opus")
            if isOpus {
                summary.opusInputTokens += entry.inputTokens
                summary.opusOutputTokens += entry.outputTokens
                summary.opusCacheReadTokens += entry.cacheReadTokens
                summary.opusCacheCreationTokens += entry.cacheCreationTokens
            } else {
                summary.sonnetInputTokens += entry.inputTokens
                summary.sonnetOutputTokens += entry.outputTokens
                summary.sonnetCacheReadTokens += entry.cacheReadTokens
                summary.sonnetCacheCreationTokens += entry.cacheCreationTokens
            }
        }
        return summary
    }
}
