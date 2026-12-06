import CoreGraphics

/// Сугроб: карта высот с шагом `cell` пикселей. Координаты локальные:
/// x от левого края поверхности, y от её верхней кромки.
final class Drift {
    static let cell: CGFloat = 3

    var heights: [CGFloat]
    var visible: [Bool]
    let maxHeight: CGFloat
    let taper: Bool
    var dirty = true
    /// Предельный перепад высот между соседними ячейками (угол естественного откоса).
    let maxSlope: CGFloat = 1.6

    init(width: CGFloat, maxHeight: CGFloat, taper: Bool) {
        let n = max(1, Int(ceil(width / Drift.cell)))
        heights = Array(repeating: 0, count: n)
        visible = Array(repeating: true, count: n)
        self.maxHeight = maxHeight
        self.taper = taper
    }

    var count: Int { heights.count }

    func resize(width: CGFloat) {
        let n = max(1, Int(ceil(width / Drift.cell)))
        if n > count {
            heights.append(contentsOf: Array(repeating: 0, count: n - count))
            visible.append(contentsOf: Array(repeating: true, count: n - visible.count))
        } else if n < count {
            heights.removeLast(count - n)
            visible.removeLast(visible.count - n)
        }
        dirty = true
    }

    func index(forLocalX x: CGFloat) -> Int? {
        guard x >= 0 else { return nil }
        let i = Int(x / Drift.cell)
        return i < count ? i : nil
    }

    func cap(_ i: Int) -> CGFloat {
        guard taper else { return maxHeight }
        let d = CGFloat(min(i, count - 1 - i))
        return min(maxHeight, 2 + d * 0.9)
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

    /// Забирает снег вокруг ячейки (для катания снежного кома).
    func take(around i: Int, radius: Int, amount: CGFloat) -> CGFloat {
        var taken: CGFloat = 0
        let per = amount / CGFloat(2 * radius + 1)
        for k in -radius...radius {
            let j = i + k
            guard j >= 0 && j < count && visible[j] else { continue }
            let t = min(heights[j], per)
            heights[j] -= t
            taken += t
        }
        if taken > 0 { dirty = true }
        return taken
    }

    func makePath() -> CGPath {
        let path = CGMutablePath()
        let cell = Drift.cell
        var i = 0
        while i < count {
            guard visible[i] && heights[i] > 0.35 else { i += 1; continue }
            var j = i
            while j + 1 < count && visible[j + 1] && heights[j + 1] > 0.35 { j += 1 }
            let x0 = CGFloat(i) * cell
            let x1 = CGFloat(j + 1) * cell
            path.move(to: CGPoint(x: x0, y: -1))
            path.addLine(to: CGPoint(x: x0, y: heights[i] * 0.6))
            var prev = CGPoint(x: x0 + cell * 0.5, y: heights[i])
            path.addLine(to: prev)
            for k in stride(from: i + 1, through: j, by: 1) {
                let p = CGPoint(x: (CGFloat(k) + 0.5) * cell, y: heights[k])
                let mid = CGPoint(x: (prev.x + p.x) / 2, y: (prev.y + p.y) / 2)
                path.addQuadCurve(to: mid, control: prev)
                prev = p
            }
            path.addLine(to: prev)
            path.addLine(to: CGPoint(x: x1, y: heights[j] * 0.6))
            path.addLine(to: CGPoint(x: x1, y: -1))
            path.closeSubpath()
            i = j + 1
        }
        return path
    }
}
