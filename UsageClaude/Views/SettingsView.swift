import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @Bindable var viewModel: UsageViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKeys.monthlyPrice) private var monthlyPrice: Double = AppConstants.defaultMonthlyPrice
    @AppStorage(SettingsKeys.alertsEnabled) private var alertsEnabled: Bool = true
    @AppStorage(SettingsKeys.warningThreshold) private var warningThreshold: Int = AppConstants.warningThreshold
    @AppStorage(SettingsKeys.criticalThreshold) private var criticalThreshold: Int = AppConstants.criticalThreshold
    @AppStorage(SettingsKeys.refreshInterval) private var refreshInterval: Double = AppConstants.defaultRefreshInterval
    @State private var launchAtLogin: Bool = false
    @State private var priceText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Title bar
            HStack {
                Text("Settings")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(.bottom, 20)

            // MENU BAR section
            sectionHeader("MENU BAR")
            card {
                settingsRow(label: "Display quota") {
                    Picker("", selection: $viewModel.selectedQuota) {
                        ForEach(QuotaType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 140)
                    .onChange(of: viewModel.selectedQuota) { _, newValue in
                        viewModel.setSelectedQuota(newValue)
                    }
                }
            }
            .padding(.bottom, 16)

            // SUBSCRIPTION section
            sectionHeader("SUBSCRIPTION")
            card {
                settingsRow(label: "Monthly price") {
                    HStack(spacing: 4) {
                        Text("$")
                            .foregroundStyle(.secondary)
                            .font(.system(size: 13))
                        TextField("20", text: $priceText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: priceText) { _, v in
                                if let d = Double(v) { monthlyPrice = d }
                            }
                    }
                }
            }
            .padding(.bottom, 16)

            // ALERTS section
            sectionHeader("ALERTS")
            card {
                settingsRow(label: "Notifications") {
                    Toggle("", isOn: $alertsEnabled).labelsHidden()
                }
                if alertsEnabled {
                    Divider().padding(.horizontal, 12)
                    settingsRow(label: "Warning at") {
                        HStack(spacing: 8) {
                            Text("\(warningThreshold)%")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.orange)
                                .frame(width: 36, alignment: .trailing)
                            Stepper("", value: $warningThreshold, in: 50...95, step: 5)
                                .labelsHidden()
                        }
                    }
                    Divider().padding(.horizontal, 12)
                    settingsRow(label: "Critical at") {
                        HStack(spacing: 8) {
                            Text("\(criticalThreshold)%")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.red)
                                .frame(width: 36, alignment: .trailing)
                            Stepper("", value: $criticalThreshold, in: 60...100, step: 5)
                                .labelsHidden()
                        }
                    }
                }
            }
            .padding(.bottom, 16)

            // GENERAL section
            sectionHeader("GENERAL")
            card {
                settingsRow(label: "Refresh interval") {
                    Picker("", selection: $refreshInterval) {
                        Text("1 min").tag(60.0)
                        Text("5 min").tag(300.0)
                        Text("10 min").tag(600.0)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 80)
                }
                Divider().padding(.horizontal, 12)
                settingsRow(label: "Launch at login") {
                    Toggle("", isOn: $launchAtLogin)
                        .labelsHidden()
                        .onChange(of: launchAtLogin) { _, newValue in
                            setLaunchAtLogin(newValue)
                        }
                }
            }
        }
        .padding(20)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            priceText = String(format: "%.0f", monthlyPrice)
        }
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 6)
            .padding(.leading, 4)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(NSColor.quaternarySystemFill))
        )
    }

    private func settingsRow<Control: View>(label: String, @ViewBuilder control: () -> Control) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
            Spacer()
            control()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            print("Launch at login error: \(error)")
        }
    }
}
