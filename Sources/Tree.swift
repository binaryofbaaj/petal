import Foundation

// A small seeded random generator, so each garden's tree has its own shape and keeps it.
struct Seeded {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        var z = state
        z = (z ^ (z >> 33)) &* 0xff51afd7ed558ccd
        z = (z ^ (z >> 33)) &* 0xc4ceb9fe1a85ec53
        return Double((z ^ (z >> 33)) >> 11) / Double(1 << 53)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

struct Branch {
    var x0: Double, y0: Double       // start, in tree units (1 unit = 1 row; x is doubled on screen)
    var angle: Double                // degrees, 90 = straight up
    var length: Double
    var thickness: Double            // in columns
    var depth: Int
    var birth: Double                // hours of growth when it starts to appear
    var tip: Bool = true
    var x1: Double { x0 + cos(angle * .pi / 180) * length }
    var y1: Double { y0 + sin(angle * .pi / 180) * length }
}

enum Season: String, CaseIterable {
    case spring, summer, autumn, winter
    static func of(_ date: Date) -> Season {
        switch Calendar.current.component(.month, from: date) {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }
}

enum Tree {
    static let hoursPerBranch = 0.5

    // The whole tree the seed will grow into. Branches appear one by one, in order of `birth`.
    static func grow(seed: UInt64) -> [Branch] {
        var rng = Seeded(seed)
        var branches: [Branch] = []
        // A leaning, gently curving trunk in a few segments, like a bonsai.
        var x = 0.0, y = 0.0, angle = 90 + rng.range(-12, 12), thick = 5.0
        let lean = rng.next() < 0.5 ? -1.0 : 1.0
        for i in 0..<4 {
            let len = rng.range(2.2, 3.2)
            var b = Branch(x0: x, y0: y, angle: angle, length: len, thickness: thick, depth: 0, birth: Double(i) * 0.25)
            b.tip = false
            branches.append(b)
            x = b.x1; y = b.y1
            angle += lean * rng.range(6, 16) * (i % 2 == 0 ? 1 : -0.6)
            thick = max(2, thick - 0.8)
        }
        // Then branches, breadth first, each born after its parent has finished growing.
        var queue = [(branches.count - 1, 1)]
        for i in 1..<3 { queue.append((i, 1)) } // side shoots from the trunk too
        var order = 4.0
        while !queue.isEmpty && branches.count < 160 {
            let (pi, depth) = queue.removeFirst()
            let p = branches[pi]
            let count = depth < 2 ? 2 + (rng.next() < 0.5 ? 1 : 0) : (rng.next() < 0.75 ? 2 : 1)
            for k in 0..<count {
                let spread = rng.range(18, 42) + Double(depth) * 3
                var a = p.angle + (k == 0 ? -spread : k == 1 ? spread : rng.range(-10, 10))
                a = 90 + (a - 90) * 0.9 + (a < 90 ? -4 : 4)        // reach outwards, keep some lift
                a = max(-5, min(185, a))
                let len = max(0.9, p.length * rng.range(0.68, 0.86) * (depth == 1 ? 1.3 : 1))
                let start = k == 2 ? 0.6 : 1.0                     // the occasional mid-branch shoot
                let bx = p.x0 + (p.x1 - p.x0) * start, by = p.y0 + (p.y1 - p.y0) * start
                let birth = max(order * hoursPerBranch / 2, p.birth + hoursPerBranch)
                branches.append(Branch(x0: bx, y0: by, angle: a, length: len, thickness: max(1, p.thickness * 0.62),
                                       depth: depth, birth: birth))
                branches[pi].tip = false
                order += 1
                if depth < 6 { queue.append((branches.count - 1, depth + 1)) }
            }
        }
        // Spread births evenly: one new branch every half hour of growth.
        let sorted = branches.indices.sorted { branches[$0].birth < branches[$1].birth }
        for (rank, i) in sorted.enumerated() where rank >= 4 {
            branches[i].birth = Double(rank - 3) * hoursPerBranch
        }
        return branches
    }
}

// ---------------------------------------------------------------- the garden's memory

struct Garden: Codable {
    var seed: UInt64
    var hours: Double          // active time it has grown
    var planted: Date

    static let file = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory())
        .appendingPathComponent(".local/state/petal/garden.json")

    static func load() -> Garden {
        if let data = try? Data(contentsOf: file), let g = try? JSONDecoder().decode(Garden.self, from: data) { return g }
        return Garden(seed: UInt64.random(in: 1...UInt64.max), hours: 2, planted: Date())
    }

    func save() {
        try? FileManager.default.createDirectory(at: Garden.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(self) { try? data.write(to: Garden.file, options: .atomic) }
    }
}
