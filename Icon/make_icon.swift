// Рисует значок SnowDesk (яблоко в снегу + снежинка) в PNG 1024×1024.
// Запуск: swiftc make_icon.swift -o make_icon && ./make_icon out.png
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(S), pixelsHigh: Int(S),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
let rgb = CGColorSpaceCreateDeviceRGB()

func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
}
func grad(_ cols: [CGColor], _ locs: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: cols as CFArray, locations: locs)!
}

// --- Плитка в стиле macOS (сетка 824 из 1024) ---
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

// тень плитки
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0, 0, 0, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(c(30, 50, 110)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()

// ночное небо
ctx.drawLinearGradient(grad([c(14, 22, 66), c(38, 72, 160), c(110, 160, 230)], [0, 0.55, 1]),
                       start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// мягкое свечение за яблоком
ctx.drawRadialGradient(grad([c(180, 215, 255, 0.45), c(180, 215, 255, 0)], [0, 1]),
                       startCenter: CGPoint(x: 480, y: 480), startRadius: 0,
                       endCenter: CGPoint(x: 480, y: 480), endRadius: 360, options: [])

// мелкие снежинки-точки (фиксированный «случайный» набор)
var seed: UInt64 = 7
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(seed >> 33) / CGFloat(1 << 31) }
for _ in 0..<70 {
    let x = 110 + rnd() * 804, y = 300 + rnd() * 620, r = 3 + rnd() * 7
    ctx.setFillColor(c(255, 255, 255, 0.35 + rnd() * 0.5))
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
}

// --- Снежинка ---
func snowflake(center p: CGPoint, radius R: CGFloat, width w: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: p.x, y: p.y)
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.setLineWidth(w)
    ctx.setStrokeColor(c(255, 255, 255))
    ctx.setShadow(offset: .zero, blur: 18, color: c(190, 225, 255, 0.9))
    let path = CGMutablePath()
    for i in 0..<6 {
        let t = CGAffineTransform(rotationAngle: CGFloat(i) * .pi / 3)
        path.move(to: .zero, transform: t)
        path.addLine(to: CGPoint(x: 0, y: R), transform: t)
        for (f, len) in [(0.45, 0.30), (0.72, 0.22)] as [(CGFloat, CGFloat)] {
            let b = CGPoint(x: 0, y: R * f)
            path.move(to: CGPoint(x: -R * len * 0.87, y: R * (f + len * 0.5)), transform: t)
            path.addLine(to: b, transform: t)
            path.addLine(to: CGPoint(x: R * len * 0.87, y: R * (f + len * 0.5)), transform: t)
        }
    }
    ctx.addPath(path); ctx.strokePath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.setFillColor(c(255, 255, 255))
    ctx.fillEllipse(in: CGRect(x: -w * 0.9, y: -w * 0.9, width: w * 1.8, height: w * 1.8))
    ctx.restoreGState()
}
snowflake(center: CGPoint(x: 735, y: 745), radius: 125, width: 18)
snowflake(center: CGPoint(x: 245, y: 790), radius: 50, width: 9)

// --- Яблоко ---
let ax: CGFloat = 470, ay: CGFloat = 470, s: CGFloat = 190
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ax + x * s, y: ay + y * s) }
let apple = CGMutablePath()
apple.move(to: P(0, 0.70))
apple.addCurve(to: P(0.55, 0.92), control1: P(0.15, 0.86), control2: P(0.35, 0.96))
apple.addCurve(to: P(1.0, 0.30), control1: P(0.86, 0.88), control2: P(1.03, 0.62))
apple.addCurve(to: P(0.45, -0.92), control1: P(0.98, -0.25), control2: P(0.76, -0.86))
apple.addCurve(to: P(0, -0.84), control1: P(0.25, -0.97), control2: P(0.12, -0.87))
apple.addCurve(to: P(-0.45, -0.92), control1: P(-0.12, -0.87), control2: P(-0.25, -0.97))
apple.addCurve(to: P(-1.0, 0.30), control1: P(-0.76, -0.86), control2: P(-0.98, -0.25))
apple.addCurve(to: P(-0.55, 0.92), control1: P(-1.03, 0.62), control2: P(-0.86, 0.88))
apple.addCurve(to: P(0, 0.70), control1: P(-0.35, 0.96), control2: P(-0.15, 0.86))
apple.closeSubpath()

// черенок
ctx.saveGState()
ctx.setLineCap(.round); ctx.setLineWidth(22)
ctx.setStrokeColor(c(110, 70, 40))
let stem = CGMutablePath()
stem.move(to: P(0, 0.66)); stem.addQuadCurve(to: P(0.12, 1.10), control: P(-0.02, 0.95))
ctx.addPath(stem); ctx.strokePath()
ctx.restoreGState()

// листик
ctx.saveGState()
ctx.translateBy(x: P(0.36, 1.06).x, y: P(0.36, 1.06).y)
ctx.rotate(by: 0.45)
let leaf = CGMutablePath()
leaf.move(to: CGPoint(x: -58, y: 0))
leaf.addQuadCurve(to: CGPoint(x: 58, y: 0), control: CGPoint(x: 0, y: 46))
leaf.addQuadCurve(to: CGPoint(x: -58, y: 0), control: CGPoint(x: 0, y: -46))
ctx.addPath(leaf); ctx.clip()
ctx.drawLinearGradient(grad([c(140, 215, 90), c(40, 140, 60)], [0, 1]),
                       start: CGPoint(x: 0, y: 30), end: CGPoint(x: 0, y: -30), options: [])
ctx.setStrokeColor(c(30, 110, 50, 0.8)); ctx.setLineWidth(4)
ctx.move(to: CGPoint(x: -50, y: 0)); ctx.addLine(to: CGPoint(x: 50, y: 0)); ctx.strokePath()
ctx.restoreGState()

// тело яблока
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: c(0, 0, 40, 0.45))
ctx.addPath(apple); ctx.setFillColor(c(190, 20, 35)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(apple); ctx.clip()
ctx.drawRadialGradient(grad([c(255, 110, 100), c(225, 35, 45), c(140, 10, 25)], [0, 0.5, 1]),
                       startCenter: P(-0.35, 0.35), startRadius: 0,
                       endCenter: P(0.1, -0.1), endRadius: s * 1.35, options: [.drawsAfterEndLocation])
// блик
ctx.drawRadialGradient(grad([c(255, 255, 255, 0.75), c(255, 255, 255, 0)], [0, 1]),
                       startCenter: P(-0.52, 0.42), startRadius: 0,
                       endCenter: P(-0.52, 0.42), endRadius: s * 0.32, options: [])

// снежная шапка на яблоке
let cap = CGMutablePath()
cap.move(to: P(-1.1, 1.2))
cap.addLine(to: P(-1.1, 0.45))
let drips: [(CGFloat, CGFloat)] = [(-0.85, 0.40), (-0.62, 0.52), (-0.40, 0.30), (-0.18, 0.50),
                                   (0.05, 0.42), (0.28, 0.56), (0.48, 0.34), (0.70, 0.52), (0.92, 0.42), (1.1, 0.5)]
var prev = P(-1.1, 0.45)
for (x, y) in drips {
    let p = P(x, y)
    cap.addCurve(to: p, control1: CGPoint(x: prev.x + 0.02 * s, y: prev.y - 0.16 * s), control2: CGPoint(x: p.x - 0.02 * s, y: p.y - 0.16 * s))
    prev = p
}
cap.addLine(to: P(1.1, 1.2)); cap.closeSubpath()
ctx.addPath(cap); ctx.clip()
ctx.drawLinearGradient(grad([c(255, 255, 255), c(215, 232, 255)], [0, 1]),
                       start: P(0, 1.0), end: P(0, 0.3), options: [])
ctx.restoreGState()

// --- Сугроб внизу ---
let drift = CGMutablePath()
drift.move(to: CGPoint(x: 80, y: 80))
drift.addLine(to: CGPoint(x: 80, y: 330))
drift.addCurve(to: CGPoint(x: 470, y: 345), control1: CGPoint(x: 200, y: 400), control2: CGPoint(x: 330, y: 300))
drift.addCurve(to: CGPoint(x: 944, y: 380), control1: CGPoint(x: 620, y: 395), control2: CGPoint(x: 800, y: 440))
drift.addLine(to: CGPoint(x: 944, y: 80)); drift.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 20, color: c(20, 40, 100, 0.35))
ctx.addPath(drift); ctx.setFillColor(c(235, 244, 255)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(drift); ctx.clip()
ctx.drawLinearGradient(grad([c(255, 255, 255), c(196, 220, 250)], [0, 1]),
                       start: CGPoint(x: 512, y: 420), end: CGPoint(x: 512, y: 100), options: [])
// искорки на снегу
for _ in 0..<26 {
    let x = 110 + rnd() * 800, y = 120 + rnd() * 200, r = 2 + rnd() * 3
    ctx.setFillColor(c(255, 255, 255, 0.95))
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    ctx.setFillColor(c(150, 190, 240, 0.5))
    ctx.fillEllipse(in: CGRect(x: x - r + 3, y: y - r - 4, width: 2 * r, height: 2 * r))
}
ctx.restoreGState()

ctx.restoreGState() // плитка

// тонкая светлая обводка плитки
ctx.addPath(tilePath); ctx.setStrokeColor(c(255, 255, 255, 0.18)); ctx.setLineWidth(3); ctx.strokePath()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("saved \(out)")
