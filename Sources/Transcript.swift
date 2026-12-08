import Foundation

/// The last thing that decided where a conversation stands.
enum Event: Equatable {
    case none
    case prompted
    case working
    case tool(String)
    case ended(asksQuestion: Bool)
    case interrupted
    case retrying(Int, Int, serverError: Bool)
    case error(kind: String, text: String)

    var isOver: Bool {
        switch self {
        case .none, .ended: return true
        default: return false
        }
    }
}

/// Something Claude wants to know.
struct Question: Equatable {
    struct Choice: Equatable { var label: String, about = "" }
    /// An open list of choices in Terminal: that part of the screen, to recognise it, and the key for "Chat about this".
    struct List: Equatable { var screen: String, chat: String }
    var text: String
    /// One click each. Empty when the answer has to be typed.
    var choices: [Choice] = []
    /// Nil for a question at the end of a normal message.
    var list: List?

    init(text: String, choices: [Choice], list: List?) { (self.text, self.choices, self.list) = (text, choices, list) }

    /// From the last paragraph of a message, if that asks something.
    init?(endOf message: String) {
        guard let last = message.components(separatedBy: "\n\n").last(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              // A question between quotes is one the user could ask.
              last.replacingOccurrences(of: #""[^"]*"|“[^”]*”"#, with: "\"\"", options: .regularExpression)
                  .range(of: #"[\w)”"'*`]\?([\s*_)”"']|$)"#, options: .regularExpression) != nil else { return nil }
        text = String(last.replacingOccurrences(of: #"\*\*|`"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines).prefix(600))
    }
}

private let isoParser: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()

private func plainText(_ content: Any?) -> String {
    content as? String ?? (content as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n")
}

/// A prompt as one readable line: no attached context, no image markers.
func cleanPrompt(_ text: String) -> String {
    // What the user pasted is part of the task, the marks around it are not.
    text.replacingOccurrences(of: "</?pasted_content[^>]*>", with: " ", options: .regularExpression).replacingOccurrences(of: #"<([a-z_-]+)[^>]*>[\s\S]*?</\1>|\[Image #\d+\]"#, with: " ", options: .regularExpression)
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
}

/// Instructions the user gives from the window. They are typed into the session, so the transcript remembers them too.
enum Order: String, CaseIterable {
    case first = "Pixel Theater: please do this task first: "
    case skip = "Pixel Theater: skip this task, I no longer need it: "
    case change = "Pixel Theater: I changed a task, please do the new version. It was: "
    case sort = "Pixel Theater: please do the tasks in this order, most important first: "

    /// One line without control characters, because it is typed into a Terminal.
    static func change(_ task: String, to new: String) -> String { Order.change.message(task) + " It is now: “" + new + "”" }
    static func sort(_ tasks: [String]) -> String { Order.sort.rawValue + tasks.map { "“" + short($0, 60) + "”" }.joined(separator: " ") }

    static func short(_ task: String, _ length: Int = 140) -> String {
        String(task.filter { !$0.isNewline && $0.asciiValue.map { $0 >= 32 } ?? true }.prefix(length)).trimmingCharacters(in: ["“", "”", " "])
    }

    func message(_ task: String) -> String { rawValue + "“" + Order.short(task) + "”" }

    static func read(_ text: String) -> (order: Order, task: String)? {
        allCases.first { text.hasPrefix($0.rawValue) }.map { ($0, text.dropFirst($0.rawValue.count).trimmingCharacters(in: ["“", "”", " "])) }
    }
}

/// A task in at most two or three lines of the board: without the polite start, up to a natural stop.
func shortened(_ task: String, to limit: Int = 105) -> String {
    let filler = #"^((hey|hi|ok|and|also|please|just|now|can you|could you|i want you to|i would like you to|make me able to|make it able to)[, ]+)+"#
    var text = task.replacingOccurrences(of: filler, with: "", options: [.regularExpression, .caseInsensitive])
    if text.isEmpty { text = task }
    text = text.prefix(1).uppercased() + text.dropFirst()
    guard text.count > limit else { return text }
    let start = String(text.prefix(limit))
    // Whole sentences if there are any, otherwise up to the last comma or joining word, otherwise the last whole word.
    if let end = start.range(of: #"[.!?](?= [^ ]*$| .*$)"#, options: .regularExpression), start.distance(from: start.startIndex, to: end.lowerBound) > 25 {
        let last = start.range(of: #"^.*[.!?](?= )"#, options: .regularExpression) ?? start.startIndex..<end.upperBound
        return String(start[last])
    }
    let stop = start.range(of: #"^.{35,}(?=[,;:(] ?| (and|but|so|because|where|which|that|then|with|if) )"#, options: .regularExpression)
        ?? start.range(of: #"^.*(?= )"#, options: .regularExpression) ?? start.startIndex..<start.endIndex
    return start[stop].trimmingCharacters(in: [" ", ",", ":", ";", "("]) + "…"
}

/// "Yes", "continue", "you were cut off, go on": an answer, not something new to do.
func isTask(_ prompt: String) -> Bool {
    let chatter = #"^(please |ok,? |yes,? )?(continue|go on|go ahead|carry on|(claude --)?resume)( please| now| working| where .*| the task.*| this session.*)?[.! ]*$"#
        + #"|\byou were cut off\b|^my answer: |^(yes|yep|yeah|ok|okay|ja|no|nee|sure|thanks|thank you|do it)[.! ]*$"#
    return !prompt.isEmpty && prompt.range(of: chatter, options: [.regularExpression, .caseInsensitive]) == nil
}

/// A question to Claude, also without a question mark. "When you are done, save it" is not one.
func isQuestion(_ prompt: String) -> Bool {
    let verb = "(is|are|was|were|do|does|did|can|will|should)"
    let start = #"^(\W|and |but |so |ok,? |hey,? )*(which|who|why|how|is|are|was|were|does|did|what(?! (i|you|we) )|(where|when) "# + verb + #"|(do|have|should|can) (i|we|they)|(do|have) you|wie|wat|waar|waarom|hoe|welke)\b"#
    // A long message is a task, whatever it asks along the way.
    return prompt.count < 300 && prompt.range(of: #"[^\s/]\?+(?=[\s"”')]|$)|"# + start, options: [.regularExpression, .caseInsensitive]) != nil
}

/// The words that say what a text is about, cut short so "video" and "videos" are the same.
private func keywords(_ text: String) -> Set<Substring> {
    let common: Set<Substring> = ["the", "and", "are", "you", "your", "can", "could", "did", "does", "has", "have", "was", "were", "will", "would", "should", "with", "for", "from", "this", "that", "these", "those", "there",
                                  "what", "how", "who", "all", "any", "every", "thing", "now", "not", "but", "still", "just", "also", "already", "again", "make", "made", "get", "got", "want", "need", "please"]
    return Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count > 2 && !common.contains($0) }.map { $0.prefix(5) })
}

struct Answer: Equatable { var question: String, text: String }

/// A conversation, built up one JSONL line at a time.
struct Transcript {
    /// Subagent files mark every line as a side conversation; in a main file such lines are skipped.
    var isAgent = false

    private(set) var event = Event.none
    private(set) var at = Date.distantPast
    private(set) var cwd: String?
    private(set) var entrypoint: String?
    /// What the user asked for in the running turn, including messages sent while Claude was busy.
    private(set) var tasks: [String] = []
    /// Sent by the user but not picked up by Claude yet.
    private(set) var queue: [String] = []

    private var custom: String?, ai: String?, lastPrompt: String?
    /// What the last message asked.
    private(set) var question: Question?
    /// This turn: how many tools were used, which files were written, and how the last message begins.
    private(set) var steps = 0, changed: [String] = [], conclusion = ""
    private var given: [String: Date] = [:]
    /// When the user last gave a new task.
    private(set) var newestTask: Date?
    private var openCalls: [(id: String, name: String)] = []
    private var stamp = Date.distantPast
    private var messageID: String?

    init(isAgent: Bool = false) { self.isAgent = isAgent }

    /// Everything asked for, in the order the user wants it.
    var jobs: [TeamTask] {
        var jobs: [TeamTask] = []
        for (text, kind) in tasks.map({ ($0, TeamTask.Kind.asked) }) + queue.map({ ($0, .inLine) }) where isTask(text) {
            guard let (order, task) = Order.read(text) else { jobs.append(TeamTask(text: text, kind: kind, since: given[text])); continue }
            if order == .sort {
                for name in task.components(separatedBy: "” “").reversed() {
                    if let i = jobs.firstIndex(where: { Order.short($0.text, 60) == name }) { jobs.insert(jobs.remove(at: i), at: 0) }
                }
                continue
            }
            if order == .change {
                let parts = task.components(separatedBy: "” It is now: “")
                if parts.count == 2, let i = jobs.firstIndex(where: { Order.short($0.text) == parts[0] }) { jobs[i].text = parts[1] }
                continue
            }
            guard let i = jobs.firstIndex(where: { Order.short($0.text) == task }) else { continue }
            let job = jobs.remove(at: i)
            if order == .first { jobs.insert(job, at: 0) }
        }
        return jobs
    }

    /// The last message without its markup.
    private var lines: [String] {
        conclusion.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: ["#", "*", "-", " ", "`", "|"]).isEmpty }
            .map { cleanPrompt($0.replacingOccurrences(of: #"[*`#]|^- |\[([^\]]*)\]\([^)]*\)"#, with: "$1", options: .regularExpression)) }
    }

    /// What the last message says about the questions of this turn, at most two.
    /// shortcut: it compares words, so an answer in other words is missed. Asking Claude for a short answer would cost tokens.
    var answers: [Answer] {
        guard event.isOver else { return [] }
        let asked = tasks.filter { isTask($0) && Order.read($0) == nil }, lines = lines
        var answers: [Answer] = []
        for question in asked where isQuestion(question) {
            var best = (score: 0, text: "")
            if asked.count == 1 { best.text = lines.first ?? "" } else {
                // Between other work the answer can be anywhere: from the first sentence that is most about the question.
                let words = keywords(question)
                for line in lines {
                    line.enumerateSubstrings(in: line.startIndex..., options: .bySentences) { sentence, range, _, _ in
                        let score = keywords(sentence ?? "").intersection(words).count
                        if score > best.score { best = (score, String(line[range.lowerBound...])) }
                    }
                }
            }
            if !best.text.isEmpty, !answers.contains(where: { $0.text == best.text }) { answers.append(Answer(question: question, text: best.text)) }
        }
        return answers.suffix(2)
    }

    /// What came out of the last turn, in two lines.
    var summary: [String] {
        let first = lines.first ?? ""
        let files = changed.prefix(3).joined(separator: ", ") + (changed.count > 3 ? " and \(changed.count - 3) more" : "")
        return (first.isEmpty ? [] : [shortened(first, to: 130)]) + (files.isEmpty ? [] : ["Changed: " + files])
    }

    private mutating func noteTask(_ text: String) {
        guard isTask(text), Order.read(text) == nil else { return }
        newestTask = max(newestTask ?? .distantPast, stamp)
        given[text] = stamp
    }

    var title: String? {
        // The voice app names sessions after the raw spoken prompt; Claude's own title reads better.
        let given = custom?.hasPrefix("voice:") == true && ai != nil ? nil : custom
        return (given ?? ai ?? lastPrompt).map(cleanPrompt)
    }

    mutating func read(_ line: Data) {
        // These carry whole API requests, can be megabytes each, and say nothing we need.
        if line.starts(with: Data(#"{"type":"api-request"#.utf8)) { return }
        guard let entry = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { return }
        cwd = entry["cwd"] as? String ?? cwd
        entrypoint = entry["entrypoint"] as? String ?? entrypoint
        if entry["isMeta"] as? Bool == true || (!isAgent && entry["isSidechain"] as? Bool == true) { return }

        stamp = (entry["timestamp"] as? String).flatMap(isoParser.date) ?? stamp
        let old = event
        switch entry["type"] as? String {
        case "custom-title": custom = entry["customTitle"] as? String
        case "ai-title": ai = entry["aiTitle"] as? String
        case "last-prompt": lastPrompt = entry["lastPrompt"] as? String
        case "queue-operation": readQueue(entry)
        case "attachment": readAttachment(entry)
        case "assistant": readAssistant(entry)
        case "user": readUser(entry)
        case "system" where entry["subtype"] as? String == "api_error":
            let answered = (entry["error"] as? [String: Any])?["status"] is Int
            event = .retrying(entry["retryAttempt"] as? Int ?? 1, entry["maxRetries"] as? Int ?? 10, serverError: answered)
        default: return
        }
        if event != old || ["assistant", "user"].contains(entry["type"] as? String) {
            at = stamp
        }
    }

    private mutating func readQueue(_ entry: [String: Any]) {
        let content = cleanPrompt(entry["content"] as? String ?? "")
        switch entry["operation"] as? String {
        case "enqueue":
            queue.append(content)
            noteTask(content)
        case "remove": if let i = queue.firstIndex(of: content) { queue.remove(at: i) }
        default: if !queue.isEmpty { queue.removeFirst() }
        }
    }

    private mutating func readAttachment(_ entry: [String: Any]) {
        guard let attachment = entry["attachment"] as? [String: Any], attachment["type"] as? String == "queued_command",
              attachment["humanTurn"] as? Bool == true else { return }
        tasks.append(cleanPrompt(plainText(attachment["prompt"])))
    }

    private mutating func readAssistant(_ entry: [String: Any]) {
        let message = entry["message"] as? [String: Any]
        let text = plainText(message?["content"])
        if entry["isApiErrorMessage"] as? Bool == true {
            event = .error(kind: entry["error"] as? String ?? "", text: text)
            return
        }
        // "No response requested." is filler Claude Code adds when reopening a stopped session.
        if message?["model"] as? String == "<synthetic>" { return }

        if messageID != message?["id"] as? String { openCalls = [] }
        messageID = message?["id"] as? String
        for block in message?["content"] as? [[String: Any]] ?? [] where block["type"] as? String == "tool_use" {
            openCalls.append((block["id"] as? String ?? "", block["name"] as? String ?? "a tool"))
            steps += 1
            if ["Edit", "Write", "NotebookEdit"].contains(block["name"] as? String), let input = block["input"] as? [String: Any],
               let path = (input["file_path"] ?? input["notebook_path"]) as? String {
                let file = (path as NSString).lastPathComponent
                if !changed.contains(file) { changed.append(file) }
            }
        }
        let stop = message?["stop_reason"] as? String
        if let call = openCalls.first {
            event = .tool(call.name)
        } else if stop == nil || stop == "tool_use" || text.isEmpty {
            event = .working
        } else {
            question = Question(endOf: text)
            conclusion = text
            event = .ended(asksQuestion: question != nil)
        }
    }

    private mutating func readUser(_ entry: [String: Any]) {
        let content = (entry["message"] as? [String: Any])?["content"]
        let text = plainText(content)
        let results = (content as? [[String: Any]] ?? []).compactMap { $0["tool_use_id"] as? String }
        // Typed slash commands and ! shell lines do not start a turn.
        if ["<command-", "<local-command", "<bash-"].contains(where: text.hasPrefix) { return }
        if entry["isCompactSummary"] as? Bool == true {
            event = .ended(asksQuestion: false)
        } else if text.hasPrefix("[Request interrupted") {
            event = .interrupted
        } else if !results.isEmpty {
            // Claude can call several tools in one message: the oldest one without a result is what it is busy with.
            openCalls.removeAll { results.contains($0.id) }
            event = openCalls.first.map { .tool($0.name) } ?? .prompted
        } else {
            if !text.hasPrefix("<task-notification") { startTurn(cleanPrompt(text), queued: entry["promptSource"] as? String == "queued") }
            event = .prompted
        }
    }

    private mutating func startTurn(_ prompt: String, queued: Bool) {
        noteTask(prompt)
        // Whatever was still in line is gone once the user can type at an empty prompt again.
        if !queued { queue = [] }
        if event.isOver { (steps, changed, conclusion) = (0, [], "") }
        guard isTask(prompt) else { return }
        if event.isOver || event == .interrupted { (tasks, given) = ([], [prompt: stamp]) }
        tasks.append(prompt)
    }
}

/// Reads each file once and after that only what was added to it.
final class Follower {
    private var files: [String: (offset: UInt64, transcript: Transcript)] = [:]
    /// shortcut: only the last 16 MB of a file is read, so a turn longer than that loses its first task. Raise it if that happens.
    private let reach: UInt64 = 16 << 20

    func transcript(_ url: URL, isAgent: Bool = false) -> Transcript {
        guard let file = try? FileHandle(forReadingFrom: url), let size = try? file.seekToEnd() else { return Transcript() }
        defer { try? file.close() }
        var (offset, transcript) = files[url.path] ?? (0, Transcript(isAgent: isAgent))
        if size < offset { (offset, transcript) = (0, Transcript(isAgent: isAgent)) }
        if size == offset { return transcript }

        let skipsAhead = offset == 0 && size > reach
        if skipsAhead { offset = size - reach }
        // A line still being written has no newline yet; it stays for the next time.
        guard (try? file.seek(toOffset: offset)) != nil, let data = try? file.readToEnd(),
              let end = data.lastIndex(of: UInt8(ascii: "\n")) else { return transcript }
        for line in data[...end].split(separator: UInt8(ascii: "\n")).dropFirst(skipsAhead ? 1 : 0) {
            autoreleasepool { transcript.read(line) }
        }
        files[url.path] = (offset + UInt64(end - data.startIndex) + 1, transcript)
        return transcript
    }
}
