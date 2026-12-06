import AppKit
import SpriteKit

/// Все текстуры рисуются кодом — никаких файлов-ассетов.
enum Tex {
    static let soft: SKTexture = make(64) { ctx, s in
        let c = CGPoint(x: s / 2, y: s / 2)
        let colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                      CGColor(red: 1, green: 1, blue: 1, alpha: 0.6),
                      CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1])!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: s / 2, options: [])
    }

    static let crystal: SKTexture = make(64) { ctx, s in
        let c = CGPoint(x: s / 2, y: s / 2)
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.setLineWidth(s * 0.055)
        ctx.setLineCap(.round)
        let arm = s * 0.44
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3
            let dir = CGPoint(x: cos(a), y: sin(a))
            ctx.move(to: c)
            ctx.addLine(to: CGPoint(x: c.x + dir.x * arm, y: c.y + dir.y * arm))
            for f: CGFloat in [0.45, 0.7] {
                let base = CGPoint(x: c.x + dir.x * arm * f, y: c.y + dir.y * arm * f)
                for side: CGFloat in [-1, 1] {
                    let b = a + side * .pi / 4
                    let len = arm * (f == 0.45 ? 0.32 : 0.22)
                    ctx.move(to: base)
                    ctx.addLine(to: CGPoint(x: base.x + cos(b) * len, y: base.y + sin(b) * len))
                }
            }
        }
        ctx.strokePath()
    }

    static let ball: SKTexture = make(128) { ctx, s in
        let rect = CGRect(x: 2, y: 2, width: s - 4, height: s - 4)
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()
        let colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                      CGColor(red: 0.93, green: 0.96, blue: 1, alpha: 1),
                      CGColor(red: 0.74, green: 0.82, blue: 0.93, alpha: 1)] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: s * 0.38, y: s * 0.64), startRadius: 0,
                               endCenter: CGPoint(x: s / 2, y: s / 2), endRadius: s / 2,
                               options: [.drawsAfterEndLocation])
        ctx.restoreGState()
        ctx.setStrokeColor(CGColor(red: 0.68, green: 0.77, blue: 0.9, alpha: 0.8))
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: rect)
    }

    static let splat: SKTexture = make(96) { ctx, s in
        ctx.setFillColor(CGColor(red: 0.98, green: 0.99, blue: 1, alpha: 0.95))
        let c = CGPoint(x: s / 2, y: s / 2)
        ctx.fillEllipse(in: CGRect(x: c.x - s * 0.22, y: c.y - s * 0.2, width: s * 0.44, height: s * 0.4))
        for k in 0..<9 {
            let a = CGFloat(k) / 9 * 2 * .pi + CGFloat(k % 3) * 0.3
            let dist = s * (0.2 + CGFloat((k * 7) % 5) * 0.045)
            let r = s * (0.05 + CGFloat((k * 3) % 4) * 0.025)
            let p = CGPoint(x: c.x + cos(a) * dist, y: c.y + sin(a) * dist)
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }
    }

    private static func make(_ size: CGFloat, _ draw: @escaping (CGContext, CGFloat) -> Void) -> SKTexture {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            draw(ctx, size)
            return true
        }
        return SKTexture(image: img)
    }
}
