# Claude Usage Monitor — macOS Menu Bar App

## Amaç

Claude Pro/Max abonelik kullanımını macOS menü barından takip eden native bir uygulama. Kullanıcı, Claude'un 3 farklı kullanım kotasını (Current Session, All Models, Sonnet Only) anlık olarak görebilir, geçmiş kullanım trendini izleyebilir, eşik uyarıları alabilir ve maliyet analizi yapabilir.

## Teknoloji

- **Swift + SwiftUI** (Pure SwiftUI, macOS 13+ minimum deployment target)
- `MenuBarExtra` API ile menü bar ikonu
- Swift Charts framework ile grafik
- `FileManager` + `DispatchSource.makeFileSystemObjectSource` ile dosya izleme
- SMLoginItemSetEnabled / ServiceManagement ile Launch at Login

## Menü Bar Kompakt Görünüm

- **Outline (çerçeve) daire** içinde yüzde rakamı (% işareti yok, sadece sayı)
- Daire normalde **gri**, kullanım >%80 olduğunda **kırmızıya** döner (hem çerçeve hem rakam)
- Hangi kotanın gösterileceği kullanıcı tarafından ayarlardan seçilir (varsayılan: Current Session)
- Daire boyutu macOS menü bar yüksekliğine (~22px) orantılı

## Popover Genişletilmiş Görünüm (500px genişlik)

### Header
- Plan adı (Claude Max Plan)
- Bağlantı durumu göstergesi (yeşil nokta: veri dosyası erişilebilir, kırmızı: dosya yok/eski)
- Son güncelleme zamanı

### 3 Kota Bölümü
Her kota için aynı düzen:
- **Kota adı** + tip etiketi (haftalık vb.)
- Menü bar'da gösterilen kota işaretlenir
- **Yüzde** — büyük, sağ hizada. Renk: yeşil (<%50), sarı (%50-80), kırmızı (>%80)
- **İlerleme çubuğu** — Claude mavisi (#6b8aed)
- **Sıfırlanma zamanı** — amber renkle vurgulanan geri sayım

Kotalar:
1. **Current Session** — 5 saatlik pencere, `five_hour` alanından okunur
2. **All Models** — haftalık (7 gün), `seven_day` alanından okunur
3. **Sonnet Only** — haftalık, `sonnet_only` alanından okunur (hook güncellemesi gerekli)

### Kullanım Grafiği
- Son 7 günün çubuk grafiği (Swift Charts)
- Grafik başlığı: "Son 7 Gün — All Models" (veya seçili kota)
- Çubuk renkleri kullanım seviyesine göre: yeşil/sarı/kırmızı

### Uyarı Eşikleri
- %80 uyarısı (sarı) — macOS notification (`UNUserNotificationCenter`)
- %95 kritik uyarı (kırmızı) — macOS notification
- Toggle switch ile açılıp kapatılabilir

### Maliyet Hesaplama Paneli
Footer'daki "Hesapla" butonuyla açılır/kapanır (toggle).

**Abonelik Değer Analizi:**
- Aylık ücret (kullanıcı ayarlardan girer, örn: $100)
- Kullanılan değer = kullanım yüzdesi × aylık ücret
- Kalan gün sayısı ve kalan değer

**API Eşdeğeri Maliyet:**
- Session JSONL dosyalarından gerçek token kullanımı okunur
- Her mesajda `input_tokens`, `output_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens` ve `model` alanları mevcut
- API fiyatlandırması (uygulama içinde sabitler olarak tanımlı, güncellenebilir):
  - Opus: $15/M input, $75/M output
  - Sonnet: $3/M input, $15/M output
  - Cache read: %90 indirimli, cache creation: %25 ek
- Toplam API eşdeğer maliyeti = Σ (token × fiyat) tüm mesajlar için
- Abonelik vs API karşılaştırma göstergesi (hangisi avantajlı)
- Not: "Yaklaşık hesaplama" ibaresi gösterilir

### Footer
- ⚙️ Ayarlar
- 💰 Hesapla (maliyet panelini açar/kapar)
- ↗ Claude.ai (tarayıcıda açar)
- Versiyon numarası

## Ayarlar Paneli

- Menü bar'da gösterilecek kota seçimi (dropdown: Current Session / All Models / Sonnet Only)
- Aylık abonelik ücreti girişi (maliyet hesaplama için)
- Uyarı eşikleri açma/kapatma ve özelleştirme
- Güncelleme sıklığı (varsayılan: 5 dakika)
- Launch at Login toggle

## Veri Kaynağı

### Kullanım Kotaları
**Birincil kaynak:** `~/.claude/usage-tracker/rate_limits.json`

Bu dosya Claude Code'un statusline hook sistemi tarafından otomatik güncellenir. Mevcut format:
```json
{
  "current_session": {
    "used_percentage": 19,
    "resets_at": "in 3h 52m"
  },
  "all_models": {
    "used_percentage": 23,
    "resets_at": "Wed 3:00 PM"
  },
  "sonnet_only": {
    "used_percentage": 14,
    "resets_at": "Wed 3:00 PM"
  }
}
```

**Hook güncellemesi gerekli:** Mevcut `~/.claude/usage-tracker/statusline-hook.sh` sadece `five_hour` ve `seven_day` alanlarını kaydediyor. Claude Code'un statusline JSON'ındaki Sonnet-specific kota alanını da kaydetmesi için hook güncellenecek.

**Statusline JSON kaynağı:** Claude Code her yanıtta statusline JSON'ı hook script'e pipe eder. JSON'da `rate_limits` objesi şu alanları içerir:
- `five_hour.used_percentage` + `five_hour.resets_at` (unix timestamp)
- `seven_day.used_percentage` + `seven_day.resets_at` (unix timestamp)
- (Sonnet alanı araştırılacak, yoksa seven_day ile aynı reset ile ayrı tutulacak)

**Okuma stratejisi:**
- Uygulama başlatıldığında dosyayı oku
- `DispatchSource.makeFileSystemObjectSource` ile dosya değişikliklerini dinle (anlık güncelleme)
- Yedek olarak 5 dakikada bir polling (Timer)
- Dosya yoksa veya okunamazsa: "Veri yok — Claude Code çalıştırın" mesajı göster

### Maliyet Hesaplama Token Verileri
**Kaynak:** `~/.claude/projects/*//*.jsonl`

Session JSONL dosyalarında her assistant mesajında token kullanımı var:
```json
{
  "model": "claude-opus-4-6",
  "usage": {
    "input_tokens": 3,
    "cache_creation_input_tokens": 15580,
    "cache_read_input_tokens": 50905,
    "output_tokens": 20
  }
}
```

**Okuma stratejisi:**
- Tüm proje dizinlerindeki JSONL dosyalarını tara
- Son 30 günlük assistant mesajlarını filtrele
- Model bazında token toplamlarını hesapla
- API fiyat sabitleriyle çarp

## Veri Depolama

- **UserDefaults** ile:
  - Kullanıcı ayarları (seçili kota, abonelik ücreti, uyarı eşikleri, güncelleme sıklığı)
  - Son bilinen kullanım değerleri (dosya erişilemezse göstermek için)
- **Application Support dizini** (`~/Library/Application Support/UsageClaude/`) ile:
  - Günlük kullanım geçmişi (son 30 gün, grafik için)
  - JSON formatında: `[{"date": "2026-03-24", "current_session": 42, "all_models": 25, "sonnet_only": 14}]`

## Mimari

```
UsageClaude/
├── UsageClaude.xcodeproj
├── UsageClaude/
│   ├── UsageClaudeApp.swift          # @main, MenuBarExtra tanımı
│   ├── Models/
│   │   ├── UsageData.swift           # Kota modeli (yüzde, sıfırlanma, tip)
│   │   └── CostCalculation.swift     # Maliyet hesaplama modeli
│   ├── Services/
│   │   ├── RateLimitFileService.swift # rate_limits.json okuma + dosya izleme
│   │   ├── TokenUsageService.swift   # JSONL dosyalarından token toplama
│   │   ├── UsageHistoryService.swift # Geçmiş veri kayıt/okuma
│   │   └── NotificationService.swift # macOS bildirim yönetimi
│   ├── ViewModels/
│   │   └── UsageViewModel.swift      # Ana state yönetimi, timer, dosya izleme
│   ├── Views/
│   │   ├── MenuBarIcon.swift         # Outline daire + rakam
│   │   ├── PopoverView.swift         # Ana popover container
│   │   ├── QuotaRowView.swift        # Tekil kota satırı (ilerleme çubuğu + yüzde)
│   │   ├── UsageChartView.swift      # Swift Charts grafiği
│   │   ├── AlertsView.swift          # Uyarı eşikleri bölümü
│   │   ├── CostPanelView.swift       # Maliyet hesaplama paneli
│   │   └── SettingsView.swift        # Ayarlar penceresi
│   └── Utilities/
│       ├── Constants.swift           # Renkler, API fiyatları, varsayılan değerler
│       └── FileWatcher.swift         # DispatchSource dosya izleme wrapper
```

## İlk Adım: Statusline Hook Güncellemesi

Uygulama geliştirilmeden önce `~/.claude/usage-tracker/statusline-hook.sh` güncellenmeli:
- Sonnet-only kota alanını Claude Code statusline JSON'ından oku
- `rate_limits.json`'a 3. kota olarak yaz
- Reset zamanlarını unix timestamp olarak da kaydet (Swift'te Date hesaplama için)

Güncellenmiş JSON formatı:
```json
{
  "current_session": {
    "used_percentage": 19,
    "resets_at": "in 3h 52m",
    "resets_at_epoch": 1711310400
  },
  "all_models": {
    "used_percentage": 23,
    "resets_at": "Wed 3:00 PM",
    "resets_at_epoch": 1711540800
  },
  "sonnet_only": {
    "used_percentage": 14,
    "resets_at": "Wed 3:00 PM",
    "resets_at_epoch": 1711540800
  },
  "updated_at": 1711296541
}
```

## Renk Paleti

| Kullanım | Renk | Hex |
|----------|------|-----|
| Normal metin | Açık gri | #e0e0e0 |
| İkincil metin | Gri | #888888 |
| İlerleme çubuğu | Claude mavisi | #6b8aed |
| Düşük kullanım (<%50) | Yeşil | #4ade80 |
| Orta kullanım (%50-80) | Sarı | #facc15 |
| Yüksek kullanım (>%80) | Kırmızı | #f87171 |
| Vurgu / amber | Amber | #d4a574 |
| Arka plan | Sistem (macOS vibrancy) | — |

Not: Uygulama macOS'un native vibrancy/material arka planını kullanır (NSVisualEffectView eşdeğeri SwiftUI'da). Sabit koyu arka plan yerine sistem temasına uyum sağlar.

## Doğrulama Planı

1. **Hook Testi** — Güncellenmiş hook'un 3 kotayı doğru yazdığını kontrol et
2. **Build & Run** — Xcode'da build et, menü bar'da ikon görünsün
3. **Dosya Okuma** — rate_limits.json'dan 3 kotanın doğru okunduğunu doğrula
4. **Dosya İzleme** — JSON değiştiğinde UI'ın otomatik güncellendiğini test et
5. **3 Kota** — Tüm kotaların popover'da doğru gösterildiğini doğrula
6. **Timer Yedek** — 5 dakikada bir polling'in çalıştığını kontrol et
7. **Uyarılar** — Eşik aşıldığında macOS notification geldiğini test et
8. **Maliyet Paneli** — JSONL'den token okuma ve hesaplamaların doğruluğunu kontrol et
9. **Launch at Login** — Sistem yeniden başlatıldığında uygulamanın açıldığını doğrula
10. **Veri Yok Durumu** — rate_limits.json yokken uygun mesaj gösterildiğini doğrula
