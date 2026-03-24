import SwiftUI
import Charts

struct UsageChartView: View {
    let history: [DailyUsageSnapshot]
    let selectedQuota: QuotaType

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 7 Days — \(selectedQuota.displayName)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            if history.isEmpty {
                Text("No history yet")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                Chart(history, id: \.date) { snapshot in
                    BarMark(
                        x: .value("Date", shortDate(snapshot.date)),
                        y: .value("Usage", value(for: snapshot))
                    )
                    .foregroundStyle(AppConstants.Colors.forPercentage(value(for: snapshot)))
                    .cornerRadius(3)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(values: [0, 25, 50, 75, 100]) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            Text("\(value.as(Int.self) ?? 0)%")
                                .font(.system(size: 9))
                        }
                    }
                }
                .frame(height: 120)
            }
        }
    }

    private func value(for snapshot: DailyUsageSnapshot) -> Int {
        switch selectedQuota {
        case .currentSession: return snapshot.currentSession
        case .allModels: return snapshot.allModels
        case .sonnetOnly: return snapshot.sonnetOnly
        }
    }

    private func shortDate(_ dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3 else { return dateStr }
        let months = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let month = Int(parts[1]) ?? 0
        let day = parts[2]
        return "\(day) \(months[min(month, 12)])"
    }
}
