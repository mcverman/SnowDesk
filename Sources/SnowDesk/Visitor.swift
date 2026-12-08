import AppKit
import SpriteKit

/// Гость, который время от времени выбегает на экран: пингвин.
final class Visitor {
    enum Kind { case hug, hat, push, slide }
    enum Phase { case hopIn, approach, act, run, slide, standUp, walkOut, hopOut }

    let penguin = Penguin()
    let kind: Kind
    let key: SurfaceKey
    /// Положение по x от левого края поверхности.
    var off: CGFloat
    /// Куда идёт: +1 — вправо, −1 — влево.
    var dir: CGFloat
    var phase: Phase
    var t: CGFloat = 0
    var step: CGFloat = 0
    var speed: CGFloat = 0
    /// 0 — стоит, 1 — лежит на животе.
    var lie: CGFloat = 0
    var knocked: CGFloat = 0
    var pushAt: CGFloat = -1
    var hopFrom = CGPoint.zero
    weak var head: SnowBody?
    var hat: SKNode?
    private var fired = Set<Int>()

    init(kind: Kind, key: SurfaceKey, off: CGFloat, dir: CGFloat, phase: Phase) {
        self.kind = kind
        self.key = key
        self.off = off
        self.dir = dir
        self.phase = phase
    }

    func next(_ p: Phase) {
        phase = p
        t = 0
        fired.removeAll()
    }

    /// true ровно один раз, когда время фазы дошло до `at`.
    func once(_ id: Int, at: CGFloat) -> Bool {
        guard t >= at, !fired.contains(id) else { return false }
        fired.insert(id)
        return true
    }
}

extension SnowScene {
    var hasSnowmen: Bool { bodies.contains { $0.role == .head && !$0.node.isHidden } }
    var hasVisitor: Bool { visitor != nil }

    /// Зовёт пингвина. Возвращает false, если он уже здесь или ему некуда выйти.
    @discardableResult
    func summonVisitor() -> Bool {
        guard visitor == nil else { return false }
        var options: [(SnowBody, Surface, Drift.Span)] = []
        for h in bodies where h.role == .head && !h.node.isHidden {
            let r = root(h)
            guard !r.held, !h.held, case .surface(let key, let off) = r.support, let s = surfaces[key],
                  let sp = s.drift.span(containing: off), s.isGround || sp.limit > 60 else { continue }
            options.append((h, s, sp))
        }
        let kinds: [Visitor.Kind] = options.isEmpty ? [.slide] : [.hug, .hat, .push, .hug, .hat, .push, .slide]
        let kind = kinds.randomElement()!
        guard kind != .slide, let (head, s, sp) = options.randomElement() else { return startSlide() }

        let r = root(head)
        guard case .surface(_, let roff) = r.support else { return startSlide() }
        let gap = r.r + 16
        var sides: [CGFloat] = []
        if roff - gap - sp.x0 > 12 { sides.append(1) }     // подходит слева
        if sp.x1 - (roff + gap) > 12 { sides.append(-1) }  // подходит справа
        guard let dir = sides.randomElement() else { return startSlide() }

        let v: Visitor
        if s.isGround {
            v = Visitor(kind: kind, key: .ground, off: dir > 0 ? -30 : s.frame.width + 30, dir: dir, phase: .approach)
        } else {
            let edge = dir > 0 ? sp.x0 : sp.x1
            v = Visitor(kind: kind, key: s.key, off: edge + dir * 12, dir: dir, phase: .hopIn)
            v.hopFrom = CGPoint(x: s.frame.minX + edge - dir * 26, y: s.top - 34)
            v.penguin.node.alpha = 0
        }
        v.head = head
        if kind == .hat {
            let hat = SnowBody.santaHat(11)
            hat.position = CGPoint(x: 0, y: -6)
            v.penguin.carry.addChild(hat)
            v.hat = hat
        }
        start(v)
        return true
    }

    /// Пингвин разбегается и катится на животе по самому длинному сугробу.
    private func startSlide() -> Bool {
        var options: [(Surface, Drift.Span)] = []
        for s in active where (driftsOn || s.isGround) {
            for sp in s.drift.spans where sp.x1 - sp.x0 > 320 && (s.isGround || sp.limit > 60) {
                let mid = (sp.x0 + sp.x1) / 2
                if s.isGround || s.drift.height(atLocalX: mid) > 3 { options.append((s, sp)) }
            }
        }
        guard let (s, sp) = options.randomElement() else { return false }
        let dir: CGFloat = Bool.random() ? 1 : -1
        let v: Visitor
        if s.isGround {
            v = Visitor(kind: .slide, key: .ground, off: dir > 0 ? -30 : s.frame.width + 30, dir: dir, phase: .run)
        } else {
            let edge = dir > 0 ? sp.x0 : sp.x1
            v = Visitor(kind: .slide, key: s.key, off: edge + dir * 12, dir: dir, phase: .hopIn)
            v.hopFrom = CGPoint(x: s.frame.minX + edge - dir * 26, y: s.top - 34)
            v.penguin.node.alpha = 0
        }
        v.speed = 120
        start(v)
        return true
    }

    private func start(_ v: Visitor) {
        v.penguin.facing = v.dir
        v.penguin.node.zPosition = 5
        bodyLayer.addChild(v.penguin.node)
        visitor = v
        if let s = surfaces[v.key], v.phase != .hopIn { place(v, s) }
        if v.phase == .hopIn { v.penguin.node.position = v.hopFrom }
    }

    func dismissVisitor() {
        guard let v = visitor else { return }
        visitor = nil
        v.hat?.removeFromParent()
        v.penguin.node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
    }

    private func footY(_ s: Surface, _ off: CGFloat) -> CGFloat {
        let h = s.drift.height(atLocalX: off)
        let lim = s.drift.span(containing: off)?.limit ?? .greatestFiniteMagnitude
        return s.top + max(0, min(h, lim)) * 0.85
    }

    private func place(_ v: Visitor, _ s: Surface) {
        let p = v.penguin
        p.node.position = CGPoint(x: s.frame.minX + v.off, y: footY(s, v.off) + 13 * v.lie)
        p.node.zRotation = -v.dir * 1.45 * v.lie
        if !s.isGround, let i = s.drift.index(forLocalX: v.off) {
            p.node.isHidden = !s.drift.visible[i]
        } else {
            p.node.isHidden = false
        }
    }

    /// Уходит: разворачивается (если нужно) и идёт к краю.
    private func leave(_ v: Visitor, turn: Bool) {
        if turn { v.dir = -v.dir }
        v.penguin.rest()
        v.penguin.facing = v.dir
        v.hat?.removeFromParent()
        v.hat = nil
        v.next(.walkOut)
    }

    private func wobbleStack(_ r: SnowBody) {
        var cur: SnowBody? = r
        var n = 0
        while let c = cur, n < 30 { c.wobble(); cur = bodies.first { $0.below === c }; n += 1 }
    }

    private func hearts(at p: CGPoint) {
        for k in 0..<3 {
            let l = SKLabelNode(text: "♥")
            l.fontName = "HelveticaNeue-Bold"
            l.fontSize = CGFloat(15 + k * 4)
            l.fontColor = NSColor(calibratedRed: 1, green: 0.3, blue: 0.45, alpha: 1)
            l.position = CGPoint(x: p.x + CGFloat.random(in: -10...10), y: p.y)
            l.alpha = 0
            fxLayer.addChild(l)
            l.run(.sequence([
                .wait(forDuration: Double(k) * 0.25),
                .group([.fadeIn(withDuration: 0.15),
                        .moveBy(x: CGFloat.random(in: -18...18), y: 60, duration: 1.4),
                        .sequence([.wait(forDuration: 0.9), .fadeOut(withDuration: 0.5)])]),
                .removeFromParent(),
            ]))
        }
    }

    func updateVisitor(_ dt: CGFloat) {
        guard let v = visitor else { return }
        let p = v.penguin
        guard let s = surfaces[v.key] else { dismissVisitor(); return }
        v.t += dt
        let W = s.frame.width

        switch v.phase {
        case .hopIn:
            let k = min(1, v.t / 0.55)
            let to = CGPoint(x: s.frame.minX + v.off, y: footY(s, v.off))
            p.node.position = CGPoint(x: v.hopFrom.x + (to.x - v.hopFrom.x) * k,
                                      y: v.hopFrom.y + (to.y - v.hopFrom.y) * k + sin(k * .pi) * 46)
            p.node.alpha = min(1, k * 3)
            p.arms(v.hat != nil ? 0.9 : 0.6 * (1 - k))
            if k >= 1 {
                p.rest()
                v.next(v.kind == .slide ? .run : .approach)
            }
            return

        case .approach:
            guard let head = v.head, bodies.contains(where: { $0 === head }), head.role == .head, !head.held else {
                leave(v, turn: true); break
            }
            let r = root(head)
            guard !r.held, case .surface(let k, let roff) = r.support, k == v.key else { leave(v, turn: true); break }
            let gap = v.kind == .hug ? r.r * 0.8 + 8 : r.r + 14
            let goal = roff - v.dir * gap
            let delta = goal - v.off
            if abs(delta) < 1.5 {
                v.off = goal
                p.rest()
                p.facing = v.dir
                v.next(.act)
            } else {
                let sd: CGFloat = delta > 0 ? 1 : -1
                p.facing = sd
                v.off += sd * min(abs(delta), 80 * dt)
                v.step += dt * 11
                p.waddle(v.step)
                if v.hat != nil { p.arms(0.9) }
            }

        case .act:
            act(v, s, dt)

        case .run:
            v.speed = min(270, v.speed + 400 * dt)
            v.off += v.dir * v.speed * dt
            v.step += dt * 19
            p.waddle(v.step, hurry: true)
            let inside = v.dir > 0 ? v.off > 60 : v.off < W - 60
            if v.t > 0.5 && inside {
                v.speed = 440
                p.rest()
                p.arms(0.15)
                say(["Уиии!", "Поберегись!", "Юхуу!"].randomElement()!,
                    at: CGPoint(x: s.frame.minX + v.off, y: footY(s, v.off) + 70))
                v.next(.slide)
            }

        case .slide:
            v.lie = min(1, v.lie + dt * 7)
            v.speed -= 150 * dt
            v.off += v.dir * v.speed * dt
            carve(v, s)
            let sp = s.drift.span(containing: v.off)
            let atEnd: Bool
            if s.isGround {
                atEnd = v.off < -40 || v.off > W + 40
            } else {
                atEnd = sp == nil || (v.dir > 0 ? v.off > sp!.x1 - 24 : v.off < sp!.x0 + 24)
            }
            if atEnd && s.isGround { dismissVisitor(); return }
            if v.speed < 45 || atEnd { v.next(.standUp) }

        case .standUp:
            v.lie = max(0, 1 - v.t / 0.35)
            if v.lie <= 0 {
                if s.isGround || Bool.random() {
                    say(["Ещё разок!", "Вот это скорость!", "Хорошо пошло!"].randomElement()!,
                        at: CGPoint(x: s.frame.minX + v.off, y: footY(s, v.off) + 64))
                }
                leave(v, turn: false)
            }

        case .walkOut:
            v.off += v.dir * 105 * dt
            v.step += dt * 14
            p.waddle(v.step, hurry: true)
            if s.isGround {
                if v.off < -40 || v.off > W + 40 { dismissVisitor(); return }
            } else {
                let sp = s.drift.span(containing: v.off)
                let atEdge = sp == nil || (v.dir > 0 ? v.off >= sp!.x1 - 6 : v.off <= sp!.x0 + 6)
                if atEdge {
                    v.hopFrom = p.node.position
                    v.next(.hopOut)
                    return
                }
            }

        case .hopOut:
            let k = min(1, v.t / 0.5)
            p.node.position = CGPoint(x: v.hopFrom.x + v.dir * 36 * k,
                                      y: v.hopFrom.y - 60 * k + sin(k * .pi) * 30)
            p.node.alpha = 1 - k
            if k >= 1 { dismissVisitor() }
            return
        }
        if visitor === v { place(v, s) }
    }

    /// Пингвин на животе пропахивает в сугробе борозду; снег летит у него из-под живота.
    private func carve(_ v: Visitor, _ s: Surface) {
        guard let i = s.drift.index(forLocalX: v.off), s.drift.visible[i] else { return }
        let h = s.drift.heights[i]
        guard h > 1 else { return }
        let removed = s.drift.dent(x: v.off, y: h * 0.45 + 11, radius: 11)
        v.knocked += removed
        if v.knocked > 3 {
            spawnClump(at: CGPoint(x: s.frame.minX + v.off - v.dir * 8, y: s.top + h + 2), amount: v.knocked,
                       v: CGVector(dx: -v.dir * CGFloat.random(in: 30...130) + v.dir * v.speed * 0.3,
                                   dy: CGFloat.random(in: 90...220)),
                       origin: nil, small: true)
            v.knocked = 0
        }
    }

    private func act(_ v: Visitor, _ s: Surface, _ dt: CGFloat) {
        let p = v.penguin
        guard let head = v.head, bodies.contains(where: { $0 === head }), !head.held else { leave(v, turn: true); return }
        let r = root(head)
        let top = CGPoint(x: s.frame.minX + v.off, y: footY(s, v.off) + 56)

        switch v.kind {
        case .hug:
            let k = min(1, v.t / 0.3)
            p.arms(0.55 * k)
            p.body.zRotation = -0.14 * k
            if v.once(1, at: 0.35) {
                hearts(at: CGPoint(x: (top.x + r.p.x) / 2, y: top.y - 6))
                wobbleStack(r)
                say(["Обнимашки!", "Ты мой лучший друг!", "Какой ты холодненький!"].randomElement()!, at: top)
            }
            if v.once(2, at: 1.5), head.role == .head {
                say(["Ой, тепло!", "Спасибо, дружок!", "Только не растопи меня!"].randomElement()!, above: head)
            }
            if v.t > 2.6 { leave(v, turn: true) }

        case .hat:
            p.arms(v.t < 0.3 ? 0.9 : max(0, 0.9 - (v.t - 0.3) * 3))
            if v.once(1, at: 0.25), let hat = v.hat {
                // подбрасывает шапку, она летит по дуге и садится на голову
                let from = p.carry.convert(CGPoint(x: 0, y: -6), to: fxLayer)
                hat.removeFromParent()
                hat.position = from
                hat.setScale(1)
                fxLayer.addChild(hat)
                let to = head.p
                let path = CGMutablePath()
                path.move(to: from)
                path.addQuadCurve(to: to, control: CGPoint(x: (from.x + to.x) / 2, y: max(from.y, to.y) + head.r + 60))
                hat.run(.group([.follow(path, asOffset: false, orientToPath: false, duration: 0.5),
                                .scale(to: head.r / 11, duration: 0.5),
                                .rotate(byAngle: -v.dir * 2 * .pi, duration: 0.5)]))
            }
            if v.once(2, at: 0.76) {
                v.hat?.removeFromParent()
                v.hat = nil
                if head.role == .head {
                    if head.hatNode != nil { _ = head.knockHat(into: fxLayer, direction: v.dir) }
                    head.putHat(4)
                    head.wobble()
                    puff(at: CGPoint(x: head.p.x, y: head.p.y + head.r * 0.8), count: 5)
                }
            }
            if v.once(3, at: 1.05) {
                say(["С Новым годом!", "Вот, примерь!", "Теперь ты Дед Мороз!"].randomElement()!, at: top)
            }
            if v.once(4, at: 1.9), head.role == .head {
                say(["Хо-хо-хо!", "Мне идёт?", "Спасибо!"].randomElement()!, above: head)
            }
            if v.t > 2.5 { leave(v, turn: true) }

        case .push:
            let contact = (root(head).support.surfaceOffset ?? v.off) - v.dir * (r.r + 7)
            if v.pushAt < 0 {
                if v.t < 0.45 {
                    // отходит для разбега
                    v.off -= v.dir * 55 * dt
                    v.step += dt * 12
                    p.waddle(v.step)
                    p.facing = v.dir
                } else {
                    v.off += v.dir * 280 * dt
                    v.step += dt * 22
                    p.waddle(v.step, hurry: true)
                    if (contact - v.off) * v.dir <= 0 {
                        v.off = contact
                        v.pushAt = v.t
                        p.rest()
                        p.arms(0.45)
                        p.body.zRotation = -0.25
                        wobbleStack(r)
                        puff(at: CGPoint(x: r.p.x, y: r.p.y - r.r * 0.7), count: 6)
                        if head.role == .head && head.hatNode != nil && Bool.random() {
                            _ = head.knockHat(into: fxLayer, direction: v.dir)
                        }
                    }
                }
            } else {
                let since = v.t - v.pushAt
                if since < 0.4, case .surface(let k, let o) = r.support {
                    // толкает: снеговик едет по снегу (и может съехать с края окна)
                    let dx = v.dir * 120 * dt
                    r.support = .surface(k, o + dx)
                    v.off += dx
                }
                if v.once(1, at: v.pushAt + 0.5) {
                    say(["Хе-хе!", "Поехали!", "Ой, я нечаянно!"].randomElement()!, at: top)
                }
                if since > 1.1 { leave(v, turn: true) }
            }
        case .slide:
            leave(v, turn: false)
        }
    }
}

extension Support {
    var surfaceOffset: CGFloat? {
        if case .surface(_, let o) = self { return o }
        return nil
    }
}
