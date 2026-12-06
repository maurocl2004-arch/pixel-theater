import CoreGraphics
import Foundation
import IOSurface

/// One entry on the big board. The window writes the text, the scene draws the screen around it.
struct ScreenLine: Equatable {
    var text: String
    /// The task as it was given.
    var full = ""
    var rows = 1
    var waits = false
    /// It was not finished when the session got cut off.
    var died = false
    /// How long ago it was given.
    var time = ""
    /// The seat of the worker on it: the mark before the line has the colour of their shirt.
    var seat: Int?
}

/// The part of the day, by the clock.
enum Daylight {
    case morning, day, evening, night
    init(hour: Int) { self = (6..<9).contains(hour) ? .morning : (9..<17).contains(hour) ? .day : (17..<20).contains(hour) ? .evening : .night }
}

/// The style of an office: every project has its own, whatever the state does to the colour of the walls.
struct Decor {
    var paper, floor: Int
    var fabric, rug: UInt32
    init(_ n: Int) {
        (paper, floor) = (n % 4, n / 4 % 3)
        fabric = [0xC2453F, 0x2F8F83, 0xE0B23C, 0x6A5ACD][n / 12 % 4]
        rug = [0xB9425A, 0x3F7F94, 0x5E8C4F, 0x8A5BA8][n / 48 % 4]
    }
}

/// One office you look into from the front, 150 pixels wide between its side walls. A team makes it deeper, a longer list on the screen makes the wall higher.
struct Scene {
    static let width = 150, scale = 2
    /// How deep the side walls and the ceiling look.
    static let side = 9, ceiling = 7, fullWidth = width + 2 * side
    static let partyLength = 48
    static let screenLeft = 8, screenTop = 6, screenRight = 143, row = 7
    /// The wall below the board, where everything else hangs.
    private static let strip = 24

    let wall: Int, height: Int
    /// Where the thought bubble is, for the text in it.
    private(set) var bubble: (x: Int, y: Int, width: Int)?
    private(set) var px: [UInt32]

    private static let line: UInt32 = 0x1E1B26, white: UInt32 = 0xFFFFFF
    private static let shirts: [UInt32] = [0x3B82C4, 0xD6455D, 0x3FA071, 0xE98A3A, 0xF2EFE4, 0x5FC4C9, 0xE3C23F, 0xC77DA8, 0x8C93A3, 0xA6D15A, 0x9A6B4B]

    /// The wall is the status: it has to read from the corner of your eye.
    static func wall(_ state: State) -> UInt32 {
        switch state {
        case .typing, .thinking: return 0x8CC7D6
        case .done: return 0xA5D39B
        case .waiting: return 0xFFD23F
        case .stuck: return 0xEE9A4D
        case .failed: return 0xE5484D
        case .cutoff: return 0x3B4250
        case .stopped: return 0x9AA0A8
        }
    }

    // MARK: Drawing

    private mutating func dot(_ x: Int, _ y: Int, _ c: UInt32) {
        let x = x + Scene.side, y = y + Scene.ceiling
        if (0..<Scene.fullWidth).contains(x), (0..<height + Scene.ceiling).contains(y) { px[y * Scene.fullWidth + x] = c }
    }

    private mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        for j in y..<y + h { for i in x..<x + w { dot(i, j, c) } }
    }

    /// A filled shape with a dark outline around it.
    private mutating func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        rect(x - 1, y, w + 2, h, Scene.line)
        rect(x, y - 1, w, h + 2, Scene.line)
        rect(x, y, w, h, c)
    }

    /// `lying` turns the sprite a quarter so the head points left.
    private mutating func sprite(_ rows: [String], _ x: Int, _ y: Int, _ colors: [Character: UInt32],
                                 flipped: Bool = false, lying: Bool = false, outlined: Bool = true) {
        var dots: [(Int, Int, UInt32)] = []
        for (r, row) in rows.enumerated() {
            for (c, key) in row.enumerated() {
                guard let color = colors[key] else { continue }
                let across = flipped ? row.count - 1 - c : c
                dots.append(lying ? (x + r, y + row.count - 1 - c, color) : (x + across, y + r, color))
            }
        }
        if outlined { for (i, j, _) in dots { dot(i - 1, j, Scene.line); dot(i + 1, j, Scene.line); dot(i, j - 1, Scene.line); dot(i, j + 1, Scene.line) } }
        for (i, j, c) in dots { dot(i, j, c) }
    }

    private static func shade(_ c: UInt32, _ keep: Double) -> UInt32 { tint(c, keep, keep, keep) }
    private static func tint(_ c: UInt32, _ r: Double, _ g: Double, _ b: Double) -> UInt32 {
        UInt32(Double(c >> 16 & 255) * r) << 16 | UInt32(Double(c >> 8 & 255) * g) << 8 | UInt32(Double(c & 255) * b)
    }

    private mutating func dim(_ keep: Double) { px = px.map { Scene.shade($0, keep) } }

    /// For the screen. The graphics chip takes this as it is, while macOS converts the colours of an image for every frame.
    func surface() -> IOSurface? {
        let size = Scene.fullWidth * 4
        guard let surface = IOSurface(properties: [.width: Scene.fullWidth, .height: height + Scene.ceiling, .bytesPerElement: 4, .pixelFormat: 0x42475241 as UInt32]) else { return nil }
        surface.lock(options: [], seed: nil)
        px.map { $0 | 0xFF000000 }.withUnsafeBytes { from in
            for y in 0..<height + Scene.ceiling { memcpy(surface.baseAddress + y * surface.bytesPerRow, from.baseAddress! + y * size, size) }
        }
        surface.unlock(options: [], seed: nil)
        return surface
    }

    func image() -> CGImage {
        let bytes = px.withUnsafeBytes { Data($0) }
        return CGImage(width: Scene.fullWidth, height: height + Scene.ceiling, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Scene.fullWidth * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    // MARK: The whole picture

    /// `frame` runs at eight per second; 0 means a still picture.
    /// `doing` is what the lead uses, `party` the frames since something got done, `thought` whose thought it is (a seat, or nil
    /// for the lead) and how wide its text. `decor` is the style of the office.
    init(state: State, look: Int, frame: Int, hour: Int, crew: Crew, items: [Item], screen: [ScreenLine],
         doing: String? = nil, party: Int? = nil, thought: (seat: Int?, width: Int)? = nil, decor: Int = 0) {
        let team = !crew.workers.isEmpty, tick = frame / 2, blink = tick % 4 < 2
        wall = max(2, screen.reduce(0) { $0 + $1.rows }) * Scene.row + 12 + Scene.strip
        let taped = state == .cutoff || state == .stopped
        height = wall + (team ? Floor.depth : 30) + (taped ? 6 : 0)
        px = [UInt32](repeating: 0xB47B4B, count: Scene.fullWidth * (height + Scene.ceiling))
        let roams = ![.cutoff, .stopped, .failed].contains(state)
        let busy = state == .typing || state == .thinking, daylight = Daylight(hour: hour)
        let jump = party == nil ? 0 : [0, 2, 3, 2][frame / 2 % 4]

        // The empty office stays the same, so it is only drawn once.
        let key = [wall, height, decor, team ? 1 : 0, Int(Scene.wall(state)), daylight.hashValue]
        if let empty = Scene.rooms[key] { px = empty } else {
            room(state, daylight, Decor(decor), team: team)
            if Scene.rooms.count > 60 { Scene.rooms = [:] }
            Scene.rooms[key] = px
        }
        let visible = items.filter { crew.isDown($0, frame) }
        for item in visible { draw(item, Decor(decor), team: team, tick: tick) }
        board(state, screen)
        drinks()

        // From the wall towards the viewer, so whoever is in front covers what is behind.
        let places = crew.workers.map { $0.now(frame, roams: roams) }, walkers = zip(crew.workers, places.map(\.step)).map { ($0, $1) }
        for case let (worker, step?) in walkers where step.at.y < 26 { walker(worker.look, shirt: worker.seat, step, frame) }
        for (worker, step) in walkers where step == nil && !worker.sits {
            walker(worker.look, shirt: worker.seat, Step(at: Floor.standing(worker.seat), dy: 1), 0)
            block(Floor.standing(worker.seat).x + 8, wall + 10, 2, 2, Scene.white)
        }
        let seated = walkers.filter { $0.0.sits && $0.1 == nil }.map(\.0)
        if team {
            for worker in seated where worker.seat % 2 == 0 { person(Art.front, Art.torso, worker.look, shirt: worker.seat, Floor.seat(worker.seat).x, wall + 11 - jump) }
            table(34, 25, 102, 13)
            for worker in crew.workers where worker.sits { laptop(worker.seat, on: busy, typing: seated.contains { $0.seat == worker.seat }, frame) }
            for (worker, place) in zip(crew.workers, places) { if let drink = place.cup { cup(drink, Floor.seat(worker.seat).x + 12, wall + (worker.seat % 2 == 0 ? 24 : 30), tick) } }
        } else {
            table(38, -3, 34, 11)
            block(54, wall - 5, 5, 1, 0x9AA1AE)
            block(56, wall - 16, 2, 11, 0xC7CCD6)
            if busy { rect(55, wall - 15, 1, 9, 0x8CE0B8) }
        }
        if visible.contains(.lamp) { lamp(team ? 37 : 64, team ? wall + 17 : wall - 12) }

        let x = team ? 18 : 22, y = team ? wall + 16 : wall - 12
        let rest = crew.lead(frame, look: look)
        if !team { armchair(rest.inArmchair ? look : nil, rest.cup, frame) }
        lead(state, look, x, y, frame: frame, team: team, rest: rest, party: party, jump: jump)
        if let step = rest.step { walker(look, shirt: look / 60, step, frame) }
        for worker in crew.workers where worker.sits && worker.seat % 2 == 1 {
            chairBack(Floor.seat(worker.seat).x, person: seated.first { $0.seat == worker.seat }, jump: jump)
        }
        for case let (worker, step?) in walkers where step.at.y >= 26 { walker(worker.look, shirt: worker.seat, step, frame) }
        if frame > 0, let step = crew.courier?.step(frame, y: team ? Floor.aisle : 28) { walker(look / 3 + 11, shirt: 4, step, frame) }

        if busy || state == .done { light(daylight, team: team) }
        shell(state, daylight)
        if taped {
            dim(state == .cutoff ? 0.6 : 0.8)
            for j in height - 6..<height { for i in -Scene.side..<Scene.width + Scene.side { dot(i, j, (i + j + tick / 2 + 28) % 14 < 7 ? 0xFF8A1F : 0x1B1D22) } }
        }
        if state == .cutoff { pulledPlug(team ? 128 : 118, wall + (team ? 43 : 13), spark: blink) }
        for (worker, step) in walkers where worker.sits && step == nil && busy {
            if let doing = worker.task.doing { icon(doing, Floor.seat(worker.seat).x, wall + (worker.seat % 2 == 0 ? -3 : 22)) }
        }
        if party == nil {
            if let doing, state == .typing { icon(doing, x + 15, y - 8) } else { sign(state, x + 15, y - 8, tick) }
        }

        if let thought {
            var head: Spot?
            if let seat = thought.seat {
                if let (worker, step) = walkers.first(where: { $0.0.seat == seat }) {
                    head = step.map { Spot(x: $0.at.x, y: $0.at.y - 21) } ?? (worker.sits ? Spot(x: Floor.seat(seat).x, y: seat % 2 == 0 ? 11 : 36) : Spot(x: Floor.standing(seat).x, y: Floor.aisle - 21))
                }
            } else if let step = rest.step { head = Spot(x: step.at.x, y: step.at.y - 21) } else { head = rest.inArmchair ? Spot(x: 77, y: -5) : Spot(x: x, y: y - wall) }
            if let head { think(head, thought.width, besideSign: thought.seat == nil && busy) }
        }
        if let party { confetti(party) }
    }

    /// A cloud with room for one line of text, above the head or next to the sign that is already there.
    private mutating func think(_ head: Spot, _ width: Int, besideSign: Bool) {
        let y = max(wall - 23, wall + head.y - (besideSign ? 21 : 13))
        let x = besideSign && head.y < 0 ? head.x + 32 : max(2, min(Scene.width - width - 2, head.x + 6 - width / 2))
        block(x, y, min(width, Scene.width - x - 1), 9, Scene.white)
        for (i, j) in [(x, y), (x + width - 1, y), (x, y + 8), (x + width - 1, y + 8)] { dot(i, j, Scene.line) }
        if !besideSign, y + 11 < wall + head.y { block(head.x + 6, y + 11, 1, 1, Scene.white) }
        bubble = (x, y, width)
    }

    private mutating func confetti(_ t: Int) {
        for i in 0..<70 {
            let y = (t - i * 37 % 22) * 4 - 6, x = (i * 53 + i * i * 7) % Scene.width + [0, 1, 2, 1][(t + i) / 2 % 4]
            if y > -6 { rect(x, y, 2, (t + i) % 4 < 2 ? 2 : 1, [0xFF5D5D, 0xFFD23F, 0x5BD68A, 0x66B8FF, 0xF48FD0][i % 5]) }
        }
    }

    /// What somebody uses right now.
    private mutating func icon(_ doing: String, _ x: Int, _ y: Int) {
        block(x, y, 13, 11, Scene.white)
        rect(x - 1, y + 10, 3, 2, Scene.white)
        dot(x - 2, y + 11, Scene.line)
        rect(x - 1, y + 12, 3, 1, Scene.line)
        sprite(Art.tools[doing] ?? Art.gear, x + 2, y + 2, ["#": Scene.line, "y": 0xFFB52E, "b": 0x66B8FF, "g": 0x4FA85A, "w": 0xE8EEF4, "r": 0xD6455D], outlined: false)
    }

    /// The colour of the light. At night only the desk lamps are on.
    private mutating func light(_ daylight: Daylight, team: Bool) {
        let (r, g, b): (Double, Double, Double)
        switch daylight {
        case .morning: (r, g, b) = (1, 0.95, 0.86)
        case .day: return
        case .evening: (r, g, b) = (1, 0.86, 0.74)
        case .night: (r, g, b) = (0.72, 0.76, 0.92)
        }
        let cx = team ? 80.0 : 58, cy = Double(wall + (team ? 28 : 4)), rx = team ? 82.0 : 62, ry = team ? 40.0 : 30, board = wall - Scene.strip - 3
        // Every pixel, eight times a second. So whole numbers (of 256), and the pool of light is only worked out once per room size.
        let key = [wall, height]
        if Scene.glows[key] == nil {
            Scene.glows[key] = px.indices.map { i in
                let dx = (Double(i % Scene.fullWidth - Scene.side) - cx) / rx, dy = (Double(i / Scene.fullWidth - Scene.ceiling) - cy) / ry
                return UInt32(max(0, 1 - dx * dx - dy * dy) * 256)
            }
        }
        let glows = Scene.glows[key]!, pool: UInt32 = daylight == .night ? 1 : 0
        let (r0, g0, b0) = (UInt32(r * 256), UInt32(g * 256), UInt32(b * 256)), (r1, g1, b1) = (256 - r0, max(243, g0) - g0, max(205, b0) - b0)
        for y in 0..<height + Scene.ceiling {
            let row = y * Scene.fullWidth, isBoard = (3...board).contains(y - Scene.ceiling)
            for part in isBoard ? [0..<Scene.side + 3, Scene.side + 147..<Scene.fullWidth] : [0..<Scene.fullWidth] {
                for i in row + part.lowerBound..<row + part.upperBound {
                    let c = px[i], glow = glows[i] &* pool
                    let red = ((c >> 16 & 255) &* (r0 &+ ((r1 &* glow) >> 8))) >> 8, green = ((c >> 8 & 255) &* (g0 &+ ((g1 &* glow) >> 8))) >> 8
                    px[i] = red << 16 | green << 8 | ((c & 255) &* (b0 &+ ((b1 &* glow) >> 8))) >> 8
                }
            }
        }
    }
    private static var rooms: [[Int]: [UInt32]] = [:]
    private static var glows: [[Int]: [UInt32]] = [:]

    /// Ceiling and side walls, coming towards you. Drawn last: whoever leaves disappears behind the door post.
    private mutating func shell(_ state: State, _ daylight: Daylight) {
        let color = Scene.wall(state), lit = daylight == .night && [.typing, .thinking, .done].contains(state) ? 0.75 : 1
        for j in 0..<Scene.ceiling {
            let inset = j * Scene.side / Scene.ceiling
            rect(inset - Scene.side, j - Scene.ceiling, Scene.fullWidth - 2 * inset, 1, Scene.shade(0xE4E1D8, (0.96 - Double(j) * 0.035) * lit))
            if (2...4).contains(j) { for x in [28, 92] { rect(x + (x < 75 ? j : -j), j - Scene.ceiling, 30, 1, 0xFFFBE2) } }
        }
        rect(0, -1, Scene.width, 1, Scene.line)
        for i in 0..<Scene.side {
            // From the front (i = 0) to the corner with the back wall.
            let top = i * Scene.ceiling / Scene.side - Scene.ceiling, bottom = height - (height - wall) * (i + 1) / Scene.side
            for x in [i - Scene.side, Scene.width + Scene.side - 1 - i] {
                let side = x < 0 ? 0.62 : 0.74
                rect(x, top, 1, bottom - top, Scene.shade(color, (side + Double(i) * 0.012) * lit))
                rect(x, bottom - 4, 1, 4, Scene.shade(color, (side - 0.14) * lit))
                rect(x, top, 1, 1, Scene.line)
                rect(x, bottom - 1, 1, 2, Scene.line)
                // A picture on the left wall, seen from the side.
                if x < 0, (2...6).contains(i) {
                    let (from, to) = (wall - 41 + i, wall - 19 - i)
                    rect(x, from, 1, to - from, i == 2 || i == 6 ? Scene.line : Scene.shade([0xF6E7C8, 0xE86A4A, 0x3B7A78][i - 3], lit))
                    for y in [from, to] { dot(x, y, Scene.line) }
                }
                // The door everybody comes in through.
                if x > Scene.width, (2...6).contains(i) {
                    rect(x, bottom - 31, 1, 30, i == 2 || i == 6 ? Scene.line : Scene.shade(0x8B5530, lit))
                    if i == 5 { rect(x, bottom - 17, 1, 2, 0xFFD95A) }
                }
            }
        }
        for x in [-1, Scene.width] { rect(x, -1, 1, wall + 1, Scene.line) }
    }

    private mutating func armchair(_ look: Int?, _ drink: Drink?, _ frame: Int) {
        block(76, wall - 1, 14, 9, 0x4C7A8A)
        if let look { person(Art.front, Art.torso, look, shirt: look / 60, 77, wall - 5) }
        block(77, wall + 9, 12, 6, 0x5A8C9D)
        for x in [75, 89] { block(x, wall + 5, 2, 11, 0x3F6877) }
        if look != nil {
            for x in [79, 84] { block(x, wall + 11, 3, 6, 0x3A4660); rect(x, wall + 16, 3, 2, 0x2A2430) }
            if let drink { cup(drink, 88, wall + 5, frame / 2) }
        }
    }

    // MARK: Furniture

    private mutating func room(_ state: State, _ daylight: Daylight, _ decor: Decor, team: Bool) {
        let color = Scene.wall(state), w = wall
        rect(0, 0, Scene.width, wall, color)
        let soft = Scene.shade(color, 0.94), groove = Scene.shade(color, 0.84)
        switch decor.paper {
        case 0: for x in stride(from: 3, to: Scene.width, by: 10) { rect(x, 0, 5, w, soft) }
        case 1:
            rect(0, w - 11, Scene.width, 8, Scene.shade(color, 0.9))
            rect(0, w - 12, Scene.width, 1, groove)
            for x in stride(from: 5, to: Scene.width, by: 7) { rect(x, w - 10, 1, 7, groove) }
        case 2: for y in stride(from: 1, to: w - 4, by: 5) { for x in stride(from: 2 + y % 2 * 4, to: Scene.width, by: 8) { rect(x, y, 2, 2, soft) } }
        default:
            for y in stride(from: 3, to: w - 3, by: 4) {
                rect(0, y, Scene.width, 1, soft)
                for x in stride(from: y / 4 % 2 * 5, to: Scene.width, by: 10) { rect(x, y - 3, 1, 3, soft) }
            }
        }
        rect(0, wall - 3, Scene.width, 3, Scene.shade(color, 0.82))
        let left = -Scene.side, right = Scene.width + Scene.side
        switch decor.floor {
        case 0:
            for y in stride(from: wall + 6, to: height, by: 7) {
                rect(left, y, Scene.fullWidth, 1, 0xA06B40)
                for x in stride(from: (y - wall) * 5 % 37 + left, to: right, by: 37) { rect(x, y - 6, 1, 6, 0xA06B40) }
            }
        case 1:
            rect(left, w, Scene.fullWidth, height - w, 0xD3C9B6)
            for (row, y) in stride(from: w, to: height, by: 5).enumerated() { for x in stride(from: left + row % 2 * 10, to: right, by: 20) { rect(x, y, 10, 5, 0xBBAF9A) } }
        default:
            rect(left, w, Scene.fullWidth, height - w, 0x8A93A3)
            for y in stride(from: w + 1, to: height, by: 2) { for x in stride(from: left + y * 7 % 11, to: right, by: 11) { dot(x, y, 0x7B8494) } }
        }
        let shadow = px[(w + 3 + Scene.ceiling) * Scene.fullWidth + Scene.side + 1]
        rect(0, wall, Scene.width, 1, Scene.line)
        // The shadow of the back wall and of the board.
        rect(0, wall + 1, Scene.width, 2, Scene.shade(shadow, 0.82))
        rect(5, wall - Scene.strip, 142, 1, Scene.shade(color, 0.8))

        // Outside is the real time of day.
        let night = daylight == .night, top = wall - 22
        block(4, top, 18, 15, Scene.white)
        rect(5, top + 1, 16, 13, night ? 0x27335C : daylight == .day ? 0xCDEBFA : 0xF9BE86)
        if night {
            rect(16, top + 3, 3, 3, 0xF6EFC8)
            for (x, y) in [(7, 3), (10, 7), (7, 11), (18, 10)] { dot(x, top + y, 0xF6EFC8) }
        } else {
            rect(15, top + (daylight == .day ? 3 : 8), 4, 4, daylight == .day ? 0xFFD95A : 0xF0703C)
            rect(6, top + 9, 7, 2, Scene.white)
        }
        rect(12, top + 1, 1, 13, Scene.white)

        // Curtains, with the folds a bit darker.
        rect(1, top - 1, 24, 1, 0x6B4A2E)
        for x in [2, 20] {
            block(x, top, 4, 15, decor.fabric)
            rect(x + 1, top, 1, 15, Scene.shade(decor.fabric, 0.8))
        }
        // Mugs above the coffee.
        rect(111, w - 18, 24, 1, 0x7C4A28)
        for (i, mug) in [0xF2EFE4, 0xD6455D, 0x3B82C4, 0xF2EFE4, 0xE3C23F].enumerated() { rect(113 + i * 4 + (i > 2 ? 1 : 0), w - 21, 3, 3, UInt32(mug)) }
        // At the door.
        let mat = team ? w + Floor.aisle - 3 : w + 23
        rect(138, mat, 20, 5, Scene.shade(decor.fabric, 0.7))
        rect(139, mat + 1, 19, 3, Scene.shade(decor.fabric, 0.85))
        if team {
            poster(decor.paper, 39, top)
            poster(decor.paper + 1 + decor.floor, 55, top)
        } else {
            // A bin under the desk, with a page that did not work out.
            block(50, w + 13, 5, 6, 0x9AA1AE)
            for x in [51, 53] { rect(x, w + 14, 1, 5, 0x7B8290) }
            rect(51, w + 11, 3, 2, Scene.white)
        }
    }

    private mutating func poster(_ n: Int, _ x: Int, _ y: Int) {
        let paper: [UInt32] = [0xF6E7C8, 0x27335C, 0xF2EFE4, 0xE86A4A]
        block(x, y, 11, 14, paper[n % 4])
        switch n % 4 {
        case 0: // a sun behind the hills
            rect(x + 3, y + 3, 5, 5, 0xF0703C)
            rect(x, y + 8, 11, 6, 0x3B7A78)
            rect(x + 2, y + 7, 4, 1, 0x3B7A78)
        case 1: // a rocket
            sprite(["..r..", ".www.", ".wbw.", ".www.", "rwwwr", "r.y.r", "..y.."], x + 3, y + 3, ["r": 0xE5484D, "w": Scene.white, "b": 0x66B8FF, "y": 0xFFD23F], outlined: false)
            for (i, j) in [(1, 2), (9, 4), (1, 10), (9, 11)] { dot(x + i, y + j, 0xF6EFC8) }
        case 2: // shapes
            rect(x + 1, y + 1, 5, 6, 0xD6455D)
            rect(x + 7, y + 1, 3, 3, 0xE3C23F)
            rect(x + 4, y + 8, 6, 5, 0x3B5BA5)
            rect(x + 1, y + 9, 2, 4, Scene.line)
        default: // a cup of coffee
            rect(x + 2, y + 6, 6, 5, Scene.white)
            rect(x + 8, y + 7, 1, 2, Scene.white)
            for i in [3, 6] { rect(x + i, y + 2, 1, 3, 0xF6C8B4) }
        }
    }

    private mutating func table(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        block(x + 2, wall + y + h, 4, 8, 0x5E3620)
        block(x + w - 6, wall + y + h, 4, 8, 0x5E3620)
        block(x, wall + y, w, h + 4, 0x8B5530)
        for j in stride(from: 3, to: h, by: 4) { rect(x, wall + y + j, w, 1, 0x774626) }
        rect(x, wall + y + h, w, 4, 0x643A20)
        rect(x, wall + y + h, w, 1, Scene.line)
    }

    private mutating func drinks() {
        block(112, wall - 4, 22, 8, 0xA8683A)
        rect(112, wall - 4, 22, 2, 0xE8E4DA)
        rect(122, wall - 1, 1, 5, 0x7C4A28)
        // Coffee
        block(113, wall - 15, 8, 10, 0xB8324A)
        rect(114, wall - 11, 6, 5, 0x2A2430)
        rect(116, wall - 11, 2, 1, 0xC7CCD6)
        rect(115, wall - 8, 3, 2, Scene.white)
        dot(119, wall - 14, 0x5BD68A)
        // Tea
        block(126, wall - 10, 5, 5, 0x3FA071)
        rect(127, wall - 12, 3, 1, Scene.line)
        block(124, wall - 9, 1, 2, 0x3FA071)
        rect(127, wall - 8, 3, 2, 0xE9F3D2)
        // Water
        block(138, wall - 10, 8, 14, 0xF2EFE4)
        block(139, wall - 18, 6, 7, 0x7CC4EE)
        rect(140, wall - 17, 1, 5, 0xD6F1FF)
        rect(140, wall - 7, 1, 2, 0x3B82C4)
        rect(143, wall - 7, 1, 2, 0xD6455D)
        rect(139, wall - 4, 6, 1, 0x9AA1AE)
    }

    private mutating func cup(_ drink: Drink, _ x: Int, _ y: Int, _ tick: Int) {
        block(x, y, 3, 3, drink == .water ? 0x9ED8F5 : Scene.white)
        rect(x, y, 3, 1, [0x6B3F22, 0x8DB84A, 0xD6F1FF][drink.rawValue])
        guard drink != .water else { return }
        dot(x + (tick % 4 < 2 ? 1 : 0), y - 3, Scene.white)
        dot(x + (tick % 4 < 2 ? 1 : 2), y - 5, Scene.white)
    }

    /// Everything the session is busy with, where everybody can see it.
    private mutating func board(_ state: State, _ lines: [ScreenLine]) {
        let h = wall - Scene.strip - 7
        block(4, 4, 142, h, 0xC7CCD6)
        let glass: UInt32
        switch state {
        case .failed: glass = 0x4A1015
        case .done: glass = 0x14382A
        case .cutoff, .stopped: glass = 0x0E0F13
        default: glass = 0x14202E
        }
        rect(6, 5, 138, h - 3, glass)
        dot(144, 4 + h - 2, state == .cutoff ? 0xD1242F : 0x5BD68A)
        var y = Scene.screenTop
        for line in lines {
            if let seat = line.seat { rect(Scene.screenLeft, y + 1, 3, 4, Scene.shirts[seat % Scene.shirts.count]) }
            y += line.rows * Scene.row
        }
    }

    private mutating func laptop(_ seat: Int, on: Bool, typing: Bool, _ frame: Int) {
        let x = Floor.seat(seat).x
        if seat % 2 == 0 {
            block(x + 2, wall + 23, 8, 5, 0xB9BFCA)
            rect(x + 5, wall + 25, 2, 1, Scene.white)
        } else {
            block(x + 1, wall + 28, 9, 6, 0x2A2F3A)
            guard on else { return }
            rect(x + 2, wall + 29, 7, 4, 0x16324A)
            for row in 0..<2 {
                let moves = typing ? frame / 4 : 0
                rect(x + 2, wall + 29 + row * 2, 2 + (moves + row * 3 + seat) % 5, 1, row == 0 ? 0x8CE0B8 : 0xFFD23F)
            }
        }
    }

    private mutating func lamp(_ x: Int, _ y: Int) {
        block(x + 1, y + 10, 5, 1, 0x3A4052)
        rect(x + 3, y + 4, 1, 6, 0x3A4052)
        block(x, y, 7, 3, 0xE98A3A)
        rect(x + 1, y + 4, 5, 1, 0xFFF1B0)
    }

    private mutating func draw(_ item: Item, _ decor: Decor, team: Bool, tick: Int) {
        let w = wall, top = w - 22, x: Int, y: Int
        switch item {
        case .lamp: break // stands on the table, which comes later
        case .clock:
            sprite(Art.clock, 96, top, ["w": Scene.white, "k": Scene.line])
        case .picture:
            block(74, top + 1, 17, 12, 0xA8683A)
            rect(76, top + 3, 13, 8, 0xA9D8E8)
            rect(78, top + 4, 3, 3, 0xFFD95A)
            for (i, h) in [2, 3, 4, 3, 2, 3, 4, 5, 4, 3, 2, 2, 3].enumerated() { rect(76 + i, top + 11 - h, 1, h, 0x4E9A4B) }
        case .plant:
            (x, y) = team ? (23, w - 11) : (3, w + 10)
            block(x + 3, y + 11, 5, 5, 0xE8E4DA)
            sprite(Art.leaves, x, y, ["g": 0x4FA85A, "d": 0x2F7A45])
        case .cactus:
            block(8, top + 12, 4, 2, 0xC8643C)
            sprite(["..g.", "g.g.", "gggg", "..gg", "..g."], 8, top + 6, ["g": 0x3F9A52])
        case .books:
            block(93, w - 11, 15, 18, 0xB07F4C)
            for shelf in 0..<2 {
                rect(94, w - 8 + shelf * 7, 13, 6, 0x4F3220)
                for book in 0..<6 where (book + shelf) % 5 != 3 {
                    let short = (book + shelf) % 2
                    rect(95 + book * 2, w - 7 + shelf * 7 + short, 2, 5 - short, [0x3B5BA5, 0xF2EFE4, 0xB8324A, 0x3FA071, 0xE3C23F][(book * 2 + shelf) % 5])
                }
            }
        case .rug:
            let (left, top, width, depth) = team ? (24, w + 40, 118, 19) : (50, w + 9, 84, 17)
            rect(left, top, width, depth, Scene.shade(decor.rug, 0.82))
            rect(left + 2, top + 2, width - 4, depth - 4, 0xE0B65C)
            rect(left + 3, top + 3, width - 6, depth - 6, decor.rug)
            for x in stride(from: left + 9, to: left + width - 9, by: 12) { rect(x, top + depth / 2 - 1, 3, 3, Scene.shade(decor.rug, 0.82)) }
        case .cat:
            (x, y) = team ? (8, w + 46) : (96, w + 19)
            sprite(tick % 16 < 8 ? Art.cat : Art.catBreathing, x, y, ["o": 0xE59A48, "d": 0xB9702B, "k": Scene.line])
        case .ivy:
            rect(25, top + 5, 12, 1, 0x7C4A28)
            block(29, top + 2, 4, 2, 0xE8E4DA)
            sprite([".gg.gdg.", "gdg..gg.", "g......d", "g......g", "d......g", ".......d"], 27, top, ["g": 0x4FA85A, "d": 0x2F7A45], outlined: false)
        case .beanbag:
            (x, y) = team ? (2, w + 5) : (122, w + 11)
            sprite(Art.beanbag, x, y, ["c": 0x9A78D8, "d": 0x7A5BB5, "l": 0xB79BEA])
        case .skateboard:
            block(1, w - 9, 3, 13, 0xF0703C)
            rect(2, w - 7, 1, 9, 0xFFD23F)
            for wheel in [w - 7, w + 1] { rect(4, wheel, 1, 2, Scene.white) }
        case .dog:
            (x, y) = team ? (3, w + 54) : (20, w + 20)
            sprite(tick % 24 < 20 ? Art.dog : Art.dogWagging, x, y, ["w": 0xF1DFC0, "b": 0x8A5A34, "k": Scene.line])
        case .lights:
            rect(0, 1, Scene.width, 1, 0x4A4A52)
            for i in 0..<15 {
                let on = (i + tick / 4) % 3 != 0
                rect(4 + i * 10, 2, 2, 2, Scene.shade([0xFF5D5D, 0xFFE066, 0x6BE07E, 0x66B8FF][i % 4], on ? 1 : 0.6))
            }
        }
    }

    // MARK: People

    private static func colors(_ look: Int, shirt: Int) -> [Character: UInt32] {
        let shirt = shirts[shirt % shirts.count]
        return ["H": [0x2B2230, 0x6B3F22, 0xD39A4A, 0x9C3B22, 0xB9B4B0][look % 5], "S": [0xF6CFAE, 0xDDA47A, 0xAE7048, 0x744829][look / 5 % 4],
                "T": shirt, "D": shade(shirt, 0.78), "P": 0x3A4660, "B": 0x2A2430, "E": line, "M": 0x9B3B3B]
    }

    private mutating func person(_ heads: [[String]], _ body: [String], _ look: Int, shirt: Int, _ x: Int, _ y: Int,
                                 fromBehind: Bool = false, flipped: Bool = false, lying: Bool = false) {
        var colors = Scene.colors(look, shirt: shirt)
        let skin = colors["S"]
        if fromBehind { for key: Character in ["S", "E", "M"] { colors[key] = colors["H"] } }
        colors["A"] = skin // hands stay skin, also from behind
        sprite(heads[look / 20 % heads.count] + body, x, y, colors, flipped: flipped, lying: lying)
    }

    private mutating func walker(_ look: Int, shirt: Int, _ step: Step, _ frame: Int) {
        let moves = step.dx != 0 || (step.dy != 0 && frame > 0), top = wall + step.at.y - 21
        let legs = moves && frame / 2 % 2 == 0 ? Art.legsTogether : Art.legs
        person(step.dx == 0 ? Art.front : Art.side, Art.torso + legs, look, shirt: shirt, step.at.x, top,
               fromBehind: step.dx == 0 && step.dy <= 0, flipped: step.dx < 0)
        if let drink = step.cup { cup(drink, step.at.x + (step.dx < 0 ? 0 : 9), top + 12, frame / 2) }
        guard step.carries else { return }
        block(step.at.x + (step.dx < 0 ? -2 : 4), top + 9, 9, 7, 0xC9974F)
        rect(step.at.x + (step.dx < 0 ? 2 : 8), top + 9, 1, 7, 0xE8CB92)
    }

    /// Someone in front of the table, seen from behind, or just the empty chair.
    private mutating func chairBack(_ x: Int, person worker: Worker?, jump: Int) {
        if let worker { person(Art.front, Art.torso, worker.look, shirt: worker.seat, x, wall + 36 - jump, fromBehind: true) }
        block(x + 5, wall + 54, 2, 4, 0x4B5261)
        block(x + 2, wall + 47, 8, 7, 0x3A4052)
        rect(x + 3, wall + 48, 6, 1, 0x566079)
    }

    private mutating func lead(_ state: State, _ look: Int, _ x: Int, _ y: Int, frame: Int, team: Bool, rest: Rest, party: Int?, jump: Int) {
        let colors = Scene.colors(look, shirt: look / 60), sleeve = colors["D"]!, skin = colors["S"]!
        let blink = frame / 2 % 4 < 2
        block(x - 2, y + 9, 2, 9, 0x3A4052)
        block(x - 2, y + 18, 11, 2, 0x3A4052)
        block(x + 3, y + 20, 2, 2, 0x4B5261)
        if rest.step != nil || rest.inArmchair { return }
        if party != nil, state == .done {
            for arm in [x - 2, x + 11] {
                block(arm, y - 1 - jump, 2, 3, skin)
                block(arm, y + 3 - jump, 2, 7, sleeve)
            }
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, x, y + 1 - jump)
            return
        }

        switch state {
        case .failed:
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, team ? 6 : 10, team ? wall + 47 : wall + 15, lying: true)
        case .waiting:
            block(x + (blink ? 11 : 12), y + 1, 2, 3, skin)
            block(x + 11, y + 5, 2, 6, sleeve)
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, x, y + 1)
        case .done:
            sprite(Art.side[look / 20 % 3].map { $0.replacingOccurrences(of: "E", with: "S") } + Art.relaxedBody, x - 3, y + 2, colors)
            rect(x + 2, y + 8, 2, 1, Scene.line)
            rect(x + 5, y + 8, 2, 1, Scene.line)
            cup(rest.cup ?? .coffee, x + 24, y + 8, frame / 2)
        default:
            person(Art.side, Art.seatedBody, look, shirt: look / 60, x, y)
            switch state {
            case .typing:
                block(x + 18, y + 13, 9, 1, 0xE6E8EB)
                rect(x + 6, y + 12, 8, 2, sleeve)
                rect(x + 14, frame / 2 % 2 == 0 ? y + 11 : y + 12, 3, 1, skin)
                rect(x + 15, frame / 2 % 2 == 0 ? y + 13 : y + 12, 3, 1, skin)
            case .thinking:
                rect(x + 6, y + 12, 6, 2, sleeve)
                rect(x + 10, y + 9, 2, 4, sleeve)
                rect(x + 9, y + 7, 3, 2, skin)
            case .stuck:
                rect(x + 9, y + 4, 2, 8, sleeve)
                rect(x + (blink ? 7 : 8), y + 1, 3, 3, skin)
            default:
                rect(x + 7, y + 11, 2, 5, sleeve)
                rect(x + 7, y + 16, 2, 1, skin)
            }
        }
    }

    private mutating func pulledPlug(_ x: Int, _ y: Int, spark: Bool) {
        rect(x, y, 1, 7, 0xFF8A1F)
        rect(x, y + 7, 5, 1, 0xFF8A1F)
        rect(x + 4, y + 6, 3, 3, 0xFF8A1F)
        rect(x + 7, y + 6, 2, 1, Scene.white)
        rect(x + 7, y + 8, 2, 1, Scene.white)
        block(x + 14, y + 5, 7, 5, 0xC9CDD3)
        dot(x + 16, y + 7, Scene.line)
        dot(x + 18, y + 7, Scene.line)
        if spark { for (i, j) in [(10, 4), (11, 7), (10, 10), (12, 5)] { dot(x + i, y + j, 0xFFD23F) } }
    }

    /// The lead's speech bubble.
    private mutating func sign(_ state: State, _ x: Int, _ y: Int, _ tick: Int) {
        if state == .typing || state == .done { return }
        block(x, y, 13, 11, Scene.white)
        rect(x - 1, y + 10, 3, 2, Scene.white)
        dot(x - 2, y + 11, Scene.line)
        rect(x - 1, y + 12, 3, 1, Scene.line)
        let red: UInt32 = 0xD1242F
        switch state {
        case .thinking: for i in 0..<3 where tick / 2 % 3 >= i { rect(x + 2 + i * 3 + i / 2, y + 5, 2, 2, 0x2F6DB5) }
        case .waiting:
            rect(x + 5, y + 1, 3, 6, red)
            rect(x + 5, y + 8, 3, 2, red)
        case .stuck: sprite(Art.hourglass, x + 3, y + 2, ["#": Scene.line, "o": 0xEE9A4D], outlined: false)
        case .failed: sprite(Art.cross, x + 3, y + 2, ["#": red], outlined: false)
        case .stopped:
            rect(x + 3, y + 2, 3, 7, Scene.line)
            rect(x + 8, y + 2, 3, 7, Scene.line)
        case .cutoff: sprite(Art.noSignal, x + 2, y + 2, ["#": Scene.line, "/": red], outlined: false)
        case .typing, .done: break
        }
    }
}

// MARK: - Pixels

/// H hair, S skin, E eye, M mouth, A hand, T shirt, D shirt shade, P trousers, B shoes.
enum Art {
    /// Short, long and curly, from the front. Seen from behind it is all hair.
    static let front = [
        ["...HHHHHH...", "..HHHHHHHH..", "..HHHHHHHH..", "..HHSHHSHH..", "..HSESSESH..", "..SSESSESS..", "..SSSSSSSS..", "...SSMMSS...", "....SSSS...."],
        ["...HHHHHH...", "..HHHHHHHH..", ".HHHHHHHHHH.", ".HHSSHHHHHH.", ".HHSESSESHH.", ".HHSESSESHH.", ".HHSSSSSSHH.", ".HHHSMMSHHH.", ".HH.SSSS.HH."],
        ["..HHHHHHHH..", ".HHHHHHHHHH.", ".HHHHHHHHHH.", ".HHHHHHHHHH.", ".HHSESSESHH.", ".HSSESSESSH.", "..SSSSSSSS..", "...SSMMSS...", "....SSSS...."],
    ]
    /// The same three, looking right.
    static let side = [
        ["...HHHHHH...", "..HHHHHHHH..", "..HHHHHHHH..", "..HHHSHSSS..", "..HHSSESSE..", "..HSSSESSE..", "..HSSSSSSS..", "...SSSSSS...", "....SSSS...."],
        ["...HHHHHH...", "..HHHHHHHH..", ".HHHHHHHHH..", ".HHHHHSSSS..", ".HHHSSESSE..", ".HHHSSESSE..", ".HHHSSSSSS..", ".HHHSSSSS...", ".HHHSSSS...."],
        ["..HHHHHHHH..", ".HHHHHHHHHH.", ".HHHHHHHHHH.", ".HHHHHHSSS..", ".HHHSSESSE..", "..HHSSESSE..", "..HSSSSSSS..", "...SSSSSS...", "....SSSS...."],
    ]
    static let torso = ["..TTTTTTTT..", ".DTTTTTTTTD.", ".DTTTTTTTTD.", ".DTTTTTTTTD.", ".ATTTTTTTTA.", "..TTTTTTTT..", "..DDDDDDDD.."]
    static let legs = ["..PPPPPPPP..", "..PPPPPPPP..", "..PPP..PPP..", "..PPP..PPP..", "..PPP..PPP..", "..BBB..BBB.."]
    static let legsTogether = ["..PPPPPPPP..", "...PPPPPP...", "...PPPPPP...", "...PPPPPP...", "...PPPBBB...", "...BBB......"]
    static let seatedBody = [
        "...TTTTTT.....", "..TTTTTTTT....", "..TTTTTTTT....", "..TTTTTTTT....", "..TTTTTTTT....", "..TTTTTTTT....", "..DDDDDDDD....",
        "..PPPPPPPPPP..", "..PPPPPPPPPPP.", "..........PPP.", "..........PPP.", "..........BBBB",
    ]
    static let relaxedBody = [
        "...TTTTTT.....PPPPPPBB..", "..TTTTTTTT..PPPPPPPPBB..", "..TTTTTTTTTPPPPPP...BB..", "..TTTTTTTTPPPP..........",
        "..TTTTTTTPPPP...........", "..DDDDDDPPPP............", "...PPPPPPPP.............",
    ]
    static let leaves = [
        ".....g.....", "..g..gg..g.", "..gg.gd.gg.", "g..ggggdg..", "gg..ggdg..g", ".gg.gdg.ggd", "..gggdgggd.", "...ggdggd..", "....gdgd...", "....gdg....", ".....d.....",
    ]
    static let clock = ["..wwwww..", ".wwwkwww.", "wwwwkwwww", "wwwwkwwww", "wwwwkkkww", "wwwwwwwww", "wwwwwwwww", ".wwwwwww.", "..wwwww.."]
    static let cat = ["..........o.o", "..........ooo", "...oodood.kok", "..oodoodooooo", "oooooooooooo.", "d.ooooooooo.."]
    static let dog = [".........bwwb.", "..wwbbww.bkwkb", ".wwbbbbwwwwkw.", "wwwwbbwwwwww..", "b.wwwwwwwww..."]
    static let dogWagging = [".........bwwb.", "b.wwbbww.bkwkb", "bwwbbbbwwwwkw.", "wwwwbbwwwwww..", "..wwwwwwwww..."]
    static let beanbag = ["....cccc.....", "..lllcccccc..", ".llccccccccc.", ".lccdcccccccc", "ccccddccccccc", "cccccdddccccd", "ccccccccddddd", ".ddddddddddd."]
    static let catBreathing = ["..........o.o", "...oodood.ooo", "..oodoodookok", "..oodoodooooo", "oooooooooooo.", "d.ooooooooo.."]
    /// By what the window says somebody is doing.
    static let tools: [String: [String]] = [
        "Running a command": ["#########", "#.......#", "#.#.....#", "#..#....#", "#.#.###.#", "#.......#", "#########"],
        "Writing code": ["......##.", ".....#yy#", "....#yy#.", "...#yy#..", "..#yy#...", "..##....", ".#......."],
        "Reading files": [".###.###.", "#www#www#", "#www#www#", "#www#www#", "#www#www#", "#########", "....#...."],
        "Searching files": ["..###....", ".#bbb#...", "#bbwbb#..", "#bbbbb#..", ".#bbb#...", "..####...", ".....###."],
        "Searching the web": ["..#####..", ".#bbgbb#.", "#bggbbgb#", "#bgggbbb#", "#bbggbgb#", ".#bbbgb#.", "..#####.."],
        "Running agents": ["..#...#..", ".###.###.", "..#...#..", ".###.###.", "#########", "####.####", "........."],
    ]
    static let gear = ["...#.#...", ".#######.", ".##...##.", "###...###", ".##...##.", ".#######.", "...#.#..."]
    static let hourglass = ["#######", ".#ooo#.", "..#o#..", "...#...", "..#.#..", ".#.o.#.", "#######"]
    static let cross = ["##...##", "###.###", ".#####.", "..###..", ".#####.", "###.###", "##...##"]
    static let noSignal = ["/.......#", "//....#.#", ".//...#.#", "..//#.#.#", "...//.#.#", "#.#.//#.#", "#.#.#//.#"]
}
