import Foundation

/// What a project is about, guessed from its name. It decides the corner next to the coffee, the floor and the chair.
enum Theme: Int, CaseIterable {
    case film, stage, music, food, photo, travel, game, shop, garden, money, robot, design, plain

    /// Dutch and English. Long words also count as the start of one: "bakker" finds "bakkerij".
    private static let words: [Theme: String] = [
        .film: "film movie video cinema footage reel shot resolve davinci youtube montage", .stage: "theater theatre stage festival concert podium event",
        .music: "music muziek song audio podcast sound radio band", .food: "recipe recept food restaurant bakery bakker menu cook kitchen keuken cafe coffee pizza catering eten",
        .photo: "photo foto gallery portrait wedding portfolio camera studio", .travel: "travel trip reis hotel boat flight booking map tour vakantie museum",
        .game: "game play arcade pixel spel quest", .shop: "shop store winkel price prijs product cart order", .garden: "garden tuin plant flower bloem farm green",
        .money: "money geld finance budget tax bank invoice factuur crypto data stats dashboard analytics", .robot: "ai bot robot agent assistant jarvis brain llm gpt claude mcp",
        .design: "web website site page landing design blog brand logo app",
    ]

    init(_ name: String) {
        let parts = name.lowercased().split { !$0.isLetter }
        self = Theme.allCases.first { theme in
            (Theme.words[theme] ?? "").split(separator: " ").contains { word in parts.contains { $0 == word || $0 == word + "s" || (word.count > 4 && $0.hasPrefix(word)) } }
        } ?? .plain
    }

    /// The name of the project says most. The title of the session only helps when the name says nothing.
    static func of(_ project: String, title: String) -> Theme {
        let theme = Theme(project)
        return theme == .plain ? Theme(title) : theme
    }

    var floor: Int? { [.film: 3, .photo: 3, .food: 1, .shop: 1, .stage: 0, .music: 0, .game: 2, .robot: 2][self] }
    var hasCanvasChair: Bool { self == .film || self == .stage || self == .photo }
}

/// The style of an office: every project has its own, whatever the state does to the colour of the walls.
struct Decor: Hashable {
    var theme: Theme
    var paper, floor: Int
    var fabric, rug: UInt32
    init(_ n: Int, _ theme: Theme = .plain) {
        self.theme = theme
        (paper, floor) = (n % 4, theme.floor ?? n / 4 % 3)
        fabric = [0xC2453F, 0x2F8F83, 0xE0B23C, 0x6A5ACD][theme == .stage ? 0 : n / 12 % 4]
        rug = [0xB9425A, 0x3F7F94, 0x5E8C4F, 0x8A5BA8][n / 48 % 4]
    }
}

extension Scene {
    // MARK: The empty room

    mutating func room(_ state: State, _ daylight: Daylight, _ decor: Decor, team: Bool) {
        let color = Scene.wall(state), w = wall
        rect(0, 0, Scene.width, w, color)
        let soft = Scene.shade(color, 0.94), groove = Scene.shade(color, 0.84), bright = Scene.lighter(color, 0.14)
        switch decor.paper {
        case 0: for x in stride(from: 3, to: Scene.width, by: 10) { rect(x, 0, 5, w, soft); rect(x + 7, 0, 1, w, bright) }
        case 1:
            rect(0, w - 13, Scene.width, 9, Scene.shade(color, 0.9))
            rect(0, w - 14, Scene.width, 1, bright)
            rect(0, w - 13, Scene.width, 1, groove)
            for x in stride(from: 5, to: Scene.width, by: 8) { rect(x, w - 11, 1, 7, groove); rect(x + 1, w - 11, 1, 7, bright) }
        case 2: for y in stride(from: 2, to: w - 6, by: 6) { for x in stride(from: 3 + y / 6 % 2 * 5, to: Scene.width, by: 10) { rect(x - 1, y, 3, 1, soft); rect(x, y - 1, 1, 3, soft); dot(x, y, bright) } }
        default:
            for y in stride(from: 3, to: w - 3, by: 4) {
                let shift = y / 4 % 2 * 5
                for x in stride(from: shift, to: Scene.width, by: 10) {
                    if (x * 7 + y * 13) % 11 < 2 { rect(x + 1, y - 3, 9, 3, soft) } else if (x * 5 + y * 3) % 13 < 2 { rect(x + 1, y - 3, 9, 3, bright) }
                    rect(x, y - 3, 1, 3, groove)
                }
                rect(0, y, Scene.width, 1, groove)
            }
        }
        rect(5, w - Scene.strip, Scene.width - 8, 1, Scene.shade(color, 0.8)) // the shadow of the board
        rect(0, w - 4, Scene.width, 1, Scene.lighter(color, 0.35))
        rect(0, w - 3, Scene.width, 2, Scene.shade(color, 0.84))
        rect(0, w - 1, Scene.width, 1, Scene.shade(color, 0.7))

        floor(decor)
        rect(0, w, Scene.width, 1, Scene.line)
        shadow(0, w + 1, Scene.width, 2)
        window(daylight, decor)

        // Mugs above the coffee.
        rect(141, w - 18, 24, 1, 0x9A6238)
        rect(141, w - 17, 24, 1, 0x5E3620)
        for (i, mug) in ([0xF2EFE4, 0xD6455D, 0x3B82C4, 0xF2EFE4, 0xE3C23F] as [UInt32]).enumerated() {
            rect(142 + i * 5, w - 21, 3, 3, mug)
            rect(144 + i * 5, w - 21, 1, 3, Scene.shade(mug, 0.78))
            dot(145 + i * 5, w - 20, Scene.shade(mug, 0.78))
        }
        // At the door.
        let mat = team ? w + Floor.aisle - 3 : w + 23
        rect(167, mat, 22, 5, Scene.shade(decor.fabric, 0.6))
        for x in stride(from: 168, to: 188, by: 2) { rect(x, mat + 1, 1, 3, Scene.shade(decor.fabric, 0.85)) }
        if team {
            poster(decor.paper, 39, w - 22)
            poster(decor.paper + 1 + decor.floor % 3, 55, w - 22)
        } else {
            // A bin under the desk, with a page that did not work out.
            block(50, w + 13, 5, 6, 0x9AA1AE)
            for x in [51, 53] { rect(x, w + 14, 1, 5, 0x7B8290) }
            rect(50, w + 13, 5, 1, 0xC7CCD6)
            rect(51, w + 11, 3, 2, Scene.white)
        }
    }

    private mutating func floor(_ decor: Decor) {
        let left = -Scene.side, right = Scene.width + Scene.side, w = wall
        switch decor.floor {
        case 0:
            for (row, y) in stride(from: w, to: height, by: 7).enumerated() {
                for (n, x) in stride(from: left - 37 + row * 35 % 37, to: right, by: 37).enumerated() {
                    let wood: UInt32 = [0xB47B4B, 0xAC7345, 0xBB8353, 0xB0774A, 0xB88050][(row * 3 + n * 7) % 5]
                    rect(x, y, 37, 7, wood)
                    rect(x, y, 37, 1, Scene.lighter(wood, 0.1))
                    for k in 0..<3 { rect(x + 4 + (row * 11 + n * 5 + k * 12) % 28, y + 2 + k * 3 / 2, 5 - k, 1, Scene.shade(wood, 0.92)) }
                    if (row + n * 3) % 5 == 0 { rect(x + 18, y + 3, 2, 1, Scene.shade(wood, 0.72)) }
                    rect(x, y, 1, 7, 0x8F5D36)
                    rect(x, y + 6, 37, 1, 0x96633A)
                }
            }
        case 1:
            for (row, y) in stride(from: w, to: height, by: 6).enumerated() {
                for (n, x) in stride(from: left, to: right, by: 11).enumerated() {
                    let tile: UInt32 = (row + n) % 2 == 0 ? 0xDAD1BF : 0xB5A994
                    rect(x, y, 11, 6, tile)
                    rect(x, y, 10, 1, Scene.lighter(tile, 0.25))
                    rect(x + 10, y, 1, 6, Scene.shade(tile, 0.8))
                    rect(x, y + 5, 11, 1, Scene.shade(tile, 0.8))
                }
            }
        case 2:
            rect(left, w, Scene.fullWidth, height - w, 0x8A93A3)
            for y in w + 1..<height { for x in stride(from: left + y * 5 % 7, to: right, by: 7) { dot(x, y, y % 2 == 0 ? 0x7B8494 : 0x98A1B0) } }
            for y in stride(from: w + 15, to: height, by: 16) { rect(left, y, Scene.fullWidth, 1, 0x7F8898) }
            for x in stride(from: 14, to: right, by: 28) { rect(x, w + 1, 1, height - w, 0x7F8898) }
        default:
            rect(left, w, Scene.fullWidth, height - w, 0x6A6E79)
            for y in w + 1..<height { for x in stride(from: left + y * 17 % 23, to: right, by: 23) { dot(x, y, y % 3 == 0 ? 0x7B7F8B : 0x5D616C) } }
            for x in stride(from: 24, to: right, by: 45) { rect(x, w + 1, 1, height - w, 0x5A5E69) }
            // Where the actors have to stand.
            rect(142, w + 13, 5, 1, 0xFFD23F)
            rect(144, w + 14, 1, 3, 0xFFD23F)
        }
    }

    private mutating func window(_ daylight: Daylight, _ decor: Decor) {
        let top = wall - 22, night = daylight == .night
        block(4, top, 18, 15, Scene.white)
        let sky: [UInt32] = night ? [0x1A2348, 0x27335C, 0x34427A] : daylight == .day ? [0x9FD6F2, 0xB8E2F7, 0xD6F0FB] : [0xE98A6A, 0xF6A878, 0xFBD08E]
        for (i, c) in sky.enumerated() { rect(5, top + 1 + i * 4, 16, 5, c) }
        if night {
            rect(16, top + 2, 3, 3, 0xF6EFC8)
            dot(16, top + 2, 0xCFC79C)
            for (x, y) in [(7, 2), (10, 5), (14, 6), (19, 7)] { dot(x, top + y, 0xF6EFC8) }
        } else {
            rect(15, top + (daylight == .day ? 2 : 6), 4, 4, daylight == .day ? 0xFFD95A : 0xF0603C)
            rect(6, top + 4, 5, 1, Scene.white)
            rect(7, top + 3, 3, 1, Scene.white)
        }
        // The rest of the city.
        for (i, h) in [3, 3, 5, 5, 2, 4, 4, 6, 6, 3, 3, 5, 4, 4, 2, 3].enumerated() {
            rect(5 + i, top + 14 - h, 1, h, night ? 0x121934 : daylight == .day ? 0x8DB0C6 : 0xA4604F)
            if night, i % 3 == 0, h > 3 { dot(5 + i, top + 15 - h, 0xFFD95A) }
        }
        rect(12, top + 1, 1, 13, Scene.white)
        rect(13, top + 1, 1, 13, 0xC9CDD3)
        block(3, top + 15, 20, 1, Scene.white)
        // Curtains, with folds and a tie.
        rect(0, top - 2, 26, 1, 0x9A6238)
        for x in [1, 20] {
            block(x, top, 5, 14, decor.fabric)
            for (i, tone) in [1.0, 0.78, 1, 0.88, 0.7].enumerated() { rect(x + i, top, 1, 14, Scene.shade(decor.fabric, tone)) }
            rect(x, top + 9, 5, 1, 0xF0D48A)
        }
    }

    private mutating func poster(_ n: Int, _ x: Int, _ y: Int) {
        let paper: [UInt32] = [0xF6E7C8, 0x27335C, 0xF2EFE4, 0xE86A4A]
        shadow(x + 1, y + 2, 12, 14)
        block(x, y, 11, 14, paper[n % 4])
        switch n % 4 {
        case 0: // a sun behind the hills
            rect(x + 2, y + 3, 7, 4, 0xF0703C)
            rect(x + 3, y + 2, 5, 6, 0xF0703C)
            rect(x + 3, y + 3, 2, 1, 0xF9A36A)
            rect(x, y + 8, 11, 6, 0x3B7A78)
            rect(x + 2, y + 7, 4, 1, 0x3B7A78)
            rect(x, y + 11, 11, 3, 0x2A5C5E)
            rect(x + 5, y + 10, 6, 1, 0x2A5C5E)
        case 1: // a rocket
            sprite(["..r..", ".www.", ".wbw.", ".wwv.", "rwwvr", "r.y.r", "..o.."], x + 3, y + 3,
                   ["r": 0xE5484D, "w": Scene.white, "v": 0xB9BFCA, "b": 0x66B8FF, "y": 0xFFD23F, "o": 0xF0703C], outlined: false)
            for (i, j) in [(1, 2), (9, 4), (1, 10), (9, 11), (7, 1)] { dot(x + i, y + j, 0xF6EFC8) }
        case 2: // shapes
            rect(x + 1, y + 1, 5, 6, 0xD6455D)
            rect(x + 7, y + 1, 3, 3, 0xE3C23F)
            rect(x + 7, y + 5, 3, 2, 0x9AA1AE)
            rect(x + 4, y + 8, 6, 5, 0x3B5BA5)
            rect(x + 1, y + 9, 2, 4, Scene.line)
        default: // a cup of coffee
            rect(x + 2, y + 6, 6, 5, Scene.white)
            rect(x + 2, y + 6, 6, 1, 0x6B3F22)
            rect(x + 7, y + 7, 1, 4, 0xD9D5CA)
            rect(x + 8, y + 7, 1, 2, Scene.white)
            rect(x + 1, y + 11, 8, 1, 0xB84A30)
            for i in [3, 6] { rect(x + i, y + 3, 1, 2, 0xF6C8B4); dot(x + i + 1, y + 2, 0xF6C8B4) }
        }
    }

    // MARK: Furniture

    mutating func table(_ x: Int, _ y: Int, _ w: Int, _ h: Int) {
        let top = wall + y
        shadow(x + 1, top + h + 5, w, 5)
        for leg in [x + 2, x + w - 6] {
            block(leg, top + h, 4, 8, 0x5E3620)
            rect(leg, top + h, 1, 8, 0x7A4A2C)
        }
        block(x, top, w, h + 4, 0x8F5832)
        rect(x, top, w, 1, 0xB47646)
        for j in stride(from: 3, to: h, by: 4) {
            rect(x, top + j, w, 1, 0x7A4828)
            for k in stride(from: x + 3 + j * 7 % 11, to: x + w - 13, by: 23) { rect(k, top + j - 2, 6, 1, 0x9E6439); rect(k + 9, top + j - 1, 3, 1, 0x834D2B) }
        }
        rect(x, top + h, w, 4, 0x6A3E22)
        rect(x, top + h, w, 1, Scene.line)
        rect(x, top + h + 1, w, 1, 0x84502E)
    }

    /// What lies on the desk of somebody who works alone.
    mutating func deskThings() {
        let w = wall
        for x in [44, 60] { rect(x, w + 10, 6, 1, 0x4A2A16); rect(x + 2, w + 10, 2, 1, 0xE0B65C) }
        rect(47, w + 1, 7, 4, 0xF2EFE4)
        rect(48, w + 2, 5, 1, 0xB9BFCA)
        rect(48, w + 4, 3, 1, 0xB9BFCA)
        block(60, w - 3, 2, 3, 0x3B82C4)
        for (x, c) in [(60, 0xE3C23F), (61, 0xD6455D)] as [(Int, UInt32)] { rect(x, w - 6, 1, 2, c) }
    }

    /// At the end of the big table, where nobody sits.
    mutating func tableThings() {
        let w = wall
        block(146, w + 27, 8, 6, 0xF2EFE4)
        for y in [28, 30, 32] { rect(147, w + y, y == 32 ? 3 : 6, 1, 0xA9B0BD) }
        rect(156, w + 30, 5, 1, 0xE3C23F)
        dot(161, w + 30, Scene.line)
        block(158, w + 24, 3, 3, 0xE8E4DA)
        for (x, y, c) in [(157, 21, 0xE5484D), (160, 20, 0xFFD23F), (162, 22, 0xE88AB8)] as [(Int, Int, UInt32)] { rect(x, w + y, 2, 2, c); dot(x, w + y + 2, 0x3F8A4C) }
    }

    mutating func armchair(_ decor: Decor, _ look: Int?, _ drink: Drink?, _ frame: Int) {
        let w = wall
        shadow(74, w + 15, 19, 4)
        if decor.theme.hasCanvasChair {
            // A director's chair.
            for (x, dx) in [(76, 1), (89, -1)] { for i in 0..<8 { rect(x + dx * i * 12 / 8, w + 10 + i, 2, 1, 0xB98A52) } }
            for x in [75, 90] { block(x, w - 3, 1, 14, 0xB98A52) }
            block(76, w - 2, 14, 6, 0x23232B)
            rect(79, w, 8, 1, 0xF2EFE4)
            rect(80, w + 2, 6, 1, 0xF2EFE4)
            if let look { person(Art.front, Art.torso, look, shirt: look / 60, 77, w - 5) }
            block(76, w + 9, 14, 2, 0x23232B)
            for x in [74, 89] { block(x, w + 4, 3, 1, 0xD3A468) }
        } else {
            let cloth: UInt32 = 0x4F8092
            block(76, w - 1, 14, 9, cloth)
            rect(77, w - 1, 12, 1, Scene.lighter(cloth, 0.25))
            for x in [80, 85] { dot(x, w + 3, Scene.shade(cloth, 0.6)) }
            if let look { person(Art.front, Art.torso, look, shirt: look / 60, 77, w - 5) }
            block(77, w + 9, 12, 6, Scene.lighter(cloth, 0.1))
            rect(77, w + 9, 12, 1, Scene.lighter(cloth, 0.35))
            rect(77, w + 13, 12, 2, Scene.shade(cloth, 0.8))
            for x in [75, 89] {
                block(x, w + 5, 2, 11, Scene.shade(cloth, 0.82))
                rect(x, w + 5, 2, 1, Scene.lighter(cloth, 0.2))
            }
        }
        if let look {
            let trousers = Scene.colors(look, shirt: 0)["P"]!
            for x in [79, 84] { block(x, w + 11, 3, 6, trousers); rect(x + 2, w + 11, 1, 5, Scene.shade(trousers, 0.74)); rect(x, w + 16, 3, 2, 0x2A2430) }
            if let drink { cup(drink, 88, w + 5, frame / 2) }
        }
    }

    mutating func drinks() {
        let w = wall
        shadow(141, w + 5, 25, 2)
        shadow(167, w + 5, 11, 2)
        block(142, w - 4, 22, 8, 0xA8683A)
        rect(142, w - 4, 22, 1, 0xF6F3EA)
        rect(142, w - 3, 22, 1, 0xCFCABD)
        for x in [143, 153] {
            rect(x, w - 1, 9, 4, 0xB87545)
            rect(x, w + 3, 9, 1, 0x7C4A28)
            rect(x + 3, w, 3, 1, 0x5E3620)
        }
        // Coffee
        block(143, w - 15, 8, 10, 0xB8324A)
        rect(143, w - 15, 8, 1, 0xDB6A7C)
        rect(150, w - 14, 1, 9, 0x8E2438)
        rect(144, w - 11, 6, 5, 0x2A2430)
        rect(146, w - 11, 2, 1, 0xC7CCD6)
        rect(145, w - 8, 3, 2, Scene.white)
        rect(144, w - 13, 3, 1, 0x2A2430)
        dot(149, w - 13, 0x5BD68A)
        // Tea
        block(156, w - 10, 5, 5, 0x3FA071)
        rect(157, w - 10, 1, 4, 0x74C79D)
        rect(160, w - 9, 1, 4, 0x2D7A55)
        rect(157, w - 12, 3, 1, Scene.line)
        block(154, w - 9, 1, 2, 0x3FA071)
        rect(158, w - 8, 2, 2, 0xE9F3D2)
        // Water
        block(168, w - 10, 8, 14, 0xF2EFE4)
        rect(174, w - 10, 2, 14, 0xCFCBBE)
        block(169, w - 18, 6, 7, 0x7CC4EE)
        rect(169, w - 18, 6, 2, 0xBFE6FA)
        rect(170, w - 17, 1, 5, 0xE4F6FF)
        dot(173, w - 14, 0xE4F6FF)
        rect(174, w - 16, 1, 5, 0x5AA5D2)
        rect(170, w - 7, 1, 2, 0x3B82C4)
        rect(173, w - 7, 1, 2, 0xD6455D)
        rect(169, w - 4, 6, 1, 0x9AA1AE)
        rect(170, w - 1, 4, 3, 0xDEDACD)
    }

    mutating func cup(_ drink: Drink, _ x: Int, _ y: Int, _ tick: Int) {
        block(x, y, 3, 3, drink == .water ? 0x9ED8F5 : Scene.white)
        rect(x, y, 3, 1, [0x6B3F22, 0x8DB84A, 0xD6F1FF][drink.rawValue])
        rect(x + 2, y + 1, 1, 2, drink == .water ? 0x74B8DC : 0xCFCBBE)
        guard drink != .water else { return }
        dot(x + (tick % 4 < 2 ? 1 : 0), y - 3, Scene.white)
        dot(x + (tick % 4 < 2 ? 1 : 2), y - 5, Scene.white)
    }

    /// Everything the session is busy with, where everybody can see it.
    mutating func board(_ state: State, _ lines: [ScreenLine], _ theme: Theme) {
        let h = wall - Scene.strip - 7, w = Scene.width - 8
        block(4, 4, w, h, theme == .film ? 0x1D1D22 : 0xC7CCD6)
        if theme == .film {
            // Like a strip of film.
            for x in stride(from: 6, to: w + 2, by: 4) { rect(x, 4, 2, 1, 0xF2EFE4); rect(x, 4 + h - 1, 2, 1, 0xF2EFE4) }
        } else {
            rect(4, 4, w, 1, 0xEEF1F5)
            rect(4, 4, 1, h, 0xE0E4EA)
            rect(4, 3 + h, w, 1, 0x8F96A3)
            rect(3 + w, 5, 1, h - 1, 0xA3AAB6)
        }
        let glass: UInt32
        switch state {
        case .failed: glass = 0x4A1015
        case .done: glass = 0x14382A
        case .cutoff, .stopped: glass = 0x0E0F13
        default: glass = 0x14202E
        }
        rect(6, 5, w - 4, h - 3, glass)
        rect(6, 5, w - 4, 1, Scene.shade(glass, 0.6))
        // A little reflection, where there is no text.
        for i in 0..<5 { rect(Scene.width - 12 + i, 11 - i * 1, 2, 1, Scene.lighter(glass, 0.12)) }
        dot(w + 2, 4 + h - 2, state == .cutoff ? 0xD1242F : 0x5BD68A)
        var y = Scene.screenTop
        for line in lines {
            if let seat = line.seat {
                let shirt = Scene.shirts[seat % Scene.shirts.count]
                rect(Scene.screenLeft, y + 1, 3, 4, shirt)
                rect(Scene.screenLeft, y + 1, 3, 1, Scene.lighter(shirt, 0.3))
            }
            y += line.rows * Scene.row
        }
    }

    mutating func laptop(_ seat: Int, on: Bool, typing: Bool, _ frame: Int) {
        let x = Floor.seat(seat).x
        if seat % 2 == 0 {
            block(x + 2, wall + 23, 8, 5, 0xB9BFCA)
            rect(x + 2, wall + 23, 8, 1, 0xE0E4EA)
            rect(x + 9, wall + 24, 1, 4, 0x98A0AE)
            rect(x + 5, wall + 25, 2, 1, Scene.white)
        } else {
            block(x + 1, wall + 28, 9, 6, 0x2A2F3A)
            guard on else { return }
            rect(x + 2, wall + 29, 7, 4, 0x16324A)
            for row in 0..<3 {
                let moves = typing ? frame / 4 : 0
                rect(x + 2 + row % 2, wall + 29 + row, 2 + (moves + row * 3 + seat) % 5, 1, [0x8CE0B8, 0xFFD23F, 0x7CB8F0][row])
            }
        }
    }

    mutating func lamp(_ x: Int, _ y: Int) {
        block(x + 1, y + 10, 5, 1, 0x3A4052)
        rect(x + 3, y + 4, 1, 6, 0x5A6278)
        block(x, y, 7, 3, 0xE98A3A)
        rect(x + 1, y, 4, 1, 0xFFC07A)
        rect(x + 6, y, 1, 3, 0xB9641F)
        rect(x + 1, y + 4, 5, 1, 0xFFF1B0)
    }

    mutating func draw(_ item: Item, _ decor: Decor, team: Bool, tick: Int) {
        let w = wall, top = w - 22, x: Int, y: Int
        switch item {
        case .lamp: break // stands on the table, which comes later
        case .clock:
            sprite(Art.clock, 96, top, ["w": Scene.white, "k": Scene.line, "g": 0xC9CDD3, "r": 0xD6455D])
        case .picture:
            shadow(75, top + 3, 18, 12)
            block(74, top + 1, 17, 12, 0xA8683A)
            rect(74, top + 1, 17, 1, 0xCB8C58)
            rect(74, top + 12, 17, 1, 0x7C4A28)
            rect(76, top + 3, 13, 8, 0xA9D8E8)
            rect(76, top + 3, 13, 2, 0xC8E8F2)
            rect(78, top + 4, 3, 3, 0xFFD95A)
            for (i, h) in [2, 3, 4, 3, 2, 3, 4, 5, 4, 3, 2, 2, 3].enumerated() {
                rect(76 + i, top + 11 - h, 1, h, 0x4E9A4B)
                rect(76 + i, top + 11 - h, 1, 1, 0x7CC070)
            }
            rect(76, top + 10, 13, 1, 0x3A7A3C)
        case .plant:
            (x, y) = team ? (23, w - 11) : (3, w + 10)
            shadow(x + 2, y + 15, 9, 2)
            block(x + 3, y + 11, 5, 5, 0xE8E4DA)
            rect(x + 2, y + 11, 7, 1, 0xF6F3EA)
            rect(x + 7, y + 12, 1, 4, 0xBDB8AA)
            sprite(Art.leaves, x, y, ["g": 0x4FA85A, "d": 0x2F7A45, "l": 0x86D07C])
        case .cactus:
            block(8, top + 12, 4, 2, 0xC8643C)
            rect(8, top + 12, 4, 1, 0xE08A5E)
            sprite(["..g.", "g.l.", "gglg", "..lg", "..g."], 8, top + 6, ["g": 0x3F9A52, "l": 0x74C879])
        case .books:
            shadow(93, w + 7, 17, 2)
            block(93, w - 11, 15, 18, 0xB07F4C)
            rect(93, w - 11, 15, 1, 0xD6A670)
            rect(107, w - 10, 1, 17, 0x8A5F34)
            for shelf in 0..<2 {
                rect(94, w - 8 + shelf * 7, 13, 6, 0x4F3220)
                for book in 0..<6 where (book + shelf) % 5 != 3 {
                    let short = (book + shelf) % 2, cover: UInt32 = [0x3B5BA5, 0xF2EFE4, 0xB8324A, 0x3FA071, 0xE3C23F][(book * 2 + shelf) % 5]
                    rect(95 + book * 2, w - 7 + shelf * 7 + short, 2, 5 - short, cover)
                    rect(96 + book * 2, w - 7 + shelf * 7 + short, 1, 5 - short, Scene.shade(cover, 0.8))
                    dot(95 + book * 2, w - 5 + shelf * 7, Scene.lighter(cover, 0.5))
                }
            }
        case .rug:
            let (left, top, width, depth) = team ? (24, w + 40, 148, 19) : (50, w + 9, 112, 17)
            for j in stride(from: top, to: top + depth, by: 2) { dot(left - 1, j, 0xF0DDB0); dot(left + width, j, 0xF0DDB0) }
            rect(left, top, width, depth, Scene.shade(decor.rug, 0.78))
            rect(left + 2, top + 2, width - 4, depth - 4, 0xE0B65C)
            rect(left + 3, top + 3, width - 6, depth - 6, decor.rug)
            for x in stride(from: left + 9, to: left + width - 9, by: 12) {
                let y = top + depth / 2
                rect(x - 1, y, 5, 1, Scene.lighter(decor.rug, 0.35))
                rect(x, y - 1, 3, 3, Scene.lighter(decor.rug, 0.2))
                dot(x + 1, y, 0xF0DDB0)
                dot(x + 7, y - 2, Scene.shade(decor.rug, 0.8))
                dot(x + 7, y + 2, Scene.shade(decor.rug, 0.8))
            }
        case .cat:
            (x, y) = team ? (8, w + 46) : (96, w + 19)
            shadow(x, y + 5, 14, 2)
            sprite(tick % 16 < 8 ? Art.cat : Art.catBreathing, x, y, ["o": 0xE59A48, "d": 0xB9702B, "k": Scene.line, "w": 0xF8DDB8])
        case .ivy:
            rect(25, top + 5, 12, 1, 0x9A6238)
            block(29, top + 2, 4, 2, 0xE8E4DA)
            sprite([".gl.gdl.", "gdg..gg.", "l......d", "g......l", "d......g", ".......d"], 27, top, ["g": 0x4FA85A, "d": 0x2F7A45, "l": 0x86D07C], outlined: false)
        case .beanbag:
            (x, y) = team ? (2, w + 5) : (151, w + 11)
            shadow(x, y + 7, 14, 2)
            sprite(Art.beanbag, x, y, ["c": 0x9A78D8, "d": 0x7A5BB5, "l": 0xB79BEA])
        case .skateboard:
            block(1, w - 9, 3, 13, 0xF0703C)
            rect(1, w - 9, 1, 13, 0xFFA066)
            rect(2, w - 6, 1, 7, 0xFFD23F)
            for wheel in [w - 7, w + 1] { rect(4, wheel, 1, 2, Scene.white) }
        case .dog:
            (x, y) = team ? (3, w + 54) : (20, w + 20)
            shadow(x, y + 4, 14, 2)
            sprite(tick % 24 < 20 ? Art.dog : Art.dogWagging, x, y, ["w": 0xF1DFC0, "b": 0x8A5A34, "k": Scene.line, "s": 0xD3BC96])
        case .lights:
            rect(0, 1, Scene.width, 1, 0x4A4A52)
            for i in 0..<18 {
                let on = (i + tick / 4) % 3 != 0, color: UInt32 = [0xFF5D5D, 0xFFE066, 0x6BE07E, 0x66B8FF][i % 4]
                rect(4 + i * 10, 2, 2, 2, Scene.shade(color, on ? 1 : 0.6))
                if on { dot(4 + i * 10, 2, Scene.lighter(color, 0.6)) }
            }
        }
    }

    // MARK: The corner of the project

    private mutating func disc(_ x: Int, _ y: Int, _ size: Int, _ c: UInt32) {
        for grown in [1, 0] {
            let r = Double(size) / 2 + Double(grown), middle = Double(size) / 2 - 0.5
            for j in -1...size { for i in -1...size where pow(Double(i) - middle, 2) + pow(Double(j) - middle, 2) <= r * r { dot(x + i, y + j, grown == 1 ? Scene.line : c) } }
        }
    }

    private mutating func stand(_ x: Int, from top: Int, to bottom: Int) {
        rect(x, top, 1, bottom - top - 4, 0x9AA1AE)
        for i in 0..<5 { dot(x - i / 2 - i % 2, bottom - 5 + i, Scene.line); dot(x, bottom - 5 + i, Scene.line); dot(x + i / 2 + i % 2, bottom - 5 + i, Scene.line) }
    }

    /// Thirty pixels between the books and the coffee, from the board down to the floor.
    mutating func corner(_ theme: Theme, _ tick: Int) {
        let w = wall, top = w - 22
        shadow(110, w + 9, 28, 3)
        switch theme {
        case .film:
            // A painted sunset on a roll, a lamp on it, and the camera in front.
            block(110, top, 19, 1, 0xB9BFCA)
            block(112, top + 2, 15, 25, 0xF08A5C)
            for (i, c) in ([0x5B4A8C, 0x8E5A9A, 0xD0688A, 0xF08A5C, 0xF9B46A] as [UInt32]).enumerated() { rect(112, top + 2 + i * 3, 15, 3, c) }
            rect(117, top + 11, 6, 4, 0xFFE08A)
            rect(112, top + 15, 15, 8, 0x2F4F6B)
            for (x, y) in [(117, 16), (119, 18), (116, 20)] { rect(x, top + y, 5, 1, 0xF9B46A) }
            rect(112, top + 23, 15, 4, 0x243E55)
            stand(134, from: top + 8, to: w + 11)
            block(130, top + 2, 7, 6, 0x2A2F3A)
            rect(131, top + 3, 5, 1, 0x5A6278)
            rect(129, top + 1, 1, 8, tick % 40 < 38 ? 0xFFF1B0 : 0xE0B65C)
            for (x, y) in [(127, 2), (125, 5), (127, 7), (124, 9)] { dot(x, top + y, 0xFFF1B0) }
            stand(123, from: w + 5, to: w + 18)
            disc(117, w - 9, 5, 0x3A4052)
            disc(124, w - 9, 5, 0x3A4052)
            for x in [119, 126] { dot(x, w - 7, 0xC7CCD6); dot(x + (tick % 4 < 2 ? 1 : -1), w - 7 + (tick % 4 < 2 ? 1 : -1), 0x8F96A3) }
            block(118, w - 3, 11, 7, 0x23252E)
            rect(118, w - 3, 11, 1, 0x5A6278)
            rect(121, w - 1, 5, 3, 0x3A4052)
            dot(127, w - 1, tick % 8 < 5 ? 0xFF4D4D : 0x6B1E1E)
            block(114, w - 2, 3, 4, 0x3A4052)
            rect(113, w - 1, 1, 2, 0x8CC7F0)
            block(109, w + 11, 8, 6, 0x23232B)
            for x in stride(from: 109, to: 117, by: 3) { rect(x, w + 11, 2, 1, Scene.white); rect(x + 1, w + 12, 1, 1, Scene.white) }
            rect(110, w + 14, 5, 1, 0x9AA1AE)
            rect(110, w + 16, 3, 1, 0x9AA1AE)
        case .photo:
            block(110, top, 19, 1, 0xB9BFCA)
            block(112, top + 2, 15, 26, 0xF3C9C4)
            rect(112, top + 2, 3, 26, 0xF9DEDA)
            rect(112, top + 23, 15, 5, 0xE5B3AD)
            block(116, w - 4, 7, 2, 0xB98A52)
            for x in [116, 122] { rect(x, w - 1, 1, 6, 0x7C4A28) }
            block(118, w - 9, 3, 4, 0x66B8FF)
            for (x, y, c) in [(116, 13, 0xE5484D), (119, 15, 0xFFD23F), (121, 12, 0xF2EFE4)] as [(Int, Int, UInt32)] { rect(x, w - y, 2, 2, c); dot(x + 1, w - y + 2, 0x3F8A4C) }
            stand(134, from: top + 9, to: w + 11)
            sprite(["..www", ".wwww", "wwwwv", "wwwvv", ".wvvv", "..vvv"], 130, top + 2, ["w": 0xFDFBF3, "v": 0xD9D5CA])
            stand(130, from: w + 8, to: w + 19)
            block(126, w + 1, 9, 6, 0x23252E)
            rect(126, w + 1, 9, 1, 0x5A6278)
            block(128, w - 1, 4, 1, 0x3A4052)
            disc(123, w + 2, 4, 0x3A4052)
            dot(124, w + 3, 0x8CC7F0)
        case .stage:
            block(109, top, 29, 26, 0x1B1624)
            // A light on whoever dares.
            for y in 0..<20 { rect(123 - y / 4, top + 2 + y, 2 + y / 2, 1, y % 2 == 0 ? 0x4A4257 : 0x5B5268) }
            for side in [0, 1] {
                for i in 0..<9 {
                    let x = side == 0 ? 109 + i : 137 - i, fold = [1, 0.78, 0.62][i % 3]
                    rect(x, top, 1, 24 - (i > 6 ? 5 : 0), Scene.shade(0xC62F3B, fold))
                }
            }
            for x in 109..<138 { rect(x, top, 1, 4 + (x % 6 < 3 ? 1 : 0), Scene.shade(0xB02833, x % 3 == 0 ? 0.75 : 1)); dot(x, top + 5 + (x % 6 < 3 ? 1 : 0), 0xF0C45A) }
            rect(123, w - 9, 1, 11, 0xC7CCD6)
            rect(122, w - 11, 3, 3, 0x9AA1AE)
            rect(121, w + 1, 5, 1, 0x9AA1AE)
            block(107, w + 4, 33, 5, 0x9E6439)
            rect(107, w + 4, 33, 1, 0xC98C58)
            for x in stride(from: 112, to: 140, by: 7) { rect(x, w + 5, 1, 4, 0x7A4828) }
            for (i, x) in stride(from: 109, to: 139, by: 5).enumerated() { dot(x, w + 8, (tick / 3 + i) % 3 == 0 ? 0xFFF6CF : 0xF0B03A) }
        case .music:
            for (x, label) in [(111, 0xE5484D), (123, 0xE3C23F)] as [(Int, UInt32)] {
                disc(x, top, 9, 0x23232B)
                rect(x + 1, top + 4, 7, 1, 0x3A3A46)
                rect(x + 3, top + 3, 3, 3, label)
                dot(x + 4, top + 4, Scene.white)
            }
            block(110, w - 7, 15, 16, 0x2A2430)
            rect(110, w - 7, 15, 3, 0x8F96A3)
            for (i, x) in [112, 115, 118, 121].enumerated() { dot(x, w - 6, i == 3 ? 0xFF4D4D : 0x23232B) }
            rect(111, w - 3, 13, 11, 0x4A4453)
            for y in stride(from: w - 2, to: w + 8, by: 2) { for x in stride(from: 112, to: 124, by: 2) { dot(x, y, 0x35303D) } }
            disc(114, w - 1, 7, tick % 4 < 2 ? 0x57505F : 0x635B6C)
            sprite([".kk.", ".kk.", "..n.", "..n.", "..n.", "..n.", "..n.", "..n.", ".rnr", "rrnrr", "rrnrd", ".rnd.", "rrnrdd", "rrwrrd", "rrrrdd", ".rddd."], 130, w - 7,
                   ["k": 0x5E3620, "n": 0xD3A468, "r": 0xD8383F, "d": 0x9E242C, "w": Scene.white])
        case .food:
            rect(109, top + 1, 29, 1, 0x9AA1AE)
            for (i, x) in [111, 119, 127].enumerated() {
                rect(x + 2, top + 2, 1, 4, 0x3A4052)
                disc(x, top + 6, 5, [0xC8643C, 0x5A6278, 0xC8643C][i])
                dot(x + 1, top + 7, 0xF2EFE4)
            }
            block(134, top + 3, 3, 7, 0xF2EFE4)
            block(110, w - 6, 15, 16, 0xC7CCD6)
            rect(110, w - 6, 15, 2, 0x3A4052)
            for x in [112, 115, 118, 121] { dot(x, w - 3, 0xD6455D) }
            block(112, w + 1, 11, 6, 0x3A2420)
            rect(113, w + 3, 9, 3, tick % 6 < 3 ? 0xF08A3C : 0xE0702C)
            rect(112, w - 1, 11, 1, 0xEEF1F5)
            block(112, w - 10, 7, 3, 0xD6455D)
            rect(112, w - 10, 7, 1, 0xF2EFE4)
            rect(120, w - 9, 3, 1, 0x3A4052)
            for i in 0..<2 { dot(114 + i * 3 + (tick % 6 < 3 ? 0 : 1), w - 13 - i, Scene.white) }
            block(127, w - 4, 11, 14, 0xA8683A)
            rect(127, w - 4, 11, 2, 0xF2EFE4)
            rect(128, w, 9, 1, 0x7C4A28)
            rect(131, w + 2, 3, 1, 0xE0B65C)
            rect(128, w - 6, 5, 2, 0xD9B27C)
            for (x, c) in [(128, 0xE5484D), (130, 0x5BB55A), (132, 0xFFD23F)] as [(Int, UInt32)] { rect(x, w - 7, 2, 2, c) }
            sprite([".www.", "wwwww", ".wvw."], 133, w - 8, ["w": Scene.white, "v": 0xD9D5CA])
        case .shop:
            block(110, top, 27, 21, 0xB98A52)
            for shelf in 0..<3 {
                rect(111, top + 1 + shelf * 7, 25, 6, 0x5E3F26)
                for (i, width) in [3, 4, 3, 5, 3, 4].enumerated() {
                    let x = 112 + [0, 4, 9, 13, 18, 22][i], h = 3 + (i + shelf) % 3, box: UInt32 = [0xE5484D, 0x3B82C4, 0xFFD23F, 0x5BB55A, 0xF2EFE4, 0xE88AB8][(i + shelf * 2) % 6]
                    rect(x, top + 7 + shelf * 7 - h, min(width, 136 - x), h, box)
                    rect(x, top + 7 + shelf * 7 - h, min(width, 136 - x), 1, Scene.lighter(box, 0.4))
                }
            }
            block(112, w + 1, 23, 10, 0x2F8F83)
            rect(112, w + 1, 23, 2, 0xF2EFE4)
            for x in stride(from: 114, to: 135, by: 5) { rect(x, w + 4, 1, 7, 0x257268) }
            block(120, w - 6, 10, 6, 0xC7CCD6)
            rect(121, w - 5, 5, 2, 0x16324A)
            rect(122, w - 4, 3, 1, tick % 12 < 8 ? 0x8CE0B8 : 0x3FA071)
            for x in [121, 123, 125] { dot(x, w - 2, 0x5A6278) }
            rect(127, w - 5, 2, 4, 0x9AA1AE)
            block(114, w - 3, 3, 3, 0xC9974F)
        case .travel:
            block(110, top, 28, 15, 0xA8683A)
            rect(111, top + 1, 26, 13, 0x9FD6F2)
            for (x, y, n) in [(112, 3, 6), (113, 5, 4), (115, 7, 2), (116, 8, 3), (116, 10, 2), (121, 3, 4), (121, 6, 4), (122, 8, 3), (123, 10, 1), (125, 2, 10), (126, 4, 9), (128, 6, 4), (133, 9, 3)] {
                rect(x, top + y, n, 2, 0x6DB56B)
                rect(x, top + y, n, 1, 0x93D08C)
            }
            for (x, y) in [(115, 6), (117, 5), (119, 4), (121, 4), (123, 5), (126, 6), (129, 7), (132, 9)] { dot(x, top + y, 0xD6263B) }
            disc(112, w - 7, 9, 0x5AA5D2)
            for (x, y, n) in [(113, 5, 3), (114, 3, 4), (117, 1, 3), (118, 5, 2)] { rect(x + (tick / 6 % 2), w - y, n, 2, 0x6DB56B) }
            dot(114, w - 6, 0xE4F6FF)
            rect(116, w + 3, 1, 4, 0xE0B65C)
            block(113, w + 7, 7, 2, 0x7C4A28)
            block(124, w + 1, 13, 9, 0xB0703C)
            rect(124, w + 1, 13, 1, 0xD8985E)
            for x in [127, 133] { rect(x, w + 1, 1, 9, 0x6B3F22) }
            rect(129, w + 4, 3, 2, 0xFFD23F)
            block(126, w - 5, 10, 5, 0x2F8F83)
            rect(126, w - 5, 10, 1, 0x62BDB0)
            rect(129, w - 3, 2, 2, 0xE5484D)
            block(129, w - 7, 4, 0, 0x23232B)
        case .game:
            block(110, top + 1, 15, 31, 0x5B3FA8)
            rect(110, top + 1, 2, 31, 0x7E62CC)
            rect(123, top + 1, 2, 31, 0x43308A)
            rect(112, top + 2, 11, 4, tick % 10 < 8 ? 0xFFD23F : 0xE0A52E)
            rect(114, top + 3, 7, 2, 0xE5484D)
            block(112, top + 8, 11, 10, 0x0E1220)
            let march = tick / 4 % 4
            for i in 0..<2 { sprite(["g.g", "ggg", "g.g"], 113 + i * 4 + march % 3, top + 9, ["g": 0x6BE07E], outlined: false) }
            rect(113 + (tick / 2) % 8, top + 16, 2, 1, 0x66B8FF)
            dot(117, top + 14 - tick % 3, Scene.white)
            block(111, top + 20, 13, 3, 0x2A2430)
            rect(113, top + 18, 1, 3, 0xE5484D)
            for (x, c) in [(117, 0xFF5D5D), (119, 0xFFE066), (121, 0x66B8FF)] as [(Int, UInt32)] { dot(x, top + 21, c) }
            rect(114, top + 26, 7, 4, 0x2A2430)
            for x in [115, 118] { rect(x, top + 27, 1, 2, 0xFFD23F) }
            sprite(["..p...p..", "...ppp...", ".ppppppp.", "pp.ppp.pp", "ppppppppp", "p.ppppp.p", "p.p...p.p", "...p.p..."], 128, top + 1, ["p": tick % 16 < 13 ? 0xFF6FD8 : 0xB84A9A], outlined: false)
            block(129, w + 1, 8, 3, 0xD6455D)
            rect(129, w + 1, 8, 1, 0xF08A9A)
            rect(132, w + 5, 2, 4, 0x9AA1AE)
            rect(130, w + 8, 6, 1, 0x5A6278)
        case .robot:
            block(110, top + 1, 11, 31, 0x23252E)
            for row in 0..<7 {
                rect(111, top + 3 + row * 4, 9, 3, 0x3A4052)
                rect(111, top + 3 + row * 4, 9, 1, 0x5A6278)
                for led in 0..<3 { dot(112 + led * 2, top + 4 + row * 4, (tick / 2 + row * 3 + led * 5) % 7 < 3 ? 0x5BD68A : 0x1F4F38) }
                dot(118, top + 4 + row * 4, (tick + row) % 9 == 0 ? 0xFFD23F : 0x66B8FF)
            }
            let up = tick % 16 < 8
            rect(130, w - 16, 1, 3, 0x9AA1AE)
            rect(129, w - 17, 3, 2, up ? 0xFF5D5D : 0x9E3A3A)
            block(125, w - 12, 11, 8, 0xE0E4EA)
            rect(125, w - 12, 11, 1, Scene.white)
            rect(135, w - 11, 1, 7, 0xA9B0BD)
            rect(126, w - 10, 9, 4, 0x14202E)
            for x in [128, 132] { rect(x, w - (tick % 30 == 0 ? 8 : 9), 1, tick % 30 == 0 ? 1 : 2, 0x6FE3FF) }
            block(126, w - 2, 9, 8, 0xC7CCD6)
            rect(126, w - 2, 9, 1, 0xEEF1F5)
            rect(129, w + 1, 3, 2, 0x66B8FF)
            block(123, w - 1, 1, 5, 0x9AA1AE)
            block(137, up ? w - 6 : w - 4, 1, 5, 0x9AA1AE)
            for x in [126, 131] { block(x, w + 7, 4, 2, 0x3A4052) }
        case .design:
            block(110, top, 28, 15, 0xB98A52)
            rect(111, top + 1, 26, 13, 0xD9B27C)
            rect(113, top + 2, 9, 11, 0xF2EFE4)
            rect(113, top + 2, 9, 2, 0x3B5BA5)
            rect(114, top + 5, 7, 3, 0x9FD6F2)
            for y in [9, 11] { rect(114, top + y, y == 9 ? 7 : 4, 1, 0xA9B0BD) }
            for (i, c) in ([0xE5484D, 0xF08A3C, 0xFFD23F, 0x5BB55A, 0x3B82C4, 0x8A5BA8] as [UInt32]).enumerated() { rect(124 + i % 3 * 4, top + 2 + i / 3 * 4, 3, 3, c) }
            rect(125, top + 10, 4, 3, 0xFFF1A8)
            rect(131, top + 10, 4, 3, 0xF7B7D3)
            block(110, w - 5, 17, 11, 0xE0E4EA)
            rect(111, w - 4, 15, 8, 0xF8F6F0)
            rect(111, w - 4, 15, 2, 0x2F8F83)
            rect(112, w - 1, 6, 4, 0xF9B46A)
            for y in [-1, 1, 3] { rect(119, w + y, y == 3 ? 3 : 6, 1, 0xA9B0BD) }
            sprite(["k..", "kk.", "kkk", ".k."], 121 + tick / 8 % 3, w, ["k": Scene.line], outlined: false)
            block(116, w + 7, 5, 1, 0xB9BFCA)
            block(114, w + 9, 9, 1, 0xB9BFCA)
            block(130, w + 1, 7, 9, 0x5A6278)
            rect(130, w + 1, 1, 9, 0x8089A0)
            for (x, h, c) in [(130, 6, 0xF2EFE4), (132, 9, 0x9FD6F2), (135, 5, 0xF7B7D3)] as [(Int, Int, UInt32)] { block(x, w - h, 1, h, c) }
        case .money:
            block(110, top, 28, 17, 0xC7CCD6)
            rect(111, top + 1, 26, 15, 0xFBFAF5)
            rect(113, top + 2, 1, 12, 0x5A6278)
            rect(113, top + 13, 22, 1, 0x5A6278)
            for (i, h) in [3, 5, 4, 7, 9].enumerated() { rect(115 + i * 4, top + 13 - h, 3, h, [0x7CB8F0, 0x66B8FF, 0x7CB8F0, 0x3B82C4, 0x2F6DB5][i]) }
            for (x, y) in [(115, 9), (117, 8), (119, 7), (121, 7), (123, 8), (125, 6), (127, 5), (129, 4), (131, 3), (133, 2)] { rect(x, top + y, 2, 1, 0x3FA071) }
            block(110, w - 3, 13, 12, 0x5A6278)
            rect(110, w - 3, 13, 1, 0x8F98AE)
            rect(112, w - 1, 9, 8, 0x475066)
            disc(114, w + 1, 4, 0xC7CCD6)
            dot(115 + tick / 8 % 2, w + 2, Scene.line)
            rect(120, w + 1, 1, 3, 0xE0B65C)
            block(127, w - 4, 10, 14, 0x9AA1AE)
            for y in [-3, 2, 6] { rect(128, w + y, 8, 3, 0xB9BFCA); rect(130, w + y + 1, 4, 1, 0x5A6278) }
            for i in 0..<3 { rect(129, w - 6 - i, 5, 1, i % 2 == 0 ? 0xE3C23F : 0xB8942A) }
        case .garden:
            for y in [top + 8, w - 2] { rect(109, y, 20, 1, 0xB98A52); rect(109, y + 1, 20, 1, 0x7C4A28) }
            for x in [110, 127] { rect(x, top + 10, 1, 31 - 8, 0x7C4A28) }
            for (i, x) in [110, 116, 122].enumerated() {
                for (y, n) in [(top + 5, i), (w - 5, i + 1)] {
                    block(x, y, 4, 2, 0xC8643C)
                    rect(x, y, 4, 1, 0xE08A5E)
                    rect(x, y - 3, 4, 2, 0x4FA85A)
                    dot(x + 1, y - 3, 0x86D07C)
                    for k in 0..<2 { rect(x + k * 2 + n % 2, y - 5 + k, 2, 2, [0xE5484D, 0xFFD23F, 0xE88AB8, 0xF2EFE4][n % 4]) }
                }
            }
            block(111, w + 4, 8, 6, 0x3B82C4)
            rect(111, w + 4, 8, 1, 0x7CB8F0)
            for i in 0..<4 { rect(120 + i, w + 7 - i, 2, 1, 0x2F6DB5) }
            rect(112, w + 2, 6, 1, 0x2F6DB5)
            rect(133, w - 10, 1, 13, 0x3F8A4C)
            for (x, y) in [(130, -4), (134, -7), (131, -1)] { rect(x, w + y, 3, 2, 0x4FA85A) }
            disc(129, w - 18 + tick / 12 % 2, 9, 0xFFC83A)
            disc(131, w - 16 + tick / 12 % 2, 5, 0x6B3F22)
            block(130, w + 3, 7, 7, 0xC8643C)
            rect(129, w + 3, 9, 2, 0xE08A5E)
        case .plain:
            block(111, top, 25, 13, 0xA8683A)
            rect(112, top + 1, 23, 11, 0xD9B27C)
            for (x, y, c) in [(113, 2, 0xFFF1A8), (118, 3, 0xF7B7D3), (124, 2, 0xF2EFE4), (130, 3, 0xB8E2F7), (114, 8, 0xB8E2F7), (120, 8, 0xFFF1A8)] as [(Int, Int, UInt32)] {
                rect(x, top + y, 4, 4, c)
                dot(x + 1, top + y, 0xD6455D)
                rect(x + 1, top + y + 2, 2, 1, Scene.shade(c, 0.75))
            }
            block(110, w - 7, 11, 17, 0x8F98AE)
            for y in [-6, -1, 4] { rect(111, w + y, 9, 4, 0xA9B0BD); rect(111, w + y, 9, 1, 0xC7CCD6); rect(114, w + y + 2, 3, 1, 0x475066) }
            block(113, w - 11, 4, 3, 0xE8E4DA)
            sprite([".l.g.", "gglgd", ".gdg."], 112, w - 14, ["g": 0x4FA85A, "d": 0x2F7A45, "l": 0x86D07C])
            block(125, w + 3, 12, 7, 0xA8683A)
            rect(126, w + 5, 10, 1, 0x7C4A28)
            block(125, w - 5, 12, 7, 0xE0E4EA)
            rect(125, w - 5, 12, 1, Scene.white)
            rect(127, w - 1, 8, 1, 0x3A4052)
            rect(128, w, 6, 2 + tick / 6 % 2, Scene.white)
            dot(135, w - 3, tick % 10 < 5 ? 0x5BD68A : 0x2D7A55)
            rect(127, w - 8, 7, 2, 0xF2EFE4)
        }
    }
}
