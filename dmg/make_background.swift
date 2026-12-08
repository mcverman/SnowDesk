// Рисует фон окна установщика SnowDesk: 660×400 и @2x.
// Использование: make_background <папка> — создаст background.png и background@2x.png.
import AppKit

let W: CGFloat = 660, H: CGFloat = 400
/// Где Finder поставит значки (центры, отсчёт от левого верхнего угла) — их же передаёт make_dmg.sh.
let appCenter = CGPoint(x: 165, y: 190)
let appsCenter = CGPoint(x: 495, y: 190)

/// Детерминированный генератор случайных чисел, чтобы фон был одинаковым при каждой сборке.
struct RNG {
    var s: UInt64 = 0x5EED_5A0D
    mutating func next() -> CGFloat {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat(Double(s >> 11) / Double(1 << 53))
    }
    mutating func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * next() }
}

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

func draw(scale: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    let ns = NSGraphicsContext(bitmapImageRep: rep)!
    let ctx = ns.cgContext
    // Контекст уже переводит точки в пиксели (rep.size задан в точках).
    // Координаты: начало в левом верхнем углу, y вниз (как у Finder).
    ctx.translateBy(x: 0, y: H)
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    var rng = RNG()

    // Ночное небо
    let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                         colors: [color(0.03, 0.06, 0.17), color(0.08, 0.15, 0.33), color(0.16, 0.27, 0.5)] as CFArray,
                         locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: H), options: [])

    // Звёзды
    for _ in 0..<90 {
        let p = CGPoint(x: rng.r(0, W), y: rng.r(30, 260))
        let r = rng.r(0.4, 1.3)
        ctx.setFillColor(color(1, 1, 1, rng.r(0.35, 0.9)))
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }

    // Луна с ореолом
    let moon = CGPoint(x: 590, y: 78)
    let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [color(1, 0.97, 0.85, 0.35), color(1, 0.97, 0.85, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(halo, startCenter: moon, startRadius: 18, endCenter: moon, endRadius: 70, options: [])
    ctx.setFillColor(color(1, 0.97, 0.86))
    ctx.fillEllipse(in: CGRect(x: moon.x - 20, y: moon.y - 20, width: 40, height: 40))
    ctx.setFillColor(color(0.9, 0.86, 0.72, 0.6))
    for (dx, dy, r) in [(-6.0, -4.0, 5.0), (7.0, 5.0, 3.5), (-2.0, 9.0, 2.5)] {
        ctx.fillEllipse(in: CGRect(x: moon.x + dx - r, y: moon.y + dy - r, width: 2 * r, height: 2 * r))
    }

    // Гирлянда сверху
    let wire = CGMutablePath()
    wire.move(to: CGPoint(x: -10, y: 6))
    var bulbs: [CGPoint] = []
    let span: CGFloat = 112
    var x: CGFloat = -10
    while x < W + 10 {
        let p0 = CGPoint(x: x, y: 6), p1 = CGPoint(x: x + span, y: 6), c = CGPoint(x: x + span / 2, y: 40)
        wire.addQuadCurve(to: p1, control: c)
        for k in 1...3 {
            let t = CGFloat(k) / 4, u = 1 - t
            bulbs.append(CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p1.x,
                                 y: u * u * p0.y + 2 * u * t * c.y + t * t * p1.y))
        }
        x += span
    }
    ctx.addPath(wire)
    ctx.setStrokeColor(color(0.1, 0.25, 0.13))
    ctx.setLineWidth(1.6)
    ctx.strokePath()
    let bulbColors = [color(1, 0.28, 0.32), color(1, 0.8, 0.22), color(0.3, 0.9, 0.42), color(0.35, 0.62, 1), color(1, 0.48, 0.86)]
    for (i, b) in bulbs.enumerated() {
        let c = bulbColors[i % bulbColors.count]
        let center = CGPoint(x: b.x, y: b.y + 9)
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [c.copy(alpha: 0.75)!, c.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: 15, options: [])
        ctx.setFillColor(color(0.1, 0.25, 0.13))
        ctx.fill(CGRect(x: b.x - 2.5, y: b.y - 1, width: 5, height: 5))
        ctx.setFillColor(c)
        ctx.fillEllipse(in: CGRect(x: center.x - 3.5, y: center.y - 5.5, width: 7, height: 11))
    }

    // Падающий снег
    for _ in 0..<70 {
        let p = CGPoint(x: rng.r(0, W), y: rng.r(45, 330))
        let r = rng.r(0.8, 2.4)
        ctx.setFillColor(color(1, 1, 1, rng.r(0.5, 0.95)))
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
    }

    // Сугроб: волнистый, с горками под значками, чтобы подписи Finder читались на белом
    let drift = CGMutablePath()
    drift.move(to: CGPoint(x: 0, y: H))
    drift.addLine(to: CGPoint(x: 0, y: 318))
    drift.addCurve(to: CGPoint(x: appCenter.x, y: 246), control1: CGPoint(x: 40, y: 300), control2: CGPoint(x: 70, y: 246))
    drift.addCurve(to: CGPoint(x: 330, y: 318), control1: CGPoint(x: 260, y: 246), control2: CGPoint(x: 280, y: 316))
    drift.addCurve(to: CGPoint(x: appsCenter.x, y: 246), control1: CGPoint(x: 380, y: 316), control2: CGPoint(x: 400, y: 246))
    drift.addCurve(to: CGPoint(x: W, y: 312), control1: CGPoint(x: 590, y: 246), control2: CGPoint(x: 620, y: 300))
    drift.addLine(to: CGPoint(x: W, y: H))
    drift.closeSubpath()
    ctx.saveGState()
    ctx.addPath(drift)
    ctx.clip()
    let snow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                          colors: [color(0.98, 0.99, 1), color(0.86, 0.91, 0.98)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(snow, start: CGPoint(x: 0, y: 240), end: CGPoint(x: 0, y: H), options: [])
    ctx.restoreGState()
    ctx.addPath(drift)
    ctx.setStrokeColor(color(0.72, 0.82, 0.96))
    ctx.setLineWidth(1.5)
    ctx.strokePath()

    // Снежная стрелка между значками
    let ax0: CGFloat = 245, ax1: CGFloat = 415, ay: CGFloat = 178
    let arrow = CGMutablePath()
    arrow.move(to: CGPoint(x: ax0, y: ay + 10))
    arrow.addQuadCurve(to: CGPoint(x: ax1 - 30, y: ay + 6), control: CGPoint(x: 330, y: ay - 22))
    arrow.addLine(to: CGPoint(x: ax1 - 34, y: ay + 22))
    arrow.addLine(to: CGPoint(x: ax1, y: ay - 2))
    arrow.addLine(to: CGPoint(x: ax1 - 40, y: ay - 22))
    arrow.addLine(to: CGPoint(x: ax1 - 34, y: ay - 8))
    arrow.addQuadCurve(to: CGPoint(x: ax0, y: ay - 6), control: CGPoint(x: 330, y: ay - 40))
    arrow.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 3), blur: 8, color: color(0.3, 0.55, 1, 0.6))
    ctx.addPath(arrow)
    ctx.setFillColor(color(0.97, 0.98, 1))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(arrow)
    ctx.setStrokeColor(color(0.7, 0.8, 0.95))
    ctx.setLineWidth(1.2)
    ctx.strokePath()
    // комочки снега на стрелке
    ctx.setFillColor(color(1, 1, 1))
    for (px, py, r) in [(262.0, 165.0, 5.0), (290.0, 156.0, 6.0), (322.0, 151.0, 5.5), (352.0, 153.0, 5.0), (377.0, 160.0, 4.0)] {
        ctx.fillEllipse(in: CGRect(x: px - r, y: py - r, width: 2 * r, height: 2 * r))
    }

    // Надписи
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, color c: NSColor, centerY y: CGFloat, shadow: Bool) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: c,
            .paragraphStyle: para,
        ]
        if shadow {
            let sh = NSShadow()
            sh.shadowColor = NSColor(calibratedRed: 0, green: 0.05, blue: 0.2, alpha: 0.8)
            sh.shadowBlurRadius = 4
            sh.shadowOffset = NSSize(width: 0, height: -1)
            attrs[.shadow] = sh
        }
        let str = NSAttributedString(string: s, attributes: attrs)
        let h = str.size().height
        str.draw(in: CGRect(x: 0, y: y - h / 2, width: W, height: h))
    }
    text("Перетащите SnowDesk в «Программы»", size: 19, weight: .semibold, color: .white, centerY: 84, shadow: true)
    text("Первый запуск: правый клик по SnowDesk → «Открыть»", size: 12.5, weight: .medium,
         color: NSColor(calibratedRed: 0.2, green: 0.3, blue: 0.5, alpha: 1), centerY: 372, shadow: false)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
for (scale, name) in [(CGFloat(1), "background.png"), (2, "background@2x.png")] {
    let data = draw(scale: scale).representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: out).appendingPathComponent(name))
}
print("Фон готов: \(out)/background.png, background@2x.png")
