import Foundation

/// Who everybody is, and what they say to each other. All of it is made up here; Claude has nothing to do with it.
enum Talk {
    /// At most four letters, or the tag does not fit between two chairs. And no N, which cannot be read this small.
    static let names = ["Zara", "Fred", "Mila", "Sam", "Otto", "Otis", "Lou", "Kai", "Zoe", "Remy", "Ada", "Bo", "Yara", "Leo", "Ella", "Max", "Ivy", "Amir",
                        "Eva", "Gus", "Liv", "Jude", "Rosa", "Tom", "Fay", "Eli", "Kate", "Abel"]

    /// The same person always has the same name, unless somebody in the room has it already.
    static func name(_ look: Int, not taken: [String] = []) -> String {
        let start = look / 13 % names.count
        return (names[start...] + names[..<start]).first { !taken.contains($0) } ?? names[start]
    }

    /// `@a` starts and `@b` answers.
    static let team = [
        ("Tea, @b?", "Yes please, @a!"), ("Is it done yet, @b?", "Define done"), ("@b, does yours work?", "On my machine it does"),
        ("Who took my mug?", "Not me, @a"), ("Can you check this, @b?", "Looks good to me"), ("I found the bug!", "Which one, @a?"),
        ("Lunch, @b?", "Two more minutes"), ("Did you save it, @b?", "Twice. I know you"), ("Your chair squeaks, @b", "I think that is you, @a"),
        ("High five, @b!", "After this line"), ("Tabs or spaces, @b?", "Don't start, @a"), ("Almost there, @b", "You said that an hour ago"),
    ]
    static let themed: [Theme: [(String, String)]] = [
        .film: [("Quiet on set, @b!", "You are the loud one, @a"), ("And… action!", "Wait, the lens cap"), ("One more take, @b?", "That was take twelve")],
        .stage: [("Break a leg, @b!", "Please don't, @a"), ("Where is the spotlight?", "You are standing in it")],
        .music: [("Louder, @b?", "It goes to eleven"), ("Is that in tune, @b?", "It is jazz, @a")],
        .food: [("Taste this, @b", "More salt, @a"), ("Something is burning, @b", "That is my code")],
        .photo: [("Say cheese, @b!", "Not my good side"), ("Who moved the light?", "The sun did, @a")],
        .travel: [("Window or aisle, @b?", "Is there a beach?"), ("Are we there yet, @b?", "Left at the next line")],
        .game: [("Rematch, @b?", "You want revenge, @a"), ("New high score!", "Cheater")],
        .shop: [("Is that on sale, @b?", "For you? No"), ("Who is at the till?", "I thought you were, @a")],
        .garden: [("Did you water it, @b?", "I thought you did"), ("It grew, @b!", "So did the list")],
        .money: [("Does it add up, @b?", "Give or take a zero"), ("What is the code, @b?", "Nice try, @a")],
        .robot: [("Is the robot listening?", "Beep. I mean, no"), ("Who trained you, @b?", "Coffee, mostly")],
        .design: [("Bigger logo, @b?", "Again?"), ("Is this blue, @b?", "It is called ocean, @a")],
    ]

    /// `@a` asks, `@b` says what day it is, and `@a` does not take it well. Sunday is day 1, as in Calendar.
    static func weekend(day: Int = Calendar.current.component(.weekday, from: Date()), seed: Int) -> [String] {
        let name = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][day - 1], isWeekend = day == 1 || day == 7
        let outbursts = isWeekend ? ["Then why am I here?!", "And I am at WORK?!"] : ["NOOO!", "ONLY \(name.uppercased())?!", "Who made this week?!", "I want a new calendar!"]
        return ["Is it weekend yet, @b?", isWeekend ? "It is \(name), @a" : "It is only \(name), @a", outbursts[seed % outbursts.count]]
    }

    /// A courier who is in the wrong building, and what the lead says to that. `@b` is the lead.
    static let courier = [
        ("Pizza for the dentist!", "Do I look like a dentist?"), ("Here is your piano!", "In that little box?"), ("Who ordered the snake?", "NOBODY! Out!"),
        ("Your 400 rubber ducks!", "We only need one"), ("Is this the swimming pool?", "Do you see any water?"), ("Happy birthday, Grandma!", "My name is @b"),
        ("Fresh fish for the zoo!", "So that is the smell"), ("A crown for the king!", "Finally! Oh, not me?"),
    ]
    static let oops = "Oops, wrong building!"
    /// The seat of whoever is only visiting.
    static let guest = -1

    /// From one office to another.
    static let hello = ["Hi @b, how is it going?", "@b! All good over there?", "Hey @b, still busy?", "@b, can you hear me?"]
    static func reply(_ state: State) -> [String]? {
        [.typing: ["Busy busy! You, @a?", "Good, almost got it"], .thinking: ["Shh, I am thinking", "One second, @a"], .waiting: ["Waiting for the boss", "The boss has to say yes"],
         .stuck: ["Don't ask, @a…", "HELP!"], .done: ["All done! Coffee, @a?", "Finished. Feet up!"]][state]
    }

    static func fill(_ line: String, _ a: String, _ b: String) -> String { line.replacingOccurrences(of: "@a", with: a).replacingOccurrences(of: "@b", with: b) }
}
