import AppKit
import SpriteKit

enum SurfaceKey: Hashable {
    case ground
    case window(Int)
}

enum BodyRole { case plain, head, torso, base }

/// На чём лежит ком: ни на чём (летит), на поверхности (окно/земля) или на другом коме.
enum Support {
    case none
    case surface(SurfaceKey, CGFloat)   // смещение по x от левого края поверхности
    case body(SnowBody, CGFloat)        // смещение по x от центра нижнего кома
}

/// Снежный ком. Несколько комов друг на друге автоматически становятся снеговиком.
final class SnowBody {
    let node = SKNode()
    let ball = SKSpriteNode(texture: Tex.ball)
    let deco = SKNode()
    var hatNode: SKNode?

    var p: CGPoint
    var v = CGVector.zero
    var r: CGFloat {
        didSet {
            ball.size = CGSize(width: r * 2.1, height: r * 2.1)
            if role != .plain && abs(r - oldValue) > 0.5 { rebuildDeco() }
        }
    }
    var support: Support = .none
    var held = false
    private(set) var role: BodyRole = .plain
    var hat = Int.random(in: 0...3)
    let noseDir: CGFloat = Bool.random() ? 1 : -1
    let scarfColor: NSColor = [
        NSColor(calibratedRed: 0.86, green: 0.15, blue: 0.2, alpha: 1),
        NSColor(calibratedRed: 0.15, green: 0.55, blue: 0.3, alpha: 1),
        NSColor(calibratedRed: 0.2, green: 0.4, blue: 0.85, alpha: 1),
        NSColor(calibratedRed: 0.95, green: 0.6, blue: 0.1, alpha: 1),
    ].randomElement()!

    init(position: CGPoint, radius: CGFloat) {
        p = position
        r = radius
        ball.size = CGSize(width: radius * 2.1, height: radius * 2.1)
        deco.zPosition = 1
        node.addChild(ball)
        node.addChild(deco)
        node.position = position
    }

    var isFree: Bool {
        if case .none = support { return true }
        return false
    }

    var below: SnowBody? {
        if case .body(let b, _) = support { return b }
        return nil
    }

    func setRole(_ newRole: BodyRole) {
        guard newRole != role else { return }
        role = newRole
        rebuildDeco()
    }

    /// Надевает новую шапку (4 — шапка Деда Мороза).
    func putHat(_ type: Int) {
        hat = type
        if role == .head { rebuildDeco() }
    }

    func wobble() {
        node.removeAction(forKey: "wobble")
        node.run(.sequence([
            .rotate(toAngle: 0.18, duration: 0.07),
            .rotate(toAngle: -0.12, duration: 0.1),
            .rotate(toAngle: 0.05, duration: 0.08),
            .rotate(toAngle: 0, duration: 0.08),
        ]), withKey: "wobble")
    }

    /// Сбивает шапку снежком. Возвращает true, если шапка была.
    func knockHat(into layer: SKNode, direction: CGFloat) -> Bool {
        guard role == .head, let h = hatNode else { return false }
        h.move(toParent: layer)
        hatNode = nil
        hat = 0
        h.run(.sequence([
            .group([.moveBy(x: direction * 70, y: 90, duration: 0.35),
                    .rotate(byAngle: -direction * 2.5, duration: 0.35)]),
            .group([.moveBy(x: direction * 60, y: -500, duration: 1.0),
                    .rotate(byAngle: -direction * 3, duration: 1.0),
                    .fadeOut(withDuration: 1.0)]),
            .removeFromParent(),
        ]))
        return true
    }

    // MARK: - Украшения

    private static let coal = NSColor(calibratedWhite: 0.1, alpha: 1)
    private static let stick = NSColor(calibratedRed: 0.38, green: 0.25, blue: 0.14, alpha: 1)

    private func circle(_ x: CGFloat, _ y: CGFloat, _ rad: CGFloat, _ color: NSColor) -> SKShapeNode {
        let n = SKShapeNode(circleOfRadius: max(0.8, rad))
        n.position = CGPoint(x: x, y: y)
        n.fillColor = color
        n.strokeColor = .clear
        n.lineWidth = 0
        return n
    }

    private func shape(_ path: CGPath, fill: NSColor, stroke: NSColor = .clear, width: CGFloat = 0) -> SKShapeNode {
        let n = SKShapeNode(path: path)
        n.fillColor = fill
        n.strokeColor = stroke
        n.lineWidth = width
        return n
    }

    func rebuildDeco() {
        deco.removeAllChildren()
        hatNode = nil
        let R = r
        switch role {
        case .plain:
            break
        case .head:
            // глаза-угольки
            deco.addChild(circle(-0.3 * R, 0.22 * R, 0.1 * R, SnowBody.coal))
            deco.addChild(circle(0.3 * R, 0.22 * R, 0.1 * R, SnowBody.coal))
            deco.addChild(circle(-0.27 * R, 0.26 * R, 0.03 * R, .white))
            deco.addChild(circle(0.33 * R, 0.26 * R, 0.03 * R, .white))
            // румянец
            deco.addChild(circle(-0.52 * R, -0.08 * R, 0.13 * R,
                                 NSColor(calibratedRed: 1, green: 0.5, blue: 0.6, alpha: 0.35)))
            deco.addChild(circle(0.52 * R, -0.08 * R, 0.13 * R,
                                 NSColor(calibratedRed: 1, green: 0.5, blue: 0.6, alpha: 0.35)))
            // нос-морковка
            let nose = CGMutablePath()
            nose.move(to: CGPoint(x: 0, y: 0.1 * R))
            nose.addLine(to: CGPoint(x: 0, y: -0.08 * R))
            nose.addLine(to: CGPoint(x: noseDir * 0.8 * R, y: -0.03 * R))
            nose.closeSubpath()
            deco.addChild(shape(nose, fill: NSColor(calibratedRed: 1, green: 0.55, blue: 0.1, alpha: 1),
                                stroke: NSColor(calibratedRed: 0.85, green: 0.4, blue: 0.05, alpha: 1), width: 1))
            // улыбка
            for k in 0..<5 {
                let a = CGFloat.pi * (1.2 + 0.15 * CGFloat(k))
                deco.addChild(circle(0.45 * R * cos(a), -0.02 * R + 0.45 * R * sin(a), 0.05 * R, SnowBody.coal))
            }
            // шарф
            let scarf = SKShapeNode(rect: CGRect(x: -0.75 * R, y: -0.98 * R, width: 1.5 * R, height: 0.26 * R),
                                    cornerRadius: 0.1 * R)
            scarf.fillColor = scarfColor
            scarf.strokeColor = .clear
            deco.addChild(scarf)
            let tail = SKShapeNode(rect: CGRect(x: 0, y: -0.6 * R, width: 0.24 * R, height: 0.6 * R),
                                   cornerRadius: 0.08 * R)
            tail.fillColor = scarfColor
            tail.strokeColor = .clear
            tail.position = CGPoint(x: -noseDir * 0.35 * R, y: -0.85 * R)
            tail.zRotation = noseDir * 0.25
            deco.addChild(tail)
            // шапка
            if let h = makeHat(R) {
                h.zRotation = CGFloat.random(in: -0.15...0.15)
                deco.addChild(h)
                hatNode = h
            }
        case .torso:
            for side: CGFloat in [-1, 1] {
                let arm = CGMutablePath()
                arm.move(to: CGPoint(x: side * 0.8 * R, y: 0.15 * R))
                arm.addLine(to: CGPoint(x: side * 1.75 * R, y: 0.8 * R))
                arm.move(to: CGPoint(x: side * 1.35 * R, y: 0.52 * R))
                arm.addLine(to: CGPoint(x: side * 1.45 * R, y: 0.95 * R))
                arm.move(to: CGPoint(x: side * 1.55 * R, y: 0.66 * R))
                arm.addLine(to: CGPoint(x: side * 1.9 * R, y: 0.7 * R))
                let n = shape(arm, fill: .clear, stroke: SnowBody.stick, width: max(2, 0.08 * R))
                n.lineCap = .round
                n.zPosition = -2
                deco.addChild(n)
            }
            for y: CGFloat in [0.4, 0.05, -0.3] {
                deco.addChild(circle(0, y * R, 0.085 * R, SnowBody.coal))
            }
        case .base:
            for y: CGFloat in [0.35, -0.05] {
                deco.addChild(circle(0, y * R, 0.075 * R, SnowBody.coal))
            }
        }
    }

    private func makeHat(_ R: CGFloat) -> SKNode? {
        let h = SKNode()
        h.zPosition = 1
        switch hat {
        case 1: // цилиндр
            let black = NSColor(calibratedWhite: 0.1, alpha: 1)
            let brim = SKShapeNode(rect: CGRect(x: -0.72 * R, y: 0.72 * R, width: 1.44 * R, height: 0.13 * R),
                                   cornerRadius: 0.05 * R)
            brim.fillColor = black; brim.strokeColor = .clear
            let crown = SKShapeNode(rect: CGRect(x: -0.45 * R, y: 0.8 * R, width: 0.9 * R, height: 0.78 * R))
            crown.fillColor = black; crown.strokeColor = .clear
            let band = SKShapeNode(rect: CGRect(x: -0.45 * R, y: 0.85 * R, width: 0.9 * R, height: 0.14 * R))
            band.fillColor = scarfColor; band.strokeColor = .clear
            h.addChild(crown); h.addChild(brim); h.addChild(band)
        case 2: // шапка с помпоном
            let cap = CGMutablePath()
            cap.addArc(center: CGPoint(x: 0, y: 0.6 * R), radius: 0.72 * R, startAngle: 0, endAngle: .pi, clockwise: false)
            cap.closeSubpath()
            h.addChild(shape(cap, fill: scarfColor))
            let band = SKShapeNode(rect: CGRect(x: -0.78 * R, y: 0.5 * R, width: 1.56 * R, height: 0.22 * R),
                                   cornerRadius: 0.1 * R)
            band.fillColor = NSColor(calibratedWhite: 0.96, alpha: 1); band.strokeColor = .clear
            h.addChild(band)
            h.addChild(circle(0, 1.36 * R, 0.18 * R, NSColor(calibratedWhite: 0.97, alpha: 1)))
        case 4: // шапка Деда Мороза
            h.addChild(SnowBody.santaHat(R))
        case 3: // ведро
            let bucket = CGMutablePath()
            bucket.move(to: CGPoint(x: -0.62 * R, y: 0.66 * R))
            bucket.addLine(to: CGPoint(x: 0.62 * R, y: 0.66 * R))
            bucket.addLine(to: CGPoint(x: 0.45 * R, y: 1.3 * R))
            bucket.addLine(to: CGPoint(x: -0.45 * R, y: 1.3 * R))
            bucket.closeSubpath()
            h.addChild(shape(bucket, fill: NSColor(calibratedRed: 0.55, green: 0.6, blue: 0.68, alpha: 1),
                             stroke: NSColor(calibratedRed: 0.4, green: 0.45, blue: 0.52, alpha: 1), width: 1.5))
        default:
            return nil
        }
        return h
    }

    /// Красный колпак с помпоном. Его же носит в лапах пингвин.
    static func santaHat(_ R: CGFloat) -> SKNode {
        let h = SKNode()
        let red = NSColor(calibratedRed: 0.86, green: 0.1, blue: 0.16, alpha: 1)
        let white = NSColor(calibratedWhite: 0.97, alpha: 1)
        let cap = CGMutablePath()
        cap.move(to: CGPoint(x: -0.68 * R, y: 0.66 * R))
        cap.addQuadCurve(to: CGPoint(x: 0.95 * R, y: 1.25 * R), control: CGPoint(x: -0.15 * R, y: 2.0 * R))
        cap.addQuadCurve(to: CGPoint(x: 0.68 * R, y: 0.66 * R), control: CGPoint(x: 0.45 * R, y: 1.25 * R))
        cap.closeSubpath()
        let capNode = SKShapeNode(path: cap)
        capNode.fillColor = red
        capNode.strokeColor = NSColor(calibratedRed: 0.6, green: 0.05, blue: 0.1, alpha: 1)
        capNode.lineWidth = 1
        h.addChild(capNode)
        let band = SKShapeNode(rect: CGRect(x: -0.8 * R, y: 0.52 * R, width: 1.6 * R, height: 0.26 * R),
                               cornerRadius: 0.12 * R)
        band.fillColor = white
        band.strokeColor = .clear
        h.addChild(band)
        let pom = SKShapeNode(circleOfRadius: max(1, 0.17 * R))
        pom.position = CGPoint(x: 0.95 * R, y: 1.22 * R)
        pom.fillColor = white
        pom.strokeColor = .clear
        h.addChild(pom)
        return h
    }
}
