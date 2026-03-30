import SwiftUI
import Charts

struct UsageChartView: View {
    let history: [DailyUsageSnapshot]
    let sessionHistory: [SessionRecord]
    let selectedQuota: QuotaType

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if selectedQuota == .currentSession {
                sessionChart
            } else {
                dailyChart
            }
        }
    }

    // MARK: - Session chart (Current Session)

    private var sessionChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Son \(sessionHistory.count) Session — Zirve Kullanım")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            if sessionHistory.isEmpty {
                noDataLabel
            } else {
                Chart(sessionHistory) { session in
                    BarMark(
                        x: .value("Session", sessionLabel(session)),
                        y: .value("Peak", session.peakUsage)
                    )
                    .foregroundStyle(AppConstants.Colors.forPercentage(session.peakUsage))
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
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.system(size: 8))
                    }
                }
                .frame(height: 120)
                .clipped()
            }
        }
    }

    // MARK: - Daily chart (All Models / Sonnet)

    private var dailyChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Son 7 Gün — \(selectedQuota.displayName)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
            if history.isEmpty {
                noDataLabel
            } else {
                Chart(history, id: \.date) { snapshot in
                    BarMark(
                        x: .value("Date", shortDate(snapshot.date)),
                        y: .value("Usage", dailyValue(for: snapshot))
                    )
                    .foregroundStyle(AppConstants.Colors.forPercentage(dailyValue(for: snapshot)))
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
                .clipped()
            }
        }
    }

    // MARK: - Helpers

    private var noDataLabel: some View {
        Text("Henüz veri yok")
            .font(.system(size: 11))
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, minHeight: 100)
    }

    private func dailyValue(for snapshot: DailyUsageSnapshot) -> Int {
        switch selectedQuota {
        case .currentSession: return snapshot.currentSession
        case .allModels:      return snapshot.allModels
        case .sonnetOnly:     return snapshot.sonnetOnly
        }
    }

    /// Session için kısa etiket: bugün "14:30", diğer günler "23 Mar"
    private func sessionLabel(_ session: SessionRecord) -> String {
        let cal = Calendar.current
        let now = Date()
        let date = session.startedAt

        let hhmm: String = {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            return f.string(from: date)
        }()

        if cal.isDateInToday(date) {
            return hhmm
        } else if cal.isDateInYesterday(date) {
            return "Dün\n\(hhmm)"
        } else {
            let f = DateFormatter()
            f.dateFormat = "d MMM"
            f.locale = Locale(identifier: "tr_TR")
            return f.string(from: date)
        }
    }

    private func shortDate(_ dateStr: String) -> String {
        let parts = dateStr.split(separator: "-")
        guard parts.count == 3 else { return dateStr }
        let months = ["", "Oca", "Şub", "Mar", "Nis", "May", "Haz",
                      "Tem", "Ağu", "Eyl", "Eki", "Kas", "Ara"]
        let month = Int(parts[1]) ?? 0
        let day = parts[2]
        return "\(day) \(months[min(month, 12)])"
    }
}
