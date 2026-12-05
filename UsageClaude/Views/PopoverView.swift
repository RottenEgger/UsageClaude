import SwiftUI

/// Menü çubuğu simgesine tıklayınca açılan panel.
/// Satırlar claude.ai'nin gönderdiği limit listesinden kurulur; sabit satır yok.
struct PopoverView: View {
    @Bindable var viewModel: UsageViewModel
    var openSettings: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection
            Divider().padding(.vertical, 8)
            content
            Divider().padding(.vertical, 8)
            footerSection
        }
        .padding(16)
        .frame(width: 380)
        .onAppear { viewModel.refreshIfStale() }
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = viewModel.snapshot {
            if snapshot.limits.isEmpty {
                messageView(icon: "questionmark.circle",
                            title: "Limit bilgisi bulunamadı",
                            detail: "claude.ai'nin veri biçimi değişmiş olabilir.")
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if snapshot.session == nil {
                        missingSessionRow
                    }
                    ForEach(snapshot.limits) { limit in
                        LimitRowView(limit: limit)
                    }
                }
                .opacity(viewModel.hasFreshData ? 1 : 0.5)

                Divider().padding(.vertical, 8)
                UsageChartView(history: viewModel.weeklyHistory)

                if let credits = snapshot.credits {
                    Divider().padding(.vertical, 8)
                    creditsRow(credits)
                }
            }
        } else {
            switch viewModel.fetchState {
            case .loading:
                messageView(icon: "hourglass", title: "Yükleniyor…", detail: nil)
            case .sessionExpired:
                messageView(icon: "person.crop.circle.badge.exclamationmark",
                            title: "claude.ai oturumu geçersiz",
                            detail: "Claude masaüstü uygulamasında oturum açık olmalı.")
            case .failed(let message):
                messageView(icon: "exclamationmark.triangle", title: "Veri alınamadı", detail: message)
            case .ok:
                EmptyView()
            }
        }
    }

    // MARK: - Bölümler

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Claude kullanımı")
                    .font(.system(size: 14, weight: .bold))
                statusText
                    .font(.system(size: 11))
            }
            Spacer()
            Button(action: { viewModel.refresh() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Şimdi yenile")
            Circle()
                .fill(viewModel.fetchState == .ok ? .green : .red)
                .frame(width: 8, height: 8)
                .padding(.top, 3)
        }
    }

    @ViewBuilder
    private var statusText: some View {
        if let last = viewModel.lastSuccess {
            if viewModel.fetchState == .ok {
                Text("Güncellendi: \(last, style: .relative) önce")
                    .foregroundStyle(.secondary)
            } else {
                Text("Eski veri · son başarılı \(last.formatted(date: .omitted, time: .shortened))")
                    .foregroundStyle(AppConstants.Colors.amber)
            }
        }
    }

    /// claude.ai 5 saatlik oturum bilgisi göndermiyorsa (Ultra planda bu limit yok, 2026-12-05) satır yine görünsün
    /// ama "–" desin; 0 göstermek yanıltıcı olur.
    private var missingSessionRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("5 saatlik oturum")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("–")
                    .font(.system(size: 20, weight: .bold))
            }
            Text("Bu planda 5 saatlik limit yok")
                .font(.system(size: 11))
        }
        .foregroundStyle(.secondary)
    }

    private func creditsRow(_ credits: CreditsInfo) -> some View {
        HStack {
            Text("Ek kullanım kredisi")
                .font(.system(size: 12))
            Spacer()
            if credits.needsAttention {
                Text(creditsDetail(credits))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(AppConstants.Colors.red)
            } else {
                Text("kapalı")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func creditsDetail(_ credits: CreditsInfo) -> String {
        let used = Self.money(credits.usedMinor, credits.currency)
        let state = credits.isEnabled ? "açık" : "kapalı"
        if let limit = credits.limitMinor {
            return "\(state) · \(used) / \(Self.money(limit, credits.currency))"
        }
        return "\(state) · \(used) harcandı"
    }

    private static func money(_ minor: Int, _ currency: String) -> String {
        (Double(minor) / 100).formatted(.currency(code: currency).locale(Locale(identifier: "tr_TR")))
    }

    private func messageView(icon: String, title: String, detail: String?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.system(size: 13, weight: .medium))
            if let detail {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private var footerSection: some View {
        HStack(spacing: 12) {
            Button(action: openSettings) {
                Label("Ayarlar", systemImage: "gear")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            Spacer()
            Button(action: {
                NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/usage")!)
            }) {
                Label("claude.ai", systemImage: "arrow.up.right")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            Button(action: { NSApplication.shared.terminate(nil) }) {
                Label("Çıkış", systemImage: "power")
                    .font(.system(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
    }
}
