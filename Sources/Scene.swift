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
    /// Written on the second board, below the tasks.
    var isAnswer = false
}

extension [ScreenLine] {
    /// The row the second board starts on. It is only there when there is an answer.
    var answerRow: Int? { contains(where: \.isAnswer) ? Swift.max(1, filter { !$0.isAnswer }.reduce(0) { $0 + $1.rows }) + 1 : nil }
    var height: Int { filter { $0.isAnswer || answerRow == nil }.reduce(answerRow ?? 0) { $0 + $1.rows } }
}

/// The part of the day, by the clock.
enum Daylight {
    case morning, day, evening, night
    init(hour: Int) { self = (6..<9).contains(hour) ? .morning : (9..<17).contains(hour) ? .day : (17..<20).contains(hour) ? .evening : .night }
}

/// One office you look into from the front, 180 pixels wide between its side walls. They are all the same size.
struct Scene {
    static let width = 180, scale = 2
    /// How deep the side walls and the ceiling look.
    static let side = 9, ceiling = 7, fullWidth = width + 2 * side
    static let partyLength = 48
    static let screenLeft = 8, screenTop = 6, screenRight = 173, row = 7
    /// The wall below the board, where everything else hangs.
    static let strip = 24
    /// How many lines every board has room for; more when one of them needs it.
    static let boardRows = 4

    let wall: Int, height: Int
    /// Corridors are narrower than offices, and may have something below the floor.
    let width: Int, below: Int
    private var columns: Int { width + 2 * Scene.side }
    private var rows: Int { Scene.ceiling + height + below }
    var size: (columns: Int, rows: Int) { (columns, rows) }
    /// Where the thought bubble is, for the text in it.
    private(set) var bubble: (x: Int, y: Int, width: Int)?
    private(set) var px: [UInt32]

    static let line: UInt32 = 0x1E1B26, white: UInt32 = 0xFFFFFF
    static let shirts: [UInt32] = [0x3B82C4, 0xD6455D, 0x3FA071, 0xE98A3A, 0xF2EFE4, 0x5FC4C9, 0xE3C23F, 0xC77DA8, 0x8C93A3, 0xA6D15A, 0x9A6B4B]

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

    mutating func dot(_ x: Int, _ y: Int, _ c: UInt32) {
        let x = x + Scene.side, y = y + Scene.ceiling, columns = width + 2 * Scene.side
        if x >= 0, x < columns, y >= 0, y < rows { px[y * columns + x] = c }
    }

    mutating func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        for j in y..<y + h { for i in x..<x + w { dot(i, j, c) } }
    }

    /// A filled shape with a dark outline around it.
    mutating func block(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: UInt32) {
        rect(x - 1, y, w + 2, h, Scene.line)
        rect(x, y - 1, w, h + 2, Scene.line)
        rect(x, y, w, h, c)
    }

    /// `lying` turns the sprite a quarter so the head points left.
    mutating func sprite(_ rows: [String], _ x: Int, _ y: Int, _ colors: [Character: UInt32],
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

    static func shade(_ c: UInt32, _ keep: Double) -> UInt32 { tint(c, keep, keep, keep) }
    static func tint(_ c: UInt32, _ r: Double, _ g: Double, _ b: Double) -> UInt32 {
        UInt32(Double(c >> 16 & 255) * r) << 16 | UInt32(Double(c >> 8 & 255) * g) << 8 | UInt32(Double(c & 255) * b)
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ part: Double) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { $0 | UInt32(Double(a >> $1 & 255) * (1 - part) + Double(b >> $1 & 255) * part) << $1 }
    }
    static func lighter(_ c: UInt32, _ part: Double) -> UInt32 { mix(c, 0xFFFFFF, part) }

    /// Darker where something stands or hangs.
    mutating func shadow(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        for j in y..<y + h where (0..<height).contains(j) {
            for i in max(-Scene.side, x)..<max(max(-Scene.side, x), min(width + Scene.side, x + w)) {
                let at = (j + Scene.ceiling) * columns + i + Scene.side
                px[at] = Scene.shade(px[at], 0.8)
            }
        }
    }

    /// Keeps only what is drawn between these columns, and from this row on.
    mutating func only(_ xs: Range<Int>, from top: Int = -Scene.ceiling, _ draw: (inout Scene) -> Void) {
        let old = px, left = xs.lowerBound + Scene.side, right = xs.upperBound + Scene.side
        draw(&self)
        for row in 0..<rows {
            let start = row * columns
            if row < top + Scene.ceiling { px.replaceSubrange(start..<start + columns, with: old[start..<start + columns]); continue }
            px.replaceSubrange(start..<start + left, with: old[start..<start + left])
            px.replaceSubrange(start + right..<start + columns, with: old[start + right..<start + columns])
        }
    }

    private mutating func dim(_ keep: Double) { px = px.map { Scene.shade($0, keep) } }

    /// For the screen. The graphics chip takes this as it is, while macOS converts the colours of an image for every frame.
    func surface() -> IOSurface? {
        let size = columns * 4
        guard let surface = IOSurface(properties: [.width: columns, .height: rows, .bytesPerElement: 4, .pixelFormat: 0x42475241 as UInt32]) else { return nil }
        surface.lock(options: [], seed: nil)
        px.map { $0 | 0xFF000000 }.withUnsafeBytes { from in
            for y in 0..<rows { memcpy(surface.baseAddress + y * surface.bytesPerRow, from.baseAddress! + y * size, size) }
        }
        surface.unlock(options: [], seed: nil)
        return surface
    }

    func image() -> CGImage {
        let bytes = px.withUnsafeBytes { Data($0) }
        return CGImage(width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: CGDataProvider(data: bytes as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    // MARK: The whole picture

    /// `frame` runs at eight per second; 0 means a still picture.
    /// An empty canvas.
    init(width: Int, wall: Int, height: Int, below: Int = 0) {
        (self.width, self.wall, self.height, self.below) = (width, wall, height, below)
        px = [UInt32](repeating: 0xB47B4B, count: (width + 2 * Scene.side) * (Scene.ceiling + height + below))
    }

    /// `doing` is what the lead uses, `party` the frames since something got done, `thought` whose thought it is (a seat, `Talk.guest`,
    /// or nil for the lead) and how wide its text. `decor` is the style of the office, `mad` the frames since the lead lost it.
    init(state: State, look: Int, frame: Int, hour: Int, crew: Crew, items: [Item], screen: [ScreenLine],
         doing: String? = nil, party: Int? = nil, thought: (seat: Int?, width: Int, aloud: Bool)? = nil, decor: Decor = Decor(0), name: String = "",
         rows: Int = Scene.boardRows, doors: (left: Int?, right: Int) = (nil, 0), guest: Person? = nil, mad: Int? = nil) {
        let tick = frame / 2, blink = tick % 4 < 2
        let taped = state == .cutoff || state == .stopped
        let high = max(rows, screen.height) * Scene.row + 12 + Scene.strip
        self.init(width: Scene.width, wall: high, height: high + Floor.depth)
        let roams = ![.cutoff, .stopped, .failed].contains(state)
        let busy = state == .typing || state == .thinking, daylight = Daylight(hour: hour)
        let jump = party == nil ? 0 : [0, 2, 3, 2][frame / 2 % 4]

        // The empty office stays the same, so it is only drawn once.
        let key = [wall, height, decor.hashValue, Int(Scene.wall(state)), daylight.hashValue]
        if let empty = Scene.rooms[key] { px = empty } else {
            room(state, daylight, decor)
            if Scene.rooms.count > 60 { Scene.rooms = [:] }
            Scene.rooms[key] = px
        }
        let visible = items.filter { crew.isDown($0, frame) }
        for item in visible { draw(item, decor, tick: tick) }
        board(state, screen, decor.theme)
        corner(decor.theme, tick)
        drinks()

        // From the wall towards the viewer, so whoever is in front covers what is behind.
        let places = crew.workers.map { $0.now(frame, roams: roams) }, walkers = zip(crew.workers, places.map(\.step)).map { ($0, $1) }
        let rest = crew.lead(frame, look: look)
        if let step = rest.step, step.at.y < 26 { walker(look, shirt: look / 60, step, frame) }
        if let guest { walker(guest.look, shirt: guest.shirt, guest.step, frame) }
        for case let (worker, step?) in walkers where step.at.y < 26 { walker(worker.look, shirt: worker.seat, step, frame, job: worker.job) }
        for (worker, step) in walkers where step == nil && !worker.sits {
            walker(worker.look, shirt: worker.seat, Step(at: Floor.standing(worker.seat), dy: 1), 0)
            block(Floor.standing(worker.seat).x + 8, wall + 10, 2, 2, Scene.white)
        }
        let seated = walkers.filter { $0.0.sits && $0.1 == nil }.map(\.0)
        for worker in seated where worker.seat % 2 == 0 { person(Art.front, Art.torso, worker.look, shirt: worker.seat, Floor.seat(worker.seat).x, wall + 11 - jump, worn: worker.job.map { Art.worn[$0]!.front }) }
        table(34, 25, 132, 13)
        tableThings()
        for worker in crew.workers where worker.sits { laptop(worker.seat, on: busy && worker.task != nil, typing: seated.contains { $0.seat == worker.seat }, frame) }
        for (worker, place) in zip(crew.workers, places) { if let drink = place.cup { cup(drink, Floor.seat(worker.seat).x + 12, wall + (worker.seat % 2 == 0 ? 24 : 30), tick) } }
        if visible.contains(.lamp) { lamp(37, wall + 17) }

        let x = 18, y = wall + 16
        armchair(decor, rest.inArmchair ? look : nil, rest.cup, frame, mad: mad)
        lead(state, look, x, y, frame: frame, rest: rest, party: party, jump: jump, mad: mad)
        if let step = rest.step, step.at.y >= 26 { walker(look, shirt: look / 60, step, frame) }
        for worker in crew.workers where worker.sits && worker.seat % 2 == 1 {
            chairBack(Floor.seat(worker.seat).x, person: seated.first { $0.seat == worker.seat }, jump: jump)
        }
        for case let (worker, step?) in walkers where step.at.y >= 26 { walker(worker.look, shirt: worker.seat, step, frame, job: worker.job) }
        if frame > 0, let step = crew.courier?.step(frame, y: Floor.aisle) { walker(look / 3 + 11, shirt: 4, step, frame) }

        if busy || state == .done { light(daylight) }
        for (worker, step) in walkers {
            let seat = Floor.seat(worker.seat)
            if let step { tag(worker.name, step.at.x, wall + step.at.y - 31) } else if !worker.sits { tag(worker.name, Floor.standing(worker.seat).x, wall + Floor.aisle - 31) } else {
                tag(worker.name, seat.x, worker.seat % 2 == 0 ? wall : wall + 55)
            }
        }
        if let step = rest.step { tag(name, step.at.x, wall + step.at.y - 31) } else if rest.inArmchair { tag(name, Floor.armchair.x, wall + 55) } else if state != .failed {
            tag(name, x - 1, y + 25)
        }
        shell(Scene.wall(state), lit: daylight == .night && (busy || state == .done) ? 0.75 : 1, lamps: [(24, 28), (76, 28), (128, 28)], doors: doors, beyond: (0xE9DFC8, 0xE9DFC8))
        // Whoever is in a doorway is seen through it.
        if doors.right > 0 {
            for case let (worker, step?) in walkers where step.at.x > Scene.width - 12 { only(Scene.width..<Scene.width + 6) { $0.walker(worker.look, shirt: worker.seat, step, frame, job: worker.job) } }
            if let step = crew.courier?.step(frame, y: Floor.aisle), step.at.x > Scene.width - 12 { only(Scene.width..<Scene.width + 6) { $0.walker(look / 3 + 11, shirt: 4, step, frame) } }
        }
        if let guest, guest.step.at.x < 0 { only(-6..<0) { $0.walker(guest.look, shirt: guest.shirt, guest.step, frame) } }
        if taped {
            dim(state == .cutoff ? 0.6 : 0.8)
            for j in height - 6..<height { for i in -Scene.side..<Scene.width + Scene.side { dot(i, j, (i + j + tick / 2 + 28) % 14 < 7 ? 0xFF8A1F : 0x1B1D22) } }
        }
        if state == .cutoff { pulledPlug(150, wall + 43, spark: blink) }
        for (worker, step) in walkers where worker.sits && step == nil && busy {
            if let doing = worker.task?.doing { icon(doing, Floor.seat(worker.seat).x, wall + (worker.seat % 2 == 0 ? -13 : 20)) }
        }
        if party == nil {
            if let doing, state == .typing { icon(doing, x + 15, y - 8) } else { sign(state, x + 15, y - 8, tick) }
        }

        if let thought {
            var head: Spot?
            if thought.seat == Talk.guest { head = guest.map { Spot(x: $0.step.at.x, y: $0.step.at.y - 21) } } else if let seat = thought.seat {
                if let (worker, step) = walkers.first(where: { $0.0.seat == seat }) {
                    head = step.map { Spot(x: $0.at.x, y: $0.at.y - 21) } ?? (worker.sits ? Spot(x: Floor.seat(seat).x, y: seat % 2 == 0 ? 11 : 36) : Spot(x: Floor.standing(seat).x, y: Floor.aisle - 21))
                }
            } else if let step = rest.step { head = Spot(x: step.at.x, y: step.at.y - 21) } else { head = rest.inArmchair ? Spot(x: Floor.armchair.x, y: 31) : Spot(x: x, y: y - wall - (guest == nil ? 0 : 14)) } // above the guest
            if let head { think(head, thought.width, besideSign: thought.seat == nil && (state != .done || mad != nil && rest.step == nil), aloud: thought.aloud) }
        }
        if let party { confetti(party) }
    }

    /// A cloud with room for one line of text, above the head or next to the sign that is already there.
    private mutating func think(_ head: Spot, _ width: Int, besideSign: Bool, aloud: Bool) {
        let y = max(wall - 23, wall + head.y - (besideSign ? 21 : 15))
        let x = besideSign && head.y < 0 ? head.x + 32 : max(2, min(Scene.width - width - 2, head.x + 6 - width / 2))
        block(x, y, min(width, Scene.width - x - 1), 9, Scene.white)
        for (i, j) in [(x, y), (x + width - 1, y), (x, y + 8), (x + width - 1, y + 8)] { dot(i, j, Scene.line) }
        if !besideSign, y + 11 < wall + head.y - 1 { block(head.x + 6, y + 11, 1, 1, Scene.white) }
        // Words point at whoever says them.
        if aloud {
            let at = besideSign && head.y < 0 ? x + 2 : max(x + 2, min(x + width - 5, head.x + 5))
            block(at, y + 9, 2, 1, Scene.white)
            rect(at, y + 8, 2, 2, Scene.white)
        }
        bubble = (x, y, width)
    }

    /// A name of a few letters under or above somebody who is twelve pixels wide.
    private mutating func tag(_ name: String, _ x: Int, _ y: Int) {
        guard !name.isEmpty else { return }
        let width = name.count * 4 + 1, left = x + 6 - width / 2
        rect(left, y, width, 7, Scene.line)
        for (i, letter) in name.uppercased().enumerated() {
            for (row, bits) in (Art.letters[letter] ?? "").enumerated() {
                for column in 0..<3 where bits.wholeNumberValue! >> (2 - column) & 1 == 1 { dot(left + 1 + i * 4 + column, y + 1 + row, 0xF7F4EC) }
            }
        }
    }

    private mutating func confetti(_ t: Int) {
        for i in 0..<84 {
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
    private mutating func light(_ daylight: Daylight) {
        let (r, g, b): (Double, Double, Double)
        switch daylight {
        case .morning: (r, g, b) = (1, 0.95, 0.86)
        case .day: return
        case .evening: (r, g, b) = (1, 0.86, 0.74)
        case .night: (r, g, b) = (0.72, 0.76, 0.92)
        }
        let cx = 98.0, cy = Double(wall + 28), rx = 100.0, ry = 40.0, board = wall - Scene.strip - 3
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
            for part in isBoard ? [0..<Scene.side + 3, Scene.fullWidth - Scene.side - 3..<Scene.fullWidth] : [0..<Scene.fullWidth] {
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
    mutating func shell(_ color: UInt32, lit: Double, lamps: [(x: Int, width: Int)], doors: (left: Int?, right: Int?), beyond: (left: UInt32, right: UInt32)) {
        for j in 0..<Scene.ceiling {
            let inset = j * Scene.side / Scene.ceiling
            rect(inset - Scene.side, j - Scene.ceiling, columns - 2 * inset, 1, Scene.shade(0xE4E1D8, (0.96 - Double(j) * 0.035) * lit))
            guard (2...4).contains(j) else { continue }
            for lamp in lamps { rect(lamp.x + (width / 2 - lamp.x - lamp.width / 2) / 40 * j, j - Scene.ceiling, lamp.width, 1, j == 4 ? 0xF3E9B8 : 0xFFFBE2) }
        }
        rect(0, -1, width, 1, Scene.line)
        for i in 0..<Scene.side {
            // From the front (i = 0) to the corner with the back wall.
            let top = i * Scene.ceiling / Scene.side - Scene.ceiling, bottom = height - (height - wall) * (i + 1) / Scene.side
            for x in [i - Scene.side, width + Scene.side - 1 - i] {
                let isLeft = x < 0, side = isLeft ? 0.62 : 0.74
                rect(x, top, 1, bottom - top, Scene.shade(color, (side + Double(i) * 0.012) * lit))
                rect(x, bottom - 4, 1, 4, Scene.shade(color, (side - 0.14) * lit))
                rect(x, top, 1, 1, Scene.line)
                rect(x, bottom - 1, 1, 2, Scene.line)
                guard (2...6).contains(i) else { continue }
                if let open = isLeft ? doors.left : doors.right {
                    let isOpen = i > 2 && i < 3 + open, behind = isLeft ? beyond.left : beyond.right
                    rect(x, bottom - 31, 1, 30, i == 2 || i == 6 ? Scene.line : isOpen ? Scene.shade(behind, 0.9) : Scene.shade(0x8B5530, lit))
                    if isOpen { rect(x, bottom - 6, 1, 5, Scene.shade(behind, 0.6)) } else {
                        if i == 3 || i == 5 { for y in [27, 13] { rect(x, bottom - y, 1, 9, Scene.shade(0x6E4225, lit)) } }
                        if i == 3 { rect(x, bottom - 17, 1, 2, 0xFFD95A) }
                    }
                } else {
                    // A picture, seen from the side.
                    let (from, to) = (wall - 41 + i, wall - 19 - i)
                    rect(x, from, 1, to - from, i == 2 || i == 6 ? Scene.line : Scene.shade([0xF6E7C8, 0xE86A4A, 0x3B7A78][i - 3], lit))
                    for y in [from, to] { dot(x, y, Scene.line) }
                }
            }
        }
        for x in [-1, width] { rect(x, -1, 1, wall + 1, Scene.line) }
    }

    // MARK: People

    static func colors(_ look: Int, shirt: Int) -> [Character: UInt32] {
        let shirt = shirts[shirt % shirts.count]
        let hair: UInt32 = [0x322A3C, 0x6B3F22, 0xD39A4A, 0x9C3B22, 0xB9B4B0][look % 5], skin: UInt32 = [0xF6CFAE, 0xDDA47A, 0xAE7048, 0x744829][look / 5 % 4]
        let trousers: UInt32 = [0x3F4C69, 0x35313F, 0x6A563F, 0x46594F][look / 7 % 4]
        return ["H": hair, "h": lighter(hair, 0.2), "k": shade(hair, 0.68), "e": shade(hair, 0.6), "S": skin, "s": shade(skin, 0.84), "R": mix(skin, 0xE0604F, 0.28),
                "E": line, "W": 0xF7F4EC, "M": mix(skin, 0x8E2B35, 0.7), "T": shirt, "L": lighter(shirt, 0.22), "D": shade(shirt, 0.76),
                "C": look / 3 % 3 == 0 ? white : look / 3 % 3 == 1 ? shade(skin, 0.9) : shade(shirt, 0.6), "N": [shirt, shade(shirt, 0.84), lighter(shirt, 0.5)][look / 11 % 3],
                "P": trousers, "p": shade(trousers, 0.74), "B": 0x2A2430, "b": 0x6B6474]
    }

    mutating func person(_ heads: [[String]], _ body: [String], _ look: Int, shirt: Int, _ x: Int, _ y: Int,
                                 fromBehind: Bool = false, flipped: Bool = false, lying: Bool = false, changed: [Character: UInt32] = [:], worn: [String]? = nil) {
        var colors = Scene.colors(look, shirt: shirt).merging(changed) { $1 }
        let skin = colors["S"], hair = heads[0].count - 9
        var head = heads[look / 20 % heads.count]
        if let worn {
            head = zip(head, worn).map { String(zip($0, $1).map { $1 == "." ? $0 : $1 }) }
            colors.merge(Art.wornColors) { $1 }
        }
        if fromBehind {
            for (key, tone) in zip("SEWeMRsCN", "HHHkHHkTT") as Zip2Sequence<String, String> { colors[key] = colors[tone] }
        }
        colors["A"] = skin // hands stay skin, also from behind
        // Whatever hair sticks out on top does not make anybody shorter.
        sprite(head + body, lying ? x - hair : x, lying ? y : y - hair, colors, flipped: flipped, lying: lying)
    }

    mutating func walker(_ look: Int, shirt: Int, _ step: Step, _ frame: Int, job: Job? = nil) {
        let moves = step.dx != 0 || (step.dy != 0 && frame > 0), top = wall + step.at.y - 21
        shadow(step.at.x + 1, wall + step.at.y, 10, 2)
        let legs = moves && frame / 2 % 2 == 0 ? Art.legsTogether : Art.legs
        person(step.dx == 0 ? Art.front : Art.side, Art.torso + legs, look, shirt: shirt, step.at.x, top,
               fromBehind: step.dx == 0 && step.dy <= 0, flipped: step.dx < 0, worn: job.map { step.dx == 0 ? Art.worn[$0]!.front : Art.worn[$0]!.side })
        if let drink = step.cup { cup(drink, step.at.x + (step.dx < 0 ? 0 : 9), top + 12, frame / 2) }
        guard step.carries else { return }
        block(step.at.x + (step.dx < 0 ? -2 : 4), top + 9, 9, 7, 0xC9974F)
        rect(step.at.x + (step.dx < 0 ? 2 : 8), top + 9, 1, 7, 0xE8CB92)
    }

    /// Someone in front of the table, seen from behind, or just the empty chair.
    private mutating func chairBack(_ x: Int, person worker: Worker?, jump: Int) {
        if let worker { person(Art.front, Art.torso, worker.look, shirt: worker.seat, x, wall + 36 - jump, fromBehind: true) }
        shadow(x, wall + 57, 12, 3)
        block(x + 5, wall + 54, 2, 4, 0x6A7286)
        for foot in [x + 1, x + 9] { rect(foot, wall + 58, 2, 1, Scene.line) }
        block(x + 2, wall + 47, 8, 7, 0x3A4052)
        rect(x + 2, wall + 47, 8, 1, 0x6A7690)
        for seam in [x + 4, x + 7] { rect(seam, wall + 49, 1, 4, 0x2E3344) }
    }

    private mutating func lead(_ state: State, _ look: Int, _ x: Int, _ y: Int, frame: Int, rest: Rest, party: Int?, jump: Int, mad: Int?) {
        let colors = Scene.colors(look, shirt: look / 60), sleeve = colors["D"]!, skin = colors["S"]!
        let blink = frame / 2 % 4 < 2
        shadow(x - 2, y + 22, 13, 2)
        block(x - 2, y + 9, 2, 9, 0x3A4052)
        rect(x - 2, y + 9, 1, 9, 0x6A7690)
        block(x - 2, y + 18, 11, 2, 0x3A4052)
        rect(x - 2, y + 18, 11, 1, 0x566079)
        block(x + 3, y + 20, 2, 2, 0x6A7286)
        for foot in [x - 1, x + 7] { rect(foot, y + 22, 2, 1, Scene.line) }
        if rest.step != nil || rest.inArmchair { return }
        if party != nil, state == .done {
            for arm in [x - 2, x + 11] {
                block(arm, y - 1 - jump, 2, 3, skin)
                block(arm, y + 3 - jump, 2, 7, sleeve)
            }
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, x, y + 1 - jump)
            return
        }

        if let mad { return despair(look, x, y, frame, beat: mad) }
        switch state {
        case .failed:
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, 6, wall + 47, lying: true)
        case .stuck:
            despair(look, x, y, frame, beat: frame % 64)
        case .waiting:
            block(x + (blink ? 11 : 12), y + 1, 2, 3, skin)
            block(x + 11, y + 5, 2, 6, sleeve)
            person(Art.front, Art.torso + Art.legs, look, shirt: look / 60, x, y + 1)
        case .done:
            let asleep = colors.merging(["E": skin, "W": skin, "e": skin]) { $1 }
            sprite(Art.side[look / 20 % Art.side.count] + Art.relaxedBody, x - 3, y, asleep)
            rect(x + 2, y + 7, 2, 1, Scene.line)
            rect(x + 5, y + 7, 2, 1, Scene.line)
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
            default:
                rect(x + 7, y + 11, 2, 5, sleeve)
                rect(x + 7, y + 16, 2, 1, skin)
            }
        }
    }

    /// Nothing works: both hands in the hair, and paper everywhere.
    private mutating func despair(_ look: Int, _ x: Int, _ y: Int, _ frame: Int, beat: Int) {
        for (dx, dy) in [(9, 3), (15, 7), (4, 8), (19, 2)] { paper(x + dx, y + 22 + dy) }
        fury(look, x, y + 3, frame, beat: beat, body: Art.torsoWithoutArms + Art.shortLegs)
        // Another page that did not work out.
        if beat < 16 { paper(x + 12 + beat, y + 9 - beat * (12 - beat) / 5) }
    }

    /// Both hands in the hair, the face red, and steam.

    mutating func fury(_ look: Int, _ x: Int, _ top: Int, _ frame: Int, beat: Int, body: [String]) {
        let colors = Scene.colors(look, shirt: look / 60), skin = colors["S"]!, sleeve = colors["T"]!
        // Shakes the head for a while, then just sits there for a moment.
        let shaking = beat < 40, turn = shaking ? [0, 1, 0, -1][frame / 2 % 4] : 0, head = top + (shaking ? 0 : 1)
        person(Art.front, body, look, shirt: look / 60, x + turn, head, changed: ["E": skin, "W": skin, "e": skin, "M": 0x5A1E28, "R": Scene.mix(skin, 0xE03A2F, 0.5)])
        let x = x + turn
        // Eyes squeezed shut, teeth together.
        for (i, j) in [(3, 3), (4, 4), (3, 5), (8, 3), (7, 4), (8, 5)] { dot(x + i, head + j, Scene.line) }
        rect(x + 4, head + 7, 4, 1, 0xF7F4EC)
        for i in [4, 7] { dot(x + i, head + 7, 0x5A1E28) }
        for right in [false, true] {
            let side = { (from: Int, width: Int) in right ? x + 12 - from - width : x + from }
            block(side(-2, 2), head + 5, 2, 5, sleeve)
            rect(side(0, 2), head + 9, 2, 2, sleeve)
            block(side(-2, 2), head + 1, 2, 4, skin)
            rect(side(-2, 2), head + 5, 2, 1, Scene.shade(sleeve, 0.76))
            block(side(-1, 4), head - 1, 4, 2, skin)
            for finger in [0, 2] { dot(side(finger, 1), head - 1, Scene.shade(skin, 0.8)) }
        }
        // Steam, a cloud of scribbles and a drop of sweat.
        if shaking {
            let puff = frame / 2 % 4
            for at in [x - 4 - puff, x + 15 + puff] { rect(at, head - puff / 2, 2, 2, Scene.white) }
        } else {
            rect(x + 13, head - 2 + beat % 8 / 2, 1, 2, 0x66B8FF)
        }
        sprite(frame / 4 % 2 == 0 ? Art.scribble : Art.scribble.reversed(), x + 2, head - 9, ["#": Scene.line], outlined: false)
    }

    private mutating func paper(_ x: Int, _ y: Int) {
        block(x, y, 2, 2, Scene.white)
        dot(x + 1, y + 1, 0xB9BFCA)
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

/// H hair, h its light, k its shade, S skin, s its shade, R cheek, E eye, W white of the eye, e eyelash, M mouth, A hand,
/// T shirt, L its light, D its shade, C collar, N buttons, P trousers, p their shade, B shoes, b their light.
enum Art {
    private static let face = ["..RSSSSSSR..", "..sSSMMSSs..", "....ssss...."], cheek = ["..ksRRSSSS..", "...sSSSMM...", "....ssss...."]
    /// Tousled, long, curly, in a bun and with a beard, from the front. Seen from behind it is all hair.
    static let front = [
        ["....HhH.H...", "..HHhhHHHHk.", ".HHhhhHHhHHk", ".HhhHHHhhHHk", ".HhHHhHHkHkk", ".HkHSkHHkSHk", ".kHSeSSkeSkk", "..kWESSEWSk."] + face,
        ["............", "...HHhhHHH..", "..HhhhHHHHk.", ".HHhhHHHHHHk", ".HhHHHHkHHHk", ".HHHkSSSkHHk", ".HHSeSSSeSHk", ".HkWESSEWkHk", ".HHRSSSSRHHk", ".HhHSMMSHHHk", ".HhH.ss.HHkk"],
        ["...HhHHhH...", ".HhHHhHHhHk.", "HhHHhHHhHHHk", "HHhHHhHHhHHk", "HhHHhHHhHHkk", "HHhHkHHkHHHk", "HHSSeSSeSSHk", "kHSWESSEWSkk"] + face,
        ["....HhHk....", "....HHHk....", "..HHhhHHHk..", ".HhhhHHHHHk.", ".HhHHHHHHHk.", ".HHkSSSSkHk.", ".HSSeSSeSSk.", "..SWESSEWS.."] + face,
        ["............", "...HHhhHH...", "..HHhhHHHk..", "..HhhHHHHk..", "..HHHHHHHk..", "..HSSkSSSk..", "..SSeSSeSS..", "..SWESSEWS..", "..kSSSSSSk..", "..HkkMMkkH..", "...kHHHHk..."],
    ]
    /// The same five, looking right.
    static let side = [
        ["....HhH.H...", "..HHhhHHHHk.", ".HHhhhHHhHHk", ".HhhHHHhhHHk", ".HhHHhHHHHkk", ".HHkHkHSkHS.", ".kHHSSeSSe..", ".kHSSWESWE.."] + cheek,
        ["............", "...HHhhHHH..", "..HhhhHHHHk.", ".HHhhHHHHHk.", ".HhHHHHHkHk.", ".HhHHHkSkS..", ".HhHSSeSSe..", ".HhHSWESWE..", ".HhHRRSSSS..", ".HhHsSSMM...", ".HhkHss....."],
        ["...HhHHhH...", ".HhHHhHHhHk.", "HhHHhHHhHHHk", "HHhHHhHHhHHk", "HhHHhHHhHHkk", "HHhHHHkHkSS.", "HHhHSSeSSe..", "kHHSSWESWE.."] + cheek,
        ["..HhHk......", "..HHHk......", "..HHhhHHHk..", ".HhhhHHHHHk.", ".HhHHHHHHHk.", ".HHHkSkSSS..", ".kHSSSeSSe..", "..HSSWESWE.."] + cheek,
        ["............", "...HHhhHH...", "..HHhhHHHk..", "..HhhHHHHk..", "..HHHHHHHk..", "..HHkSSSSS..", "..HSSSeSSe..", "..HSSWESWE..", "..kHkSSSSS..", "..kHHkkMM...", "...kHHHHk..."],
    ]
    /// What the staff wears on top of that: headphones, a beret, a helmet and a visor. A dot leaves the head as it is, a space takes hair away.
    static let worn: [Job: (front: [String], side: [String])] = {
        let none = [String](repeating: "............", count: 6)
        let beret = ["     4      ", "  43333333  ", " 4433333333 ", "443333333335", ".5333333355."] + none
        let helmet = ["    7666    ", "  77666668  ", " 7766666668 ", " 7666666668 ", "888888888888"] + none
        return [
            .coder: (["..11111111..", ".1........1.", "1..........1", "1..........1", "1..........1", "22........22", "22........22", "22........22"] + none.prefix(3),
                     ["....111.....", "....11......", "....11......", "....11......", "....11......", "...2222.....", "...2222.....", "...2222....."] + none.prefix(3)),
            .designer: (beret, beret), .tester: (helmet, helmet),
            .writer: (none.prefix(4) + [".9999999999.", "000000000000"] + none.prefix(5), none.prefix(4) + [".9999999999.", "......000000"] + none.prefix(5)),
        ]
    }()
    static let wornColors: [Character: UInt32] = ["1": 0xE4E7EE, "2": 0x2FC6A8, "3": 0xD8344F, "4": 0xF06A7E, "5": 0xA02038, "6": 0xFFC928, "7": 0xFFE68A, "8": 0xD8960F, "9": 0xF7F4EC, "0": 0x45C46B]
    static let torso = ["..LTTCCTTT..", ".LTTTCCTTTD.", ".TDLTNNTTDD.", ".TDLTNNTTDD.", ".ADTTNNTTDA.", "..TTTNNTTD..", "..DDDDDDDD.."]
    static let torsoWithoutArms = ["..LTTCCTTT..", "..LTTCCTTD..", "..LTTNNTTD..", "..LTTNNTTD..", "..TTTNNTTD..", "..TTTNNTTD..", "..DDDDDDDD.."]
    static let shortLegs = ["..PPPPPPPp..", "..PPp..PPp..", "..BBb..BBb.."]
    static let scribble = [".##..##.#", "#..##..#.", ".#.#.##.#", "#.#.#..#."]
    static let legs = ["..PPPPPPPp..", "..PPPPpPPp..", "..PPp..PPp..", "..PPp..PPp..", "..PPp..PPp..", "..BBb..BBb.."]
    static let legsTogether = ["..PPPPPPPp..", "...PPPPPp...", "...PPpPPp...", "...PPpPPp...", "...PPpBBb...", "...BBb......"]
    static let seatedBody = [
        "...LTTTCC.....", "..LTTTTTTT....", "..LTTTTTTD....", "..LTTTTTTD....", "..TTTTTTTD....", "..TTTTTTDD....", "..DDDDDDDD....",
        "..PPPPPPPPPP..", "..ppPPPPPPPPP.", "..........PPp.", "..........PPp.", "..........BBbb",
    ]
    static let relaxedBody = [
        "...LTTTCC.....PPPPPPBb..", "..LTTTTTTT..PPPPPPPpBb..", "..LTTTTTTTTPPPPpp...Bb..", "..TTTTTTTDPPPp..........",
        "..TTTTTTDPPPp...........", "..DDDDDDPPpp............", "...pppppppp.............",
    ]
    static let leaves = [
        ".....l.....", "..l..lg..l.", "..gg.gd.lg.", "l..glggdg..", "gl..lgdg..l", ".gg.gdg.lgd", "..lggdlggd.", "...ggdggd..", "....gdgd...", "....gdg....", ".....d.....",
    ]
    static let clock = ["..wwkww..", ".wwwkwww.", "wwwwkwwwg", "wwwwkwwwg", "kwwwrkkwk", "wwwwwwwwg", "wwwwwwwgg", ".wwwwwgg.", "..ggkgg.."]
    static let cat = ["..........o.o", "..........ooo", "...oodood.kok", "..oodoodoowwo", "oooooooooowo.", "d.owwwwwowo.."]
    static let dog = [".........bwwb.", "..wwbbww.bkwkb", ".wwbbbbwwwwkw.", "wwwwbbwwwwsw..", "b.sssswwsss..."]
    static let dogWagging = [".........bwwb.", "b.wwbbww.bkwkb", "bwwbbbbwwwwkw.", "wwwwbbwwwwsw..", "..sssswwsss..."]
    static let beanbag = ["....cccc.....", "..lllcccccc..", ".llccccccccc.", ".lccdcccccccc", "ccccddccccccc", "cccccdddccccd", "ccccccccddddd", ".ddddddddddd."]
    static let catBreathing = ["..........o.o", "...oodood.ooo", "..oodoodookok", "..oodoodoowwo", "oooooooooowo.", "d.owwwwwowo.."]
    /// By what the window says somebody is doing.
    static let tools: [String: [String]] = [
        "Running a command": ["#########", "#.......#", "#.#.....#", "#..#....#", "#.#.###.#", "#.......#", "#########"],
        "Writing code": ["......##.", ".....#yy#", "....#yy#.", "...#yy#..", "..#yy#...", "..##....", ".#......."],
        "Reading files": [".###.###.", "#www#www#", "#www#www#", "#www#www#", "#www#www#", "#########", "....#...."],
        "Searching files": ["..###....", ".#bbb#...", "#bbwbb#..", "#bbbbb#..", ".#bbb#...", "..####...", ".....###."],
        "Searching the web": ["..#####..", ".#bbgbb#.", "#bggbbgb#", "#bgggbbb#", "#bbggbgb#", ".#bbbgb#.", "..#####.."],
        "Running agents": ["..#...#..", ".###.###.", "..#...#..", ".###.###.", "#########", "####.####", "........."],
    ]
    /// Three by five pixels: every digit is a row, and its bits are the dots.
    static let letters: [Character: String] = [
        "A": "25755", "B": "65656", "C": "34443", "D": "65556", "E": "74647", "F": "74644", "G": "34553", "H": "55755", "I": "72227", "J": "11152", "K": "55655", "L": "44447",
        "M": "57755", "O": "25552", "P": "65644", "R": "65655", "S": "34216", "T": "72222", "U": "55557", "V": "55552", "X": "55255", "Y": "55222", "Z": "71247",
    ]
    static let digits = ["75557", "26227", "71747", "71717", "55711", "74717", "74757", "71111", "75757", "75717"]
    static let gear = ["...#.#...", ".#######.", ".##...##.", "###...###", ".##...##.", ".#######.", "...#.#..."]
    static let hourglass = ["#######", ".#ooo#.", "..#o#..", "...#...", "..#.#..", ".#.o.#.", "#######"]
    static let cross = ["##...##", "###.###", ".#####.", "..###..", ".#####.", "###.###", "##...##"]
    static let noSignal = ["/.......#", "//....#.#", ".//...#.#", "..//#.#.#", "...//.#.#", "#.#.//#.#", "#.#.#//.#"]
}
