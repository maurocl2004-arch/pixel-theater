import Foundation

/// Things workers bring along. Each has one fixed place in the room.
enum Item: String, Codable, CaseIterable {
    case plant, clock, picture, lamp, rug, cactus, cat, lights, books, ivy, beanbag, skateboard, dog

    /// Where somebody stands to put it down, in pixels from the left.
    var spot: Int { [.plant: 22, .clock: 95, .picture: 76, .lamp: 60, .rug: 70, .cactus: 8, .cat: 100, .lights: 60, .books: 94, .ivy: 28,
                       .beanbag: 120, .skateboard: 6, .dog: 30][self]! }
    var name: String {
        [.plant: "a plant", .clock: "a clock", .picture: "a picture frame", .lamp: "a lamp", .rug: "a rug", .cactus: "a cactus",
         .cat: "the office cat", .lights: "a string of lights", .books: "a bookshelf",
         .ivy: "a hanging plant", .beanbag: "a beanbag", .skateboard: "a skateboard", .dog: "the office dog"][self]!
    }
}

struct Keepsake: Codable, Equatable {
    var item: Item
    var since: Date
}

/// The room of one project, which fills up over about five months.
struct Office: Codable {
    /// How many days into a project each next item may come in.
    static let schedule = [0, 2, 5, 9, 15, 22, 31, 42, 56, 74, 97, 126, 161]
    private static let day: TimeInterval = 86400

    var began: Date
    var lastWorker: Date
    var items: [Keepsake] = []

    /// An older project gets what it would have collected by now. A new one starts bare.
    init(project: String, began: Date, lastWorker: Date, now: Date) {
        (self.began, self.lastWorker) = (began, lastWorker)
        for days in Office.schedule where now.timeIntervalSince(began) > Double(days + 1) * Office.day {
            items.append(Keepsake(item: next(project), since: began + Double(days) * Office.day))
        }
    }

    /// Every project collects the same things, starting with another one.
    private func next(_ project: String) -> Item {
        let all = Item.allCases, start = stableHash(project) % all.count
        return (all[start...] + all[..<start]).first { item in !items.contains { $0.item == item } } ?? .plant
    }

    /// A worker who started on a new task brings the next item, if one is due. Returns whether anything changed.
    mutating func welcome(workerAt date: Date, project: String, now: Date) -> Bool {
        guard date > lastWorker else { return false }
        lastWorker = date
        if items.count < Office.schedule.count, now.timeIntervalSince(began) >= Double(Office.schedule[items.count]) * Office.day {
            items.append(Keepsake(item: next(project), since: now))
        }
        return true
    }
}

/// Kept in the app's own preferences, because Claude Code throws old transcripts away.
final class Offices {
    private var all = UserDefaults.standard.data(forKey: "offices").flatMap { try? JSONDecoder().decode([String: Office].self, from: $0) } ?? [:]

    func items(_ project: String) -> [Keepsake] { all[project]?.items ?? [] }

    func visit(_ project: String, newestTask: Date?, began: () -> Date, now: Date) -> [Keepsake] {
        var office = all[project] ?? Office(project: project, began: began(), lastWorker: newestTask ?? now, now: now)
        let changed = newestTask.map { office.welcome(workerAt: $0, project: project, now: now) } ?? false
        if changed || all[project] == nil {
            all[project] = office
            UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: "offices")
        }
        return office.items
    }
}
