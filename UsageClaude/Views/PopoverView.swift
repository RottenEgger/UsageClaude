import SwiftUI

struct PopoverView: View {
    @Bindable var viewModel: UsageViewModel
    var openSettings: () -> Void = {}

    @State private var chartQuota: QuotaType = .currentSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            Divider().padding(.vertical, 8)
            if let limits = viewModel.rateLimits {
                quotaSection(limits: limits)
            } else {
                noDataView
            }
            Divider().padding(.vertical, 8)
            chartSection
            if viewModel.showCostPanel {
                Divider().padding(.vertical, 8)
                CostPanelView(
                    rateLimits: viewModel.rateLimits,
                    tokenSummary: viewModel.tokenSummary,
                    monthlyPrice: viewModel.monthlyPrice
                )
                .onAppear { viewModel.loadCostData() }
            }
            Divider().padding(.vertical, 8)
            footerSection
        }
        .padding(16)
        .frame(width: 420)
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude Max Plan")
                    .font(.system(size: 14, weight: .bold))
                if let date = viewModel.lastUpdated {
                    Text("Updated \(date, style: .relative) ago")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if !viewModel.isConnected {
                Button(action: { viewModel.refresh() }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            Circle()
                .fill(viewModel.isConnected ? .green : .red)
                .frame(width: 8, height: 8)
        }
    }

    private func quotaSection(limits: RateLimitsData) -> some View {
        VStack(spacing: 12) {
            ForEach(QuotaType.allCases, id: \.self) { type in
                QuotaRowView(
                    type: type,
                    info: limits.quota(for: type),
                    isSelected: viewModel.selectedQuota == type
                )
            }
        }
    }

    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("", selection: $chartQuota) {
                ForEach(QuotaType.allCases, id: \.self) { type in
                    Text(type.shortName).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            UsageChartView(
                history: viewModel.usageHistory,
                sessionHistory: viewModel.sessionHistory,
                selectedQuota: chartQuota
            )
        }
    }

    private var noDataView: some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("No data available")
                .font(.system(size: 13, weight: .medium))
            Text("Make sure Claude Desktop is running")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            if let err = viewModel.lastError {
                Text(err)
                    .font(.system(size: 10))
                    .foregroundStyle(.red.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private var footerSection: some View {
        HStack(spacing: 12) {
            Button(action: openSettings) {
                Label("Settings", systemImage: "gear")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            Button(action: { viewModel.showCostPanel.toggle() }) {
                Label("Calculate", systemImage: "dollarsign.circle")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            Spacer()
            Button(action: {
                NSWorkspace.shared.open(URL(string: "https://claude.ai")!)
            }) {
                Label("Claude.ai", systemImage: "arrow.up.right")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            Button(action: { NSApplication.shared.terminate(nil) }) {
                Label("Quit", systemImage: "power")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
    }
}
