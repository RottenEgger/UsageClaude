import SwiftUI
import ServiceManagement

struct SettingsView: View {
    @Bindable var viewModel: UsageViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage(SettingsKeys.alertsEnabled) private var alertsEnabled: Bool = true
    @AppStorage(SettingsKeys.paceAlertEnabled) private var paceAlertEnabled: Bool = true
    @AppStorage(SettingsKeys.warningThreshold) private var warningThreshold: Int = AppConstants.warningThreshold
    @AppStorage(SettingsKeys.criticalThreshold) private var criticalThreshold: Int = AppConstants.criticalThreshold
    @AppStorage(SettingsKeys.refreshInterval) private var refreshInterval: Double = AppConstants.defaultRefreshInterval
    @State private var launchAtLogin: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Title bar
            HStack {
                Text("Ayarlar")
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

            // MENÜ ÇUBUĞU
            sectionHeader("MENÜ ÇUBUĞU")
            card {
                settingsRow(label: "Sayı neyi göstersin") {
                    Picker("", selection: Binding(
                        get: { viewModel.menuBarSelection },
                        set: { viewModel.setMenuBarSelection($0) }
                    )) {
                        Text("Otomatik").tag(autoMenuBarLimit)
                        ForEach(menuBarOptions, id: \.id) { option in
                            Text(option.title).tag(option.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 180)
                }
                Text("Otomatik: 5 saatlik oturum limiti varsa onu, yoksa haftalık kullanımı gösterir. Kutu her zaman haftalık kullanımdır.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 16)

            // ALERTS section
            sectionHeader("BİLDİRİMLER")
            card {
                settingsRow(label: "Bildirimler") {
                    Toggle("", isOn: $alertsEnabled).labelsHidden()
                }
                if alertsEnabled {
                    Divider().padding(.horizontal, 12)
                    settingsRow(label: "Uyarı eşiği") {
                        HStack(spacing: 8) {
                            Text("%\(warningThreshold)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.orange)
                                .frame(width: 36, alignment: .trailing)
                            Stepper("", value: $warningThreshold, in: 50...95, step: 5)
                                .labelsHidden()
                        }
                    }
                    Divider().padding(.horizontal, 12)
                    settingsRow(label: "Kritik eşik") {
                        HStack(spacing: 8) {
                            Text("%\(criticalThreshold)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.red)
                                .frame(width: 36, alignment: .trailing)
                            Stepper("", value: $criticalThreshold, in: 60...100, step: 5)
                                .labelsHidden()
                        }
                    }
                    Divider().padding(.horizontal, 12)
                    settingsRow(label: "Tempo uyarısı") {
                        Toggle("", isOn: $paceAlertEnabled).labelsHidden()
                    }
                    Text("Bu hızla haftalık limit sıfırlanmadan önce dolacaksa haber verir. Tempo düzelip yeniden bozulursa tekrar söyler; en çok günde bir.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 16)

            // GENERAL section
            sectionHeader("GENEL")
            card {
                settingsRow(label: "Yenileme aralığı") {
                    Picker("", selection: $refreshInterval) {
                        ForEach(AppConstants.refreshIntervals, id: \.self) { seconds in
                            Text(seconds < 60 ? "\(Int(seconds)) sn" : "\(Int(seconds / 60)) dk").tag(seconds)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 80)
                }
                Divider().padding(.horizontal, 12)
                settingsRow(label: "Girişte başlat") {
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
        }
    }

    /// Seçilebilecek limitler: o an claude.ai'nin gönderdikleri. Seçili olan artık
    /// gelmiyorsa da listede kalsın ki seçici boş görünmesin.
    private var menuBarOptions: [(id: String, title: String)] {
        var options = (viewModel.snapshot?.limits ?? []).map { (id: $0.id, title: $0.title) }
        let selected = viewModel.menuBarSelection
        if selected != autoMenuBarLimit, !options.contains(where: { $0.id == selected }) {
            options.append((id: selected, title: "\(selected) (şu an veri yok)"))
        }
        return options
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
            print("Girişte başlatma ayarlanamadı: \(error)")
        }
    }
}
