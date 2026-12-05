import SwiftUI
import Charts

/// "Bu hafta + ideal çizgi": genel haftalık kullanımın bu haftaki seyri ve haftayı tam
/// bitirecek eşit hız (kesik çizgi). Çizgi kesik çizginin altındaysa rahatsın.
struct UsageChartView: View {
    let chart: WeekChart?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Bu hafta")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let chart {
                    deltaText(chart.delta)
                        .font(.system(size: 11))
                }
            }
            if let chart {
                chartView(chart)
                    .frame(height: 110)
                Text("Kesik çizgi: haftaya eşit yayılmış kullanım")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            } else {
                Text("Henüz veri yok")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
    }

    private func chartView(_ chart: WeekChart) -> some View {
        let color = AppConstants.Colors.forPercentage(chart.current)
        return Chart {
            // İdeal: pencere başında %0, sonunda %100.
            ForEach([(chart.windowStart, 0), (chart.windowEnd, 100)], id: \.0) { point in
                LineMark(x: .value("Zaman", point.0), y: .value("Kullanım", point.1),
                         series: .value("Seri", "İdeal"))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            // Bu hafta: dolgu + çizgi.
            ForEach(chart.points, id: \.date) { point in
                AreaMark(x: .value("Zaman", point.date),
                         yStart: .value("Taban", 0),
                         yEnd: .value("Kullanım", point.percentage))
                    .foregroundStyle(color.opacity(0.15))
                LineMark(x: .value("Zaman", point.date), y: .value("Kullanım", point.percentage),
                         series: .value("Seri", "Bu hafta"))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            PointMark(x: .value("Zaman", chart.now), y: .value("Kullanım", chart.current))
                .foregroundStyle(color)
                .symbolSize(30)
        }
        .chartXScale(domain: chart.windowStart...chart.windowEnd)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { value in
                AxisGridLine()
                AxisValueLabel(centered: true) {
                    if let date = value.as(Date.self) {
                        Text(date.formatted(Self.weekday))
                            .font(.system(size: 9))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 50, 100]) { value in
                AxisGridLine()
                AxisValueLabel {
                    Text("%\(value.as(Int.self) ?? 0)")
                        .font(.system(size: 9))
                }
            }
        }
    }

    /// "Pzt", "Sal"… Sistem dili ne olursa olsun Türkçe. Düz metne çevrilerek gösterilir;
    /// `Text(date, format:)` dili ekranın diline geri çeviriyor.
    private static let weekday = Date.FormatStyle().weekday(.abbreviated).locale(Locale(identifier: "tr_TR"))

    /// "ideal çizginin 12 puan altında" — ±2 puan "ideal çizgide" sayılır.
    @ViewBuilder
    private func deltaText(_ delta: Int) -> some View {
        if abs(delta) <= 2 {
            Text("ideal çizgide")
                .foregroundStyle(.secondary)
        } else if delta < 0 {
            Text("ideal çizginin \(-delta) puan altında")
                .foregroundStyle(.secondary)
        } else {
            Text("ideal çizginin \(delta) puan üstünde")
                .foregroundStyle(delta >= 15 ? AppConstants.Colors.red : AppConstants.Colors.amber)
        }
    }
}
