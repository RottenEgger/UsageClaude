import SwiftUI

@MainActor @Observable
final class UsageViewModel {
    /// Bağlantının durumu. "Veri yok", "alınamadı" ve "%0" birbirinden ayrı tutulur.
    enum FetchState: Equatable {
        case loading
        case ok
        /// Ağ ya da çözme hatası; son başarılı veri (varsa) soluk gösterilir.
        case failed(String)
        /// 401/403: claude.ai oturumu geçersiz.
        case sessionExpired
    }

    private(set) var snapshot: UsageSnapshot?
    private(set) var lastSuccess: Date?
    private(set) var fetchState: FetchState = .loading
    /// Bu haftanın ölçümleri (grafik için).
    private(set) var weeklySamples: [WeeklySample] = []
    var menuBarSelection: String

    private var apiService: ClaudeAPIService?
    private var refreshTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    /// Günlük tepe değerleri: artık ekranda yok ama uzun dönem kayıt olarak tutuluyor.
    private let historyService = UsageHistoryService()
    private let sampleStore = WeeklySampleStore()
    private let notificationService = NotificationService()

    private var refreshInterval: TimeInterval {
        let stored = UserDefaults.standard.double(forKey: SettingsKeys.refreshInterval)
        return AppConstants.refreshIntervals.contains(stored) ? stored : AppConstants.defaultRefreshInterval
    }

    init() {
        menuBarSelection = UserDefaults.standard.string(forKey: SettingsKeys.menuBarLimit) ?? autoMenuBarLimit
        start()
    }

    func start() {
        notificationService.requestPermission()
        apiService = ClaudeAPIService()
        if !UserDefaults.standard.bool(forKey: SettingsKeys.legacyHistoryImported) {
            historyService.importLegacyHistory(from: AppConstants.legacyHistoryPath)
            UserDefaults.standard.set(true, forKey: SettingsKeys.legacyHistoryImported)
        }
        weeklySamples = sampleStore.load()
        fetchFromAPI()

        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = self?.refreshInterval ?? AppConstants.defaultRefreshInterval
                try? await Task.sleep(for: .seconds(interval))
                guard let self, !Task.isCancelled else { return }
                self.fetchFromAPI()
            }
        }
    }

    func refresh() {
        fetchFromAPI()
    }

    /// Panel açılınca çağrılır: veri birkaç saniyeden eskiyse hemen yeniler, böylece
    /// paneli açtığında yenileme aralığını beklemen gerekmez.
    func refreshIfStale() {
        guard let lastSuccess, Date().timeIntervalSince(lastSuccess) < AppConstants.refreshOnOpenAfter else {
            fetchFromAPI()
            return
        }
    }

    func setMenuBarSelection(_ id: String) {
        menuBarSelection = id
        UserDefaults.standard.set(id, forKey: SettingsKeys.menuBarLimit)
    }

    private func fetchFromAPI() {
        if apiService == nil { apiService = ClaudeAPIService() }
        guard let service = apiService else {
            fetchState = .failed("Claude masaüstü uygulamasının oturumu okunamadı.")
            return
        }

        Task {
            do {
                let data = try await service.fetchUsage()
                self.snapshot = data
                self.lastSuccess = Date()
                self.fetchState = .ok
                self.retryTask?.cancel()
                self.retryTask = nil

                if let weekly = data.weeklyAll {
                    self.historyService.record(percentage: weekly.percentage, on: Self.todayString())
                    if let resetsAt = weekly.resetsAt {
                        self.sampleStore.record(percentage: weekly.percentage, resetsAt: resetsAt)
                        self.weeklySamples = self.sampleStore.load()
                    }
                }
                self.notificationService.check(data)
            } catch ClaudeAPIService.APIError.httpError(let code) where code == 401 || code == 403 {
                // Önbellek temizlendi; bir sonraki denemede güncel çerezden yeniden okunur.
                self.apiService = nil
                self.fetchState = .sessionExpired
                self.startRetryLoopIfNeeded()
            } catch {
                self.fetchState = .failed(Self.describe(error))
                self.startRetryLoopIfNeeded()
            }
        }
    }

    /// Hata olunca giderek artan aralıklarla yeniden dener; ilk başarıda durur.
    private func startRetryLoopIfNeeded() {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self] in
            for delay in [30.0, 60.0, 120.0, 300.0] {
                try? await Task.sleep(for: .seconds(delay))
                guard let self, !Task.isCancelled, self.fetchState != .ok else { return }
                self.fetchFromAPI()
            }
            self?.retryTask = nil
        }
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case ClaudeAPIService.APIError.httpError(let code): return "claude.ai hata verdi (kod \(code))."
        case is UsageParser.ParseError, is DecodingError: return "claude.ai'nin cevabı okunamadı."
        default: return "Bağlantı kurulamadı."
        }
    }

    // MARK: - Ekran için hesaplanan değerler

    /// Son başarılı veri hâlâ güvenilir mi? Uzun süredir güncellenemediyse eski sayıyı
    /// taze gibi göstermeyiz.
    var hasFreshData: Bool {
        guard snapshot != nil, let lastSuccess else { return false }
        return Date().timeIntervalSince(lastSuccess) < AppConstants.staleDataInterval
    }

    /// "Bu hafta + ideal çizgi" grafiği. Sıfırlanma anı bilinmiyorsa çizilemez.
    var weekChart: WeekChart? {
        guard let weekly = snapshot?.weeklyAll, let resetsAt = weekly.resetsAt else { return nil }
        return WeekChart.make(samples: weeklySamples, current: weekly.percentage, resetsAt: resetsAt)
    }

    /// Menü çubuğundaki sayının gösterdiği limit.
    /// Otomatik: oturum limiti varsa o, yoksa genel haftalık.
    var menuBarLimit: UsageLimit? {
        guard let snapshot else { return nil }
        if menuBarSelection == autoMenuBarLimit {
            return snapshot.session ?? snapshot.weeklyAll
        }
        return snapshot.limit(id: menuBarSelection)
    }

    /// Menü çubuğundaki sayı. `nil` → "–".
    var menuBarPercentage: Int? {
        hasFreshData ? menuBarLimit?.percentage : nil
    }

    /// Menü çubuğundaki kutu: her zaman genel haftalık kota.
    var menuBarWeeklyPercentage: Int? {
        hasFreshData ? snapshot?.weeklyAll?.percentage : nil
    }

    static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
