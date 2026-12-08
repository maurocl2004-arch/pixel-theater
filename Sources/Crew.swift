import Foundation

/// The same number for the same text on every run, for looks that stay.
func stableHash(_ text: String) -> Int { text.utf8.reduce(5381) { ($0 &* 33 &+ Int($1)) & 0xFFFFFF } }

/// A place on the floor: the left side and the feet of whoever stands there, in pixels from the left and below the wall.
struct Spot: Equatable { var x: Int, y: Int }

/// What there is to drink, from left to right along the wall.
enum Drink: Int, CaseIterable {
    case coffee, tea, water
    /// Where somebody stands to pour it.
    var spot: Int { [141, 152, 166][rawValue] }
}

/// Someone on their feet. No direction means standing still, looking at the wall.
struct Step: Equatable {
    var at: Spot
    var dx = 0, dy = 0
    var carries = false
    var cup: Drink?
    /// What they are on their way to.
    var fetches: Drink?
}

/// An office: an aisle along the wall, a lane on the right and a path in front, around one big table.
enum Floor {
    static let depth = 62, aisle = 20, lane = 168, front = 59, seats = 11
    static let door = Spot(x: 180, y: aisle), armchair = Spot(x: 143, y: front)

    /// Even seats are behind the table, odd ones in front of it.
    static func seat(_ n: Int) -> Spot { n % 2 == 0 ? Spot(x: 46 + n / 2 * 15, y: 26) : Spot(x: 53 + n / 2 * 15, y: front) }
    /// To the right of the chairs of the staff, who would cover their faces.
    static func standing(_ n: Int) -> Spot { Spot(x: 106 + n / 2 % 4 * 17, y: aisle) }

    static func route(from start: Spot, toSeat n: Int) -> [Spot] {
        let seat = seat(n)
        return n % 2 == 0 ? [start, Spot(x: seat.x, y: aisle), seat]
            : [start, Spot(x: lane, y: aisle), Spot(x: lane, y: front), seat]
    }

    static func length(_ route: [Spot]) -> Int { zip(route, route.dropFirst()).reduce(0) { $0 + abs($1.1.x - $1.0.x) + abs($1.1.y - $1.0.y) } }

    /// One pixel per frame along the route; nil once it is behind them.
    static func walk(_ route: [Spot], _ distance: Int) -> Step? {
        var left = distance
        for (a, b) in zip(route, route.dropFirst()) {
            let length = abs(b.x - a.x) + abs(b.y - a.y), dx = (b.x - a.x).signum(), dy = (b.y - a.y).signum()
            if left < length { return Step(at: Spot(x: a.x + dx * left, y: a.y + dy * left), dx: dx, dy: dy) }
            left -= length
        }
        return nil
    }

    /// Sitting for a minute or so, then getting coffee, tea or water, or now and then just looking around; over and over.
    /// `back` is the way from a place along the wall to the chair. The cup is the one on the table.
    static func breaks(_ t: Int, look: Int, back: (Int) -> [Spot]) -> (step: Step?, cup: Drink?) {
        // The longest walk there and back, with the pause, fits in 700 frames.
        let sitting = 200 + look % 500, round = t / (sitting + 700), phase = t % (sitting + 700) - sitting, pause = 40
        let drink = { (round: Int) in round < 0 ? nil : Drink(rawValue: (look / 7 + round) % 4) }
        if phase < 0 { return (nil, phase + sitting < 300 ? drink(round - 1) : nil) }
        let route = back(drink(round)?.spot ?? (look % 2 == 0 ? 6 : 76)), length = length(route)
        if phase < length + pause {
            var step = walk(route.reversed(), phase) ?? Step(at: route[0])
            step.fetches = drink(round)
            return (step, nil)
        }
        guard var step = walk(route, phase - length - pause) else { return (nil, drink(round)) }
        step.cup = drink(round)
        return (step, nil)
    }
}

/// Carries a box from the door to where the item belongs, and puts it down.
struct Delivery {
    static let unpacking = 16
    var item: Item
    var started: Int

    func path(y: Int) -> [Spot] { [Spot(x: Floor.door.x, y: y), Spot(x: item.spot, y: y)] }
    func isDown(_ frame: Int) -> Bool { frame == 0 || frame - started >= Floor.length(path(y: 0)) }

    /// On the way there and while unpacking; nil when the hands are free again.
    func step(_ frame: Int, y: Int) -> Step? {
        let t = frame - started, path = path(y: y)
        if var step = Floor.walk(path, t) { step.carries = true; return step }
        return t < Floor.length(path) + Delivery.unpacking ? Step(at: path[1]) : nil
    }
}

/// The staff of every office. They stay, also when there is nothing to do.
enum Job: String, CaseIterable {
    case coder, designer, tester, writer
    /// Behind the table, where you can see their faces.
    var seat: Int { Job.allCases.firstIndex(of: self)! * 2 }

    private static let words: [(Job, String)] = [
        (.designer, "colou?r|design|style|look|font|logo|button|layout|animat|photo|image|picture|window|menu|page|website"),
        (.tester, "test|check|fix|bug|error|broken|crash|slow"),
        (.writer, "text|word|title|translate|copy|readme|mail|message|blog|name|list|plan|script|caption"),
    ]
    /// Who a task is for, by a word in it. The coder does the rest.
    init(for task: String) {
        self = Job.words.first { task.range(of: #"\b("# + $0.1 + ")", options: [.regularExpression, .caseInsensitive]) != nil }?.0 ?? .coder
    }
}

struct Worker {
    /// Only the staff can be without one.
    var task: TeamTask?
    var job: Job?
    var look: Int
    var seat: Int
    var from = Floor.door
    var arrived: Int
    var delivery: Delivery?
    var name = ""

    var sits: Bool { task?.kind != .inLine && seat < Floor.seats }

    /// Where they are when not in their place, and what is in their cup when they are.
    /// Frame 0 means animation is off: everybody is in their place.
    func now(_ frame: Int, roams: Bool) -> (step: Step?, cup: Drink?) {
        guard frame > 0 else { return (nil, nil) }
        var t = frame - arrived, start = from
        if let delivery {
            if let step = delivery.step(frame, y: Floor.aisle) { return (step, nil) }
            t -= Floor.length(delivery.path(y: 0)) + Delivery.unpacking
            start = Spot(x: delivery.item.spot, y: Floor.aisle)
        }
        guard sits else { return (Floor.walk([start, Floor.standing(seat)], t), nil) }
        let home = Floor.route(from: start, toSeat: seat)
        if let step = Floor.walk(home, t) { return (step, nil) }
        guard roams else { return (nil, nil) }
        return Floor.breaks(t - Floor.length(home), look: look) { Floor.route(from: Spot(x: $0, y: Floor.aisle), toSeat: seat) }
    }
}

/// Where a lead with nothing to do is. Nothing filled in means: at the desk, feet up.
struct Rest {
    var step: Step?, cup: Drink?, inArmchair = false
}

/// Who is in a room. Remembers seats, so nobody changes chairs when somebody else comes or goes.
struct Crew {
    private(set) var workers: [Worker] = []
    /// Brings an item when no new worker is there to do it.
    private(set) var courier: Delivery?
    private var items: [Item]?
    /// Since when the lead has nothing to do.
    private var restingSince: Int?

    mutating func update(team: [TeamTask], items new: [Item], resting: Int? = nil, frame: Int, lead: String = "", project: String = "") {
        restingSince = resting.map { restingSince ?? frame - $0 }
        let opening = items == nil
        let gift = !opening && new.count > items!.count ? new.last : nil
        items = new

        // First they come up the stairs, one behind the other.
        var entrance = frame + Hall.climb + Hall.swing
        var before = workers, newcomer: Int?
        workers = []
        // Whoever was there before the window opened is already seated, each at another point of their round.
        let seated = { (look: Int) in -300 - look % 900 }
        if opening {
            for job in Job.allCases {
                let look = stableHash("\(project) \(job)")
                // Their chairs are next to each other, and two names of four letters do not fit there.
                before.append(Worker(job: job, look: look, seat: job.seat, arrived: seated(look), name: Talk.name(look, not: [lead] + before.map(\.name) + Talk.names.filter { $0.count > 3 })))
            }
        }
        for i in before.indices where before[i].job != nil && !team.contains(where: { $0.text == before[i].task?.text }) { before[i].task = nil }
        for task in team {
            if let i = before.firstIndex(where: { $0.task?.text == task.text }) {
                var worker = before.remove(at: i)
                if worker.task?.kind == .inLine, task.kind != .inLine, worker.arrived <= frame {
                    (worker.from, worker.arrived, worker.delivery) = (Floor.standing(worker.seat), frame, nil)
                }
                worker.task = task
                workers.append(worker)
            } else if task.kind == .asked, let i = before.firstIndex(where: { $0.task == nil && $0.job == Job(for: task.text) }) ?? before.firstIndex(where: { $0.task == nil }) {
                before[i].task = task
                workers.append(before.remove(at: i))
            } else {
                let taken = Set((workers + before).map(\.seat)), look = stableHash(task.text)
                let seat = (0...).first { !taken.contains($0) }!
                workers.append(Worker(task: task, look: look, seat: seat, arrived: opening ? seated(look) : entrance, name: Talk.name(look, not: [lead] + (workers + before).map(\.name))))
                if !opening {
                    newcomer = workers.count - 1
                    entrance += 20
                }
            }
        }
        workers += before.filter { $0.job != nil }
        guard let gift else { return }
        let delivery = Delivery(item: gift, started: newcomer.map { workers[$0].arrived } ?? entrance)
        if let newcomer { workers[newcomer].delivery = delivery } else { courier = delivery }
    }

    /// Who comes in from the corridor, and how many frames ago they went through the door.
    func entering(_ frame: Int, look: Int) -> [(look: Int, shirt: Int, carries: Bool, t: Int)] {
        guard frame > 0 else { return [] }
        let all = workers.filter { $0.from == Floor.door }.map { ($0.look, $0.seat, $0.delivery != nil, frame - $0.arrived) } + (courier.map { [(look / 3 + 11, 4, true, frame - $0.started)] } ?? [])
        return all.filter { $0.3 < Hall.swing }
    }

    /// A lead who has had nothing to do for a minute goes to the armchair, and gets drinks from there.
    func lead(_ frame: Int, look: Int) -> Rest {
        guard frame > 0, let restingSince else { return Rest() }
        let t = frame - restingSince - 60 * 8, way = [Spot(x: 18, y: 40), Spot(x: 18, y: Floor.front), Floor.armchair]
        if t < 0 { return Rest() }
        if let step = Floor.walk(way, t) { return Rest(step: step) }
        let now = Floor.breaks(t - Floor.length(way), look: look) { [Spot(x: $0, y: Floor.aisle), Spot(x: Floor.lane, y: Floor.aisle), Spot(x: Floor.lane, y: Floor.front), Floor.armchair] }
        return Rest(step: now.step, cup: now.cup, inArmchair: now.step == nil)
    }

    func isDown(_ item: Item, _ frame: Int) -> Bool {
        (workers.compactMap(\.delivery) + [courier].compactMap { $0 }).allSatisfy { $0.item != item || $0.isDown(frame) }
    }
}
