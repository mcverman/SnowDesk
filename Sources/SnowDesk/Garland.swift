import AppKit
import SpriteKit

/// Гирлянда под строкой меню. Мигание считается вручную каждый кадр, чтобы режим,
/// скорость и яркость менялись на лету.
final class Garland {
    let node = SKNode()
    private var bulbs: [(glow: SKSpriteNode, glass: SKShapeNode, phase: CGFloat, freq: CGFloat)] = []
    private var mode = 1
    private var speed: CGFloat = 1
    private var brightness: CGFloat = 0.75
    private var clock: CGFloat = 0

    static let wireColor = NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.14, alpha: 1)

    static func colors(scheme: Int) -> [NSColor] {
        func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor { NSColor(calibratedRed: r, green: g, blue: b, alpha: 1) }
        switch scheme {
        case 1: return [c(1, 0.86, 0.6), c(1, 0.78, 0.48), c(1, 0.92, 0.72)]
        case 2: return [c(0.55, 0.82, 1), c(0.85, 0.95, 1), c(0.35, 0.62, 1)]
        case 3: return [c(1, 0.18, 0.22), c(0.2, 0.85, 0.35), c(1, 0.95, 0.9)]
        case 4: return [c(1, 0.76, 0.22), c(1, 0.86, 0.45), c(0.95, 0.62, 0.15)]
        case 5: return [c(1, 0.4, 0.75), c(0.7, 0.4, 1), c(1, 0.65, 0.9), c(0.5, 0.45, 1)]
        default: return [c(1, 0.25, 0.3), c(1, 0.8, 0.2), c(0.3, 0.9, 0.4), c(0.3, 0.6, 1), c(1, 0.45, 0.85)]
        }
    }

    init(width: CGFloat, y0: CGFloat, scheme: Int) {
        node.zPosition = 5
        let span: CGFloat = 150, sag: CGFloat = 18
        let wire = CGMutablePath()
        wire.move(to: CGPoint(x: 0, y: y0))
        let colors = Garland.colors(scheme: scheme)
        var x: CGFloat = 0
        var n = 0
        while x < width {
            let p0 = CGPoint(x: x, y: y0)
            let p1 = CGPoint(x: x + span, y: y0)
            let c = CGPoint(x: x + span / 2, y: y0 - sag * 2)
            wire.addQuadCurve(to: p1, control: c)
            for k in 1...3 {
                let t = CGFloat(k) / 4, u = 1 - t
                let pt = CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p1.x,
                                 y: u * u * p0.y + 2 * u * t * c.y + t * t * p1.y)
                addBulb(at: pt, color: colors[n % colors.count])
                n += 1
            }
            x += span
        }
        let wireNode = SKShapeNode(path: wire)
        wireNode.strokeColor = Garland.wireColor
        wireNode.lineWidth = 1.6
        wireNode.zPosition = -1
        node.addChild(wireNode)
    }

    private func addBulb(at p: CGPoint, color: NSColor) {
        let bulb = SKNode()
        bulb.position = p
        let socket = SKShapeNode(rect: CGRect(x: -2.5, y: -4, width: 5, height: 5), cornerRadius: 1)
        socket.fillColor = Garland.wireColor
        socket.strokeColor = .clear
        bulb.addChild(socket)
        let glow = SKSpriteNode(texture: Tex.soft)
        glow.size = CGSize(width: 30, height: 30)
        glow.color = color
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.position = CGPoint(x: 0, y: -10)
        let glass = SKShapeNode(ellipseOf: CGSize(width: 7, height: 12))
        glass.fillColor = color
        glass.strokeColor = .clear
        glass.position = CGPoint(x: 0, y: -10)
        bulb.addChild(glow)
        bulb.addChild(glass)
        node.addChild(bulb)
        bulbs.append((glow, glass, CGFloat.random(in: 0...(2 * .pi)), CGFloat.random(in: 0.7...1.6)))
    }

    func configure(mode: Int, speed: CGFloat, brightness: CGFloat) {
        self.mode = mode
        self.speed = speed
        self.brightness = brightness
    }

    private static func smooth(_ a: CGFloat, _ b: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    func update(dt: CGFloat) {
        clock += dt * speed
        let t = clock
        for (i, b) in bulbs.enumerated() {
            let v: CGFloat
            switch mode {
            case 0: // горит постоянно
                v = 1
            case 1: // мерцание: каждая лампочка вспыхивает в своём ритме
                v = 0.25 + 0.75 * Garland.smooth(-0.3, 0.3, sin(t * 2.2 * b.freq + b.phase))
            case 2: // бегущие огни
                let step = Int((t * 5).rounded(.down))
                v = (i % 3 == step % 3) ? 1 : 0.15
            case 3: // дыхание: все вместе плавно
                v = 0.2 + 0.8 * (0.5 + 0.5 * sin(t * 1.8))
            case 4: // попеременно чётные и нечётные
                let step = Int((t * 1.6).rounded(.down))
                v = (i % 2 == step % 2) ? 1 : 0.15
            default: // волна
                v = 0.15 + 0.85 * (0.5 + 0.5 * sin(t * 3.5 - CGFloat(i) * 0.45))
            }
            let lit = v * brightness
            b.glow.alpha = 0.8 * lit
            b.glass.alpha = 0.35 + 0.65 * lit
        }
    }
}
