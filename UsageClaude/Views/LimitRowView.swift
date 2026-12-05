import SwiftUI

/// Paneldeki tek bir limit satırı: başlık, yüzde, çubuk, sıfırlanma zamanı.
struct LimitRowView: View {
    let limit: UsageLimit

    /// Tempo yalnız genel haftalık limitte: Fable gibi kapsamlı limitlerin payı haftalığa bağlı,
    /// orada düz doğru tahmini yanıltıcı olur.
    private var pace: Pace? {
        guard limit.id == UsageLimit.weeklyAllID, let resetsAt = limit.resetsAt else { return nil }
        return Pace.compute(percentage: limit.percentage, resetsAt: resetsAt)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("%\(limit.percentage)")
                    .font(.system(size: 20, weight: .bold).monospacedDigit())
                    .foregroundStyle(AppConstants.Colors.forPercentage(limit.percentage))
            }
            UsageBar(percentage: limit.percentage, marker: pace?.elapsedFraction)
            if let pace {
                paceText(pace)
                    .font(.system(size: 11))
            }
            HStack {
                if let resetsAt = limit.resetsAt {
                    Text("Sıfırlanma: \(Self.resetText(resetsAt))")
                        .foregroundStyle(AppConstants.Colors.amber)
                }
                Spacer()
                if let note = limit.note {
                    Text(note)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.system(size: 11))
        }
    }

    @ViewBuilder
    private func paceText(_ pace: Pace) -> some View {
        if let runsOut = pace.runsOutAt {
            Text("Bu hızla biter: \(Self.dayTime(runsOut))")
                .foregroundStyle(AppConstants.Colors.red)
        } else {
            Text("Bu hızla hafta sonunda: %\(pace.projectedPercentage)")
                .foregroundStyle(.secondary)
        }
    }

    /// "Perşembe 16:00"; bugünse "bugün 16:00".
    static func dayTime(_ date: Date, now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: date)
        if Calendar.current.isDate(date, inSameDayAs: now) { return "bugün \(time)" }
        formatter.dateFormat = "EEEE"
        return "\(formatter.string(from: date)) \(time)"
    }

    /// "Pazar 12:00 (16 sa 10 dk sonra)" ya da 24 saatten azsa "18:30 (2 sa 5 dk sonra)".
    static func resetText(_ date: Date, now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        let remaining = max(0, Int(date.timeIntervalSince(now)))
        let days = remaining / 86_400
        let hours = (remaining % 86_400) / 3_600
        let minutes = (remaining % 3_600) / 60

        formatter.dateFormat = remaining < 86_400 ? "HH:mm" : "EEEE HH:mm"
        let left = days > 0 ? "\(days) gün \(hours) sa" : "\(hours) sa \(minutes) dk"
        return "\(formatter.string(from: date)) (\(left) sonra)"
    }
}

/// İlerleme çubuğu. `marker`: haftanın geçen payı; dolu kısım işaretin önündeyse
/// ortalamanın üstünde harcıyorsun demektir.
private struct UsageBar: View {
    let percentage: Int
    let marker: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(AppConstants.Colors.forPercentage(percentage))
                    .frame(width: geo.size.width * CGFloat(min(percentage, 100)) / 100)
                if let marker {
                    Rectangle()
                        .fill(.primary)
                        .frame(width: 2, height: geo.size.height + 4)
                        .offset(x: geo.size.width * CGFloat(min(max(marker, 0), 1)) - 1)
                        .help("Haftanın geçen kısmı: ortalama hızla bugün burada olurdun")
                }
            }
        }
        .frame(height: 6)
        .padding(.vertical, 2)
    }
}
