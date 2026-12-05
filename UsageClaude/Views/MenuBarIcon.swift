import AppKit

/// Menü çubuğu simgesini çizer: ortada seçili kotanın yüzdesi, çevresinde
/// haftalık yüzde kadar çizilmiş yuvarlak köşeli bir kutu.
///
/// Neden SwiftUI görünümü değil de NSImage? macOS, MenuBarExtra etiketini
/// "şablon" (tek renk) olarak çizer ve renkleri siler. Kendi çizdiğimiz bir
/// NSImage'da `isTemplate = false` diyerek renkleri koruyabiliyoruz.
/// Ayrıntı: docs/karar-kaydi.md (2026-12-05).
enum MenuBarIcon {
    static let size = NSSize(width: 28, height: 18)
    private static let lineWidth: CGFloat = 2
    private static let cornerRadius: CGFloat = 5
    private static let fontSize: CGFloat = 10
    /// %1–5 arası haftalık kullanımda kutunun çizilen en kısa parçası (yüzde olarak).
    private static let minimumVisiblePercent: CGFloat = 5

    /// - Parameters:
    ///   - percentage: Ortadaki sayı (seçili kota). `nil` ise "–" yazılır.
    ///   - weeklyPercentage: Kutunun ne kadarının çizileceği (genel haftalık kota).
    ///     `nil` ya da 0 ise kutu çizilmez.
    static func image(percentage: Int?, weeklyPercentage: Int?) -> NSImage {
        let numberLevel = Level(percentage)
        let boxLevel = Level(weeklyPercentage)
        // Her şey sakin (%50 altı) ise simge şablon olur: macOS onu menü
        // çubuğunun rengine (açık/koyu) kendisi boyar. Bir eşik geçilince
        // renkli çizeriz.
        let useTemplate = numberLevel == .calm && boxLevel == .calm

        let image = NSImage(size: size, flipped: true) { rect in
            drawBox(in: rect, percentage: weeklyPercentage, color: boxLevel.color(template: useTemplate))
            drawNumber(in: rect, percentage: percentage, color: numberLevel.color(template: useTemplate))
            return true
        }
        image.isTemplate = useTemplate
        return image
    }

    // MARK: - Renk seviyesi

    private enum Level {
        case calm, warning, critical

        init(_ pct: Int?) {
            switch pct ?? 0 {
            case AppConstants.criticalColorThreshold...: self = .critical
            case AppConstants.warningColorThreshold...: self = .warning
            default: self = .calm
            }
        }

        func color(template: Bool) -> NSColor {
            // Şablonda yalnız saydamlık önemlidir; rengi macOS verir.
            if template { return .black }
            switch self {
            case .calm: return .labelColor
            case .warning: return MenuBarColors.yellow
            case .critical: return MenuBarColors.red
            }
        }
    }

    // MARK: - Çizim

    private static func drawBox(in rect: NSRect, percentage: Int?, color: NSColor) {
        guard let pct = percentage, pct > 0,
              let context = NSGraphicsContext.current?.cgContext else { return }

        // Çizgi kenardan taşmasın diye yolu yarım çizgi kalınlığı kadar içeri al.
        let box = rect.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
        let path = topCenterRoundedRect(box, radius: cornerRadius)
        let perimeter = 2 * (box.width - 2 * cornerRadius)
            + 2 * (box.height - 2 * cornerRadius)
            + 2 * .pi * cornerRadius

        let shown = max(CGFloat(min(pct, 100)), minimumVisiblePercent) / 100
        context.addPath(path)
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(lineWidth)
        if shown < 1 {
            // Kesik çizgi hilesi: "önce şu kadar çiz, sonra çok uzun bir boşluk bırak".
            // Böylece yolun yalnız ilk kısmı görünür.
            context.setLineCap(.round)
            context.setLineDash(phase: 0, lengths: [perimeter * shown, perimeter * 2])
        }
        context.strokePath()
    }

    /// Üst ortadan başlayıp saat yönünde dönen yuvarlak köşeli dikdörtgen.
    /// (Görüntü `flipped: true` olduğu için y aşağı doğru artar.)
    private static func topCenterRoundedRect(_ r: CGRect, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.midX, y: r.minY), radius: radius)
        path.closeSubpath()
        return path
    }

    private static func drawNumber(in rect: NSRect, percentage: Int?, color: NSColor) {
        let text = percentage.map(String.init) ?? "–"
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold),
            .foregroundColor: color,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let textSize = string.size()
        let origin = NSPoint(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2)
        string.draw(at: origin)
    }
}

/// Menü çubuğu için renkler. Panelde kullanılan sarı açık zeminde soluk kaldığı
/// için açık menü çubuğunda daha koyu tonlar kullanılır.
private enum MenuBarColors {
    static let yellow = dynamic(
        light: NSColor(red: 0.78, green: 0.53, blue: 0.00, alpha: 1),
        dark: NSColor(red: 0.98, green: 0.80, blue: 0.08, alpha: 1)
    )
    static let red = dynamic(
        light: NSColor(red: 0.85, green: 0.18, blue: 0.18, alpha: 1),
        dark: NSColor(red: 0.97, green: 0.44, blue: 0.44, alpha: 1)
    )

    private static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }
}
