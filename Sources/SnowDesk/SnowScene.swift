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
    /// Сколько времени снег ссыпается с окна, ушедшего в полосу Stage Manager.
    var collapseT: CGFloat = 0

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
    /// Снежок от обычного клика: только облачко, без следа на экране.
    var gentle = false
}

final class SnowScene: SKScene {
    private let screenFrame: CGRect
    private let topInset: CGFloat
    private(set) var bottomInset: CGFloat
    /// Положение Dock: высота нижней полосы и ширина боковых (из NSScreen.frame и visibleFrame).
    private var dockBottom: CGFloat = 0
    private var dockLeft: CGFloat = 0
    private var dockRight: CGFloat = 0
    private var dockAutohide = false
    /// Dock с автоскрытием сейчас выехал (курсор у края экрана): снег внизу на это время прячем.
    private var dockPeek = false
    private var dockCheckTime: CFTimeInterval = -100
    private var groundMaxH: CGFloat = 36
    private var collapsing: [Surface] = []
    private var settings: Settings { Settings.shared }

    var playMode = false { didSet { updateHint() } }

    var surfaces: [SurfaceKey: Surface] = [:]
    /// Поверхности от переднего окна к заднему; земля последняя.
    var active: [Surface] = []
    private var ghosts: [Int: (drift: Drift, time: CFTimeInterval)] = [:]
    private var occluders: [(order: Int, rect: CGRect)] = []
    private var flakes: [Flake] = []
    private var clumps: [Clump] = []
    private var projectiles: [Projectile] = []
    var bodies: [SnowBody] = []
    var crew: GnomeCrew?

    // Настройки, прочитанные один раз (UserDefaults не читаем каждый кадр).
    private var snowingOn = true
    private var windMode = 3
    private var windMul: CGFloat = 1
    private var speedMul: CGFloat = 1
    private var sizeMul: CGFloat = 0
    var driftsOn = true
    private var cursorWindOn = true
    private var cursorDriftsOn = true
    private var clickSnowballsOn = true
    private var windowMaxH: CGFloat = 30
    private var knocked: CGFloat = 0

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
    var topologyDirty = false

    private let driftLayer = SKNode()
    private let flakeLayer = SKNode()
    let bodyLayer = SKNode()
    let fxLayer = SKNode()
    private let uiLayer = SKNode()
    private var garland: Garland?
    private var garlandScheme = -1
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
        ground.drift.spans = [Drift.Span(x0: 0, x1: size.width, limit: .greatestFiniteMagnitude)]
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
        let st = settings
        snowingOn = st.snowing
        windMode = st.wind
        windMul = Settings.windStrengths[st.windStrength]
        speedMul = Settings.fallSpeeds[st.fallSpeed]
        driftsOn = st.drifts
        cursorWindOn = st.cursorWind
        cursorDriftsOn = st.cursorDrifts
        clickSnowballsOn = st.clickSnowballs
        windowMaxH = Settings.driftHeights[st.driftHeight]
        groundMaxH = Settings.groundHeights[st.groundHeight]
        for s in surfaces.values {
            s.drift.maxHeight = s.isGround ? groundMaxH : windowMaxH
            s.drift.dirty = true
        }

        let newSize = Settings.flakeSizes[st.flakeSize]
        if newSize != sizeMul {
            sizeMul = newSize
            for f in flakes { f.node.removeFromParent() }
            flakes.removeAll()
        }
        let density = Settings.densities[st.intensity]
        let target = Int(density * size.width * size.height / (1440 * 900))
        while flakes.count < target { flakes.append(makeFlake(randomY: true)) }
        while flakes.count > target { flakes.removeLast().node.removeFromParent() }
        if !snowingOn {
            for i in flakes.indices where flakes[i].p.y > size.height {
                flakes[i].active = false
                flakes[i].node.isHidden = true
            }
        }
        for s in active where !s.isGround { s.shape.isHidden = !driftsOn }

        if !st.garland {
            garland?.node.removeFromParent()
            garland = nil
        } else {
            if garland == nil || garlandScheme != st.garlandScheme {
                garland?.node.removeFromParent()
                let g = Garland(width: size.width, y0: size.height - topInset - 1, scheme: st.garlandScheme)
                fxLayer.addChild(g.node)
                garland = g
                garlandScheme = st.garlandScheme
            }
            garland?.configure(mode: st.garlandMode,
                               speed: Settings.garlandSpeeds[st.garlandSpeed],
                               brightness: Settings.garlandBrightness[st.garlandBrightness])
        }
    }

    private func makeFlake(randomY: Bool) -> Flake {
        let size = CGFloat.random(in: 1.6...6.5) * sizeMul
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
        return Flake(node: node, p: p, vx: 0, speed: 28 + min(size, 9) * 13 + CGFloat.random(in: -6...6),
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
        switch windMode {
        case 1: return -30 * windMul
        case 2: return 30 * windMul
        case 3: return (38 * sin(time * 0.23) + 18 * sin(time * 0.9 + 1.3)) * windMul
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
        updateCursorDrifts()
        updateFlakes(dt)
        updateClumps(dt)
        updateBodies(dt)
        updateDock(now: now)
        updateCollapsing(dt)
        updateGnomes(dt)
        updateProjectiles(dt)
        updateMelt(dt)
        garland?.update(dt: dt)
        if topologyDirty { refreshRoles() }
        if frameNo % 3 == 0 {
            for s in active { s.drift.settle(rate: 0.06) }
        }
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
            // Окно в полосе Stage Manager показано наклонённой миниатюрой: снег на него не кладём,
            // а то, что уже лежало, ссыпается вниз.
            if w.inStrip {
                if let s = surfaces.removeValue(forKey: .window(w.id)) { startCollapse(s) }
                ghosts[w.id] = nil
                continue
            }
            occluders.append((order, r))
            guard driftsOn else { continue }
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
                if abs(r.width - s.frame.width) > 0.5 {
                    // тянут за левый край — правый стоит на месте
                    let fromLeft = abs(r.maxX - s.frame.maxX) < 0.5 && abs(r.minX - s.frame.minX) > 0.5
                    s.drift.resize(width: r.width, fromLeft: fromLeft)
                }
                s.frame = r
                s.order = order
            } else {
                let drift: Drift
                if let g = ghosts.removeValue(forKey: w.id) {
                    drift = g.drift
                    drift.resize(width: r.width)
                } else {
                    drift = Drift(width: r.width, maxHeight: windowMaxH, taper: true)
                }
                drift.maxHeight = windowMaxH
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

    /// Какие куски верхней кромки окна видны. Кромка обрезается краями экрана и окнами,
    /// стоящими впереди: если переднее окно закрывает саму кромку, там снега не видно;
    /// если его нижний край висит чуть выше кромки, сугроб срезается по этому краю.
    private func computeVisibility(_ s: Surface) {
        let d = s.drift
        let top = s.top
        let minX = s.frame.minX
        var spans: [Drift.Span]
        if s.isGround {
            // Сугробы внизу не заходят на боковой Dock (нижний Dock они не перекрывают: лежат над ним).
            let x0 = dockAutohide ? 0 : dockLeft
            let x1 = s.frame.width - (dockAutohide ? 0 : dockRight)
            spans = x1 > x0 ? [Drift.Span(x0: x0, x1: x1, limit: .greatestFiniteMagnitude)] : []
        } else {
            let x0 = max(0, -minX), x1 = min(s.frame.width, size.width - minX)
            let limit = size.height - top
            spans = x1 > x0 && limit > 0.5 ? [Drift.Span(x0: x0, x1: x1, limit: limit)] : []
        }
        let reach = d.maxHeight + 4
        for f in occluders where f.order < s.order && !spans.isEmpty {
            let r = f.rect
            guard r.maxX > minX, r.minX < s.frame.maxX else { continue }
            guard r.maxY > top - 1 else { continue }          // переднее окно целиком ниже кромки
            let limit: CGFloat = r.minY <= top + 0.5 ? 0 : r.minY - top
            guard limit < reach else { continue }              // висит высоко, сугроб не достаёт
            spans = Drift.clip(spans, a: r.minX - minX, b: r.maxX - minX, limit: limit)
        }
        d.setSpans(spans)
    }

    /// Ищет поверхность, которую пересекла точка, падая от y0 к y1.
    func surfaceHit(x: CGFloat, from y0: CGFloat, to y1: CGFloat,
                            excluding ex: SurfaceKey? = nil) -> (Surface, Int)? {
        var best: (Surface, Int)?
        var bestY = -CGFloat.greatestFiniteMagnitude
        for s in active {
            if let ex = ex, s.key == ex { continue }
            if !driftsOn && !s.isGround { continue }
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
            if !driftsOn && !s.isGround { continue }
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

    /// Самый передний сугроб, в котором (или у самой поверхности которого) находится точка.
    private func driftUnder(_ p: CGPoint, above: CGFloat, below: CGFloat) -> (Surface, Int)? {
        for s in active {
            if !driftsOn && !s.isGround { continue }
            guard let i = s.column(atX: p.x), s.drift.visible[i] else { continue }
            let ly = p.y - s.top
            if ly > -below && ly < s.drift.heights[i] + above { return (s, i) }
        }
        return nil
    }

    func spawnClump(at p: CGPoint, amount: CGFloat, v: CGVector, origin: SurfaceKey?, small: Bool = false) {
        guard clumps.count < 420 else { return }
        let node = SKSpriteNode(texture: Tex.soft)
        let s = small ? 3 + sqrt(amount) * 1.8 : 7 + sqrt(amount) * 3
        node.size = CGSize(width: s, height: s)
        node.position = p
        flakeLayer.addChild(node)
        clumps.append(Clump(node: node, p: p, v: v, amount: amount, origin: origin))
    }

    // MARK: - Снежинки

    private func updateFlakes(_ dt: CGFloat) {
        let wind = currentWind()
        let snowing = snowingOn
        let cursor = cursorWindOn && mouse.x > -9000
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
            f.p.y -= f.speed * speedMul * dt

            var recycle = false
            if let (s, idx) = surfaceHit(x: f.p.x, from: prevY, to: f.p.y) {
                if melting <= 0 { deposit(s, idx, amount: f.size * rate / max(0.6, sqrt(sizeMul))) }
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

    /// Снежинка ложится на сугроб; снег делится между соседними ячейками, чтобы слой рос ровно.
    private func deposit(_ s: Surface, _ idx: Int, amount: CGFloat) {
        let d = s.drift
        var spill: CGFloat = 0
        var at = idx
        for (k, w) in [(-1, CGFloat(0.25)), (0, 0.5), (1, 0.25)] {
            var j = idx + k
            if j < 0 || j >= d.count || !d.visible[j] { j = idx }
            let res = d.add(at: j, amount: amount * w)
            if res.spill > 0 { spill += res.spill; at = res.at }
        }
        guard spill > 0, !s.isGround else { return }
        let res = (spill: spill, at: at)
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
        } else if !snowingOn {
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

    func root(_ b: SnowBody) -> SnowBody {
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

    func isResting(_ b: SnowBody) -> Bool {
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

    func topOfStack(_ b: SnowBody) -> SnowBody {
        var cur = b
        var n = 0
        while let up = bodies.first(where: { $0.below === cur }), n < 30 { cur = up; n += 1 }
        return cur
    }

    // MARK: - Публичные действия из меню

    func spawnSnowman() {
        var xs: [CGFloat] = []
        for s in active where !s.isGround && driftsOn {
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

    /// Мгновенно убирает весь снег с окон и с земли (снеговики остаются).
    func clearSnow() {
        for s in surfaces.values {
            if s.drift.heights.contains(where: { $0 > 2 }) && s.drift.visible.contains(true) {
                for _ in 0..<6 {
                    let x = s.frame.minX + CGFloat.random(in: 0...s.frame.width)
                    if x > 0 && x < size.width { puff(at: CGPoint(x: x, y: s.top + 4), count: 2) }
                }
            }
            s.drift.clear()
            s.spillLeft = 0
            s.spillRight = 0
        }
        ghosts.removeAll()
        for c in clumps { c.node.removeFromParent() }
        clumps.removeAll()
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
            // Ком лепится из снега под курсором: без снега — нет кома.
            guard let (s, i, sy) = surfaceBelow(x: pt.x, y: pt.y), pt.y - sy < 30 else {
                puff(at: pt, count: 3)
                return
            }
            let need = CGFloat.pi * 9 * 9 / (Drift.cell * SnowScene.packing)
            let got = s.drift.scoop(around: i, radius: 5, fraction: 0.7, limit: need)
            let r = sqrt(got * Drift.cell * SnowScene.packing / .pi)
            guard r >= 4 else {
                if got > 0 { s.drift.addSpread(center: i, amount: got) }
                puff(at: pt, count: 3)
                return
            }
            puff(at: CGPoint(x: pt.x, y: sy), count: 4)
            let b = addBody(at: CGPoint(x: pt.x, y: max(pt.y, s.top + s.drift.heights[i] + r * 0.82)), radius: r)
            b.held = true
            held = b
            holdOffset = CGPoint(x: pt.x - b.p.x, y: pt.y - b.p.y)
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
        // Весь прирост кома взят из сугроба: площадь кома растёт ровно на столько,
        // сколько снега убыло (с небольшим коэффициентом утрамбовки), а в сугробе остаётся борозда.
        let carriesOthers = bodies.contains { $0.below === b }
        if !carriesOthers, let (s, i, sy) = surfaceBelow(x: target.x, y: target.y - b.r * 0.82) {
            let bottom = target.y - b.r * 0.82
            if bottom - sy < 8 {
                let dist = abs(d.dx)
                if dist > 0.1 && b.r < SnowScene.maxBall {
                    let rad = max(1, Int(b.r * 0.6 / Drift.cell))
                    let contact = CGFloat(2 * rad + 1) * Drift.cell
                    let frac = min(0.6, dist / contact * 1.3)
                    let roomArea = .pi * (SnowScene.maxBall * SnowScene.maxBall - b.r * b.r)
                    let got = s.drift.scoop(around: i, radius: rad, fraction: frac,
                                            limit: roomArea / (Drift.cell * SnowScene.packing))
                    if got > 0 {
                        b.r = min(SnowScene.maxBall, sqrt(b.r * b.r + got * Drift.cell * SnowScene.packing / .pi))
                        if got > 1.5 && Int.random(in: 0..<3) == 0 {
                            puff(at: CGPoint(x: target.x - (d.dx > 0 ? 1 : -1) * b.r * 0.8, y: sy + 2), count: 1)
                        }
                    }
                }
                let nsy = s.top + s.drift.heights[i]
                target.y = max(target.y, nsy + b.r * 0.82)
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

    // MARK: - Dock и Stage Manager

    /// Раз в пару секунд пересчитывает положение Dock: сугробы внизу лежат на верхней кромке
    /// нижнего Dock и не заходят на боковой. При автоскрытии снег внизу прячется, пока Dock выдвинут.
    private func updateDock(now: CFTimeInterval) {
        if now - dockCheckTime > 2 {
            dockCheckTime = now
            dockAutohide = WindowTracker.shared.dockAutohide
            if let scr = NSScreen.screens.first(where: { $0.frame == screenFrame }) {
                let f = scr.frame, vf = scr.visibleFrame
                dockBottom = max(0, vf.minY - f.minY)
                dockLeft = max(0, vf.minX - f.minX)
                dockRight = max(0, f.maxX - vf.maxX)
            }
            bottomInset = dockBottom
            let top = (!dockAutohide && dockBottom > 6) ? dockBottom : 0
            if let g = surfaces[.ground], abs(g.top - top) > 0.5 {
                g.frame = CGRect(x: 0, y: top - 2000, width: size.width, height: 2000)
                g.shape.position = CGPoint(x: 0, y: top)
                g.drift.dirty = true
            }
        }
        guard let g = surfaces[.ground] else { return }
        if dockAutohide && mouse.x > -9000 {
            let band: CGFloat = 90
            let atEdge = mouse.y < 4 || mouse.x < 4 || mouse.x > size.width - 4
            let inDock = mouse.y < band || mouse.x < band || mouse.x > size.width - band
            if atEdge { dockPeek = true } else if !inDock { dockPeek = false }
        } else {
            dockPeek = false
        }
        let target: CGFloat = dockPeek ? 0 : 1
        if abs(g.shape.alpha - target) > 0.01 {
            g.shape.alpha += (target - g.shape.alpha) * 0.25
        }
    }

    private func startCollapse(_ s: Surface) {
        dropBodies(on: s.key, velocity: CGVector(dx: 0, dy: 60))
        s.collapseT = 0
        s.velocity = .zero
        collapsing.append(s)
        topologyDirty = true
    }

    /// Снег с окна, ушедшего в полосу Stage Manager, плавно ссыпается вниз за ~0,7 с.
    private func updateCollapsing(_ dt: CGFloat) {
        guard !collapsing.isEmpty else { return }
        active.removeAll { s in collapsing.contains { $0 === s } }
        var i = 0
        while i < collapsing.count {
            let s = collapsing[i]
            let before = Int(s.collapseT / 0.12)
            s.collapseT += dt
            if Int(s.collapseT / 0.12) != before { shed(s, fraction: 0.35) }
            s.shape.alpha = max(0, 1 - s.collapseT / 0.7)
            if s.drift.dirty { s.rebuildPath() }
            if s.collapseT >= 0.7 {
                shed(s, fraction: 1)
                s.shape.removeFromParent()
                collapsing.remove(at: i)
                continue
            }
            i += 1
        }
    }

    // MARK: - Курсор и сугробы

    /// Курсор, проходя по сугробу, продавливает в нём след и сбивает немного снега.
    private func updateCursorDrifts() {
        guard cursorDriftsOn, mouse.x > -9000, held == nil else { return }
        guard hypot(mouseVel.dx, mouseVel.dy) > 25 else { return }
        guard let (s, _) = driftUnder(mouse, above: 6, below: 2) else { return }
        let removed = s.drift.dent(x: mouse.x - s.frame.minX, y: mouse.y - s.top, radius: 9)
        guard removed > 0.05 else { return }
        knocked += removed
        if knocked > 1.5 {
            let n = knocked > 8 ? 3 : 1
            for _ in 0..<n {
                spawnClump(at: CGPoint(x: mouse.x + CGFloat.random(in: -4...4), y: mouse.y + 4),
                           amount: knocked / CGFloat(n),
                           v: CGVector(dx: mouseVel.dx * 0.3 + CGFloat.random(in: -35...35),
                                       dy: CGFloat.random(in: 60...170) + max(0, mouseVel.dy * 0.15)),
                           origin: nil, small: true)
            }
            knocked = 0
        }
    }

    /// Клик в любом месте экрана (в обычном режиме): туда летит снежок и разбивается облачком снега.
    /// Если снежки выключены, клик по сугробу просто выбивает из него горсть снежинок.
    func handleGlobalClick(_ g: CGPoint) {
        let p = CGPoint(x: g.x - screenFrame.minX, y: g.y - screenFrame.minY)
        if clickSnowballsOn {
            throwSnowball(at: p, gentle: true)
        } else {
            knockSnow(at: p)
        }
    }

    /// Выбивает горсть снежинок из сугроба в точке (координаты сцены).
    @discardableResult
    func knockSnow(at p: CGPoint) -> Bool {
        guard cursorDriftsOn else { return false }
        guard let (s, _) = driftUnder(p, above: 10, below: 4) else { return false }
        let lx = p.x - s.frame.minX
        let removed = s.drift.dent(x: lx, y: p.y - s.top + 5, radius: 15)
        guard removed > 0.5 else { return false }
        let surfaceY = s.top + s.drift.height(atLocalX: lx)
        let n = max(5, min(20, Int(removed / 3)))
        for _ in 0..<n {
            let a = CGFloat.random(in: 0.3...(.pi - 0.3))
            let sp = CGFloat.random(in: 150...380)
            spawnClump(at: CGPoint(x: p.x + CGFloat.random(in: -6...6), y: surfaceY + 3),
                       amount: removed / CGFloat(n),
                       v: CGVector(dx: cos(a) * sp, dy: sin(a) * sp), origin: nil, small: true)
        }
        puff(at: CGPoint(x: p.x, y: surfaceY), count: 6)
        return true
    }

    static let packing: CGFloat = 1.3
    static let maxBall: CGFloat = 80

    // MARK: - Снежки, брызги, реплики

    private func throwSnowball(at target: CGPoint, gentle: Bool = false) {
        let fromX = max(20, min(size.width - 20, target.x + CGFloat.random(in: -260...260)))
        let from = CGPoint(x: fromX, y: -30)
        let ctrl = CGPoint(x: (from.x + target.x) / 2, y: max(from.y, target.y) + 180)
        let node = SKSpriteNode(texture: Tex.ball)
        node.size = CGSize(width: 18, height: 18)
        node.position = from
        fxLayer.addChild(node)
        projectiles.append(Projectile(node: node, from: from, ctrl: ctrl, to: target, t: 0, gentle: gentle))
    }

    private func updateProjectiles(_ dt: CGFloat) {
        var i = 0
        while i < projectiles.count {
            var pr = projectiles[i]
            pr.t += dt / 0.42
            if pr.t >= 1 {
                pr.node.removeFromParent()
                projectiles.remove(at: i)
                impact(at: pr.to, from: pr.from, gentle: pr.gentle)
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

    private func impact(at pt: CGPoint, from: CGPoint, gentle: Bool = false) {
        snowCloud(at: pt)
        if knockSnow(at: pt) { return }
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
        if hitGnome(at: pt, from: from) { return }
        guard !gentle else { return }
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

    /// Снежок разбивается: облачко снежной пыли и разлетающиеся крошки.
    func snowCloud(at p: CGPoint) {
        let ring = SKSpriteNode(texture: Tex.soft)
        ring.size = CGSize(width: 22, height: 22)
        ring.position = p
        ring.alpha = 0.9
        fxLayer.addChild(ring)
        ring.run(.sequence([.group([.scale(to: 3.4, duration: 0.45), .fadeOut(withDuration: 0.45)]), .removeFromParent()]))
        for _ in 0..<16 {
            let n = SKSpriteNode(texture: Tex.soft)
            let s = CGFloat.random(in: 3...8)
            n.size = CGSize(width: s, height: s)
            n.position = p
            fxLayer.addChild(n)
            let a = CGFloat.random(in: 0...(2 * .pi))
            let d = CGFloat.random(in: 18...55)
            n.run(.sequence([
                .group([.moveBy(x: cos(a) * d, y: sin(a) * d, duration: 0.35),
                        .fadeOut(withDuration: 0.6)]),
                .removeFromParent(),
            ]))
            n.run(.sequence([.wait(forDuration: 0.3), .moveBy(x: 0, y: -25, duration: 0.3)]))
        }
    }

    func puff(at p: CGPoint, count: Int) {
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

    func say(_ text: String, above b: SnowBody) {
        let hatExtra: CGFloat = b.hatNode != nil ? b.r * 0.7 : 0
        say(text, at: CGPoint(x: b.p.x, y: b.p.y + b.r + hatExtra + 26))
    }

    func say(_ text: String, at p: CGPoint) {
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
        bubble.position = CGPoint(x: max(w / 2 + 6, min(size.width - w / 2 - 6, p.x)), y: min(size.height - 30, p.y))
        bubble.setScale(0.2)
        uiLayer.addChild(bubble)
        bubble.run(.sequence([
            .scale(to: 1, duration: 0.15),
            .wait(forDuration: 2.4),
            .fadeOut(withDuration: 0.4),
            .removeFromParent(),
        ]))
    }

    // MARK: - Подсказка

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
