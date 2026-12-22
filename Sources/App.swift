import Foundation
import IOKit

// ---------------------------------------------------------------- terminal

private var quitFlag: sig_atomic_t = 0

private final class Terminal {
    private var saved = termios()
    private var active = false
    func open() {
        guard tcgetattr(STDIN_FILENO, &saved) == 0 else { return }
        var mode = saved
        mode.c_lflag &= ~tcflag_t(ICANON | ECHO)
        tcsetattr(STDIN_FILENO, TCSANOW, &mode)
        active = true
        write("\u{1b}[?1049h\u{1b}[?25l\u{1b}[?7l\u{1b}[2J")
    }
    func close() {
        guard active else { return }
        write("\u{1b}[0m\u{1b}[?7h\u{1b}[?25h\u{1b}[?1049l")
        tcsetattr(STDIN_FILENO, TCSANOW, &saved)
        active = false
    }
    func keys() -> [UInt8] {
        var item = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        guard poll(&item, 1, 0) > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: 32)
        let n = read(STDIN_FILENO, &bytes, bytes.count)
        guard n > 0 else { return [113] }
        let chunk = Array(bytes.prefix(n))
        if chunk == [27] { return [113] }
        return chunk.filter { $0 != 27 && $0 != 91 }
    }
}

private func write(_ s: String) { FileHandle.standardOutput.write(Data(s.utf8)) }

private func terminalSize() -> (Int, Int) {
    var size = winsize()
    _ = ioctl(STDOUT_FILENO, TIOCGWINSZ, &size)
    return (size.ws_col > 0 ? min(240, Int(size.ws_col)) : 100, size.ws_row > 0 ? min(90, Int(size.ws_row)) : 30)
}

// Seconds since the last keyboard or mouse input anywhere on the Mac.
private func idleSeconds() -> Double? {
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
    guard service != 0 else { return nil }
    defer { IOObjectRelease(service) }
    guard let value = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? NSNumber else { return nil }
    return value.doubleValue / 1_000_000_000
}

// ---------------------------------------------------------------- words

private func duration(_ hours: Double) -> String {
    let m = Int(hours * 60)
    return m < 60 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
}

private func status(_ g: Garden, scene: Scene, season: Season, resting: Bool, preview: Bool) -> String {
    let grown = scene.branches.filter { g.hours >= $0.birth }.count
    let total = scene.branches.count
    let days = Calendar.current.dateComponents([.day], from: g.planted, to: Date()).day ?? 0
    var parts = ["petal", season.rawValue + (preview ? " (preview)" : ""), "day \(days + 1)", duration(g.hours) + " grown",
                 "\(grown) of \(total) branches"]
    if resting { parts.append("resting · the petals are falling") }
    else if grown < total {
        let next = scene.branches.map(\.birth).filter { $0 > g.hours }.min() ?? g.hours
        parts.append("next branch in " + duration(next - g.hours))
    } else { parts.append("fully grown") }
    return parts.joined(separator: "  ·  ")
}

private func compose(_ w: Int, _ h: Int, scene: inout Scene, garden: Garden, season: Season, resting: Bool,
                     preview: Bool, time: Double, shake: Int, color: Bool, hints: Bool) -> String {
    var c = Canvas(w, h)
    scene.draw(into: &c, hours: garden.hours, season: season, resting: resting, time: time, shake: shake)
    let line = status(garden, scene: scene, season: season, resting: resting, preview: preview)
    c.text(max(0, (w - Canvas.width(line)) / 2), h - 1, line, resting ? 182 : 102)
    if hints { c.text(1, 0, "space shake  ·  s seasons  ·  q quit", 238) }
    return c.render(color: color)
}

// ---------------------------------------------------------------- main

@main struct Petal {
    static let usage = """
    petal: a bonsai in your terminal that grows while you work.

      petal                 Open your garden (space shakes the tree, s previews the seasons, q quits)
      petal --once          Print the tree once and exit
      petal --season autumn Show a season (spring, summer, autumn, winter)
      petal --hours 40      Show your tree as it will look after 40 hours of growth (nothing is saved)
      petal --replant       Plant a new seed (your current tree is replaced)

    It grows only while it's open and you're at your Mac: one branch about every half hour.
    Step away for a few minutes and the petals start to fall.
    """

    static func main() {
        var args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") || args.contains("-h") { print(usage); return }
        var garden = Garden.load()
        if args == ["--replant"] {
            garden = Garden(seed: UInt64.random(in: 1...UInt64.max), hours: 2, planted: Date())
            garden.save()
            print("Planted a new seed. Run petal to watch it grow.")
            return
        }
        var forced: Season?, preview = false
        if let i = args.firstIndex(of: "--season") {
            guard i + 1 < args.count, let s = Season(rawValue: args[i + 1].lowercased()) else { fail("Use --season spring|summer|autumn|winter") }
            forced = s; args.removeSubrange(i...i + 1)
        }
        if let i = args.firstIndex(of: "--hours") {
            guard i + 1 < args.count, let hrs = Double(args[i + 1]), hrs >= 0 else { fail("Use --hours N") }
            garden.hours = hrs; preview = true; args.removeSubrange(i...i + 1)
        }
        let once = args == ["--once"]
        guard once || args.isEmpty else { fail(usage) }

        var scene = Scene(seed: garden.seed)
        let color = ProcessInfo.processInfo.environment["NO_COLOR"] == nil
        let tty = isatty(STDOUT_FILENO) == 1

        if once || !tty || isatty(STDIN_FILENO) != 1 {
            let env = ProcessInfo.processInfo.environment
            var (w, h) = tty ? terminalSize() : (100, 32)
            if let c = env["COLUMNS"].flatMap(Int.init), let l = env["LINES"].flatMap(Int.init) { (w, h) = (c, l) }
            let season = forced ?? Season.of(Date())
            var text = ""
            for step in 0...40 { // let a few petals fall first
                text = compose(w, h - 1, scene: &scene, garden: garden, season: season, resting: false, preview: preview || forced != nil,
                               time: Double(step) * 0.25, shake: 0, color: color && (tty || env["FORCE_COLOR"] != nil), hints: false)
            }
            print(text)
            return
        }

        signal(SIGINT) { _ in quitFlag = 1 }
        signal(SIGTERM) { _ in quitFlag = 1 }
        signal(SIGHUP) { _ in quitFlag = 1 }
        let terminal = Terminal()
        terminal.open()
        defer { terminal.close(); if !preview { garden.save() } }

        let start = ProcessInfo.processInfo.systemUptime
        var last = start, savedAt = start, idleCheckedAt = 0.0, idle = 0.0
        var size = (0, 0), previewSeason: Season? = nil
        while quitFlag == 0 {
            var shake = 0
            for key in terminal.keys() {
                switch key {
                case 113, 81, 3: quitFlag = 1
                case 32: shake += 1
                case 115, 83: // s: cycle through the seasons, then back to the real one
                    let all = Season.allCases
                    if let p = previewSeason, let i = all.firstIndex(of: p) { previewSeason = i + 1 < all.count ? all[i + 1] : nil }
                    else { previewSeason = all[0] }
                default: break
                }
            }
            let now = ProcessInfo.processInfo.systemUptime
            let dt = now - last; last = now
            if now - idleCheckedAt > 2 { idle = idleSeconds() ?? 0; idleCheckedAt = now }
            let resting = idle > 300
            if !preview && idle < 120 { garden.hours += dt / 3600 }
            if !preview && now - savedAt > 60 { garden.save(); savedAt = now }

            let season = previewSeason ?? forced ?? Season.of(Date())
            let s = terminalSize()
            let clear = s != size ? "\u{1b}[2J" : ""
            size = s
            write(clear + "\u{1b}[H" + compose(s.0, s.1, scene: &scene, garden: garden, season: season, resting: resting,
                                               preview: preview || previewSeason != nil || forced != nil,
                                               time: now - start, shake: shake, color: color, hints: true))
            usleep(100_000)
        }
    }

    static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("petal: \(message)\n".utf8))
        exit(1)
    }
}
