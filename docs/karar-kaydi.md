# Karar kaydı

En yeni kayıt en üstte.

## 2026-12-05 — Tempo bildirimi
- **Soru:** "Bu hızla limit sıfırlanmadan önce dolacak" diye haber versin (Fable'ın "sonra" listesi).
- **Kime soruldu:** Fable'a ayrıca sorulmadı; Opus tasarladı, Barış istedi.
- **Karar (uyarı yorgunluğuna karşı sıkı kurallar):**
  - Yalnız haftalık limitler; haftanın en az çeyreği geçmiş olmalı (ekrandaki tempo %10'dan başlıyor,
    bildirim daha temkinli); limit sıfırlanmadan en az 12 saat önce dolacak olmalı.
  - Kullanım uyarı eşiğini aştıysa tempo uyarısı ötmez (eşik uyarısı yeterli).
  - Sıklık (Barış: "haftada bir az değil mi?"): histerezis. Öttükten sonra susar; tempo güvenli bölgeye
    (bu hızla hafta sonunda %100'ün altı) dönünce yeniden kurulur; kurulsa bile en çok günde bir öter.
    Uyarı sınırı ile güvenli bölge arasında (sıfırlanmadan az önce dolmak) ne öter ne kurulur.
  - Ayarlarda ayrı "Tempo uyarısı" düğmesi (varsayılan açık).
  - Ek düzeltme: "bu hafta zaten öttü" anahtarı sıfırlanma anını saniyesiyle kullanıyordu; claude.ai bu anı
    küçük farklarla gönderdiği için aynı uyarı iki kez ötebilirdi. Anahtar en yakın saate yuvarlandı.
  - Testler gerçek saate bağlıydı (test verisinin sıfırlanma anı Ocak 2027); sabit "şimdi" verildi.

## 2026-12-05 — Grafik: "bu hafta + ideal çizgi"
- **Soru:** "Son 7 gün" çubuk grafiği yerine Fable'ın "sonra" listesindeki "bu haftanın çizgisi + ideal köşegen".
- **Kime soruldu:** Fable'a ayrıca sorulmadı (fikir ilk danışmadan); Opus tasarladı, Barış istedi.
- **Karar:**
  - Yatay eksen haftanın penceresi (sıfırlanma − 7 gün → sıfırlanma); kesik çizgi %0→%100 eşit hız.
  - Günlük tepe değeri yetmiyor: sıfırlanma gününde eski haftanın tepesi kalıyor (5 Aralık: kayıt 97, gerçek 3).
    Bu yüzden zaman damgalı ölçüm (`weekly_samples.json`): değer değişince, hafta değişince ya da saatte bir;
    14 gün saklanır. Ölçüm `resetsAt` ile haftasına bağlanır; claude.ai bu anı mikro saniye farkla
    gönderebildiği için 1 saatten az fark aynı hafta sayılır.
  - Başlıkta "ideal çizginin N puan altında/üstünde" (±2 puan "ideal çizgide"; 15+ üstünde kırmızı).
  - `weekly_history.json` (günlük tepe) kayıt olarak yazılmaya devam ediyor, ekranda yok.
  - İlk hafta çizgide yalnız başlangıç ve şimdiki nokta olur; ölçümler biriktikçe çizgi şekillenir.

## 2026-12-05 — Panelin yenilenmesi (yeni plan, yeni veri yapısı)
- **Soru:** Yeni plana geçince simge 0 gösteriyor; claude.ai artık `five_hour` ve `seven_day_sonnet`
  göndermiyor, yerine `limits` listesi geliyor. Panelde neyi güncelleyelim, ekleyelim, kaldıralım?
- **Kime soruldu:** Fable danışma
- **Cevap özeti:**
  - Uygulamanın tek işi: "bu hafta ne kadar hakkım kaldı, bu hızla biter mi?"
  - Panel `limits` listesinden dinamik çizilsin (yoksa eski alanlar); null satırlar gizlenir;
    "veri yok", "alınamadı (eski veri)" ve "%0" ayrı durumlar. Simgede "Otomatik" mod.
  - Kalkanlar: maliyet paneli, aylık ücret ayarı, Sonnet satırı, grafik seçicisi, ölü kod.
    Eklenen: kullanım kredisi satırı (açılırsa kırmızı). Sonra: tempo göstergesi.
  - Riskler: `five_hour` null geçici olabilir (kodu silme, gizle); yüzde ölçeği 0–1 mi 0–100 mü
    doğrulanmalı; oturum anahtarı düz dosyada (Keychain'e taşınabilir).
  - Düzeltme (Opus): statusline betiği ölü değil, Claude Code'un alt satırını çiziyor; kurulu
    olanına dokunulmaz, yalnız uygulamadaki kullanılmayan dosya izleyici kalkar.
- **Barış'ın kararı:** "Önce" listesine başla. Sonra ek olarak: eski geçmiş taşınsın (Fable
  "taşıma" demişti, Barış istedi), tempo göstergesi ve Keychain'e taşıma hemen yapılsın, 5 saatlik
  oturum veri yokken de panelde "–" olarak görünsün.
- **Sonradan öğrenilen (ilk sıfırdan farklı değerler, 2026-12-05 20:02):**
  - Yüzde ölçeği 0–100 (seven_day.utilization 1.0 ↔ limits.percent 1). Claude'un ekranı tamsayı
    alanı (yukarı yuvarlanmış) gösteriyor; ayrıştırıcı `percent`'i `percent_precise`'a tercih eder.
  - `is_active` "kapalı" demek değil: Fable true, genel haftalık false çıktı; büyük ihtimalle o an
    sınırlayan limit. Arayüzde soluklaştırma ve bildirim susturma kaldırıldı.
  - `five_hour` kullanımdan sonra da null: bu planda (Claude ekranında "Ultra") 5 saatlik limit yok.

## 2026-12-05 — Menü çubuğu simgesi: renk ve haftalık kutu
- **Soru:** Menü çubuğundaki yüzde renkli görünmüyor; haftalık kullanımı da uzaktan görülecek
  şekilde nasıl gösterelim? Barış'ın fikri: yüzdenin etrafında, haftalık yüzde kadar çizilen ve
  doldukça renklenen bir kutu.
- **Kime soruldu:** Fable danışma
- **Cevap özeti:**
  - Kutu 28×18 pt, köşe 5 pt, çizgi 2 pt; üst ortadan saat yönünde çizilir, %100'de kapanır.
    Haftalık %0'da kutu yok; %1–5 arası en az kısa bir parça çizilir.
    Okuma kuralı: alt ortayı geçtiyse yarıyı geçtin (sarı), son köşeye girdiyse tehlike (kırmızı).
  - "%" işareti kalkar, sayı 10 pt bold (rakamları eşit genişlikte).
  - Sayı kendi kotasına, kutu genel haftalık kotaya göre renklenir: %50 altı nötr (menü çubuğunun
    kendi yazı rengi), %50–79 sarı, %80+ kırmızı. Yeşil yalnız açılan panelde.
  - Kutu her zaman genel haftalık kotayı gösterir, sayının hangi kota olduğu ayardan seçilir.
  - Riskler: renkli simge açık/koyu menü çubuğuna kendiliğinden uymaz → her şey %50 altındayken
    tek renkli şablon simge, eşik geçilince renkli simge. Sarı açık zeminde soluk kalabilir.
    Veri yoksa ya da eskiyse sayı yerine "–", kutu yok.
- **Barış'ın kararı:** Fable'ın önerisi aynen: %50 altı nötr, "%" yok, soluk iz yok.
