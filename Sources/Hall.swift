import Foundation

/// Somebody who is not in their own office.
struct Person {
    var look: Int, shirt: Int, step: Step
    /// Which line of the talk with the lead it is: their own, the answer, or their own again.
    var turn: Int?
}

/// A corridor with the stairs of the office on its left. In a pile of offices it also has the lift.
struct Hall: Equatable {
    /// How many frames every walk between the street and a door takes, however high the stairs are, and how early a door opens.
    static let climb = 96, swing = 14
    static let lane = 24
    var wall: Int, height: Int
    /// What the building has below the corridor: that is where the stairs are.
    var below: Int
    var hasLift: Bool, hasRightDoor: Bool
    /// Counted from the top or from the left.
    var number: Int
    /// What the floor is called: the street is 0.
    var floor = 1
    /// In the pixels of the building.
    var x = 0, y = 0

    static func columns(hasLift: Bool) -> Int { (hasLift ? 66 : 34) + 2 * Scene.side }
    var width: Int { Hall.columns(hasLift: hasLift) - 2 * Scene.side }
    var size: (columns: Int, rows: Int) { (Hall.columns(hasLift: hasLift), Scene.ceiling + height + below) }

    /// From the street door up to the corridor, in as many flights as it takes.
    var stairs: [Spot] {
        let top = height - wall, flights = max(1, (below + 10) / 40)
        let up = (1...flights).map { Spot(x: $0 % 2 == 1 ? 2 : 26, y: top + (below - 2) * $0 / flights) }
        return ([Spot(x: 26, y: top)] + up + [Spot(x: flights % 2 == 1 ? -6 : 28, y: top + below - 2)]).reversed()
    }
    /// Next to the top of every flight, on the side where the stairs are not, if it fits above the door. They are 12 by 14.
    var windows: [Spot] {
        stairs.dropFirst(2).map { Spot(x: $0.x > 13 ? -7 : 26, y: $0.y + ($0.y == height - wall ? 5 : -9)) }.filter { $0.y + 17 < height - wall + below - 27 }
    }
    var toOffice: [Spot] { stairs + [Spot(x: 26, y: Hall.lane), Spot(x: -16, y: Hall.lane)] }
    var toNextOffice: [Spot] { stairs + [Spot(x: 26, y: Hall.lane), Spot(x: width + 4, y: Hall.lane)] }
    var toLift: [Spot] { stairs + [Spot(x: 26, y: Hall.lane), Spot(x: 47, y: Hall.lane), Spot(x: 47, y: 1)] }

    /// Where somebody is at `t`; nil before and after.
    static func walk(_ way: [Spot], _ t: Int) -> Step? {
        guard (0..<climb).contains(t) else { return nil }
        let parts = zip(way, way.dropFirst()).map { (a: $0, b: $1, length: max(abs($1.x - $0.x), abs($1.y - $0.y))) }
        var left = parts.reduce(0) { $0 + $1.length } * t / climb
        for (a, b, length) in parts {
            if left < length {
                return Step(at: Spot(x: a.x + (b.x - a.x) * left / length, y: a.y + (b.y - a.y) * left / length), dx: (b.x - a.x).signum(), dy: (b.y - a.y).signum())
            }
            left -= length
        }
        return nil
    }

    /// How far a door is open, 0 to 3, when somebody goes through it at 0.
    static func ajar(_ t: Int) -> Int { max(0, min(3, (swing - abs(t)) / 2)) }

    /// Every so many frames, about ten minutes, a courier walks into one of the offices, hears it is the wrong building and takes the box back.
    static let round = 4800, line = 30
    /// `doors` is how many corridors lead to a next office: they take turns.
    func visit(_ frame: Int, doors: Int) -> Traffic {
        guard frame > 0, !hasLift else { return Traffic() }
        let n = frame / Hall.round, t = frame % Hall.round - Hall.round / 2, look = stableHash("visit \(n)")
        guard hasRightDoor, n % doors == number else { return Traffic() }
        let door = Spot(x: -16, y: Floor.aisle), desk = Spot(x: 1, y: Floor.aisle), steps = Floor.length([door, desk]), talk = 3 * Hall.line
        let inside = t - Hall.climb, said = inside - steps, stay = talk + 2 * steps, back = Hall.climb + stay
        let person = { (step: Step) in
            var step = step
            step.carries = true
            return Person(look: look, shirt: look / 60, step: step)
        }
        var now = Traffic(right: max(Hall.ajar(inside), Hall.ajar(t - back)), street: max(Hall.ajar(t), Hall.ajar(t - back - Hall.climb)))
        if let step = Hall.walk(toNextOffice, t) ?? Hall.walk(toNextOffice.reversed(), t - back) { now.people = [person(step)] }
        if (0..<stay).contains(inside) {
            now.guest = person((said < 0 ? Floor.walk([door, desk], inside) : said < talk ? nil : Floor.walk([desk, door], said - talk)) ?? Step(at: desk, dy: 1))
            if (0..<talk).contains(said) { now.guest?.turn = said / Hall.line }
        }
        return now
    }
}

/// What is going on in a corridor: who is there and how far the doors are open.
struct Traffic {
    var people: [Person] = []
    /// Who went through the right door and is in the office there.
    var guest: Person?
    var left = 0, right = 0, street = 0
}

/// One lift for the whole building. Somebody takes it every minute or so, from one floor to another.
struct Lift {
    /// The last stop is the street, which is not drawn.
    var stops: Int
    static let trip = 460, opens = 124, leaves = 148, arrives = 240

    struct Moment {
        /// Between which stops the cabin is, and how far.
        var from = 0, to = 0, part = 0.0
        /// How far the doors are open, in pixels per door, and on which floor.
        var open = 0, floor: Int?
        var look = 0, isInside = false
        /// When they walk to or from the lift, since when; it goes from the stairs to the lift or back.
        var walks: (t: Int, back: Bool)?
    }

    func ends(_ n: Int) -> (from: Int, to: Int) {
        let from = stableHash("from \(n)") % stops
        return (from, (from + 1 + stableHash("to \(n)") % (stops - 1)) % stops)
    }

    func now(_ frame: Int) -> Moment {
        guard frame > 0 else { return Moment() }
        let n = frame / Lift.trip, t = frame % Lift.trip, (from, to) = ends(n), before = n > 0 ? ends(n - 1).to : from
        var now = Moment(look: stableHash("rider \(n)"))
        let doors = { (start: Int, end: Int) in max(0, min(8, t - start, end - t)) }
        if t < Lift.leaves {
            let walked = t - (Lift.opens + 8 - Hall.climb)
            (now.from, now.to, now.part) = (before, from, min(1, Double(t) / 70))
            (now.open, now.floor, now.walks, now.isInside) = (doors(Lift.opens - 12, Lift.leaves), from, (walked, false), walked >= Hall.climb)
        } else {
            (now.from, now.to, now.part) = (from, to, min(1, Double(t - Lift.leaves) / Double(Lift.arrives - Lift.leaves)))
            let walked = t - Lift.arrives - 8
            now.isInside = walked < 0
            if t >= Lift.arrives { (now.open, now.floor, now.walks) = (doors(Lift.arrives, Lift.arrives + 36), to, (walked, true)) }
        }
        return now
    }
}

extension Scene {
    /// `cabin` is where the floor of the lift is, `beyond` the walls you see through the doors, `outside` what is behind the door downstairs.
    init(_ hall: Hall, frame: Int, daylight: Daylight, traffic: Traffic, lift: Lift.Moment?, cabin: Int, beyond: (left: UInt32, right: UInt32), outside: UInt32) {
        self.init(width: hall.width, wall: hall.wall, height: hall.height, below: hall.below)
        let w = wall, tick = frame / 2
        let paint: UInt32 = 0xE9DFC8, panel: UInt32 = 0x3F6F6A
        rect(0, 0, width, w, paint)
        for x in stride(from: 2, to: width, by: 6) { rect(x, 0, 1, w, 0xDFD4BA) }
        rect(0, w - 16, width, 16, panel)
        rect(0, w - 17, width, 1, 0x7FAAA2)
        for x in stride(from: 3, to: width - 4, by: 8) { rect(x, w - 14, 5, 10, Scene.lighter(panel, 0.1)); rect(x, w - 14, 5, 1, Scene.lighter(panel, 0.3)) }
        rect(0, w - 2, width, 2, Scene.shade(panel, 0.7))
        // The same tiles and the same red runner in the whole building.
        for (row, y) in stride(from: w, to: height, by: 5).enumerated() {
            for (n, x) in stride(from: -Scene.side, to: width + Scene.side, by: 8).enumerated() {
                let tile: UInt32 = (row + n) % 2 == 0 ? 0xE2DCCE : 0x8E9A9A
                rect(x, y, 8, min(5, height - y), tile)
                rect(x, y, 8, 1, Scene.lighter(tile, 0.2))
            }
        }
        rect(-Scene.side, w + 17, width + 2 * Scene.side, 16, 0x9E2F3C)
        for y in [w + 18, w + 31] { rect(-Scene.side, y, width + 2 * Scene.side, 1, 0xE0B65C) }
        for x in stride(from: -6, to: width + Scene.side, by: 9) { rect(x, w + 24, 3, 2, 0xB9485A) }
        rect(0, w, width, 1, Scene.line)
        shadow(0, w + 1, width, 2)

        window(8, w - 62, 18, 12, [.arch, .whole][hall.number % 2], Views.other(hall.number, 1), daylight, frame: [0xA8683A, Scene.white, 0x4F8F86][hall.number % 3])
        corridorThings(hall.number, tick)
        if hall.hasLift { liftDoors(lift, hall) }
        shell(paint, lit: daylight == .night ? 0.85 : 1, lamps: hall.hasLift ? [(8, 18), (40, 18)] : [(8, 18)], doors: (traffic.left, hall.hasRightDoor ? traffic.right : nil), beyond: beyond)
        // The doors open into the corridor.
        let hinge = height - (height - w) * 7 / Scene.side
        for (open, isLeft) in [(traffic.left, true), (traffic.right, false)] where open > 0 {
            let n = open * 3, x = isLeft ? -2 : width + 2 - n
            block(x, hinge - 30, n, 29, 0x9A6238)
            if n > 5 { for y in [hinge - 27, hinge - 13] { rect(x + 2, y, n - 4, 10, 0x7A4A28) } }
            dot(isLeft ? x + n - 1 : x, hinge - 16, 0xFFD95A)
        }
        entrance(hall, traffic.street, outside, daylight)
        if hall.hasLift { shaft(lift, cabin, hall) }

        let people = traffic.people.sorted { $0.step.at.y < $1.step.at.y }
        for person in people where person.step.at.y <= Hall.lane {
            // In a doorway the wall in front of it stays in front.
            if (0...width - 12).contains(person.step.at.x) { walker(person.look, shirt: person.shirt, person.step, frame) } else {
                only(-6..<width + 6) { $0.walker(person.look, shirt: person.shirt, person.step, frame) }
            }
        }
        // The railing next to the stairs
        for x in stride(from: -7, to: 15, by: 4) { rect(x, height - 10, 1, 10, 0x5E3620) }
        rect(-9, height - 11, 25, 2, 0xB0703C)
        rect(-9, height - 12, 25, 1, Scene.line)
        block(15, height - 13, 2, 13, 0xB0703C)
        for person in people where person.step.at.y > Hall.lane { walker(person.look, shirt: person.shirt, person.step, frame) }
    }

    /// Downstairs: the door, the mailboxes and the stairs.
    private mutating func entrance(_ hall: Hall, _ open: Int, _ outside: UInt32, _ daylight: Daylight) {
        let night = daylight == .night, top = height, ground = height + below - 2, way = hall.stairs, isLeft = way[0].x < 0
        let paint: UInt32 = night ? 0xC4B48F : 0xD9CBA8
        rect(-Scene.side, top, width + 2 * Scene.side, below, paint)
        rect(-Scene.side, ground - 9, width + 2 * Scene.side, 9, 0x3F6F6A)
        rect(-Scene.side, ground - 10, width + 2 * Scene.side, 1, 0x7FAAA2)
        rect(-Scene.side, ground, width + 2 * Scene.side, 2, 0x8E9A9A)
        rect(-Scene.side, ground, width + 2 * Scene.side, 1, Scene.line)

        let boxes = isLeft ? 25 : -5
        block(boxes, ground - 14, 13, 8, 0x8F98AE)
        for i in 0..<6 { rect(boxes + 1 + i % 3 * 4, ground - 13 + i / 3 * 4, 3, 3, 0xC7CCD6); rect(boxes + 1 + i % 3 * 4, ground - 12 + i / 3 * 4, 2, 1, 0x3A4052) }

        let door = isLeft ? -7 : 28
        block(door, ground - 24, 13, 24, 0xF2EFE4)
        rect(door + 1, ground - 23, 11, 23, outside)
        rect(door + 1, ground - 3, 11, 3, Scene.shade(outside, 0.6))
        let leaf = 11 - open * 3
        rect(door + 1, ground - 23, leaf, 23, 0x2F6F8F)
        rect(door + leaf, ground - 23, 1, 23, 0x1F4C63)
        if leaf > 4 { rect(door + 2, ground - 21, leaf - 3, 10, night ? 0x3A4A78 : 0xBFE3F5) }
        dot(door + leaf - 1, ground - 9, 0xFFD95A)

        for (i, spot) in hall.windows.reversed().enumerated() {
            window(spot.x, wall + spot.y, 12, 14, [.arch, .round, .whole][(hall.number * 2 + i) % 3], Views.other(hall.number, 2 + i), daylight, frame: [Scene.white, 0xA8683A, 0xB8504A][(hall.number + i) % 3])
        }

        // Flight by flight, every step with the railing behind it.
        for (a, b) in zip(way.dropFirst(), way.dropFirst(2)) {
            let steps = max(1, (a.y - b.y) / 3), run = b.x - a.x
            for n in 0...steps {
                let x = a.x + 5 + run * n / steps, y = wall + a.y - (a.y - b.y) * n / steps
                if n % 2 == 0 { rect(x + 1, y - 9, 1, 9, 0x5E3620) }
                rect(x - 1, y - 10, 5, 1, 0xB0703C)
                rect(x - 1, y - 11, 5, 1, Scene.line)
            }
            for n in 0...steps {
                let x = a.x + 5 + run * n / steps, y = wall + a.y - (a.y - b.y) * n / steps
                rect(x - 2, y, 6, min(6, ground - y), Scene.line)
                rect(x - 1, y, 4, min(4, ground - y), 0x9A6238)
                rect(x - 1, y, 4, 1, 0xE0B080)
            }
        }
        // The floor of the corridor, open where the stairs come up.
        for (x, n) in [(-Scene.side, 25), (37, width + Scene.side - 37)] {
            rect(x, top, n, 4, Scene.line)
            rect(x, top, n, 3, 0xB4B2AE)
            rect(x, top, n, 1, 0xDAD8D2)
        }
    }

    private mutating func digit(_ n: Int, _ x: Int, _ y: Int, _ size: Int, _ c: UInt32) {
        for (row, bits) in (Art.digits[n % 10]).enumerated() {
            for column in 0..<3 where bits.wholeNumberValue! >> (2 - column) & 1 == 1 { rect(x + column * size, y + row * size, size, size, c) }
        }
    }

    private mutating func cabinInside(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        rect(x, y, w, h, 0xF3DFA8)
        rect(x, y, w, 2, 0xFFF6D6)
        for i in stride(from: x + 3, to: x + w, by: 5) { rect(i, y + 2, 1, h - 2, 0xDCC486) }
        rect(x, y + h - 10, w, 1, 0x9A6238)
        rect(x, y + h - 2, w, 2, 0x8B5530)
    }

    private mutating func liftDoors(_ lift: Lift.Moment?, _ hall: Hall) {
        let w = wall, here = lift?.floor == hall.number, open = here ? lift?.open ?? 0 : 0
        block(43, w - 28, 20, 28, 0x8F98AE)
        rect(43, w - 28, 20, 1, 0xC7CCD6)
        rect(45, w - 26, 16, 26, Scene.line)
        if open > 0 {
            cabinInside(45, w - 26, 16, 26)
            if let lift, lift.isInside { walker(lift.look, shirt: lift.look / 60, Step(at: Spot(x: 47, y: 1), dy: 1), 0) }
        }
        for side in 0..<2 {
            let left = side == 0 ? 45 : 53 + open, n = 8 - open
            guard n > 0 else { continue }
            rect(left, w - 26, n, 26, 0xB9BFCA)
            rect(side == 0 ? left : left + n - 1, w - 26, 1, 26, 0xE0E4EA)
            rect(side == 0 ? left + n - 1 : left, w - 26, 1, 26, 0x6A7286)
            if n > 5 { rect(left + 3, w - 21, 2, 8, 0x3A4052); dot(left + 3, w - 21, 0x8CC7F0) }
        }
        // Which floor the cabin is at, and the button.
        block(49, w - 37, 8, 7, 0x1B1624)
        let at = lift.map { $0.part < 0.5 ? $0.from : $0.to } ?? 0
        digit(hall.floor + hall.number - at, 50, w - 36, 1, 0xFF8A3C)
        if let lift, lift.part > 0, lift.part < 1, lift.from != lift.to { rect(54, w - 34 + (lift.to > lift.from ? 1 : 0), 3, 1, 0xFF8A3C); dot(55, w - 34 + (lift.to > lift.from ? 2 : -1), 0xFF8A3C) }
        block(38, w - 15, 2, 4, 0xC7CCD6)
        dot(38, w - 14, here ? 0xFFD23F : 0x6A7286)
        dot(38, w - 12, 0x6A7286)
        digit(hall.floor, 48, w - 59, 3, 0x3F6F6A)
    }

    private mutating func corridorThings(_ number: Int, _ tick: Int) {
        let w = wall
        block(10, w - 46, 14, 6, 0x2E9E5B) // the way out
        rect(12, w - 44, 4, 2, Scene.white)
        rect(16, w - 45, 1, 4, Scene.white)
        rect(17, w - 44, 1, 2, Scene.white)
        rect(20, w - 45, 2, 4, Scene.white)
        switch number % 3 {
        case 0: // a drinks machine and a plant
            block(4, w - 27, 14, 29, 0xC62F3B)
            rect(4, w - 27, 14, 1, 0xF07A84)
            rect(5, w - 24, 9, 17, 0x1B2A3A)
            for row in 0..<4 { for can in 0..<3 { rect(6 + can * 3, w - 23 + row * 4, 2, 3, [0xE5484D, 0x66B8FF, 0xFFD23F, 0x5BD68A, 0xF08A3C][(row * 2 + can) % 5]) } }
            rect(15, w - 20, 2, 4, tick % 12 < 8 ? 0x8CE0B8 : 0x3FA071)
            rect(5, w - 4, 9, 3, 0x2A1015)
            block(24, w - 5, 6, 7, 0xC8643C)
            rect(24, w - 5, 6, 1, 0xE08A5E)
            sprite(Art.leaves, 21, w - 17, ["g": 0x4FA85A, "d": 0x2F7A45, "l": 0x86D07C])
        case 1: // a bench under a painting
            block(7, w - 35, 20, 13, 0xE0B65C)
            rect(9, w - 33, 16, 9, 0x7CC4EE)
            rect(9, w - 27, 16, 3, 0x3B7A78)
            for (x, h) in [(11, 4), (12, 5), (13, 4), (18, 3), (19, 4), (20, 3)] { rect(x, w - 27 - h + 1, 1, h, 0xF2EFE4) }
            rect(21, w - 32, 3, 3, 0xFFE27A)
            for x in [6, 25] { block(x, w - 2, 2, 6, 0x5E3620) }
            block(4, w - 5, 26, 3, 0xB0703C)
            rect(4, w - 5, 26, 1, 0xD8985E)
            block(4, w - 12, 26, 3, 0xB0703C)
            rect(4, w - 12, 26, 1, 0xD8985E)
            rect(20, w - 7, 5, 2, 0xF2EFE4) // somebody's newspaper
        default: // the notice board and the umbrellas
            block(5, w - 36, 24, 16, 0xA8683A)
            rect(6, w - 35, 22, 14, 0xD9B27C)
            for (x, y, c) in [(7, 34, 0xFFF1A8), (13, 33, 0xF2EFE4), (20, 34, 0xF7B7D3), (8, 27, 0xB8E2F7), (15, 26, 0xFFF1A8), (22, 27, 0xC9EBC0)] as [(Int, Int, UInt32)] {
                rect(x, w - y, 5, 5, c)
                dot(x + 2, w - y, 0xD6263B)
                for line in [2, 3] { rect(x + 1, w - y + line, 3, 1, Scene.shade(c, 0.75)) }
            }
            block(22, w - 8, 6, 9, 0x5A6278)
            for (x, c) in [(22, 0xE5484D), (24, 0x3B82C4), (26, 0xE0B23C)] as [(Int, UInt32)] { rect(x, w - 15, 2, 7, c); dot(x, w - 16, Scene.line) }
            block(5, w - 5, 8, 7, 0xC9974F)
            rect(8, w - 5, 2, 7, 0xE8CB92)
        }
    }

    /// Between two floors you look straight into the shaft of the lift.
    private mutating func shaft(_ lift: Lift.Moment?, _ cabin: Int, _ hall: Hall) {
        let top = height, bottom = height + below
        rect(39, top, width + Scene.side - 39, below, Scene.line)
        rect(40, top, width + Scene.side - 40, below, 0x6E6A70)
        rect(41, top, 25, below, 0x25222C)
        for x in [42, 63] { rect(x, top, 1, below, 0x6A7286) }
        for y in stride(from: top + 3, to: bottom, by: 10) { rect(41, y, 25, 1, 0x35313F) }
        guard let lift else { return }
        for x in [51, 54] { rect(x, top, 1, max(0, min(bottom, cabin - 28) - top), 0x9AA1AE) }
        // Only the part of the cabin that is in this piece of the shaft.
        guard cabin > top, cabin - 28 < bottom else { return }
        only(41..<66, from: top) {
            $0.block(44, cabin - 28, 18, 28, 0x8F98AE)
            $0.cabinInside(45, cabin - 27, 16, 26)
            if lift.isInside { $0.person(Art.front, Art.torso + Art.legs, lift.look, shirt: lift.look / 60, 47, cabin - 23) }
        }
    }
}
