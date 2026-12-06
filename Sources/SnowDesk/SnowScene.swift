import AppKit
import SpriteKit
import QuartzCore

/// Поверхность, на которую ложится снег: верх окна или низ экрана.
final class Surface {
    let key: SurfaceKey
    var frame: CGRect          // в координатах сцены (экрана)
    let drift: Drift
    let shape = SKShapeNode()
    var order = Int.max        // 0 — самое переднее окно
    var velocity = CGVector.zero
    var spillLeft: CGFloat = 0
    var spillRight: CGFloat = 0

    init(key: SurfaceKey, frame: CGRect, drift: Drift) {
        self.key = key
        self.frame = frame
        self.drift = drift
        shape.fillColor = NSColor(calibratedRed: 0.97, green: 0.985, blue: 1.0, alpha: 1)
        shape.strokeColor = NSColor(calibratedRed: 0.7, green: 0.8, blue: 0.95, alpha: 0.9)
        shape.lineWidth = 1
        shape.isAntialiased = true
    }

    var top: CGFloat { frame.maxY }
    var isGround: Bool { key == .ground }

    func column(atX x: CGFloat) -> Int? { drift.index(forLocalX: x - frame.minX) }

    func rebuildPath() {
        shape.path = drift.makePath()
        drift.dirty = false
    }
}

struct Flake {
    let node: SKSpriteNode
    var p: CGPoint
    var vx: CGFloat
    var speed: CGFloat
    var size: CGFloat
    var phase: CGFloat
    var freq: CGFloat
    var sway: CGFloat
    var active: Bool
}

struct Clump {
    let node: SKSpriteNode
    var p: CGPoint
    var v: CGVector
    var amount: CGFloat
    var origin: SurfaceKey?
}

struct Projectile {
    let node: SKSpriteNode
    let from: CGPoint
    let ctrl: CGPoint
    let to: CGPoint
    var t: CGFloat
}

final class SnowScene: SKScene {
    private let screenFrame: CGRect
    private let topInset: CGFloat
    private let bottomInset: CGFloat
    private var settings: Settings { Settings.shared }

    var playMode = false { didSet { updateHint() } }

    private var surfaces: [SurfaceKey: Surface] = [:]
    private var active: [Surface] = []
    private var ghosts: [Int: (drift: Drift, time: CFTimeInterval)] = [:]
    private var occluders: [(order: Int, rect: CGRect)] = []
    private var flakes: [Flake] = []
    private var clumps: [Clump] = []
    private var projectiles: [Projectile] = []
    private var bodies: [SnowBody] = []

    private var held: SnowBody?
    private var holdOffset = CGPoint.zero
    private var heldVel = CGVector.zero
    private var lastDragTime: CFTimeInterval = 0

    private var mouse = CGPoint(x: -9999, y: -9999)
    private var mouseVel = CGVector.zero
    private var lastTime: TimeInterval = 0
    private var time: CGFloat = 0
    private var trackerVersion = -1
    private var lastWindowsTime: CFTimeInterval = 0
    private var frameNo = 0
    private var melting: CGFloat = 0
    private var topologyDirty = false

    private let driftLayer = SKNode()
    private let flakeLayer = SKNode()
    private let bodyLayer = SKNode()
    private let fxLayer = SKNode()
    private let uiLayer = SKNode()
    private var garlandNode: SKNode?
    private var hintNode: SKNode?

    private static let phrases = [
        "Привет! ☃️", "Холодно-то как…", "С Новым годом!", "Где моя морковка?",
        "Не тронь шарф!", "Обожаю метель", "Слепи мне друга!", "Я таю от тебя 💙",
        "Работай, я посторожу", "Снежок? Серьёзно?", "Эх, сейчас бы какао",
    ]

    init(screen: NSScreen) {
        screenFrame = screen.frame
        topInset = screen.frame.maxY - screen.visibleFrame.maxY
        bottomInset = screen.visibleFrame.minY - screen.frame.minY
        super.init(size: screen.frame.size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        anchorPoint = .zero

        driftLayer.zPosition = 10
        flakeLayer.zPosition = 20
        bodyLayer.zPosition = 30
        fxLayer.zPosition = 40
        uiLayer.zPosition = 50
        for l in [driftLayer, flakeLayer, bodyLayer, fxLayer, uiLayer] { addChild(l) }

        let ground = Surface(key: .ground,
                             frame: CGRect(x: 0, y: -2000, width: size.width, height: 2000),
                             drift: Drift(width: size.width, maxHeight: 70, taper: false))
        ground.order = Int.max
        ground.shape.zPosition = 0
        surfaces[.ground] = ground
        active = [ground]
        driftLayer.addChild(ground.shape)

        applySettings()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not supported") }

    // MARK: - Настройки

    func applySettings() {
        let density = Settings.densities[max(0, min(2, settings.intensity))]
        let target = Int(density * size.width * size.height / (1440 * 900))
        while flakes.count < target { flakes.append(makeFlake(randomY: true)) }
        while flakes.count > target { flakes.removeLast().node.removeFromParent() }
        if !settings.drifts {
            for s in active where !s.isGround { s.shape.isHidden = true }
        } else {
            for s in active { s.shape.isHidden = false }
        }
        buildGarland()
    }

    private func makeFlake(randomY: Bool) -> Flake {
        let size = CGFloat.random(in: 1.6...6.5)
        let big = size > 4.6 && Bool.random()
        let node = SKSpriteNode(texture: big ? Tex.crystal : Tex.soft)
        let s = size * (big ? 2.6 : 2.2)
        node.size = CGSize(width: s, height: s)
        node.alpha = CGFloat.random(in: 0.65...1)
        if big {
            node.run(.repeatForever(.rotate(byAngle: Bool.random() ? .pi : -.pi,
                                            duration: Double.random(in: 3...7))))
        }
        let p = CGPoint(x: CGFloat.random(in: -100...(self.size.width + 100)),
                        y: randomY ? CGFloat.random(in: 0...self.size.height) : self.size.height + 20)
        node.position = p
        flakeLayer.addChild(node)
        return Flake(node: node, p: p, vx: 0, speed: 28 + size * 13 + CGFloat.random(in: -6...6),
                     size: size, phase: CGFloat.random(in: 0...(2 * .pi)),
                     freq: CGFloat.random(in: 0.4...1.4), sway: CGFloat.random(in: 8...26),
                     active: true)
    }

    private func respawn(_ f: inout Flake, spread: Bool = false) {
        let w = currentWind()
        f.p = CGPoint(x: CGFloat.random(in: -100...(size.width + 100)) - w * 3,
                      y: size.height + (spread ? CGFloat.random(in: 0...size.height) : CGFloat.random(in: 5...60)))
        f.vx = w
    }

    private func currentWind() -> CGFloat {
        switch settings.wind {
        case 1: return -30
        case 2: return 30
        case 3: return 38 * sin(time * 0.23) + 18 * sin(time * 0.9 + 1.3)
        default: return 0
        }
    }

    // MARK: - Главный цикл

    override func update(_ currentTime: TimeInterval) {
        let dt = CGFloat(lastTime == 0 ? 1.0 / 60.0 : min(1.0 / 20.0, currentTime - lastTime))
        lastTime = currentTime
        time += dt
        frameNo += 1

        let now = CACurrentMediaTime()
        WindowTracker.shared.refreshIfNeeded(now: now)
        if WindowTracker.shared.version != trackerVersion {
            trackerVersion = WindowTracker.shared.version
            syncWindows(now: now)
        }

        updateMouse(dt)
        updateFlakes(dt)
        updateClumps(dt)
        updateBodies(dt)
        updateProjectiles(dt)
        updateMelt(dt)
        if topologyDirty { refreshRoles() }
        if frameNo % 2 == 0 {
            for s in active where s.drift.dirty { s.rebuildPath() }
        }
    }

    private func updateMouse(_ dt: CGFloat) {
        let g = NSEvent.mouseLocation
        let local = CGPoint(x: g.x - screenFrame.minX, y: g.y - screenFrame.minY)
        let inside = local.x >= 0 && local.y >= 0 && local.x <= size.width && local.y <= size.height
        if inside && mouse.x > -9000 {
            let v = CGVector(dx: (local.x - mouse.x) / dt, dy: (local.y - mouse.y) / dt)
            mouseVel = CGVector(dx: mouseVel.dx * 0.6 + v.dx * 0.4, dy: mouseVel.dy * 0.6 + v.dy * 0.4)
        } else {
            mouseVel = .zero
        }
        mouse = inside ? local : CGPoint(x: -9999, y: -9999)
    }

    // MARK: - Окна

    private func syncWindows(now: CFTimeInterval) {
        let wins = WindowTracker.shared.windows
        let dtWin = CGFloat(max(1.0 / 60.0, now - lastWindowsTime))
        lastWindowsTime = now
        var seen = Set<Int>()
        occluders.removeAll(keepingCapacity: true)

        for (order, w) in wins.enumerated() {
            let r = w.frame.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
            occluders.append((order, r))
            guard settings.drifts else { continue }
            guard r.maxX > 0, r.minX < size.width, r.maxY > 0, r.maxY <= size.height + 2 else { continue }
            seen.insert(w.id)
            let key = SurfaceKey.window(w.id)
            if let s = surfaces[key] {
                let dx = r.minX - s.frame.minX
                let dy = r.maxY - s.frame.maxY
                s.velocity = CGVector(dx: dx / dtWin, dy: dy / dtWin)
                let speed = hypot(s.velocity.dx, s.velocity.dy)
                if speed > 1100 {
                    shed(s, fraction: min(0.7, (speed - 1100) / 2500 + 0.15))
                    dropBodies(on: key, velocity: CGVector(dx: s.velocity.dx * 0.3, dy: max(0, s.velocity.dy * 0.3)))
                }
                if abs(r.width - s.frame.width) > 0.5 { s.drift.resize(width: r.width) }
                s.frame = r
                s.order = order
            } else {
                let drift: Drift
                if let g = ghosts.removeValue(forKey: w.id) {
                    drift = g.drift
                    drift.resize(width: r.width)
                } else {
                    drift = Drift(width: r.width, maxHeight: 30, taper: true)
                }
                let s = Surface(key: key, frame: r, drift: drift)
                s.order = order
                surfaces[key] = s
                driftLayer.addChild(s.shape)
            }
        }

        for (key, s) in Array(surfaces) {
            guard case .window(let id) = key, !seen.contains(id) else { continue }
            ghosts[id] = (s.drift, now)
            s.shape.removeFromParent()
            surfaces[key] = nil
            dropBodies(on: key, velocity: .zero)
        }
        for (id, g) in Array(ghosts) where now - g.time > 300 { ghosts[id] = nil }

        active = surfaces.values.sorted { $0.order < $1.order }
        for s in active {
            computeVisibility(s)
            s.shape.position = CGPoint(x: s.frame.minX, y: s.top)
            if !s.isGround { s.shape.zPosition = 1 + CGFloat(1000 - min(s.order, 999)) * 0.001 }
        }
    }

    private func computeVisibility(_ s: Surface) {
        let d = s.drift
        let top = s.top
        let front = occluders.filter { $0.order < s.order }
        var changed = false
        for i in 0..<d.count {
            let x = s.frame.minX + (CGFloat(i) + 0.5) * Drift.cell
            var vis = x >= 0 && x <= size.width && top <= size.height + 2
            if vis {
                let h = d.heights[i]
                for f in front where x >= f.rect.minX && x <= f.rect.maxX
                    && f.rect.minY < top + h + 3 && f.rect.maxY > top - 2 {
                    vis = false
                    break
                }
            }
            if d.visible[i] != vis { d.visible[i] = vis; changed = true }
        }
        if changed { d.dirty = true }
    }

    /// Ищет поверхность, которую пересекла точка, падая от y0 к y1.
    private func surfaceHit(x: CGFloat, from y0: CGFloat, to y1: CGFloat,
                            excluding ex: SurfaceKey? = nil) -> (Surface, Int)? {
        var best: (Surface, Int)?
        var bestY = -CGFloat.greatestFiniteMagnitude
        for s in active {
            if let ex = ex, s.key == ex { continue }
            if !settings.drifts && !s.isGround { continue }
            guard let i = s.column(atX: x), s.drift.visible[i] else { continue }
            let sy = s.top + s.drift.heights[i]
            if y0 >= sy - 0.5 && y1 < sy && sy > bestY {
                best = (s, i)
                bestY = sy
            }
        }
        return best
    }

    /// Ближайшая поверхность под точкой (для катания кома).
    private func surfaceBelow(x: CGFloat, y: CGFloat) -> (Surface, Int, CGFloat)? {
        var best: (Surface, Int, CGFloat)?
        for s in active {
            if !settings.drifts && !s.isGround { continue }
            guard let i = s.column(atX: x), s.drift.visible[i] else { continue }
            let sy = s.top + s.drift.heights[i]
            if sy <= y + 10 && (best == nil || sy > best!.2) { best = (s, i, sy) }
        }
        return best
    }

    private func shed(_ s: Surface, fraction: CGFloat) {
        let d = s.drift
        var acc: CGFloat = 0
        for i in 0..<d.count {
            let take = d.heights[i] * fraction
            d.heights[i] -= take
            if d.visible[i] { acc += take }
            if acc > 14 || (i == d.count - 1 && acc > 1) {
                spawnClump(at: CGPoint(x: s.frame.minX + CGFloat(i) * Drift.cell, y: s.top + d.heights[i] + 3),
                           amount: acc,
                           v: CGVector(dx: s.velocity.dx * 0.25 + CGFloat.random(in: -40...40),
                                       dy: max(0, s.velocity.dy * 0.2) + CGFloat.random(in: 0...60)),
                           origin: s.key)
                acc = 0
            }
        }
        d.dirty = true
    }

    private func spawnClump(at p: CGPoint, amount: CGFloat, v: CGVector, origin: SurfaceKey?) {
        guard clumps.count < 260 else { return }
        let node = SKSpriteNode(texture: Tex.soft)
        let s = 7 + sqrt(amount) * 3
        node.size = CGSize(width: s, height: s)
        node.position = p
        flakeLayer.addChild(node)
        clumps.append(Clump(node: node, p: p, v: v, amount: amount, origin: origin))
    }

    // MARK: - Снежинки

    private func updateFlakes(_ dt: CGFloat) {
        let wind = currentWind()
        let snowing = settings.snowing
        let cursor = settings.cursorWind && mouse.x > -9000
        let mouseR: CGFloat = 110
        let rate: CGFloat = 0.32

        for i in flakes.indices {
            var f = flakes[i]
            if !f.active {
                guard snowing else { continue }
                f.active = true
                f.node.isHidden = false
                respawn(&f, spread: true)
            }
            let prevY = f.p.y
            let target = wind + sin(time * f.freq + f.phase) * f.sway
            f.vx += (target - f.vx) * min(1, dt * 1.5)
            if cursor {
                let dx = f.p.x - mouse.x, dy = f.p.y - mouse.y
                let d2 = dx * dx + dy * dy
                if d2 < mouseR * mouseR {
                    let d = sqrt(d2) + 0.01
                    let k = 1 - d / mouseR
                    f.vx += (dx / d * 900 * k + mouseVel.dx * 0.9 * k) * dt
                    f.p.y += (dy / d * 160 * k + mouseVel.dy * 0.25 * k) * dt
                }
            }
            f.vx = max(-600, min(600, f.vx))
            f.p.x += f.vx * dt
            f.p.y -= f.speed * dt

            var recycle = false
            if let (s, idx) = surfaceHit(x: f.p.x, from: prevY, to: f.p.y) {
                if melting <= 0 { deposit(s, idx, amount: f.size * rate) }
                recycle = true
            } else if f.p.y < -12 || f.p.x < -150 || f.p.x > size.width + 150 {
                recycle = true
            }
            if recycle {
                if snowing { respawn(&f) } else { f.active = false; f.node.isHidden = true }
            }
            f.node.position = f.p
            flakes[i] = f
        }
    }

    private func deposit(_ s: Surface, _ idx: Int, amount: CGFloat) {
        let res = s.drift.add(at: idx, amount: amount)
        guard res.spill > 0, !s.isGround else { return }
        if res.at < s.drift.count / 2 {
            s.spillLeft += res.spill
            if s.spillLeft > 5 {
                spawnClump(at: CGPoint(x: s.frame.minX - 4, y: s.top + 3), amount: s.spillLeft,
                           v: CGVector(dx: -25, dy: 0), origin: s.key)
                s.spillLeft = 0
            }
        } else {
            s.spillRight += res.spill
            if s.spillRight > 5 {
                spawnClump(at: CGPoint(x: s.frame.maxX + 4, y: s.top + 3), amount: s.spillRight,
                           v: CGVector(dx: 25, dy: 0), origin: s.key)
                s.spillRight = 0
            }
        }
    }

    private func updateClumps(_ dt: CGFloat) {
        var i = 0
        while i < clumps.count {
            var c = clumps[i]
            let prevY = c.p.y
            c.v.dy -= 900 * dt
            c.v.dx *= (1 - 0.5 * dt)
            c.p.x += c.v.dx * dt
            c.p.y += c.v.dy * dt
            if let (s, idx) = surfaceHit(x: c.p.x, from: prevY, to: c.p.y, excluding: c.origin) {
                s.drift.addSpread(center: idx, amount: c.amount)
                puff(at: CGPoint(x: c.p.x, y: s.top + s.drift.heights[idx]), count: 3)
                c.node.removeFromParent()
                clumps.remove(at: i)
                continue
            }
            if c.p.y < -40 || c.p.x < -150 || c.p.x > size.width + 150 {
                c.node.removeFromParent()
                clumps.remove(at: i)
                continue
            }
            c.node.position = c.p
            clumps[i] = c
            i += 1
        }
    }

    private func updateMelt(_ dt: CGFloat) {
        var k: CGFloat = 0, lin: CGFloat = 0
        if melting > 0 {
            melting -= dt
            k = 0.9; lin = 6
        } else if !settings.snowing {
            lin = 0.4
        }
        guard lin > 0 else { return }
        for s in active {
            let d = s.drift
            var any = false
            for i in 0..<d.count where d.heights[i] > 0 {
                d.heights[i] = max(0, d.heights[i] * (1 - k * dt) - lin * dt)
                any = true
            }
            if any { d.dirty = true }
        }
    }

    // MARK: - Снежные комы и снеговики

    private func depth(_ b: SnowBody) -> Int {
        var d = 0
        var cur = b
        while let below = cur.below, d < 30 { d += 1; cur = below }
        return d
    }

    private func root(_ b: SnowBody) -> SnowBody {
        var cur = b
        var n = 0
        while let below = cur.below, n < 30 { cur = below; n += 1 }
        return cur
    }

    /// true, если `o` лежит (прямо или через другие комы) на `b`.
    private func isCarried(_ o: SnowBody, by b: SnowBody) -> Bool {
        var cur = o
        var n = 0
        while let below = cur.below, n < 30 {
            if below === b { return true }
            cur = below; n += 1
        }
        return false
    }

    private func isResting(_ b: SnowBody) -> Bool {
        let r = root(b)
        if r.held { return false }
        if case .surface = r.support { return true }
        return false
    }

    private func updateBodies(_ dt: CGFloat) {
        let ordered = bodies.map { ($0, depth($0)) }.sorted { $0.1 < $1.1 }
        for (b, d) in ordered {
            b.node.zPosition = CGFloat(d) * 0.1
            if b.held { b.node.position = b.p; continue }
            switch b.support {
            case .none:
                freeFall(b, dt)
            case .surface(let key, let off):
                if let s = surfaces[key], off >= 0, off <= s.frame.width,
                   let i = s.column(atX: s.frame.minX + off) {
                    let x = s.frame.minX + off
                    b.p = CGPoint(x: x, y: s.top + s.drift.heights[i] + b.r * 0.82)
                    b.node.isHidden = !s.drift.visible[i]
                } else {
                    b.support = .none
                    b.node.isHidden = false
                    topologyDirty = true
                }
            case .body(let below, let off):
                if bodies.contains(where: { $0 === below }) {
                    b.p = CGPoint(x: below.p.x + off, y: below.p.y + below.r * 0.78 + b.r * 0.82)
                    b.node.isHidden = below.node.isHidden
                } else {
                    b.support = .none
                    topologyDirty = true
                }
            }
            b.node.position = b.p
        }
    }

    private func freeFall(_ b: SnowBody, _ dt: CGFloat) {
        let prevBottom = b.p.y - b.r * 0.82
        b.v.dy -= 1500 * dt
        b.v.dx *= (1 - 0.3 * dt)
        b.p.x += b.v.dx * dt
        b.p.y += b.v.dy * dt
        if b.p.x < b.r { b.p.x = b.r; b.v.dx = abs(b.v.dx) * 0.4 }
        if b.p.x > size.width - b.r { b.p.x = size.width - b.r; b.v.dx = -abs(b.v.dx) * 0.4 }
        let bottom = b.p.y - b.r * 0.82
        guard b.v.dy <= 0 else { return }

        var bestY = -CGFloat.greatestFiniteMagnitude
        var newSupport: Support?
        if let (s, i) = surfaceHit(x: b.p.x, from: prevBottom, to: bottom) {
            bestY = s.top + s.drift.heights[i]
            newSupport = .surface(s.key, b.p.x - s.frame.minX)
        }
        for o in bodies where o !== b && !o.held && !isCarried(o, by: b) && isResting(o) {
            let top = o.p.y + o.r * 0.78
            if abs(b.p.x - o.p.x) < o.r * 0.8 && prevBottom >= top - 1 && bottom < top && top > bestY {
                bestY = top
                newSupport = .body(o, b.p.x - o.p.x)
            }
        }
        if let ns = newSupport {
            let impact = -b.v.dy
            b.support = ns
            b.v = .zero
            topologyDirty = true
            if impact > 450 { puff(at: CGPoint(x: b.p.x, y: bestY), count: Int(min(14, impact / 120))) }
        } else if b.p.y < -b.r * 2 {
            // упал за край экрана — ставим на землю
            b.p.y = b.r
            b.v = .zero
            b.support = .surface(.ground, b.p.x)
            topologyDirty = true
        }
    }

    private func dropBodies(on key: SurfaceKey, velocity: CGVector) {
        for b in bodies {
            if case .surface(let k, _) = b.support, k == key {
                b.support = .none
                b.v = velocity
                b.node.isHidden = false
                topologyDirty = true
            }
        }
    }

    private func refreshRoles() {
        topologyDirty = false
        var above: [ObjectIdentifier: SnowBody] = [:]
        for b in bodies {
            if let below = b.below { above[ObjectIdentifier(below)] = b }
        }
        for b in bodies {
            let up = above[ObjectIdentifier(b)]
            let hasBelow = b.below != nil
            let role: BodyRole
            if up == nil {
                role = hasBelow ? .head : .plain
            } else if let up = up, above[ObjectIdentifier(up)] == nil {
                role = .torso
            } else {
                role = .base
            }
            b.setRole(role)
        }
    }

    private func addBody(at p: CGPoint, radius: CGFloat) -> SnowBody {
        let b = SnowBody(position: p, radius: radius)
        bodies.append(b)
        bodyLayer.addChild(b.node)
        topologyDirty = true
        return b
    }

    private func bodyHit(_ pt: CGPoint) -> SnowBody? {
        var best: SnowBody?
        var bestDepth = -1
        for b in bodies where !b.node.isHidden && hypot(pt.x - b.p.x, pt.y - b.p.y) < b.r {
            let d = depth(b)
            if d > bestDepth { best = b; bestDepth = d }
        }
        return best
    }

    private func topOfStack(_ b: SnowBody) -> SnowBody {
        var cur = b
        var n = 0
        while let up = bodies.first(where: { $0.below === cur }), n < 30 { cur = up; n += 1 }
        return cur
    }

    // MARK: - Публичные действия из меню

    func spawnSnowman() {
        var xs: [CGFloat] = []
        for s in active where !s.isGround && settings.drifts {
            for i in stride(from: 12, to: s.drift.count - 12, by: 6) where s.drift.visible[i] {
                xs.append(s.frame.minX + CGFloat(i) * Drift.cell)
            }
        }
        let x = xs.randomElement() ?? CGFloat.random(in: 80...max(81, size.width - 80))
        let y0 = size.height + 60
        _ = addBody(at: CGPoint(x: x, y: y0), radius: 34)
        _ = addBody(at: CGPoint(x: x, y: y0 + 90), radius: 24)
        _ = addBody(at: CGPoint(x: x, y: y0 + 160), radius: 16)
    }

    func shakeAll() {
        for s in active where !s.isGround {
            s.velocity = CGVector(dx: CGFloat.random(in: -200...200), dy: 150)
            shed(s, fraction: 1)
            dropBodies(on: s.key, velocity: CGVector(dx: CGFloat.random(in: -150...150), dy: 250))
        }
    }

    func meltAll() {
        melting = 3
        for b in bodies {
            b.node.run(.sequence([.group([.scale(to: 0.25, duration: 2.5), .fadeOut(withDuration: 2.5)]),
                                  .removeFromParent()]))
        }
        bodies.removeAll()
        held = nil
        for c in clumps { c.node.removeFromParent() }
        clumps.removeAll()
    }

    // MARK: - Мышь (только в режиме игры)

    func handleMouseDown(_ event: NSEvent) {
        let pt = event.location(in: self)
        if event.modifierFlags.contains(.shift) || event.modifierFlags.contains(.option) {
            throwSnowball(at: pt)
            return
        }
        if let b = bodyHit(pt) {
            if event.clickCount >= 2 {
                speak(topOfStack(b))
                return
            }
            b.support = .none
            b.held = true
            held = b
            holdOffset = CGPoint(x: pt.x - b.p.x, y: pt.y - b.p.y)
            topologyDirty = true
        } else {
            let b = addBody(at: pt, radius: 9)
            b.held = true
            held = b
            holdOffset = .zero
        }
        heldVel = .zero
        lastDragTime = CACurrentMediaTime()
    }

    func handleMouseDragged(_ event: NSEvent) {
        guard let b = held else { return }
        let pt = event.location(in: self)
        var target = CGPoint(x: pt.x - holdOffset.x, y: pt.y - holdOffset.y)
        let now = CACurrentMediaTime()
        let dtm = CGFloat(max(1.0 / 240.0, now - lastDragTime))
        lastDragTime = now
        let d = CGVector(dx: target.x - b.p.x, dy: target.y - b.p.y)
        heldVel = CGVector(dx: heldVel.dx * 0.5 + d.dx / dtm * 0.5, dy: heldVel.dy * 0.5 + d.dy / dtm * 0.5)

        // Катаем ком по снегу: он собирает снег и растёт.
        let carriesOthers = bodies.contains { $0.below === b }
        if !carriesOthers, let (s, i, sy) = surfaceBelow(x: target.x, y: target.y - b.r * 0.82) {
            let bottom = target.y - b.r * 0.82
            if bottom - sy < 8 {
                if abs(d.dx) > 0.1 {
                    let want = abs(d.dx) * 0.1 * (1 + b.r / 30)
                    let rad = max(1, Int(b.r * 0.5 / Drift.cell))
                    let got = s.drift.take(around: i, radius: rad, amount: want)
                    if got > 0 {
                        b.r = min(80, sqrt(b.r * b.r + got * Drift.cell * 15 / .pi))
                    }
                }
                target.y = max(target.y, sy + b.r * 0.82)
            }
        }
        b.p = target
        b.node.position = target
    }

    func handleMouseUp(_ event: NSEvent) {
        guard let b = held else { return }
        held = nil
        b.held = false
        var v = heldVel
        if CACurrentMediaTime() - lastDragTime > 0.08 { v = .zero }
        let speed = hypot(v.dx, v.dy)
        if speed > 2200 { v = CGVector(dx: v.dx / speed * 2200, dy: v.dy / speed * 2200) }
        b.v = v
        b.support = .none
        topologyDirty = true
    }

    func handleRightMouseDown(_ event: NSEvent) {
        throwSnowball(at: event.location(in: self))
    }

    // MARK: - Снежки, брызги, реплики

    private func throwSnowball(at target: CGPoint) {
        let fromX = max(20, min(size.width - 20, target.x + CGFloat.random(in: -260...260)))
        let from = CGPoint(x: fromX, y: -30)
        let ctrl = CGPoint(x: (from.x + target.x) / 2, y: max(from.y, target.y) + 180)
        let node = SKSpriteNode(texture: Tex.ball)
        node.size = CGSize(width: 18, height: 18)
        node.position = from
        fxLayer.addChild(node)
        projectiles.append(Projectile(node: node, from: from, ctrl: ctrl, to: target, t: 0))
    }

    private func updateProjectiles(_ dt: CGFloat) {
        var i = 0
        while i < projectiles.count {
            var pr = projectiles[i]
            pr.t += dt / 0.42
            if pr.t >= 1 {
                pr.node.removeFromParent()
                projectiles.remove(at: i)
                impact(at: pr.to, from: pr.from)
                continue
            }
            let t = pr.t, u = 1 - t
            pr.node.position = CGPoint(x: u * u * pr.from.x + 2 * u * t * pr.ctrl.x + t * t * pr.to.x,
                                       y: u * u * pr.from.y + 2 * u * t * pr.ctrl.y + t * t * pr.to.y)
            pr.node.setScale(1.6 - 0.6 * t)
            projectiles[i] = pr
            i += 1
        }
    }

    private func impact(at pt: CGPoint, from: CGPoint) {
        puff(at: pt, count: 10)
        if let b = bodyHit(pt) {
            let dir: CGFloat = pt.x >= from.x ? 1 : -1
            let head = topOfStack(b)
            if !head.knockHat(into: fxLayer, direction: dir) && Int.random(in: 0..<3) == 0 && head.role == .head {
                say(["Эй!", "Ай!", "Ну всё, держись!", "Мимо! …а, нет"].randomElement()!, above: head)
            }
            if case .none = b.support {} else if b.below == nil && head === b {
                // одиночный ком отлетает
                b.support = .none
                b.v = CGVector(dx: dir * 220, dy: 320)
                topologyDirty = true
            }
            var cur: SnowBody? = root(b)
            while let c = cur { c.wobble(); cur = bodies.first { $0.below === c } }
            return
        }
        let splat = SKSpriteNode(texture: Tex.splat)
        let s = CGFloat.random(in: 34...56)
        splat.size = CGSize(width: s, height: s)
        splat.position = pt
        splat.zRotation = CGFloat.random(in: 0...(2 * .pi))
        splat.setScale(0.3)
        fxLayer.addChild(splat)
        splat.run(.sequence([
            .scale(to: 1, duration: 0.08),
            .wait(forDuration: 1.8),
            .group([.moveBy(x: 0, y: -45, duration: 3.5), .fadeOut(withDuration: 3.5),
                    .scaleY(to: 1.3, duration: 3.5)]),
            .removeFromParent(),
        ]))
    }

    private func puff(at p: CGPoint, count: Int) {
        for _ in 0..<count {
            let n = SKSpriteNode(texture: Tex.soft)
            let s = CGFloat.random(in: 4...9)
            n.size = CGSize(width: s, height: s)
            n.position = p
            fxLayer.addChild(n)
            n.run(.sequence([
                .group([.moveBy(x: CGFloat.random(in: -45...45), y: CGFloat.random(in: 8...60), duration: 0.5),
                        .fadeOut(withDuration: 0.5)]),
                .removeFromParent(),
            ]))
        }
    }

    private func speak(_ b: SnowBody) {
        if b.role == .head {
            say(SnowScene.phrases.randomElement()!, above: b)
        } else {
            say(["Я пока просто комок", "Положи на меня ещё ком!", "Покатай меня по снегу"].randomElement()!, above: b)
        }
        b.wobble()
    }

    private func say(_ text: String, above b: SnowBody) {
        let label = SKLabelNode(text: text)
        label.fontName = "HelveticaNeue-Medium"
        label.fontSize = 14
        label.fontColor = NSColor(calibratedWhite: 0.12, alpha: 1)
        label.verticalAlignmentMode = .center
        let w = label.frame.width + 22
        let bg = SKShapeNode(rect: CGRect(x: -w / 2, y: -14, width: w, height: 28), cornerRadius: 12)
        bg.fillColor = NSColor(calibratedWhite: 1, alpha: 0.95)
        bg.strokeColor = NSColor(calibratedRed: 0.6, green: 0.72, blue: 0.9, alpha: 1)
        bg.lineWidth = 1.5
        let bubble = SKNode()
        bubble.addChild(bg)
        bubble.addChild(label)
        let hatExtra: CGFloat = b.hatNode != nil ? b.r * 0.7 : 0
        bubble.position = CGPoint(x: b.p.x, y: min(size.height - 30, b.p.y + b.r + hatExtra + 26))
        bubble.setScale(0.2)
        uiLayer.addChild(bubble)
        bubble.run(.sequence([
            .scale(to: 1, duration: 0.15),
            .wait(forDuration: 2.4),
            .fadeOut(withDuration: 0.4),
            .removeFromParent(),
        ]))
    }

    // MARK: - Гирлянда и подсказка

    private func buildGarland() {
        garlandNode?.removeFromParent()
        garlandNode = nil
        guard settings.garland else { return }
        let g = SKNode()
        g.zPosition = 5
        let y0 = size.height - topInset - 1
        let span: CGFloat = 150, sag: CGFloat = 18
        let wire = CGMutablePath()
        wire.move(to: CGPoint(x: 0, y: y0))
        let colors: [NSColor] = [
            NSColor(calibratedRed: 1, green: 0.25, blue: 0.3, alpha: 1),
            NSColor(calibratedRed: 1, green: 0.8, blue: 0.2, alpha: 1),
            NSColor(calibratedRed: 0.3, green: 0.9, blue: 0.4, alpha: 1),
            NSColor(calibratedRed: 0.3, green: 0.6, blue: 1, alpha: 1),
            NSColor(calibratedRed: 1, green: 0.45, blue: 0.85, alpha: 1),
        ]
        var x: CGFloat = 0
        var n = 0
        while x < size.width {
            let p0 = CGPoint(x: x, y: y0)
            let p1 = CGPoint(x: x + span, y: y0)
            let c = CGPoint(x: x + span / 2, y: y0 - sag * 2)
            wire.addQuadCurve(to: p1, control: c)
            for k in 1...3 {
                let t = CGFloat(k) / 4, u = 1 - t
                let pt = CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * p1.x,
                                 y: u * u * p0.y + 2 * u * t * c.y + t * t * p1.y)
                g.addChild(makeBulb(at: pt, color: colors[n % colors.count]))
                n += 1
            }
            x += span
        }
        let wireNode = SKShapeNode(path: wire)
        wireNode.strokeColor = NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.14, alpha: 1)
        wireNode.lineWidth = 1.6
        wireNode.zPosition = -1
        g.addChild(wireNode)
        fxLayer.addChild(g)
        garlandNode = g
    }

    private func makeBulb(at p: CGPoint, color: NSColor) -> SKNode {
        let bulb = SKNode()
        bulb.position = p
        let socket = SKShapeNode(rect: CGRect(x: -2.5, y: -4, width: 5, height: 5), cornerRadius: 1)
        socket.fillColor = NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.14, alpha: 1)
        socket.strokeColor = .clear
        bulb.addChild(socket)
        let light = SKNode()
        let glow = SKSpriteNode(texture: Tex.soft)
        glow.size = CGSize(width: 30, height: 30)
        glow.color = color
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.alpha = 0.65
        glow.position = CGPoint(x: 0, y: -10)
        let glass = SKShapeNode(ellipseOf: CGSize(width: 7, height: 12))
        glass.fillColor = color
        glass.strokeColor = .clear
        glass.position = CGPoint(x: 0, y: -10)
        light.addChild(glow)
        light.addChild(glass)
        bulb.addChild(light)
        light.run(.repeatForever(.sequence([
            .wait(forDuration: Double.random(in: 0.3...1.6)),
            .fadeAlpha(to: 0.3, duration: 0.25),
            .wait(forDuration: Double.random(in: 0.2...0.9)),
            .fadeAlpha(to: 1, duration: 0.25),
        ])))
        return bulb
    }

    private func updateHint() {
        hintNode?.removeFromParent()
        hintNode = nil
        guard playMode else { return }
        let lines = [
            "❄  Режим игры  ❄",
            "Тяни мышкой по снегу — катай ком  •  Положи ком на ком — будет снеговик",
            "Правый клик или ⇧-клик — бросить снежок  •  Двойной клик — поболтать  •  Esc — выход",
        ]
        let node = SKNode()
        var labels: [SKLabelNode] = []
        var maxW: CGFloat = 0
        for (i, t) in lines.enumerated() {
            let l = SKLabelNode(text: t)
            l.fontName = i == 0 ? "HelveticaNeue-Bold" : "HelveticaNeue"
            l.fontSize = i == 0 ? 16 : 13
            l.fontColor = .white
            l.verticalAlignmentMode = .center
            l.position = CGPoint(x: 0, y: CGFloat(1 - i) * 22)
            labels.append(l)
            maxW = max(maxW, l.frame.width)
        }
        let bg = SKShapeNode(rect: CGRect(x: -maxW / 2 - 20, y: -40, width: maxW + 40, height: 80), cornerRadius: 16)
        bg.fillColor = NSColor(calibratedRed: 0.05, green: 0.1, blue: 0.2, alpha: 0.7)
        bg.strokeColor = NSColor(calibratedRed: 0.6, green: 0.75, blue: 1, alpha: 0.6)
        node.addChild(bg)
        labels.forEach { node.addChild($0) }
        node.position = CGPoint(x: size.width / 2, y: bottomInset + 80)
        node.alpha = 0
        uiLayer.addChild(node)
        node.run(.sequence([.fadeIn(withDuration: 0.3), .wait(forDuration: 6), .fadeAlpha(to: 0.35, duration: 1)]))
        hintNode = node
    }
}
