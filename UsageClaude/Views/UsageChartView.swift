import SwiftUI
import Charts

/// Son 7 günün genel haftalık kullanımı (her günün en yüksek değeri).
struct UsageChartView: View {
    let history: [WeeklyHistoryEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Son 7 gün — haftalık kullanım")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            if history.isEmpty {
                Text("Henüz veri yok")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                Chart(history, id: \.date) { entry in
                    BarMark(
                        x: .value("Gün", Self.shortDate(entry.date)),
                        y: .value("Kullanım", entry.percentage)
                    )
                    .foregroundStyle(AppConstants.Colors.forPercentage(entry.percentage))
                    .cornerRadius(3)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 50, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            Text("%\(value.as(Int.self) ?? 0)")
                                .font(.system(size: 9))
                        }
                    }
                }
                .frame(height: 100)
            }
        }
    }

    /// "2026-12-05" → "5 Ara"
    static func shortDate(_ text: String) -> String {
        let parts = text.split(separator: "-")
        guard parts.count == 3, let month = Int(parts[1]), (1...12).contains(month), let day = Int(parts[2]) else { return text }
        let months = ["Oca", "Şub", "Mar", "Nis", "May", "Haz", "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"]
        return "\(day) \(months[month - 1])"
    }
}
