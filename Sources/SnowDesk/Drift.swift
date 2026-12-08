import CoreGraphics

/// Сугроб: карта высот с шагом `cell` пикселей. Координаты локальные:
/// x от левого края поверхности, y от её верхней кромки.
final class Drift {
    static let cell: CGFloat = 3

    /// Видимый кусок кромки: [x0, x1) в локальных координатах. Выше `limit` снег не рисуется
    /// (там нижний край окна, стоящего впереди, или верх экрана).
    struct Span: Equatable {
        var x0: CGFloat
        var x1: CGFloat
        var limit: CGFloat
    }

    var heights: [CGFloat]
    var visible: [Bool]
    var spans: [Span]
    private(set) var width: CGFloat
    var maxHeight: CGFloat
    let taper: Bool
    var dirty = true
    /// Предельный перепад высот между соседними ячейками (угол естественного откоса).
    let maxSlope: CGFloat = 1.6

    init(width: CGFloat, maxHeight: CGFloat, taper: Bool) {
        let n = max(1, Int((width / Drift.cell).rounded(.up)))
        self.width = width
        heights = Array(repeating: 0, count: n)
        visible = Array(repeating: true, count: n)
        spans = [Span(x0: 0, x1: width, limit: .greatestFiniteMagnitude)]
        self.maxHeight = maxHeight
        self.taper = taper
    }

    var count: Int { heights.count }

    /// Меняет ширину. Если окно тянут за левый край, снег сохраняется у правого края, и наоборот.
    func resize(width w: CGFloat, fromLeft: Bool = false) {
        width = w
        let n = max(1, Int((w / Drift.cell).rounded(.up)))
        if n > count {
            let extra = Array(repeating: CGFloat(0), count: n - count)
            let extraVis = Array(repeating: true, count: n - count)
            if fromLeft {
                heights.insert(contentsOf: extra, at: 0)
                visible.insert(contentsOf: extraVis, at: 0)
            } else {
                heights.append(contentsOf: extra)
                visible.append(contentsOf: extraVis)
            }
        } else if n < count {
            let k = count - n
            if fromLeft {
                heights.removeFirst(k)
                visible.removeFirst(k)
            } else {
                heights.removeLast(k)
                visible.removeLast(k)
            }
        }
        dirty = true
    }

    func index(forLocalX x: CGFloat) -> Int? {
        guard x >= 0 else { return nil }
        let i = Int(x / Drift.cell)
        return i < count ? i : nil
    }

    /// Предел высоты в ячейке: у краёв окна сугроб скруглён.
    func cap(_ i: Int) -> CGFloat {
        guard taper else { return maxHeight }
        let d = CGFloat(min(i, count - 1 - i))
        return min(maxHeight, 1.5 + d * 2.0)
    }

    /// Высота сугроба в произвольной точке (линейно между центрами ячеек).
    func height(atLocalX x: CGFloat) -> CGFloat {
        let f = x / Drift.cell - 0.5
        let i = Int(f.rounded(.down))
        let t = f - CGFloat(i)
        let a = heights[max(0, min(count - 1, i))]
        let b = heights[max(0, min(count - 1, i + 1))]
        return a + (b - a) * t
    }

    /// Видимый кусок, в который попадает точка, если он есть.
    func span(containing x: CGFloat) -> Span? {
        spans.first { x >= $0.x0 && x <= $0.x1 }
    }

    /// Добавляет снег в ячейку; снег скатывается вниз по склону.
    /// Возвращает, сколько снега не поместилось (свалилось с края), и ячейку, где это случилось.
    @discardableResult
    func add(at i: Int, amount: CGFloat) -> (spill: CGFloat, at: Int) {
        guard i >= 0 && i < count else { return (amount, max(0, min(count - 1, i))) }
        heights[i] += amount
        var j = i
        for _ in 0..<12 {
            let h = heights[j]
            var best = j
            var bestH = h
            let order = Bool.random() ? [j - 1, j + 1] : [j + 1, j - 1]
            for n in order where n >= 0 && n < count {
                if heights[n] < bestH { best = n; bestH = heights[n] }
            }
            let diff = h - bestH
            if best != j && diff > maxSlope {
                let move = (diff - maxSlope) * 0.5
                heights[j] -= move
                heights[best] += move
                j = best
            } else {
                break
            }
        }
        dirty = true
        let c = cap(j)
        if heights[j] > c {
            let s = heights[j] - c
            heights[j] = c
            return (s, j)
        }
        return (0, j)
    }

    /// Насыпает комок снега «горкой» на несколько ячеек.
    func addSpread(center i: Int, amount: CGFloat) {
        let w = max(1, min(10, Int(amount / 2.5)))
        var sum: CGFloat = 0
        for k in -w...w { sum += CGFloat(w + 1 - abs(k)) }
        for k in -w...w {
            let j = max(0, min(count - 1, i + k))
            add(at: j, amount: amount * CGFloat(w + 1 - abs(k)) / sum)
        }
    }

    /// Сгребает долю снега вокруг ячейки (ком катится по сугробу). В центре берётся больше, к краям меньше.
    /// Возвращает, сколько снега взято; не больше `limit`.
    func scoop(around i: Int, radius: Int, fraction: CGFloat,
               limit: CGFloat = .greatestFiniteMagnitude) -> CGFloat {
        let r = max(0, radius)
        var want: [(Int, CGFloat)] = []
        var total: CGFloat = 0
        for k in -r...r {
            let j = i + k
            guard j >= 0 && j < count && visible[j] && heights[j] > 0 else { continue }
            let w = 1 - CGFloat(abs(k)) / CGFloat(r + 1) * 0.6
            let t = heights[j] * min(1, fraction * w)
            want.append((j, t))
            total += t
        }
        guard total > 0 else { return 0 }
        let scale = min(1, limit / total)
        for (j, t) in want { heights[j] = max(0, heights[j] - t * scale) }
        dirty = true
        return total * scale
    }

    /// Вдавливает снег кругом радиуса `r` с центром (x, y) в локальных координатах:
    /// всё, что выше нижней кромки круга, выбивается. Возвращает количество выбитого снега.
    func dent(x: CGFloat, y: CGFloat, radius r: CGFloat) -> CGFloat {
        let i0 = max(0, Int(((x - r) / Drift.cell).rounded(.down)))
        let i1 = min(count - 1, Int(((x + r) / Drift.cell).rounded(.down)))
        guard i0 <= i1 else { return 0 }
        var removed: CGFloat = 0
        for j in i0...i1 where visible[j] {
            let dx = (CGFloat(j) + 0.5) * Drift.cell - x
            guard abs(dx) < r else { continue }
            let bottom = max(0, y - (r * r - dx * dx).squareRoot())
            if heights[j] > bottom {
                removed += heights[j] - bottom
                heights[j] = bottom
            }
        }
        if removed > 0 { dirty = true }
        return removed
    }

    /// Снег понемногу оседает и разглаживается в ровный слой (диффузия высот).
    /// Количество снега сохраняется; срезается только то, что выше предела.
    func settle(rate: CGFloat) {
        let n = count
        guard n > 2 else { return }
        var prev = heights[0]
        var changed = false
        for i in 0..<n {
            let h = heights[i]
            let l = i > 0 ? prev : h
            let r = i + 1 < n ? heights[i + 1] : h
            prev = h
            if h == 0 && l == 0 && r == 0 { continue }
            var nh = h + rate * (l + r - 2 * h)
            let c = cap(i)
            if nh > c { nh = c }
            if nh < 0 { nh = 0 }
            if abs(nh - h) > 0.004 { changed = true }
            heights[i] = nh
        }
        if changed { dirty = true }
    }

    func clear() {
        for i in heights.indices { heights[i] = 0 }
        dirty = true
    }

    /// Пересчитывает видимость ячеек по видимым кускам.
    /// Возвращает true, если что-то поменялось.
    @discardableResult
    func setSpans(_ new: [Span]) -> Bool {
        guard new != spans else { return false }
        spans = new
        var k = 0
        let sorted = new.sorted { $0.x0 < $1.x0 }
        for i in 0..<count {
            let cx = (CGFloat(i) + 0.5) * Drift.cell
            while k < sorted.count && sorted[k].x1 <= cx { k += 1 }
            visible[i] = k < sorted.count && sorted[k].x0 <= cx
        }
        dirty = true
        return true
    }

    /// Вырезает из видимых кусков отрезок [a, b): там высота ограничена `limit` (0 — не видно совсем).
    static func clip(_ spans: [Span], a: CGFloat, b: CGFloat, limit: CGFloat) -> [Span] {
        var out: [Span] = []
        for s in spans {
            if b <= s.x0 || a >= s.x1 { out.append(s); continue }
            if a > s.x0 { out.append(Span(x0: s.x0, x1: a, limit: s.limit)) }
            let m0 = max(a, s.x0), m1 = min(b, s.x1)
            let nl = min(s.limit, limit)
            if nl > 0.5 && m1 > m0 { out.append(Span(x0: m0, x1: m1, limit: nl)) }
            if b < s.x1 { out.append(Span(x0: b, x1: s.x1, limit: s.limit)) }
        }
        return out
    }

    /// Контур сугроба: отдельный кусок для каждого видимого участка, с точной обрезкой по краям.
    func makePath() -> CGPath {
        let path = CGMutablePath()
        let cell = Drift.cell
        var pts: [CGPoint] = []
        for s in spans {
            guard s.x1 - s.x0 > 0.5 else { continue }
            pts.removeAll(keepingCapacity: true)
            pts.append(CGPoint(x: s.x0, y: min(s.limit, height(atLocalX: s.x0))))
            var k = max(0, Int((s.x0 / cell - 0.5).rounded(.up)))
            while k < count {
                let cx = (CGFloat(k) + 0.5) * cell
                if cx >= s.x1 { break }
                if cx > s.x0 { pts.append(CGPoint(x: cx, y: min(s.limit, heights[k]))) }
                k += 1
            }
            pts.append(CGPoint(x: s.x1, y: min(s.limit, height(atLocalX: s.x1))))
            guard pts.contains(where: { $0.y > 0.35 }) else { continue }
            // У настоящего края окна сугроб скруглён, а там, где его закрывает другое окно
            // или край экрана, — ровный вертикальный срез.
            if s.x0 < 0.5 { pts[0].y *= 0.5 }
            if s.x1 > width - 0.5 { pts[pts.count - 1].y *= 0.5 }
            path.move(to: CGPoint(x: s.x0, y: -1))
            path.addLine(to: pts[0])
            var prev = pts[0]
            for p in pts.dropFirst() {
                let mid = CGPoint(x: (prev.x + p.x) / 2, y: (prev.y + p.y) / 2)
                path.addQuadCurve(to: mid, control: prev)
                prev = p
            }
            path.addLine(to: prev)
            path.addLine(to: CGPoint(x: s.x1, y: -1))
            path.closeSubpath()
        }
        return path
    }
}
