import AppKit
import SpriteKit

/// Снежный гномик собственного дизайна: круглое жёлтое тельце, пушистая борода из снега,
/// высокий вязаный колпак с помпоном, круглые очки, варежки и валенки.
/// Начало координат — между валенками, смотрит вправо (для взгляда влево `facing = -1`).
final class Gnome {
    let node = SKNode()
    let body = SKNode()
    let armL = SKNode()
    let armR = SKNode()
    private let bootL: SKShapeNode
    private let bootR: SKShapeNode

    var facing: CGFloat = 1 { didSet { node.xScale = facing } }

    // Движение
    var p = CGPoint.zero
    var v = CGVector.zero
    /// На чём стоит; nil — в прыжке или падает.
    var on: SurfaceKey?
    /// x от левого края поверхности, на которой стоит.
    var off: CGFloat = 0
    var plan: [GnomeStep] = []
    var t: CGFloat = 0
    var started = false
    var walk: CGFloat = CGFloat.random(in: 0...6)
    var stun: CGFloat = 0
    var speed = CGFloat.random(in: 100...140)
    var smashOnLand = false
    var done = false

    private static let yellow = NSColor(calibratedRed: 1, green: 0.83, blue: 0.2, alpha: 1)
    private static let yellowRim = NSColor(calibratedRed: 0.85, green: 0.6, blue: 0.08, alpha: 1)
    private static let felt = NSColor(calibratedRed: 0.35, green: 0.22, blue: 0.15, alpha: 1)
    private static let snow = NSColor(calibratedRed: 0.97, green: 0.98, blue: 1, alpha: 1)

    static let hatColors: [NSColor] = [
        NSColor(calibratedRed: 0.86, green: 0.16, blue: 0.2, alpha: 1),
        NSColor(calibratedRed: 0.16, green: 0.58, blue: 0.32, alpha: 1),
        NSColor(calibratedRed: 0.2, green: 0.42, blue: 0.88, alpha: 1),
        NSColor(calibratedRed: 0.55, green: 0.28, blue: 0.8, alpha: 1),
        NSColor(calibratedRed: 0.95, green: 0.5, blue: 0.12, alpha: 1),
    ]

    private static func ellipse(_ w: CGFloat, _ h: CGFloat, _ c: NSColor, at p: CGPoint) -> SKShapeNode {
        let n = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
        n.position = p
        n.fillColor = c
        n.strokeColor = .clear
        return n
    }

    init(hat: NSColor) {
        bootL = Gnome.ellipse(9, 5.5, Gnome.felt, at: CGPoint(x: -4, y: 2.5))
        bootR = Gnome.ellipse(9, 5.5, Gnome.felt, at: CGPoint(x: 4.5, y: 2.5))
        node.addChild(bootL)
        node.addChild(bootR)
        node.addChild(body)

        // ручки с варежками (за телом)
        for (arm, x) in [(armL, CGFloat(-9)), (armR, CGFloat(9))] {
            arm.position = CGPoint(x: x, y: 14)
            arm.zPosition = -1
            let mitt = Gnome.ellipse(6, 6, hat, at: CGPoint(x: x < 0 ? -2 : 2, y: -4))
            arm.addChild(mitt)
            body.addChild(arm)
        }
        let torso = SKShapeNode(ellipseOf: CGSize(width: 21, height: 23))
        torso.position = CGPoint(x: 0, y: 13)
        torso.fillColor = Gnome.yellow
        torso.strokeColor = Gnome.yellowRim
        torso.lineWidth = 1
        body.addChild(torso)
        // борода из снега
        let beard = SKNode()
        beard.addChild(Gnome.ellipse(15, 12, Gnome.snow, at: CGPoint(x: 0.5, y: 10)))
        beard.addChild(Gnome.ellipse(8, 8, Gnome.snow, at: CGPoint(x: -4, y: 13)))
        beard.addChild(Gnome.ellipse(8, 8, Gnome.snow, at: CGPoint(x: 5, y: 13)))
        beard.addChild(Gnome.ellipse(7, 7, Gnome.snow, at: CGPoint(x: 0.5, y: 5.5)))
        body.addChild(beard)
        // круглые очки
        let rim = NSColor(calibratedWhite: 0.15, alpha: 1)
        for x: CGFloat in [-3.6, 3.8] {
            let lens = SKShapeNode(circleOfRadius: 3.3)
            lens.position = CGPoint(x: x, y: 19.5)
            lens.fillColor = NSColor(calibratedRed: 0.8, green: 0.92, blue: 1, alpha: 0.95)
            lens.strokeColor = rim
            lens.lineWidth = 1.1
            body.addChild(lens)
            body.addChild(Gnome.ellipse(2.2, 2.4, NSColor(calibratedWhite: 0.05, alpha: 1), at: CGPoint(x: x + 0.7, y: 19.3)))
        }
        let bridge = CGMutablePath()
        bridge.move(to: CGPoint(x: -0.4, y: 20))
        bridge.addLine(to: CGPoint(x: 0.6, y: 20))
        let bridgeNode = SKShapeNode(path: bridge)
        bridgeNode.strokeColor = rim
        bridgeNode.lineWidth = 1.1
        body.addChild(bridgeNode)
        // нос картошкой
        body.addChild(Gnome.ellipse(5.5, 4.8, NSColor(calibratedRed: 1, green: 0.58, blue: 0.52, alpha: 1), at: CGPoint(x: 1, y: 16)))
        // колпак
        let cone = CGMutablePath()
        cone.move(to: CGPoint(x: -10, y: 22))
        cone.addLine(to: CGPoint(x: 10, y: 22))
        cone.addQuadCurve(to: CGPoint(x: 7, y: 43), control: CGPoint(x: 9, y: 33))
        cone.addQuadCurve(to: CGPoint(x: -10, y: 22), control: CGPoint(x: -5, y: 35))
        cone.closeSubpath()
        let hatNode = SKShapeNode(path: cone)
        hatNode.fillColor = hat
        hatNode.strokeColor = hat.blended(withFraction: 0.35, of: .black) ?? hat
        hatNode.lineWidth = 0.8
        body.addChild(hatNode)
        let stripe = SKShapeNode(rect: CGRect(x: -6.5, y: 30, width: 13, height: 2.4), cornerRadius: 1)
        stripe.fillColor = NSColor(calibratedWhite: 1, alpha: 0.55)
        stripe.strokeColor = .clear
        stripe.zRotation = 0.1
        body.addChild(stripe)
        let brim = SKShapeNode(rect: CGRect(x: -11.5, y: 20, width: 23, height: 5), cornerRadius: 2.5)
        brim.fillColor = Gnome.snow
        brim.strokeColor = .clear
        body.addChild(brim)
        body.addChild(Gnome.ellipse(6.5, 6.5, Gnome.snow, at: CGPoint(x: 7.5, y: 43)))
        node.setScale(1.05)
    }

    func rest() {
        body.zRotation = 0
        body.position = .zero
        bootL.position.y = 2.5
        bootR.position.y = 2.5
        armL.zRotation = 0
        armR.zRotation = 0
    }

    func waddle(_ phase: CGFloat) {
        let s = sin(phase)
        body.zRotation = s * 0.12
        body.position.y = abs(s) * 2
        bootL.position.y = 2.5 + max(0, s) * 3.5
        bootR.position.y = 2.5 + max(0, -s) * 3.5
        armL.zRotation = -max(0, s) * 0.6
        armR.zRotation = max(0, -s) * 0.6
    }

    func airPose() {
        body.zRotation = 0
        bootL.position.y = 5
        bootR.position.y = 5
        armL.zRotation = -2.2
        armR.zRotation = 2.2
    }

    /// Руки вверх, `k` от 0 до 1.
    func cheer(_ k: CGFloat) {
        armL.zRotation = -2.4 * k
        armR.zRotation = 2.4 * k
    }
}

enum GnomeStep {
    case wait(CGFloat)
    /// Дойти до x (координаты сцены) по тому, на чём стоит.
    case walk(CGFloat)
    /// Прыгнуть на поверхность, в точку с x = off от её левого края.
    case jump(SurfaceKey, CGFloat)
    case throwAt(Int)
    case pushNearest
    /// Прыгнуть на снеговика и разнести его.
    case smash
    case cheer(CGFloat)
    case say([String])
    case exit
}

/// Компания гномиков, которая прибежала на экран.
final class GnomeCrew {
    enum Kind { case parkour, snowballFight, smash, shove }
    let kind: Kind
    var gnomes: [Gnome] = []
    var balls: [(node: SKSpriteNode, p: CGPoint, v: CGVector, from: Int)] = []
    weak var snowman: SnowBody?
    let exitDir: CGFloat
    var age: CGFloat = 0

    init(kind: Kind, exitDir: CGFloat) {
        self.kind = kind
        self.exitDir = exitDir
    }
}
