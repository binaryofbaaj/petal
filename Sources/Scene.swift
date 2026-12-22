import Foundation

struct Particle { var x: Double, y: Double, phase: Double, glyph: Unicode.Scalar, color: UInt8, landedAt: Double? }

private let palette: [Season: (glyphs: [Unicode.Scalar], colors: [UInt8])] = [
    .spring: (["&", "&", "&", "&", "&", "*"], [218, 217, 225, 218, 211]),
    .summer: (["&", "&", "&", "&", "&", "%"], [71, 107, 113, 65, 149]),
    .autumn: (["&", "&", "&", "&", "*", "&"], [166, 172, 208, 214, 130, 167]),
    .winter: ([], []),
]
private let fallGlyphs: [Season: ([Unicode.Scalar], [UInt8])] = [
    .spring: ([".", ",", "`", "'", "*"], [218, 225, 211, 224]),
    .summer: ([",", "."], [107, 113]),
    .autumn: ([",", "~", ".", "`"], [166, 172, 208, 214, 130]),
    .winter: (["*", ".", "·"], [255, 253, 189]),
]

struct Scene {
    var branches: [Branch]
    let seed: UInt64
    var particles: [Particle] = []
    var spawnDebt = 0.0, lastTime = 0.0

    init(seed: UInt64) { self.seed = seed; branches = Tree.grow(seed: seed) }

    mutating func draw(into c: inout Canvas, hours: Double, season: Season, resting: Bool, time t: Double, shake: Int) {
        let dt = max(0, min(0.5, t - lastTime)); lastTime = t
        let w = c.w, h = c.h
        let tableRow = h - 2, soilRow = h - 6
        let cx = Double(w) / 2

        // Fit the fully grown tree above the pot, so the young tree grows into its final shape.
        var minX = 0.0, maxX = 0.0, maxY = 1.0
        for b in branches { minX = min(minX, b.x0, b.x1); maxX = max(maxX, b.x0, b.x1); maxY = max(maxY, b.y1) }
        let spanX = max(abs(minX), abs(maxX)) + 2.5, spanY = maxY + 2.5
        let s = max(0.5, min(Double(soilRow - 1) / spanY, Double(w) * 0.46 / (spanX * 2), 3.2))
        func screen(_ x: Double, _ y: Double) -> (Double, Double) { (cx + x * 2 * s, Double(soilRow) - y * s) }

        // Branches.
        var leafSpots: [(Double, Double, Double, Int)] = [] // x, y, radius, index
        for (i, b) in branches.enumerated() where hours >= b.birth {
            let f = min(1, (hours - b.birth) / Tree.hoursPerBranch)
            let len = b.length * smooth(0, 1, f)
            let (ax, ay) = screen(b.x0, b.y0)
            let ex = b.x0 + cos(b.angle * .pi / 180) * len, ey = b.y0 + sin(b.angle * .pi / 180) * len
            let (bx, by) = screen(ex, ey)
            let steps = max(1, Int(hypot(bx - ax, by - ay) * 3))
            let theta = atan2(-(by - ay), bx - ax) * 180 / .pi // screen angle, up positive
            let glyph: Unicode.Scalar
            if abs(theta - 90) < 22 || abs(theta + 90) < 22 { glyph = "|" }
            else if (theta > 0 && theta < 90) || theta < -90 { glyph = "/" }
            else { glyph = "\\" }
            let horizontal = abs(theta) < 22 || abs(theta) > 158
            let grownThickness: Double = b.thickness * s * 1.05 * (0.4 + 0.6 * f)
            let thick: Int = max(1, Int(grownThickness.rounded()))
            for k in 0...steps {
                let u = Double(k) / Double(steps)
                let px = ax + (bx - ax) * u, py = ay + (by - ay) * u
                let tapered: Double = Double(thick) * (1 - 0.35 * u)
                let taper: Int = max(1, Int(tapered))
                for o in 0..<taper {
                    let x = Int(px - Double(taper - 1) / 2 + Double(o)), y = Int(py)
                    let edge = o == 0 || o == taper - 1
                    if b.depth >= 5 && season != .winter { continue } // fine twigs hide inside the foliage
                    let g: Unicode.Scalar = horizontal ? "_"
                        : edge ? glyph : ["|", "(", ")", "/", "\\", "|"][Int(hash(x, y, 7) * 6)]
                    c.put(x, y, g, edge ? 137 : (hash(x, y, 9) < 0.5 ? 94 : 58))
                    // Winter: snow settles on the tops of branches.
                    if season == .winter && o == 0 && !horizontal && hash(x, y, 13) < 0.18 { c.put(x - 1, y, ".", 255) }
                    if season == .winter && horizontal && hash(x, y, 13) < 0.4 { c.put(x, y - 1, hash(x, y, 14) < 0.5 ? "." : "_", 255) }
                }
            }
            // Foliage pads sit on the ends of the outer branches, like clouds.
            if b.depth >= 3 && b.tip && f > 0.3 { leafSpots.append((bx, by, 1.6 * max(1, s) * (0.6 + 0.4 * f), i)) }
            else if b.depth >= 4 && f > 0.6 && hash(i, 0, 5) < 0.35 { leafSpots.append((bx, by, 1.1 * max(1, s), i)) }
        }

        // Leaves or blossom, gently shimmering and swaying.
        var leafCells: [(Int, Int)] = []
        if let p = palette[season], !p.glyphs.isEmpty {
            let thin = season == .autumn ? 0.18 : 0
            for (lx, ly, r, i) in leafSpots {
                let sway = (sin(t * 0.6 + Double(i)) * 0.6).rounded()
                let ry = max(1, r * 0.75), rx = max(2, r * 2.3)
                for y in Int(ly - ry)...Int(ly + ry) { for x in Int(lx - rx)...Int(lx + rx) {
                    let d = hypot((Double(x) - lx) / rx, (Double(y) - ly) / ry)
                    let n = noise(Double(x) * 0.7, Double(y) * 1.1, Int(seed % 1000))
                    guard d < 1, n * 0.55 + (1 - d) > 0.62 + thin else { continue }
                    let xx = x + Int(sway)
                    let step = Int(t * 0.5 + hash(x, y, 21) * 8)
                    c.put(xx, y, p.glyphs[Int(hash(x, y, step) * Double(p.glyphs.count))],
                          p.colors[Int(hash(x, y, 23) * Double(p.colors.count))])
                    leafCells.append((xx, y))
                }}
            }
        }

        // The pot, the moss and the table.
        let potW = max(14, min(w - 4, Int(Double(w) * 0.26)))
        let left = Int(cx) - potW / 2
        for x in 0..<w { c.put(x, tableRow, "─", 236) }
        for x in left + 2..<left + potW - 2 { c.put(x, soilRow, hash(x, 1, 2) < 0.55 ? "~" : (hash(x, 2, 2) < 0.5 ? "," : "."), hash(x, 3, 2) < 0.6 ? 65 : 101) }
        c.put(left, soilRow + 1, "[", 137); c.put(left + potW - 1, soilRow + 1, "]", 137)
        for x in left + 1..<left + potW - 1 { c.put(x, soilRow + 1, "=", 137) }
        c.put(left + 1, soilRow + 2, "\\", 130); c.put(left + potW - 2, soilRow + 2, "/", 130)
        for x in left + 2..<left + potW - 2 { c.put(x, soilRow + 2, "_", 130) }
        c.text(left + 3, soilRow + 3, "()", 94); c.text(left + potW - 5, soilRow + 3, "()", 94)

        // Falling petals, leaves or snow.
        let (fg, fc) = fallGlyphs[season]!
        var rate: Double
        switch season {
        case .spring: rate = resting ? 5 : 0.5
        case .summer: rate = resting ? 0.6 : 0.06
        case .autumn: rate = resting ? 5 : 0.8
        case .winter: rate = Double(w) / 40 * (resting ? 2 : 1)
        }
        spawnDebt += rate * dt + Double(shake) * 35
        while spawnDebt >= 1 {
            spawnDebt -= 1
            var x: Double, y: Double
            if season == .winter || leafCells.isEmpty {
                guard season == .winter else { spawnDebt = 0; break }
                x = Double.random(in: 0..<Double(w)); y = -1
            } else {
                let cell = leafCells.randomElement()!
                x = Double(cell.0); y = Double(cell.1)
            }
            particles.append(Particle(x: x, y: y, phase: Double.random(in: 0...6.28), glyph: fg.randomElement()!,
                                      color: fc.randomElement()!, landedAt: nil))
        }
        let fall = season == .winter ? 2.2 : 1.6
        for i in particles.indices {
            if particles[i].landedAt != nil { continue }
            particles[i].y += fall * dt
            particles[i].x += (sin(t * 1.3 + particles[i].phase) * 1.4 + 0.35) * dt * 2
            let x = Int(particles[i].x)
            let onPot = x >= left && x < left + potW
            if particles[i].y >= Double(onPot ? soilRow : tableRow) - (onPot ? 0 : 0.01) {
                particles[i].y = Double(onPot ? soilRow : tableRow)
                particles[i].landedAt = t
            }
        }
        particles.removeAll { p in
            if let landed = p.landedAt { return t - landed > (season == .winter ? 12 : 40) }
            return p.x < -2 || p.x > Double(w) + 2
        }
        if particles.count > 900 { particles.removeFirst(particles.count - 900) }
        for p in particles { c.put(Int(p.x), Int(p.y), p.glyph, p.landedAt == nil ? p.color : max(p.color, p.color)) }
    }
}
