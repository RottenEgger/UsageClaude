import SwiftUI

struct CostPanelView: View {
    let rateLimits: RateLimitsData?
    let tokenSummary: TokenUsageSummary?
    let monthlyPrice: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cost Analysis")
                .font(.system(size: 13, weight: .bold))
            if let limits = rateLimits {
                subscriptionSection(limits: limits)
            }
            Divider()
            if let summary = tokenSummary {
                apiEquivalentSection(summary: summary)
            } else {
                Text("Calculating tokens...")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Text("Approximate calculation")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func subscriptionSection(limits: RateLimitsData) -> some View {
        let value = CostCalculator.subscriptionValue(usedPercentage: limits.allModels.usedPercentage, monthlyPrice: monthlyPrice)
        return VStack(alignment: .leading, spacing: 4) {
            Text("Subscription Value").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            HStack {
                Text("Used: $\(value.usedValue, specifier: "%.1f")").font(.system(size: 12))
                Spacer()
                Text("of $\(value.totalValue, specifier: "%.0f")/mo").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            HStack {
                Text("\(value.remainingDays) days left").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Text("~$\(value.remainingValue, specifier: "%.1f") remaining value").font(.system(size: 11)).foregroundStyle(AppConstants.Colors.amber)
            }
        }
    }

    private func apiEquivalentSection(summary: TokenUsageSummary) -> some View {
        let apiCost = CostCalculator.apiEquivalentCost(summary: summary)
        let totalTokensM = Double(summary.totalTokens) / 1_000_000
        return VStack(alignment: .leading, spacing: 4) {
            Text("API Equivalent (30 days)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            HStack {
                Text("~\(totalTokensM, specifier: "%.1f")M tokens").font(.system(size: 12))
                Spacer()
                Text("$\(apiCost, specifier: "%.2f")")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(apiCost > monthlyPrice ? AppConstants.Colors.green : AppConstants.Colors.red)
            }
            if apiCost > monthlyPrice {
                Text("Subscription saves you $\(apiCost - monthlyPrice, specifier: "%.2f")").font(.system(size: 11)).foregroundStyle(AppConstants.Colors.green)
            } else {
                Text("API would be $\(monthlyPrice - apiCost, specifier: "%.2f") cheaper").font(.system(size: 11)).foregroundStyle(AppConstants.Colors.red)
            }
        }
    }
}
