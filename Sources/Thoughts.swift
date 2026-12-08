import Foundation

/// What somebody is thinking: something small that fits what they are doing. All made up here, nothing is sent anywhere.
enum Thoughts {
    /// By what the window says they are doing.
    static let doing: [String: [String]] = [
        "Running a command": ["Please no red text...", "It worked on my desk", "Enter. And now we wait", "Come on, little progress bar", "I love it when it says 0 errors"],
        "Writing code": ["One more line, then coffee", "Tabs or spaces? Yes.", "This is going to look so clean", "Who needs a mouse anyway", "Future me will thank me"],
        "Reading files": ["Who wrote this? Oh. Me.", "Plot twist on line 40", "Interesting... very interesting", "I should read more books too", "Skipping to the good part"],
        "Searching files": ["It has to be here somewhere", "Warm... warmer... hot!", "Detective mode: on", "Have you seen a lost function?"],
        "Searching the web": ["Do not open the cat videos", "Page 2 of the results. Brave.", "Accept all cookies? Yum", "The internet says yes and no"],
        "Running agents": ["Teamwork! I do the pointing", "I have people for that", "Who is bringing the snacks?"],
        "Thinking": ["What if we turn it around?", "Almost... almost... got it!", "My best ideas come in the shower", "Let me sleep on it. Kidding", "Carry the one..."],
        "coffee": ["Coffee first, bugs later", "Is this decaf? Please say no", "Cup number four. Who counts?", "Double shot for double speed"],
        "tea": ["Three minutes. Not a second more", "Green tea, green tests", "Time for a proper cuppa", "Tea: coffee for calm people"],
        "water": ["Staying hydrated like a pro", "Glug glug glug", "My plant gets jealous", "Eight glasses a day, right?"],
        "walk": ["10,000 steps, here I come", "Nice weather for coding", "Stretching the legs a bit", "Nice view from over here"],
        "box": ["You will love what's in here", "Heavier than it looks!", "This room needs a little something"],
        "line": ["Almost my turn!", "I'm next, I'm next", "Nice queue we have here"],
        "stuck": ["Why does this not work?!", "It worked a minute ago", "Come on, say something", "Nothing. Nothing at all", "Did I break it?", "I need a coffee. Or three"],
        "coder": ["Anyone got a bug for me?", "My keyboard misses me", "I could rewrite it all. Again"],
        "designer": ["That wall could be bluer", "Pretty. But what if it is round?", "Drawing on a napkin again"],
        "tester": ["Nothing broke. Suspicious", "Helmet on, just in case", "What does this button do?"],
        "writer": ["Once upon a time...", "Comma here? Or, here?", "What rhymes with office?"],
        "rest": ["Done! Who's next?", "Five more minutes...", "I could get used to this", "Feet up, job done"],
    ]

    /// By a word in the task.
    static let about: [(words: String, thoughts: [String])] = [
        ("button|click|menu", ["So tempting to press it", "Big red button, please"]),
        ("sound|audio|music|voice", ["La la la... wrong key", "Can you turn it up a bit?"]),
        ("animat|celebrat|confetti", ["And... jump! Once more", "Disney started small too"]),
        ("photo|image|picture|gallery|camera", ["Say cheese!", "That's my good side"]),
        ("video|film|shot|scene|clip|edit", ["Lights, camera, action!", "We'll fix it in post"]),
        ("colou?r|design|style|look|font", ["A bit more blue. No, less", "Make the logo bigger?"]),
        ("login|password|account|user", ["Password: not password123", "Who goes there?"]),
        ("fix|bug|error|broken|crash", ["It's not a bug, it's a pet", "Squashed one, found two"]),
        ("test|check", ["Testing... one, two, three", "Trust me. But check it"]),
        ("website|page|landing|homepage", ["Above the fold, they said", "It looks great on my phone"]),
        ("database|supabase|table|sql", ["SELECT snacks FROM kitchen", "Don't drop the table!"]),
        ("text|word|title|translate|copy", ["Is it there, their or they're?", "Less is more. More or less"]),
        ("window|wall|office|room|desk", ["Can I get the window seat?", "Love what you did with the place"]),
        ("token|count|number|price|total", ["Carry the two... or three?", "That's a lot of zeros"]),
        ("plan|list|schedule|calendar|idea", ["Step one: make a list", "I have a plan. Sort of"]),
        ("mail|message|chat|question|answer", ["Reply all? Never again", "Good question, actually"]),
        ("coffee|tea|drink|food|recipe", ["Now I'm hungry", "Purely for research. Sip"]),
    ]

    /// Half of the time about the task itself, if there is something to say about it.
    static func pick(_ activity: String, task: String, seed: Int) -> String {
        let fitting = about.filter { task.range(of: #"\b("# + $0.words + ")", options: [.regularExpression, .caseInsensitive]) != nil }.flatMap(\.thoughts)
        let general = doing[activity] ?? doing["Thinking"]!
        let onTask = !fitting.isEmpty && seed % 2 == 0 && !["coffee", "tea", "water", "walk", "box", "rest"].contains(activity)
        let choice = onTask ? fitting : general
        return choice[seed / 2 % choice.count]
    }
}
