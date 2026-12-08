import AppKit
import SpriteKit

/// Поведение компании гномиков: выбегают, прыгают по окнам как по платформам,
/// толкаются, кидаются снежками, иногда разносят снеговика и убегают за край экрана.
extension SnowScene {
    private static let gGravity: CGFloat = 1400

    var hasSnowmen: Bool { bodies.contains { $0.role == .head && !$0.node.isHidden } }
    var hasCrew: Bool { crew != nil }

    /// Видимые куски верхних кромок окон, на которых гномик помещается.
    private func platforms() -> [(Surface, Drift.Span)] {
        guard driftsOn else { return [] }
        var out: [(Surface, Drift.Span)] = []
        for s in active where !s.isGround && s.top < size.height - 40 {
            for sp in s.drift.spans where sp.x1 - sp.x0 > 90 && sp.limit > 50 { out.append((s, sp)) }
        }
        return out
    }

    // MARK: - Сценарии

    @discardableResult
    func summonGnomes() -> Bool {
        guard crew == nil, surfaces[.ground] != nil else { return false }
        let plats = platforms()
        let heads = bodies.filter { $0.role == .head && !$0.node.isHidden && !$0.held && isResting($0) }
        var kinds: [GnomeCrew.Kind] = [.snowballFight, .shove]
        if !plats.isEmpty { kinds += [.parkour, .parkour] }
        if !heads.isEmpty { kinds.append(.smash) }
        let kind = kinds.randomElement()!

        let n = Int.random(in: 3...5)
        let enter: CGFloat = Bool.random() ? 1 : -1     // +1 — выбегают слева
        let c = GnomeCrew(kind: kind, exitDir: Bool.random() ? enter : -enter)
        let W = size.width
        let colors = Gnome.hatColors.shuffled()
        for i in 0..<n {
            let g = Gnome(hat: colors[i % colors.count])
            g.on = .ground
            g.off = enter > 0 ? -18 - CGFloat(i) * 24 : W + 18 + CGFloat(i) * 24
            g.facing = enter
            g.node.zPosition = 6 + CGFloat(i) * 0.01
            bodyLayer.addChild(g.node)
            c.gnomes.append(g)
            let x0 = 90 + CGFloat(n - 1 - i) * 30 + CGFloat.random(in: -8...8)
            g.plan = [.wait(CGFloat(i) * 0.22), .walk(enter > 0 ? x0 : W - x0)]
        }
        c.gnomes.first?.plan.append(.say(["Йо-хо!", "За мной!", "Снег пошёл!", "Ура, сугробы!"]))

        switch kind {
        case .parkour:
            // бегут по окнам, перепрыгивая с одного на другое
            let route = Array(plats.shuffled().prefix(3)).sorted {
                ($0.0.frame.minX + ($0.1.x0 + $0.1.x1) / 2) * enter < ($1.0.frame.minX + ($1.1.x0 + $1.1.x1) / 2) * enter
            }
            for (i, g) in c.gnomes.enumerated() {
                g.plan.append(.wait(CGFloat(i) * 0.35))
                for (s, sp) in route {
                    let a = enter > 0 ? sp.x0 + 16 : sp.x1 - 16
                    let b = enter > 0 ? sp.x1 - 16 : sp.x0 + 16
                    g.plan.append(.jump(s.key, a + enter * CGFloat.random(in: 0...30)))
                    if Int.random(in: 0..<3) == 0 { g.plan.append(.cheer(0.35)) }
                    g.plan.append(.walk(s.frame.minX + b - enter * CGFloat.random(in: 0...40)))
                }
                g.plan.append(.exit)
            }
            c.gnomes.last?.plan.insert(.say(["Хоп!", "Догоняйте!", "Выше!"]), at: 3)

        case .snowballFight:
            // две команды кидаются снежками
            for (i, g) in c.gnomes.enumerated() {
                let left = i % 2 == 0
                let x = (left ? W * 0.22 : W * 0.78) + CGFloat.random(in: -70...70)
                let fort = plats.filter { abs($0.0.frame.minX + ($0.1.x0 + $0.1.x1) / 2 - x) < 260 }.randomElement()
                if let (s, sp) = fort, Bool.random() {
                    g.plan.append(.jump(s.key, CGFloat.random(in: (sp.x0 + 14)...(sp.x1 - 14))))
                } else {
                    g.plan.append(.walk(x))
                }
                let enemies = c.gnomes.indices.filter { ($0 % 2 == 0) != left }
                for _ in 0..<Int.random(in: 3...4) {
                    g.plan.append(.wait(CGFloat.random(in: 0.35...1.1)))
                    if let e = enemies.randomElement() { g.plan.append(.throwAt(e)) }
                }
                g.plan += [.cheer(0.5), .exit]
            }
            c.gnomes.first?.plan.insert(.say(["Снежная битва!", "В атаку!", "Огонь!"]), at: 3)

        case .smash:
            // разносят снеговика
            guard let head = heads.randomElement(), case .surface(let key, let ro) = root(head).support,
                  let s = surfaces[key] else { break }
            c.snowman = head
            let rr = root(head).r
            for (i, g) in c.gnomes.enumerated() {
                let side: CGFloat = i % 2 == 0 ? -1 : 1
                let offX = ro + side * (rr + 22 + CGFloat(i / 2) * 18)
                g.plan.append(key == .ground ? .walk(s.frame.minX + offX) : .jump(key, offX))
                g.plan += [.wait(0.4 + CGFloat(i) * 0.2), .smash, .cheer(0.8), .exit]
            }
            c.gnomes.first?.plan.insert(.say(["Снеговик!", "Ломай!", "Банзай!"]), at: 3)

        case .shove:
            // собираются в кучку и толкаются, кто-нибудь да слетит вниз
            var spotKey = SurfaceKey.ground
            var center = W * CGFloat.random(in: 0.3...0.7)
            if let (s, sp) = plats.filter({ $0.1.x1 - $0.1.x0 > 160 }).randomElement(), Bool.random() {
                spotKey = s.key
                center = (sp.x0 + sp.x1) / 2
            }
            let s = surfaces[spotKey]!
            for (i, g) in c.gnomes.enumerated() {
                let x = center + (CGFloat(i) - CGFloat(n - 1) / 2) * 17
                g.plan.append(spotKey == .ground ? .walk(x) : .jump(spotKey, x))
                for _ in 0..<3 { g.plan += [.wait(CGFloat.random(in: 0.4...1.3)), .pushNearest] }
                g.plan += [.cheer(0.5), .exit]
            }
            _ = s
            c.gnomes.last?.plan.insert(.say(["Не толкайся!", "Моё место!", "Куча мала!"]), at: 3)
        }
        crew = c
        return true
    }

    func dismissGnomes() {
        guard let c = crew else { return }
        crew = nil
        for g in c.gnomes where !g.done { g.node.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()])) }
        for b in c.balls { b.node.removeFromParent() }
    }

    // MARK: - Кадр

    func updateGnomes(_ dt: CGFloat) {
        guard let c = crew else { return }
        c.age += dt
        for (i, g) in c.gnomes.enumerated() where !g.done { stepGnome(g, i, c, dt) }
        updateGnomeBalls(c, dt)
        if c.age > 50 {
            for g in c.gnomes where !g.done { finish(g) }
        }
        if c.gnomes.allSatisfy({ $0.done }) && c.balls.isEmpty { crew = nil }
    }

    private func finish(_ g: Gnome) {
        g.done = true
        g.node.run(.sequence([.fadeOut(withDuration: 0.25), .removeFromParent()]))
    }

    private func gnomeFootY(_ s: Surface, _ off: CGFloat) -> CGFloat {
        let h = s.drift.height(atLocalX: off)
        let lim = s.drift.span(containing: off)?.limit ?? .greatestFiniteMagnitude
        return s.top + max(0, min(h, lim)) * 0.85
    }

    private func land(_ g: Gnome, on s: Surface) {
        if g.v.dy < -700 { puff(at: CGPoint(x: g.p.x, y: s.top + s.drift.height(atLocalX: g.p.x - s.frame.minX)), count: 3) }
        g.on = s.key
        g.off = g.p.x - s.frame.minX
        g.v = .zero
        g.node.zRotation = 0
        g.smashOnLand = false
        g.rest()
    }

    private func launch(_ g: Gnome, to target: CGPoint) {
        let dx = target.x - g.p.x, dy = target.y - g.p.y
        let T = max(0.45, min(1.05, 0.4 + hypot(dx, dy) / 1100))
        g.v = CGVector(dx: dx / T, dy: dy / T + 0.5 * SnowScene.gGravity * T)
        if abs(dx) > 2 { g.facing = dx > 0 ? 1 : -1 }
        g.on = nil
    }

    private func stepGnome(_ g: Gnome, _ idx: Int, _ c: GnomeCrew, _ dt: CGFloat) {
        // 1. Движение: стоит на поверхности или летит.
        if let key = g.on {
            if let s = surfaces[key], s.isGround || s.drift.span(containing: g.off) != nil {
                g.p = CGPoint(x: s.frame.minX + g.off, y: gnomeFootY(s, g.off))
                if !s.isGround, let i = s.drift.index(forLocalX: g.off) {
                    g.node.isHidden = !s.drift.visible[i]
                } else {
                    g.node.isHidden = false
                }
            } else {
                // окно исчезло или гномик сошёл с края — падает
                g.on = nil
                g.v = CGVector(dx: g.facing * 50, dy: 0)
            }
        }
        if g.on == nil {
            let prev = g.p.y
            g.v.dy -= SnowScene.gGravity * dt
            g.p.x += g.v.dx * dt
            g.p.y += g.v.dy * dt
            g.node.isHidden = false
            if g.stun > 0 { g.node.zRotation += g.facing * 9 * dt } else { g.airPose() }
            if g.smashOnLand, let head = c.snowman, bodies.contains(where: { $0 === head }) {
                let center = CGPoint(x: g.p.x, y: g.p.y + 15)
                var cur: SnowBody? = root(head)
                var n = 0
                while let b = cur, n < 30 {
                    if hypot(center.x - b.p.x, center.y - b.p.y) < b.r + 6 {
                        smashSnowman(head, dir: g.v.dx >= 0 ? 1 : -1)
                        c.snowman = nil
                        g.smashOnLand = false
                        g.v = CGVector(dx: -g.v.dx * 0.3, dy: 250)
                        break
                    }
                    cur = bodies.first { $0.below === b }
                    n += 1
                }
            }
            if g.v.dy <= 0, let (s, _) = surfaceHit(x: g.p.x, from: prev, to: g.p.y) {
                land(g, on: s)
            } else if g.p.y < -40, let gr = surfaces[.ground] {
                g.p.y = gr.top
                land(g, on: gr)
            }
        }
        g.node.position = g.p

        // 2. План — только стоя на ногах.
        if g.stun > 0 {
            g.stun -= dt
            if g.on != nil { g.rest(); g.node.zRotation = 0 }
            return
        }
        guard g.on != nil else { return }
        guard let step = g.plan.first else { g.plan = [.exit]; return }
        if !g.started {
            g.started = true
            g.t = 0
            if begin(g, step, idx, c) { return }
        }
        g.t += dt
        var complete = false
        switch step {
        case .wait(let d):
            g.rest()
            complete = g.t >= d
        case .walk(let x):
            complete = walkGnome(g, toward: x, dt, speed: g.speed) || g.t > 12
        case .jump, .smash:
            complete = true   // сюда попадаем уже после приземления
        case .throwAt:
            g.armR.zRotation = 2.6 * max(0, 1 - g.t / 0.25)
            complete = g.t >= 0.4
        case .pushNearest:
            complete = g.t >= 0.4
        case .cheer(let d):
            g.cheer(1)
            g.body.position.y = abs(sin(g.t * 11)) * 6
            complete = g.t >= d
        case .say:
            complete = true
        case .exit:
            if let key = g.on, key != .ground {
                // спрыгивает с окна на землю
                if let gr = surfaces[.ground] {
                    let x = g.p.x + c.exitDir * 70
                    launch(g, to: CGPoint(x: x, y: gr.top + gr.drift.height(atLocalX: x)))
                }
                return
            }
            let edge = c.exitDir > 0 ? size.width + 40 : -40
            if walkGnome(g, toward: edge, dt, speed: g.speed * 1.4) { g.done = true; g.node.removeFromParent() }
        }
        if complete {
            g.plan.removeFirst()
            g.started = false
            g.rest()
        }
    }

    /// Начало шага. true — гномик прыгнул (шаг закончится после приземления) или шаг пропущен.
    private func begin(_ g: Gnome, _ step: GnomeStep, _ idx: Int, _ c: GnomeCrew) -> Bool {
        switch step {
        case .jump(let key, let off):
            guard let s = surfaces[key] else { skip(g); return true }
            launch(g, to: CGPoint(x: s.frame.minX + off, y: gnomeFootY(s, off)))
            return true
        case .smash:
            guard let head = c.snowman, bodies.contains(where: { $0 === head }) else { skip(g); return true }
            let r = root(head)
            g.smashOnLand = true
            launch(g, to: CGPoint(x: r.p.x, y: r.p.y - r.r * 0.3))
            return true
        case .throwAt(let j):
            guard j < c.gnomes.count, !c.gnomes[j].done, j != idx else { skip(g); return true }
            let target = c.gnomes[j]
            let from = CGPoint(x: g.p.x, y: g.p.y + 22)
            let to = CGPoint(x: target.p.x, y: target.p.y + 14)
            let dx = to.x - from.x, dy = to.y - from.y
            let T = 0.5 + abs(dx) / 1800
            g.facing = dx >= 0 ? 1 : -1
            let node = SKSpriteNode(texture: Tex.ball)
            node.size = CGSize(width: 10, height: 10)
            node.position = from
            fxLayer.addChild(node)
            c.balls.append((node, from, CGVector(dx: dx / T, dy: dy / T + 0.5 * SnowScene.gGravity * T), idx))
            return false
        case .pushNearest:
            var best: Gnome?
            var bestD: CGFloat = 40
            for o in c.gnomes where o !== g && !o.done && o.on == g.on {
                let d = abs(o.p.x - g.p.x)
                if d < bestD { best = o; bestD = d }
            }
            if let o = best {
                let dir: CGFloat = o.p.x >= g.p.x ? 1 : -1
                g.facing = dir
                g.armL.zRotation = -1.4
                g.armR.zRotation = 1.4
                o.on = nil
                o.v = CGVector(dx: dir * CGFloat.random(in: 180...280), dy: CGFloat.random(in: 200...300))
                o.stun = 0.6
                o.facing = -dir
                if Int.random(in: 0..<3) == 0 {
                    say(["Эй!", "Ой-ой!", "Нечестно!", "Хи-хи!"].randomElement()!, at: CGPoint(x: o.p.x, y: o.p.y + 54))
                }
            }
            return false
        case .say(let lines):
            say(lines.randomElement()!, at: CGPoint(x: g.p.x, y: g.p.y + 56))
            return false
        default:
            return false
        }
    }

    private func skip(_ g: Gnome) {
        g.plan.removeFirst()
        g.started = false
    }

    /// Шаг к x (координаты сцены). true — дошёл.
    private func walkGnome(_ g: Gnome, toward x: CGFloat, _ dt: CGFloat, speed: CGFloat) -> Bool {
        let dx = x - g.p.x
        if abs(dx) < 2 { return true }
        let dir: CGFloat = dx > 0 ? 1 : -1
        g.facing = dir
        g.off += dir * min(abs(dx), speed * dt)
        g.walk += dt * 17
        g.waddle(g.walk)
        return false
    }

    private func updateGnomeBalls(_ c: GnomeCrew, _ dt: CGFloat) {
        var i = 0
        while i < c.balls.count {
            var b = c.balls[i]
            let prev = b.p.y
            b.v.dy -= SnowScene.gGravity * dt
            b.p.x += b.v.dx * dt
            b.p.y += b.v.dy * dt
            b.node.position = b.p
            var hit = false
            for (j, g) in c.gnomes.enumerated() where j != b.from && !g.done && !g.node.isHidden {
                if hypot(b.p.x - g.p.x, b.p.y - (g.p.y + 14)) < 13 {
                    knockGnome(g, dir: b.v.dx >= 0 ? 1 : -1)
                    if Int.random(in: 0..<2) == 0 {
                        say(["Ай!", "Попал!", "Холодно!", "Ну погоди!"].randomElement()!, at: CGPoint(x: g.p.x, y: g.p.y + 54))
                    }
                    hit = true
                    break
                }
            }
            if !hit, b.v.dy <= 0, surfaceHit(x: b.p.x, from: prev, to: b.p.y) != nil { hit = true }
            if hit || b.p.y < -30 || b.p.x < -60 || b.p.x > size.width + 60 {
                if hit { puff(at: b.p, count: 6) }
                b.node.removeFromParent()
                c.balls.remove(at: i)
                continue
            }
            c.balls[i] = b
            i += 1
        }
    }

    private func knockGnome(_ g: Gnome, dir: CGFloat) {
        g.on = nil
        g.v = CGVector(dx: dir * 150, dy: 220)
        g.stun = 0.7
    }

    /// Снежок с клика попал в гномика.
    func hitGnome(at pt: CGPoint, from: CGPoint) -> Bool {
        guard let c = crew else { return false }
        for g in c.gnomes where !g.done && !g.node.isHidden {
            if hypot(pt.x - g.p.x, pt.y - (g.p.y + 16)) < 22 {
                knockGnome(g, dir: pt.x >= from.x ? 1 : -1)
                say(["Ай!", "Кто это?!", "Эй, там!"].randomElement()!, at: CGPoint(x: g.p.x, y: g.p.y + 54))
                return true
            }
        }
        return false
    }

    /// Снеговик разлетается на комья снега, которые падают обратно в сугробы.
    private func smashSnowman(_ head: SnowBody, dir: CGFloat) {
        var stack: [SnowBody] = []
        var cur: SnowBody? = root(head)
        while let b = cur, stack.count < 30 {
            stack.append(b)
            cur = bodies.first { $0.below === b }
        }
        for b in stack {
            let amount = CGFloat.pi * b.r * b.r / (Drift.cell * SnowScene.packing)
            let n = max(4, min(10, Int(b.r / 4)))
            for _ in 0..<n {
                let a = CGFloat.random(in: 0.25...(.pi - 0.25))
                let sp = CGFloat.random(in: 120...320)
                spawnClump(at: CGPoint(x: b.p.x + CGFloat.random(in: -b.r...b.r) * 0.5,
                                       y: b.p.y + CGFloat.random(in: -b.r...b.r) * 0.5),
                           amount: amount / CGFloat(n),
                           v: CGVector(dx: cos(a) * sp + dir * 40, dy: sin(a) * sp), origin: nil)
            }
            puff(at: b.p, count: 6)
            if b.role == .head { _ = b.knockHat(into: fxLayer, direction: dir) }
            b.node.run(.sequence([.group([.scale(to: 0.2, duration: 0.25), .fadeOut(withDuration: 0.25)]),
                                  .removeFromParent()]))
        }
        bodies.removeAll { b in stack.contains { $0 === b } }
        topologyDirty = true
    }
}
