import Foundation

/// Genel haftalık kullanımı zaman damgalı ölçümler olarak saklar ("bu hafta" çizgisi için).
///
/// Her yenilemede (2 dakikada bir) kaydetmek dosyayı şişirir; bu yüzden yalnız
/// değer değişince, hafta değişince ya da son ölçümden bu yana bir saat geçince yazılır.
/// Bir haftada en çok ~170 saatlik + ~100 değişim ölçümü olur. 14 günden eskiler silinir.
final class WeeklySampleStore {
    private let filePath: String
    static let minimumGap: TimeInterval = 3600
    static let keepFor: TimeInterval = 14 * 86_400

    init(filePath: String = AppConstants.weeklySamplesPath) {
        self.filePath = filePath
    }

    func record(percentage: Int, resetsAt: Date, now: Date = Date()) {
        var samples = load()
        if let last = samples.last,
           last.percentage == percentage,
           last.belongs(toWindowEndingAt: resetsAt),
           now.timeIntervalSince(last.date) < Self.minimumGap {
            return
        }
        samples.append(WeeklySample(date: now, percentage: percentage, resetsAt: resetsAt))
        samples.removeAll { now.timeIntervalSince($0.date) > Self.keepFor }
        save(samples)
    }

    func load() -> [WeeklySample] {
        guard let data = FileManager.default.contents(atPath: filePath) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([WeeklySample].self, from: data)) ?? []
    }

    private func save(_ samples: [WeeklySample]) {
        let directory = (filePath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(samples) {
            FileManager.default.createFile(atPath: filePath, contents: data)
        }
    }
}
