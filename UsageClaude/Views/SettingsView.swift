import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @Bindable var viewModel: UsageViewModel
    @AppStorage(SettingsKeys.monthlyPrice) private var monthlyPrice: Double = AppConstants.defaultMonthlyPrice
    @AppStorage(SettingsKeys.alertsEnabled) private var alertsEnabled: Bool = true
    @AppStorage(SettingsKeys.warningThreshold) private var warningThreshold: Int = AppConstants.warningThreshold
    @AppStorage(SettingsKeys.criticalThreshold) private var criticalThreshold: Int = AppConstants.criticalThreshold
    @AppStorage(SettingsKeys.refreshInterval) private var refreshInterval: Double = AppConstants.defaultRefreshInterval
    @State private var launchAtLogin: Bool = false

    var body: some View {
        Form {
            Section("Menu Bar Display") {
                Picker("Show quota:", selection: $viewModel.selectedQuota) {
                    ForEach(QuotaType.allCases, id: \.self) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .onChange(of: viewModel.selectedQuota) { _, newValue in
                    viewModel.setSelectedQuota(newValue)
                }
            }
            Section("Cost Calculation") {
                HStack {
                    Text("Monthly subscription: $")
                    TextField("100", value: $monthlyPrice, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                }
            }
            Section("Alerts") {
                Toggle("Enable notifications", isOn: $alertsEnabled)
                if alertsEnabled {
                    Stepper("Warning at \(warningThreshold)%", value: $warningThreshold, in: 50...95, step: 5)
                    Stepper("Critical at \(criticalThreshold)%", value: $criticalThreshold, in: 60...100, step: 5)
                }
            }
            Section("General") {
                Picker("Refresh interval:", selection: $refreshInterval) {
                    Text("1 minute").tag(60.0)
                    Text("5 minutes").tag(300.0)
                    Text("10 minutes").tag(600.0)
                }
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }
            }
        }
        .formStyle(.grouped)
        .frame(width: 350, height: 400)
        .onAppear {
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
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
