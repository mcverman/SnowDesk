import AppKit
import SpriteKit

/// Пингвин, нарисованный кодом. Начало координат — между лапами, смотрит вправо
/// (для взгляда влево `facing = -1`).
final class Penguin {
    let node = SKNode()
    /// Всё, кроме лап: качается при ходьбе и наклоняется.
    let body = SKNode()
    let flipperL = SKNode()
    let flipperR = SKNode()
    /// Что пингвин держит над головой.
    let carry = SKNode()
    private let footL: SKShapeNode
    private let footR: SKShapeNode

    var facing: CGFloat = 1 { didSet { node.xScale = facing } }

    private static let dark = NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.21, alpha: 1)
    private static let darker = NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.14, alpha: 1)
    private static let orange = NSColor(calibratedRed: 1, green: 0.6, blue: 0.1, alpha: 1)

    private static func ellipse(_ w: CGFloat, _ h: CGFloat, _ c: NSColor, at p: CGPoint) -> SKShapeNode {
        let n = SKShapeNode(ellipseOf: CGSize(width: w, height: h))
        n.position = p
        n.fillColor = c
        n.strokeColor = .clear
        return n
    }

    init() {
        footL = Penguin.ellipse(12, 5, Penguin.orange, at: CGPoint(x: -6, y: 2))
        footR = Penguin.ellipse(12, 5, Penguin.orange, at: CGPoint(x: 7, y: 2))
        node.addChild(footL)
        node.addChild(footR)
        node.addChild(body)

        for (f, x) in [(flipperL, CGFloat(-13)), (flipperR, CGFloat(13))] {
            f.position = CGPoint(x: x, y: 29)
            f.zPosition = -1
            let wing = Penguin.ellipse(8, 21, Penguin.darker, at: CGPoint(x: 0, y: -9))
            f.addChild(wing)
            body.addChild(f)
        }
        body.addChild(Penguin.ellipse(31, 43, Penguin.dark, at: CGPoint(x: 0, y: 24)))
        body.addChild(Penguin.ellipse(21, 31, NSColor(calibratedWhite: 0.98, alpha: 1), at: CGPoint(x: 3, y: 19)))
        // глаза
        for x: CGFloat in [1, 10] {
            body.addChild(Penguin.ellipse(7, 8, .white, at: CGPoint(x: x, y: 35)))
            body.addChild(Penguin.ellipse(3.6, 4.4, NSColor(calibratedWhite: 0.05, alpha: 1), at: CGPoint(x: x + 1.2, y: 34.6)))
            body.addChild(Penguin.ellipse(1.3, 1.3, .white, at: CGPoint(x: x + 1.9, y: 35.8)))
        }
        // румянец
        for x: CGFloat in [-3, 15] {
            body.addChild(Penguin.ellipse(5, 3, NSColor(calibratedRed: 1, green: 0.5, blue: 0.6, alpha: 0.55),
                                          at: CGPoint(x: x, y: 29.5)))
        }
        // клюв
        let beak = CGMutablePath()
        beak.move(to: CGPoint(x: 4, y: 31))
        beak.addLine(to: CGPoint(x: 8, y: 26.5))
        beak.addLine(to: CGPoint(x: 12, y: 31))
        beak.closeSubpath()
        let beakNode = SKShapeNode(path: beak)
        beakNode.fillColor = Penguin.orange
        beakNode.strokeColor = NSColor(calibratedRed: 0.85, green: 0.42, blue: 0.05, alpha: 1)
        beakNode.lineWidth = 0.8
        body.addChild(beakNode)
        // шарфик
        let scarfColor = NSColor(calibratedRed: 0.2, green: 0.55, blue: 0.95, alpha: 1)
        let scarf = SKShapeNode(rect: CGRect(x: -14, y: 21.5, width: 28, height: 5), cornerRadius: 2.5)
        scarf.fillColor = scarfColor
        scarf.strokeColor = .clear
        body.addChild(scarf)
        let tail = SKShapeNode(rect: CGRect(x: -2, y: -11, width: 5, height: 12), cornerRadius: 2)
        tail.fillColor = scarfColor
        tail.strokeColor = .clear
        tail.position = CGPoint(x: -8, y: 23)
        tail.zRotation = 0.35
        body.addChild(tail)

        carry.position = CGPoint(x: 0, y: 47)
        body.addChild(carry)
        rest()
    }

    /// Ласты: 0 — опущены, 1 — подняты над головой.
    func arms(_ up: CGFloat) {
        let a = 0.3 + up * 2.2
        flipperL.zRotation = -a
        flipperR.zRotation = a
    }

    func rest() {
        body.zRotation = 0
        body.position = .zero
        footL.position.y = 2
        footR.position.y = 2
        arms(0)
    }

    /// Шаг вперевалку. `phase` растёт со временем.
    func waddle(_ phase: CGFloat, hurry: Bool = false) {
        let s = sin(phase)
        body.zRotation = s * (hurry ? 0.16 : 0.11)
        body.position.y = abs(s) * 1.5
        footL.position.y = 2 + max(0, s) * 3.5
        footR.position.y = 2 + max(0, -s) * 3.5
        let flap: CGFloat = hurry ? 0.5 : 0.15
        flipperL.zRotation = -0.3 - max(0, s) * flap
        flipperR.zRotation = 0.3 + max(0, -s) * flap
    }
}
