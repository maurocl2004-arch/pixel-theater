import AppKit

/// Run with `./start --test`. The entries below copy the shape of real transcript lines.
func selfTest() {
    func transcript(_ lines: String...) -> Transcript { lines.reduce(into: Transcript()) { $0.read(Data($1.utf8)) } }
    func read(_ lines: String...) -> Event { lines.reduce(into: Transcript()) { $0.read(Data($1.utf8)) }.event }
    func state(_ e: Event, _ status: String?, for waiting: String? = nil, alive: Bool = true, quiet: TimeInterval = 10) -> State? {
        decide(e, status: status, waitingFor: waiting, alive: alive, quiet: quiet)?.0
    }
    func check(_ ok: Bool, _ what: String) {
        guard ok else { print("FAILED: \(what)"); exit(1) }
        print("ok  \(what)")
    }

    let prompt = #"{"type":"user","message":{"content":"fix the header"}}"#
    let tool = #"{"type":"assistant","message":{"id":"m1","model":"m","stop_reason":"tool_use","content":[{"type":"tool_use","id":"t1","name":"Bash"}]}}"#
    let second = #"{"type":"assistant","message":{"id":"m1","model":"m","stop_reason":"tool_use","content":[{"type":"tool_use","id":"t2","name":"Read"}]}}"#
    let result = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1","content":"ok"}]}}"#
    let end = #"{"type":"assistant","message":{"id":"m2","model":"m","stop_reason":"end_turn","content":[{"type":"text","text":"All set."}]}}"#
    let question = #"{"type":"assistant","message":{"model":"m","stop_reason":"end_turn","content":[{"type":"text","text":"Blue or **red?**"}]}}"#
    let retry = #"{"type":"system","subtype":"api_error","retryAttempt":4,"maxRetries":10}"#
    let dropped = #"{"type":"assistant","isApiErrorMessage":true,"error":"server_error","message":{"model":"<synthetic>","content":[{"type":"text","text":"API Error: Can't reach the API server — check your internet or DNS (ENOTFOUND)"}]}}"#
    let limit = #"{"type":"assistant","isApiErrorMessage":true,"error":"rate_limit","message":{"model":"<synthetic>","content":[{"type":"text","text":"You've hit your 5-hour limit · resets 10:10pm (Europe/Brussels)"}]}}"#
    let escape = #"{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#
    let filler = #"{"type":"assistant","message":{"model":"<synthetic>","stop_reason":"stop_sequence","content":[{"type":"text","text":"No response requested."}]}}"#
    let slash = #"{"type":"user","message":{"content":"<command-name>/model</command-name>"}}"#
    let noise = #"{"type":"system","subtype":"turn_duration"}"#

    check(state(read(prompt, tool), "busy") == .typing, "a running tool is typing")
    check(state(read(prompt, tool, result), "busy") == .thinking, "after a tool result it is thinking")
    check(read(prompt, tool, second, result) == .tool("Read"), "with two tools, the unfinished one counts")
    check(read(prompt, tool, second) == .tool("Bash"), "with two open tools, the first one counts")
    check(read(prompt, tool, result, end) == .ended(asksQuestion: false), "old tools do not hide the ending")
    check(state(read(prompt, tool), "waiting", for: "permission prompt") == .waiting, "a permission prompt is waiting")
    check(state(read(prompt, tool), "busy", quiet: 400) == .stuck, "a silent running task is stuck")
    check(state(read(prompt, end, noise), "idle") == .done, "a finished turn is done")
    check(state(read(prompt, end, slash), "idle", quiet: 900) == .done, "a slash command does not undo done")
    check(state(read(prompt, question), "idle") == .waiting, "a closing question is waiting")
    check(state(read(prompt, retry), "busy") == .cutoff, "retrying the connection is cut off")
    check(state(read(prompt, retry, tool), "busy") == .typing, "a retry that worked is forgotten")
    check(state(read(prompt, dropped, noise), "idle") == .cutoff, "a dropped connection is cut off")
    check(state(read(prompt, dropped, prompt), "busy") == .thinking, "continuing after a drop is thinking")
    check(decide(read(prompt, limit), status: "idle", waitingFor: nil, alive: true, quiet: 10)! == (.failed, "Usage limit, resets 10:10pm"), "a usage limit fails and says when it resets")
    check(state(read(prompt, tool, escape), "idle") == .stopped, "Esc is stopped")
    check(state(read(prompt, tool, result, filler), "idle") == .stopped, "a reopened unfinished session is stopped")
    check(state(read(prompt, tool), nil, alive: false) == .stopped, "a closed Terminal mid-task is stopped")
    check(state(read(prompt, dropped), nil, alive: false) == .cutoff, "a closed Terminal after a drop is cut off")
    check(state(read(prompt, end), nil, alive: false) == nil, "a closed finished session leaves the office")

    let enqueue = #"{"type":"queue-operation","operation":"enqueue","content":"add a footer"}"#
    let absorb = #"{"type":"queue-operation","operation":"remove","content":"add a footer"}"#
    let added = #"{"type":"attachment","attachment":{"type":"queued_command","humanTurn":true,"prompt":"add a footer"}}"#
    let carryOn = #"{"type":"user","message":{"content":"continue"}}"#
    check(transcript(prompt, tool, enqueue).queue == ["add a footer"], "a task sent while busy waits in line")
    let two = transcript(prompt, tool, enqueue, absorb, added)
    check(two.queue.isEmpty && two.tasks == ["fix the header", "add a footer"], "once picked up it joins the team")
    check(transcript(prompt, added, dropped, carryOn).tasks.count == 2, "continue after a drop keeps the team")
    check(transcript(prompt, added, end, prompt).tasks == ["fix the header"], "a new turn starts a new team")
    check(cleanPrompt("<system-reminder>\nx\n</system-reminder>[Image #5] make it\nblue") == "make it blue", "prompts are cleaned up")
    let rule = String(repeating: "─", count: 40)
    let dialog = { (choice: String, command: String) in
        "⏺ Making a file\n\(rule)\n Bash command\n╌╌╌╌╌╌\n \(command)\n╌╌╌╌╌╌\n Do you want to proceed?\n\(choice)\n   4. No\n\n Esc to cancel · Tab to amend\n"
    }
    let yes = " ❯ 1. Yes\n   2. Yes, and always allow", always = "   1. Yes\n ❯ 2. Yes, and always allow"
    check(findPrompt(on: dialog(yes, "touch a.txt"))?.request == "Bash command\ntouch a.txt\nDo you want to proceed?", "a permission prompt is read from the screen")
    check(findPrompt(on: dialog(always, "touch a.txt")) == nil, "no OK when return would mean always allow")
    check(findPrompt(on: dialog(yes, String(repeating: "x", count: 700))) == nil, "no OK for a request too long to show")
    check(findPrompt(on: dialog(yes, "echo\n " + rule + "\n rm -rf b"))?.request.contains("echo") == true, "a line inside the command cannot hide the rest")
    check(findPrompt(on: dialog(yes, "touch a.txt") + rule + "\n❯ \n" + rule) == nil, "no OK for a prompt that is already answered")
    let display = NSRect(x: 0, y: 0, width: 1400, height: 800)
    check(Edge.at(NSPoint(x: 700, y: 790), in: display, was: .right) == .top, "dropped at the top it becomes a row")
    check(Edge.at(NSPoint(x: 5, y: 400), in: display, was: .top) == .left, "dropped at the side it is stacked")
    check(Edge.at(NSPoint(x: 700, y: 400), in: display, was: .right) == .free, "dropped in the middle it stays there")
    let top = #"{"type":"attachment","attachment":{"type":"queued_command","humanTurn":true,"prompt":"\#(Order.first.message("add a footer"))"}}"#
    let skip = #"{"type":"queue-operation","operation":"enqueue","content":"\#(Order.skip.message("fix the header"))"}"#
    check(transcript(prompt, tool, added, top).jobs.map(\.text) == ["add a footer", "fix the header"], "a task can be put on top")
    check(transcript(prompt, tool, added, skip).jobs.map(\.text) == ["add a footer"], "a task can be removed")
    let skipShort = #"{"type":"queue-operation","operation":"enqueue","content":"\#(Order.skip.message("fix"))"}"#
    check(transcript(prompt, tool, added, skipShort).jobs.count == 2, "a task that only starts the same is not removed")
    check(inputBox(on: "x\n\(rule)\n❯\u{a0}\n\(rule)\n  auto mode")?.text == "", "an empty prompt can be typed in")
    check(inputBox(on: "x\n\(rule)\n❯\u{a0}Press up to edit queued messages, Enter to send them now\n\(rule)\n")?.text == "", "the hint for queued messages counts as empty")
    check(inputBox(on: "x\n\(rule)\n❯\u{a0}half a thou\n\(rule)\n")?.text == "half a thou", "a prompt in use is recognised")
    check(inputBox(on: dialog(yes, "touch a.txt")) == nil, "nothing is typed into a permission prompt")
    let start = Date(timeIntervalSince1970: 0), days = { (n: Double) in start + n * 86400 }
    var office = Office(project: "p", began: start, lastWorker: start, now: start)
    check(office.items.isEmpty && office.welcome(workerAt: days(0.1), project: "p", now: days(0.1)) && office.items.count == 1, "the first new worker brings something")
    _ = office.welcome(workerAt: days(1), project: "p", now: days(1))
    check(office.items.count == 1, "the next one waits for its time")
    for n in 2..<200 { _ = office.welcome(workerAt: days(Double(n)), project: "p", now: days(Double(n))) }
    check(Set(office.items.map(\.item)).count == Item.allCases.count, "after half a year the room is full")
    check((0..<Floor.seats).allSatisfy { n in
        let route = Floor.route(from: Floor.door, toSeat: n)
        return (0..<Floor.length(route)).allSatisfy { d in Floor.walk(route, d).map { !(27...46).contains($0.at.y) || $0.at.x > 165 } ?? false }
    }, "nobody walks through the table")
    let team = (0..<Floor.seats).map { TeamTask(text: "task \($0)", kind: .asked) }
    var crew = Crew(), cups: Set<Drink> = [], blocked = false, jumped = false
    crew.update(team: team, items: [], frame: 1)
    for worker in crew.workers {
        var last = worker.now(1, roams: true).step?.at ?? Floor.seat(worker.seat)
        for frame in 1..<9000 {
            let now = worker.now(frame, roams: true), at = now.step?.at ?? Floor.seat(worker.seat)
            if let cup = now.cup { cups.insert(cup) }
            blocked = blocked || (27...46).contains(at.y) && at.x <= 135
            jumped = jumped || abs(at.x - last.x) + abs(at.y - last.y) > 1
            last = at
        }
    }
    check(cups.count == 3, "the team drinks coffee, tea and water")
    check(!blocked && !jumped, "getting a drink goes around the table, step by step")
    check(SceneView.rows(ScreenLine(text: "short")) == 1 && SceneView.rows(ScreenLine(text: String(repeating: "longer text ", count: 30))) > 4, "long tasks get more rows")
    var book = TokenBook()
    let usage = { (id: String, out: Int) in Data(#"{"type":"assistant","message":{"id":"\#(id)","usage":{"input_tokens":1,"cache_creation_input_tokens":9,"cache_read_input_tokens":100,"output_tokens":\#(out)}}}"#.utf8) }
    for (line, file) in [(usage("a", 2), "1"), (usage("a", 5), "1"), (usage("b", 5), "1"), (usage("a", 5), "copy"), (usage("b", 5), "copy")] { book.read(line, file: file, project: "p") }
    book.read(usage("c", 5), file: "2", project: "q")
    check(book.projects["p"] == Tokens(written: 10, read: 20, reread: 200), "every message counts once, with its last count")
    check(book.total.used == 45 && Tokens.short(11_358_000) == "11.4M", "the total adds up the projects")
    check(["yes", "Continue.", "go on", "if you were cut off somewhere go on", "Resume this session. Check what is left"].allSatisfy { !isTask($0) }, "an answer is not a task")
    check(["add a continue button", "the text is cut off", "ok, now make it blue"].allSatisfy(isTask), "a real task is not mistaken for an answer")
    check(["do you have ponytail installed already?", "why do you make every thing so dark", "❯ is it done", "where do i put my api keys, and which ones", "hoe werkt dit"].allSatisfy(isQuestion), "a question is found, also without a question mark")
    check(["when you are done save to github", "do the footer", "what i want is a blue header", "can you fix the header", "open http://a.b/?q=1", "have a look at the footer"].allSatisfy { !isQuestion($0) }, "a task is not a question")
    let ask = { (text: String) in #"{"type":"user","message":{"content":"\#(text)"}}"# }, say = { (text: String) in #"{"type":"assistant","message":{"id":"m3","model":"m","stop_reason":"end_turn","content":[{"type":"text","text":"\#(text)"}]}}"# }
    let reply = say(#"**Yes**, it is free.\n\nMore about it."#), both = say(#"The header is fixed.\n\n- It took a minute. **Why it was so dark:** your brief asked for it."#)
    check(transcript(ask("is it free"), reply).answers.map(\.text) == ["Yes, it is free."], "the answer to a question is how the reply begins")
    check(transcript(prompt, tool, added.replacingOccurrences(of: "add a footer", with: "why is it so dark?"), result, both).answers == [Answer(question: "why is it so dark?", text: "Why it was so dark: your brief asked for it.")], "between other work it is the part about the question")
    check(transcript(prompt, added.replacingOccurrences(of: "add a footer", with: "are you still busy?"), both).answers.isEmpty && transcript(prompt, end).answers.isEmpty, "no answer is better than a wrong one")
    check(transcript(ask("is it free"), reply, prompt).answers.isEmpty && transcript(ask("is it free"), tool).answers.isEmpty, "the answer goes away with the next task")
    let written = ScreenLine(text: "Yes", rows: 2, isAnswer: true), given = ScreenLine(text: "task", rows: 3)
    check([written].height == 4 && [given, written].height == 6 && [given, written].answerRow == 4 && [given].height == 3, "the second board fits below the first")
    let long = "put them around the same desk but give them a bigger room where they can walk around and it would be fun to see the room change when a new worker brings a plant"
    check(shortened(long).count <= 106 && shortened(long).hasPrefix("Put them around the same desk") && shortened(long).hasSuffix("…"), "a long task is shortened")
    check(cleanPrompt("build these <pasted_content id=\"a1\">\nOne\nTwo</pasted_content id=\"a1\">") == "build these One Two", "pasted text counts, its marks do not")
    check(shortened("can you please fix the header") == "Fix the header", "the polite start is left out")
    check(shortened("The files were not written because it was too long. Write them again, one at a time, with the other tool this time, and then finish it") == "The files were not written because it was too long.", "whole sentences if possible")
    let sort = #"{"type":"attachment","attachment":{"type":"queued_command","humanTurn":true,"prompt":"\#(Order.sort(["add a footer", "fix the header"]))"}}"#
    let change = #"{"type":"attachment","attachment":{"type":"queued_command","humanTurn":true,"prompt":"\#(Order.change("add a footer", to: "add a blue footer"))"}}"#
    check(transcript(prompt, tool, added, change).jobs.map(\.text) == ["fix the header", "add a blue footer"], "a task can be changed")
    check(transcript(prompt, tool, added, sort).jobs.map(\.text) == ["add a footer", "fix the header"], "dragged tasks keep their order")
    let list = { (head: String, box: String, more: String) in "x\n\(rule)\n \(head)\n\nWhich fruit\ndo you want?\n\n❯ 1. \(box)Apple\n     Crisp and\n     easy.\n  2. \(box)Pear\n  3. \(box)Type something.\n\(more)\(rule)\n  4. Chat about this\n\nEnter to select · Esc to cancel\n\n" }
    let fruit = findQuestion(on: list("☐ Fruit", "", ""))
    check(fruit?.text == "Which fruit do you want?" && fruit?.choices == [.init(label: "Apple", about: "Crisp and easy."), .init(label: "Pear")] && fruit?.list?.chat == "4", "a list of choices is read from the screen")
    check(findQuestion(on: list("←  ☐ Fruit  ☐ Drink  ✔ Submit  →", "", ""))?.choices == [], "several questions are answered in words")
    check(findQuestion(on: list("☐ Fruit", "[ ] ", "     Submit\n"))?.choices == [], "so is one with several answers")
    check(findQuestion(on: list("☐ Fruit", "", "") + "more output") == nil && findQuestion(on: dialog(yes, "touch a.txt")) == nil, "an old list or a permission prompt is not a question")
    check(Question(endOf: "All done.\n\nShall I also do the **footer**? It takes a minute.")?.text == "Shall I also do the footer? It takes a minute.", "a question at the end is found")
    check(Question(endOf: "Why? Because.\n\nAll done, see http://a.b/?q=1 for more.") == nil, "a link is not a question")
    check(Question(endOf: "Done.\n\nAsk me then \"is it online?\" and I will look.") == nil && Question(endOf: "Shall I call it \"Menu\"?") != nil, "a question between quotes is not for the user")
    let usageText = "Current session: 33% used · resets Dec 7 at 3:50am (Europe/Brussels)\nCurrent week (all models): 55% used · resets Dec 9 at 7pm (Europe/Brussels)"
    check(Usage(usageText).session == .init(percent: 33, resets: "Dec 7 at 3:50am") && Usage(usageText).week?.percent == 55, "the usage page is read")
    let brightness = { (hour: Int) in Scene(state: .typing, look: 1, frame: 0, hour: hour, crew: Crew(), items: [], screen: []).px.reduce(0.0) { $0 + Double($1 >> 8 & 255) } }
    check([7, 18, 23].allSatisfy { (0.6..<1).contains(brightness($0) / brightness(12)) }, "evening and night are darker, not dark")
    check(["short-film", "video-editor", "bakkerij", "website", "pixel-theater", "notes"].map { Theme($0) } == [.film, .film, .food, .design, .stage, .plain], "an office fits its project")
    check(Theme.of("notes", title: "Plan the trip") == .travel && Theme.of("short-film", title: "Plan the trip") == .film, "the name of a project comes before the title")
    let said = (Talk.team + Talk.themed.values.flatMap { $0 }).flatMap { [$0.0, $0.1] } + Talk.hello + ([.typing, .thinking, .waiting, .stuck, .done] as [State]).flatMap { Talk.reply($0)! }
    check(said.allSatisfy { Talk.fill($0, "Noor", "Finn").count <= 36 } && Talk.names.allSatisfy { $0.count <= 4 && $0.uppercased().allSatisfy { Art.letters[$0] != nil } }, "names and talk fit")
    let week = (1...7).flatMap { day in (0..<4).map { Talk.weekend(day: day, seed: $0).map { Talk.fill($0, "Noor", "Finn") } } }
    check(week.joined().allSatisfy { $0.count <= 36 } && week[4][1] == "It is only Monday, Noor" && week[24][1] == "It is Saturday, Noor", "whoever asks for the weekend hears what day it is")
    var resting = Crew()
    resting.update(team: [], items: [], resting: 0, frame: 1)
    let tantrums = stride(from: 2, to: 3000, by: 10).map { frame in (resting.lead(frame, look: 1), Scene(state: .done, look: 1, frame: frame, hour: 12, crew: resting, items: [], screen: [], thought: (nil, 90, true), mad: 10).bubble) }
    check(tantrums.contains { $0.0.step != nil } && tantrums.contains { $0.0.inArmchair } && tantrums.allSatisfy { $0.1.map { $0.x + $0.width < Scene.width } == true }, "a tantrum fits in the office, also on the way to the coffee")
    check(Set(crew.workers.map(\.name)).count == crew.workers.count, "nobody in a room has the same name")
    var newcomers = Crew()
    newcomers.update(team: [], items: [], frame: 1)
    let staff = newcomers.workers.map(\.name)
    check(staff.count == Job.allCases.count && newcomers.workers.allSatisfy { $0.task == nil && $0.sits }, "the staff is there without anything to do")
    newcomers.update(team: ["pick a nicer colour", "make the logo bigger", "translate the footer"].map { TeamTask(text: $0, kind: .asked) } + [TeamTask(text: "one", kind: .helper)], items: [], frame: 2)
    check(newcomers.workers.map(\.job) == [.designer, .coder, .writer, nil, .tester], "the staff takes the tasks, and a helper comes from outside")
    check(Set(newcomers.workers.map(\.seat)).count == 5, "everybody has a chair of their own")
    var evening = newcomers
    evening.update(team: [], items: [], frame: 900)
    check(Set(evening.workers.map(\.name)) == Set(staff) && evening.workers.allSatisfy { $0.task == nil }, "when it is done the helper leaves and the staff stays")
    let there = 2 + Hall.climb + Hall.swing
    check(newcomers.entering(3, look: 0).count == 1 && newcomers.workers[3].now(there, roams: true).step?.at == Floor.door && newcomers.entering(there + Hall.swing, look: 0).isEmpty, "a helper comes up the stairs")
    let houses = [33, 70, 150].map { Hall(wall: 64, height: 126, below: $0, hasLift: false, hasRightDoor: true, number: 0) }
    check(houses.allSatisfy { hall in (1..<Hall.climb).allSatisfy { t in
        let a = Hall.walk(hall.toOffice, t - 1)!.at, b = Hall.walk(hall.toOffice, t)!.at
        return max(abs(a.x - b.x), abs(a.y - b.y)) <= 4
    } }, "nobody jumps on the stairs")
    let sights = Theme.allCases.compactMap { Views.themed[$0]?.art } + Views.others
    check(sights.count == 33 && Set(sights).count == 33 && sights.joined().allSatisfy { $0.count == 16 && $0.allSatisfy { $0 == "." || Views.colors[$0] != nil } }, "every view is another one, and fits in its window")
    check(Set((0..<5).flatMap { part in (0..<4).map { Views.other(part, $0) } }).count == 20 && (0..<5).allSatisfy { part in Set((0..<6).map { Views.other(part, $0) }).count == 6 }, "windows close to each other have different views")
    let wells = (33..<240).map { Hall(wall: 64, height: 126, below: $0, hasLift: false, hasRightDoor: true, number: 0) }
    check(wells.allSatisfy { hall in hall.windows.allSatisfy { pane in zip(hall.stairs.dropFirst(), hall.stairs.dropFirst(2)).allSatisfy { a, b in
        // Every step, with its railing of eleven pixels, next to the frame and the sill.
        (0...a.y - b.y).allSatisfy { n in
            let x = a.x + 5 + (b.x - a.x) * n / (a.y - b.y), y = a.y - n
            return x + 4 < pane.x - 2 || x - 2 > pane.x + 13 || y + 4 < pane.y - 1 || y - 11 > pane.y + 15
        }
    } } } && wells[0].windows.isEmpty && wells[60].windows.count == 2, "the stairs do not run in front of a window")
    let corridors = (0..<3).map { Hall(wall: 64, height: 126, below: 33, hasLift: false, hasRightDoor: $0 < 2, number: $0) }
    let visits = (1..<Hall.round * 4).map { frame in corridors.map { $0.visit(frame, doors: 2) } }
    let guests = visits.map { $0.compactMap(\.guest) }, boxes = visits.flatMap { $0 }.flatMap { $0.people + [$0.guest].compactMap { $0 } }
    check(zip(guests, guests.dropFirst()).filter { $0.isEmpty && !$1.isEmpty }.count == 4 && guests.allSatisfy { $0.count < 2 } && Set(guests.joined().compactMap(\.turn)) == [0, 1, 2], "a courier is in the wrong building only now and then")
    check(zip(guests, guests.dropFirst()).allSatisfy { a, b in a.isEmpty || b.isEmpty || abs(a[0].step.at.x - b[0].step.at.x) <= 1 } && boxes.allSatisfy(\.step.carries), "the courier does not jump, and takes the box back")
    check((Talk.courier.flatMap { [$0.0, Talk.fill($0.1, "", "Noor")] } + [Talk.oops]).allSatisfy { $0.count <= 36 }, "what the courier says fits")
    let rides = (1..<Lift.trip * 12).map { Lift(stops: 4).now($0) }
    check(rides.allSatisfy { $0.open <= 0 || ($0.part == 1 && $0.floor == $0.to) }, "the lift only opens where it stands")
    check(zip(rides, rides.dropFirst()).allSatisfy { $0.part < 1 || $1.part == 1 || $0.to == $1.from }, "the lift leaves from where it stopped")
    let floors = (0..<3).map { FloorPlan.Office(frame: NSRect(x: 500 * $0, y: 0, width: 396, height: 300), picture: NSRect(x: 500 * $0, y: 0, width: 396, height: 200), wall: 60 + $0, height: 93) }
    check(FloorPlan.halls(floors, isRow: true, street: 150).map(\.hasRightDoor) == [true, true, false] && FloorPlan.halls(floors, isRow: false, street: 150).map(\.floor) == [3, 2, 1], "corridors between offices, a hallway on every floor")
    let closeup = Closeup(frame: NSRect(x: 0, y: 0, width: 800, height: 200)), building = NSView(frame: NSRect(x: 0, y: 0, width: 1600, height: 400))
    closeup.documentView = building
    closeup.fitting = 0.5
    let corner = NSPoint(x: 600, y: 50), before = building.convert(corner, from: nil)
    closeup.zoom(by: 3, at: corner)
    let after = building.convert(corner, from: nil)
    check(closeup.isCloser && abs(closeup.magnification - 1.5) < 0.001 && hypot(after.x - before.x, after.y - before.y) < 2, "zooming in keeps what is under the pointer there")
    closeup.pan(-9999, 9999)
    check(abs(closeup.documentVisibleRect.maxX - 1600) < 1 && building.bounds.contains(closeup.documentVisibleRect.insetBy(dx: 1, dy: 1)), "nobody can look past the building")
    closeup.fitting = 0.4
    check(abs(closeup.magnification - 1.5) < 0.001, "a new office does not push you back")
    closeup.zoom(by: 100, at: corner)
    closeup.zoom(by: 0.001, at: corner)
    check(!closeup.isCloser && abs(closeup.magnification - 0.4) < 0.001, "zooming out ends where all offices fit")
    // Measured at a zoom of 1.24, 0.8 and 1.1, on two kinds of screens.
    let zoomed = [(87.70418000000001, 14.14583), (87.70416999999998, 13.74167), (88.12499000000003, 13.75), (87.49999000000003, 13.75), (87.5, 13.63636)].map { y, x in
        FloorPlan.Office(frame: NSRect(x: x, y: y, width: 490, height: 428), picture: NSRect(x: x, y: y, width: 490, height: 265.94168), wall: 64, height: 126).snapped
    }
    check(zoomed.allSatisfy { $0 == zoomed[0] } && zoomed[0].picture == NSRect(x: 14, y: 88, width: 490, height: 266), "offices next to each other stay in line when zoomed")
    // Folders every Mac has, and one that is gone.
    let claude = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    for (stored, cwd, used) in [("-Applications", "/Applications/Utilities", 1.0), ("-usr-bin", "/usr/bin", 2), ("-no-such-folder", "/no/such/folder", 3), ("-private-tmp", "/private/tmp", 4)] {
        let folder = claude.appendingPathComponent("projects/" + stored), chat = folder.appendingPathComponent("a.jsonl")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? Data("{\"type\":\"mode\"}\n{\"type\":\"user\",\"cwd\":\"\(cwd)\"}\n".utf8).write(to: chat)
        try? FileManager.default.setAttributes([.modificationDate: days(used)], ofItemAtPath: chat.path)
    }
    check(Scanner(root: claude).projects() == ["/usr/bin", "/Applications"], "the menu has every project that is still there, the latest first")
    try? FileManager.default.removeItem(at: claude)
    check(openCommand(folder: "/tmp/it's") == #"cd '/tmp/it'\''s' && claude"# && openCommand(folder: "/tmp/a\nb") == nil, "a project is opened in its folder")
    check(usualPlace(["/a/x", NSHomeDirectory(), "/b/y", "/b/z"]) == "/b" && usualPlace(["/a/x", "/b/y"]) == "/a" && usualPlace([]) == nil, "a new project goes where most of them are")
    let phrases = ["Bash", "Edit", "Read", "Grep", "WebSearch", "Agent"].map(toolPhrase)
    check(phrases.allSatisfy { Thoughts.doing[$0] != nil && Art.tools[$0] != nil }, "every kind of work has an icon and thoughts")
    check((Thoughts.doing.values.flatMap { $0 } + Thoughts.about.flatMap(\.thoughts)).allSatisfy { $0.count <= 36 }, "every thought fits in the bubble")
    check(projectFolder(cwd: "/Users/me/my.app/src/ui", storedIn: "-Users-me-my-app") == "/Users/me/my.app", "resume starts in the project folder")
    check(shellQuote("/tmp/it's") == #"'/tmp/it'\''s'"#, "resume paths are quoted")
    check(shellQuote("a'\u{301}; b").unicodeScalars.elementsEqual("'a'\\''\u{301}; b'".unicodeScalars), "an accent on a quote does not end the quotes")
    let id = "0b9f2c1e-5a77-4c3d-9e21-7d0a4b6c8f10"
    check(resumeCommand(folder: "/tmp/👩‍🍳 menu", id: id) == "cd '/tmp/👩‍🍳 menu' && claude --resume \(id)", "a session is resumed in its folder")
    check(resumeCommand(folder: "/tmp", id: "x; ls") == nil && resumeCommand(folder: "/tmp", id: "--help") == nil && ["\n", "\u{3}", "\u{1b}", "\u{7f}"].allSatisfy { resumeCommand(folder: "/tmp/a\($0)b", id: id) == nil }, "a name that could type something else into Terminal is refused")
}
