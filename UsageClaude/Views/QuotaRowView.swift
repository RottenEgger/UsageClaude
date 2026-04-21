import SwiftUI

struct QuotaRowView: View {
    let type: QuotaType
    let info: QuotaInfo
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 6) {
                    Text(type.displayName)
                        .font(.system(size: 13, weight: .semibold))
                    Text(type.label)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.quaternary)
                        .clipShape(Capsule())
                    if isSelected {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(AppConstants.Colors.claudeBlue)
                    }
                }
                Spacer()
                Text("\(info.usedPercentage)%")
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .foregroundStyle(AppConstants.Colors.forPercentage(info.usedPercentage))
            }
            ProgressView(value: Double(info.usedPercentage), total: 100)
                .tint(AppConstants.Colors.claudeBlue)
            Text(info.resetsAt)
                .font(.system(size: 11))
                .foregroundStyle(AppConstants.Colors.amber)
        }
        .padding(.vertical, 4)
    }
}
