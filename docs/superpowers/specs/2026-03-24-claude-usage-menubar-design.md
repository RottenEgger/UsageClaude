# Claude Usage Monitor — macOS Menu Bar App

## Amaç

Claude Pro/Max abonelik kullanımını macOS menü barından takip eden native bir uygulama. Kullanıcı, Claude'un 3 farklı kullanım kotasını (Current Session, All Models, Sonnet Only) anlık olarak görebilir, geçmiş kullanım trendini izleyebilir, eşik uyarıları alabilir ve maliyet analizi yapabilir.

## Teknoloji

- **Swift + SwiftUI** (Pure SwiftUI, macOS 13+ gerektirir)
- `MenuBarExtra` API ile menü bar ikonu
- Swift Charts framework ile grafik
- `Process` ile Claude Code CLI çağrısı
- SMLoginItemSetEnabled / ServiceManagement ile Launch at Login

## Menü Bar Kompakt Görünüm

- **Outline (çerçeve) daire** içinde yüzde rakamı (% işareti yok, sadece sayı)
- Daire normalde **gri**, kullanım >%80 olduğunda **kırmızıya** döner (hem çerçeve hem rakam)
- Hangi kotanın gösterileceği kullanıcı tarafından ayarlardan seçilir (varsayılan: Current Session)
- Daire boyutu macOS menü bar yüksekliğine (~22px) orantılı

## Popover Genişletilmiş Görünüm (500px genişlik)

### Header
- Plan adı (Claude Max Plan)
- Bağlantı durumu göstergesi (yeşil nokta)
- Son güncelleme zamanı

### 3 Kota Bölümü
Her kota için aynı düzen:
- **Kota adı** + tip etiketi (haftalık vb.)
- Menü bar'da gösterilen kota işaretlenir
- **Yüzde** — büyük, sağ hizada. Renk: yeşil (<%50), sarı (%50-80), kırmızı (>%80)
- **İlerleme çubuğu** — Claude mavisi (#6b8aed)
- **Sıfırlanma zamanı** — amber renkle vurgulanan geri sayım

Kotalar:
1. **Current Session** — saatlik sıfırlanma
2. **All Models** — haftalık sıfırlanma
3. **Sonnet Only** — haftalık sıfırlanma

### Kullanım Grafiği
- Son 7 günün çubuk grafiği (Swift Charts)
- Grafik başlığı: "Son 7 Gün — All Models" (veya seçili kota)
- Çubuk renkleri kullanım seviyesine göre: yeşil/sarı/kırmızı

### Uyarı Eşikleri
- %80 uyarısı (sarı) — macOS notification
- %95 kritik uyarı (kırmızı) — macOS notification
- Toggle switch ile açılıp kapatılabilir

### Maliyet Hesaplama Paneli
Footer'daki "Hesapla" butonuyla açılır/kapanır (toggle).

**Abonelik Değer Analizi:**
- Aylık ücret (kullanıcı ayarlardan girer, örn: $100)
- Kullanılan değer = yüzde × aylık ücret
- Kalan gün sayısı ve kalan değer

**API Eşdeğeri Maliyet:**
- Kullanım yüzdesinden tahmini token sayısı türetilir
- Opus ve Sonnet ayrı ayrı hesaplanır (güncel API fiyatlarıyla)
- Toplam API eşdeğer maliyeti
- Abonelik vs API karşılaştırma göstergesi (hangisi avantajlı)
- Not: Token sayıları tahminidir, ~yaklaşık ibaresi gösterilir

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
- Claude Code CLI yolu (varsayılan: otomatik algılama)

## Veri Kaynağı

- **Claude Code CLI** komutu ile kullanım verisi çekilir
- `Process` (Foundation) ile shell komutu çalıştırılır
- Her 5 dakikada bir otomatik güncelleme (Timer)
- Popover açıldığında da anlık güncelleme tetiklenir
- Veri parse edilerek 3 kota ayrıştırılır (yüzde, sıfırlanma zamanı)

## Veri Depolama

- **UserDefaults** ile:
  - Kullanıcı ayarları (seçili kota, abonelik ücreti, uyarı eşikleri, güncelleme sıklığı)
  - Son bilinen kullanım değerleri (CLI erişilemezse göstermek için)
- **Dosya sistemi** (Application Support) ile:
  - Günlük kullanım geçmişi (son 30 gün, grafik için)
  - JSON formatında basit log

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
│   │   ├── ClaudeCLIService.swift    # CLI çağrısı ve parse
│   │   ├── UsageHistoryService.swift # Geçmiş veri kayıt/okuma
│   │   └── NotificationService.swift # macOS bildirim yönetimi
│   ├── ViewModels/
│   │   └── UsageViewModel.swift      # Ana state yönetimi, timer
│   ├── Views/
│   │   ├── MenuBarIcon.swift         # Outline daire + rakam
│   │   ├── PopoverView.swift         # Ana popover container
│   │   ├── QuotaRowView.swift        # Tekil kota satırı
│   │   ├── UsageChartView.swift      # Swift Charts grafiği
│   │   ├── AlertsView.swift          # Uyarı eşikleri bölümü
│   │   ├── CostPanelView.swift       # Maliyet hesaplama paneli
│   │   └── SettingsView.swift        # Ayarlar penceresi
│   └── Utilities/
│       └── Constants.swift           # Renkler, varsayılan değerler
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
| Arka plan | Koyu | #1e1e2e |
| Kart arka plan | Koyu açık | rgba(255,255,255,0.04) |

## Doğrulama Planı

1. **Build & Run** — Xcode'da build et, menü bar'da ikon görünsün
2. **CLI Entegrasyonu** — Claude Code CLI çıktısını doğru parse ettiğini kontrol et
3. **3 Kota** — Tüm kotaların popover'da doğru gösterildiğini doğrula
4. **Timer** — 5 dakikada bir güncelleme tetiklendiğini kontrol et
5. **Uyarılar** — Eşik aşıldığında macOS notification geldiğini test et
6. **Maliyet Paneli** — Hesaplamaların doğruluğunu manuel olarak kontrol et
7. **Launch at Login** — Sistem yeniden başlatıldığında uygulamanın açıldığını doğrula
8. **Dark/Light Mode** — Her iki modda görünümü kontrol et
