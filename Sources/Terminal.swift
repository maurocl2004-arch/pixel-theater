import Foundation

/// The terminal a process runs in, like "/dev/ttys004". Terminal knows its tabs by the same name.
func tty(of pid: Int32) -> String? {
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
          let name = devname(dev_t(bitPattern: info.e_tdev), S_IFCHR) else { return nil }
    return "/dev/" + String(cString: name)
}

// MARK: - Talking to Terminal

/// Runs `action` on the tab (number i of window w) whose tty is the first argument. Fails when there is none.
/// By number, because "contents of" a loop variable means something else in AppleScript.
private func onTab(_ action: String) -> String {
    """
    on run argv
        with timeout of 5 seconds
            tell application "Terminal"
                repeat with w in windows
                    try
                        repeat with i from 1 to count of tabs of w
                            if tty of tab i of w is item 1 of argv then
                                \(action)
                            end if
                        end repeat
                    end try
                end repeat
            end tell
        end timeout
        error "not found"
    end run
    """
}

private let focusTab = onTab("""
    set miniaturized of w to false
    set selected of tab i of w to true
    set frontmost of w to true
    activate
    return
    """)

private let readTab = onTab("return contents of tab i of w")

/// Presses return, but only while the exact prompt the user saw is still on that screen.
private let pressReturn = onTab("""
    considering case
        if contents of tab i of w contains item 2 of argv then
            do script "" in tab i of w
            return
        end if
    end considering
    """)

/// Types text, but only into a prompt that is empty right now.
private let typeText = onTab("""
    considering case
        if contents of tab i of w contains item 3 of argv then
            do script (item 2 of argv) in tab i of w
            return
        end if
    end considering
    """)

private let runInNewWindow = """
on run argv
    tell application "Terminal"
        do script (item 1 of argv)
        activate
    end tell
end run
"""

/// What the script printed, or nil when it failed. Blocks, so not for the main thread.
private func run(_ script: String, _ arguments: String...) -> String? {
    let process = Process(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", script] + arguments
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    guard (try? process.run()) != nil else { return nil }
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil
}

private func inBackground<T>(_ work: @escaping () -> T, then done: @escaping (T) -> Void) {
    DispatchQueue.global(qos: .userInitiated).async {
        let worked = work()
        DispatchQueue.main.async { done(worked) }
    }
}

/// Brings a running session's tab to the front, or reopens a closed session in a new window.
func openInTerminal(_ session: Session, done: @escaping (Bool) -> Void) {
    inBackground({
        if let command = session.resume { return run(runInNewWindow, command) != nil }
        return session.tty.flatMap { run(focusTab, $0) } != nil
    }, then: done)
}

/// What the input box says and exactly how that looks, or nil when there is none, for example because a dialog is open.
func inputBox(on screen: String) -> (text: String, exact: String)? {
    let lines = screen.components(separatedBy: "\n")
    guard let bottom = lines.lastIndex(where: { $0.hasPrefix("──────────") }), bottom >= 2,
          lines[bottom - 2].hasPrefix("──────────"), lines[bottom - 1].hasPrefix("❯") else { return nil }
    let text = lines[bottom - 1].dropFirst().trimmingCharacters(in: .whitespaces)
    // While messages wait in line, Claude Code shows this hint in the empty box.
    return (text.hasPrefix("Press up to edit queued messages") ? "" : text, "─\n" + lines[bottom - 1] + "\n─")
}

/// Taken: something else is in the input box.
enum Sending: Equatable { case sent, failed, taken(String) }

/// Types a message to a running session. Sometimes the newline after the text already submits it, sometimes the text stays
/// in the input box. Return is only pressed when it is seen there: a permission prompt that popped up must not be answered.
/// `seen` is what the user was told is in the box and wants to type over.
private func deliver(_ text: String, _ tty: String, over seen: String?) -> Sending {
    var box: (text: String, exact: String)?
    // The box can be taken for a moment, for example by the previous message.
    let landed = (0..<6).contains { attempt in
        if attempt > 0 { Thread.sleep(forTimeInterval: 0.7) }
        box = run(readTab, tty).flatMap(inputBox)
        guard let box, box.text.isEmpty || box.text == seen else { return false }
        return run(typeText, tty, text, box.exact) != nil
    }
    guard landed else { return box.map { $0.text.isEmpty ? .failed : .taken($0.text) } ?? .failed }
    // Claude Code folds a long text. The box was empty a moment ago, so a folded text in it is this one.
    let typed = [String(text.prefix(14)), "[Pasted text"].map { "─\n❯\u{a0}" + $0 }
    for _ in 0..<3 {
        Thread.sleep(forTimeInterval: 0.5)
        if typed.contains(where: { run(pressReturn, tty, $0) != nil }) { return .sent }
    }
    // Gone from the box: sent. Claude may already have opened something else there, but then it shows above as sent.
    guard let screen = run(readTab, tty), !typed.contains(where: screen.contains) else { return .failed }
    let isSent = inputBox(on: screen)?.text.isEmpty == true || screen.components(separatedBy: "\n").contains { $0.hasPrefix("❯") && $0.dropFirst().trimmingCharacters(in: .whitespaces).hasPrefix(text.prefix(14)) }
    return isSent ? .sent : .failed
}

func send(_ text: String, tty: String, over seen: String?, done: @escaping (Sending) -> Void) { inBackground({ deliver(text, tty, over: seen) }, then: done) }

// MARK: - Questions

/// Finds an open list of choices on a Terminal screen. It is read there because the transcript often gets it only afterwards.
func findQuestion(on screen: String) -> Question? {
    let lines = screen.components(separatedBy: "\n"), plain = lines.map { $0.trimmingCharacters(in: .whitespaces) }
    let option = { (line: String) in line.range(of: #"^(❯ )?\d\. "#, options: .regularExpression).map { String(line[$0.upperBound...]) } }
    guard let end = plain.lastIndex(where: { !$0.isEmpty }), plain[end].hasPrefix("Enter to select"),
          let first = plain[..<end].lastIndex(where: { option($0) != nil && $0.contains("1. ") }),
          let top = lines[..<first].lastIndex(where: { $0.hasPrefix("──────────") }), first > top + 1,
          let chat = plain[first..<end].last(where: { $0.hasSuffix(". Chat about this") }) else { return nil }
    let heads = plain[top + 1].components(separatedBy: CharacterSet(charactersIn: "←→☐☒✔")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "Submit" }
    var text = plain[(top + 2)..<first].filter { !$0.isEmpty }.joined(separator: " "), choices: [Question.Choice] = []
    for line in plain[first..<end] {
        if line.hasPrefix("─") || option(line)?.contains("Type something") == true { break }
        if let label = option(line) { choices.append(.init(label: label)) } else if !line.isEmpty { choices[choices.count - 1].about += (choices.last!.about.isEmpty ? "" : " ") + line }
    }
    // The return that comes with a typed number would also answer the next question, or tick one more box.
    if heads.count > 1 || choices.contains(where: { $0.label.hasPrefix("[") || $0.label.contains("│") }) {
        text += " (" + choices.map { $0.label.replacingOccurrences(of: #"^\[.\] "#, with: "", options: .regularExpression) }.joined(separator: " / ") + ")"
        if heads.count > 1 { text = "\(heads.count) questions: " + heads.joined(separator: ", ") + "\n" + text }
        choices = []
    }
    let key = String(chat.replacingOccurrences(of: "❯ ", with: "").prefix(1))
    return Question(text: text, choices: choices, list: .init(screen: lines[top...end].joined(separator: "\n"), chat: key))
}

/// Picks a choice by its number, counted from 1, if the list is still the one the user saw.
func choose(_ number: Int, in list: Question.List, tty: String, done: @escaping (Bool) -> Void) {
    inBackground({ run(typeText, tty, String(number), list.screen) != nil }, then: done)
}

/// Text for a Terminal: one line, without control characters.
func oneLine(_ text: String) -> String {
    text.components(separatedBy: .newlines).joined(separator: " ").filter { $0.asciiValue.map { $0 >= 32 && $0 != 127 } ?? true }.trimmingCharacters(in: .whitespaces)
}

/// Answers in the user's own words. Text typed into a list of choices is ignored and picks the highlighted one,
/// so the list is closed first with its own "Chat about this".
func answer(_ text: String, to question: Question, tty: String, over seen: String?, done: @escaping (Sending) -> Void) {
    inBackground({
        guard let list = question.list else { return deliver(oneLine(text), tty, over: seen) }
        guard run(typeText, tty, list.chat, list.screen) != nil else { return .failed }
        Thread.sleep(forTimeInterval: 1)
        return deliver("My answer: " + oneLine(text), tty, over: seen)
    }, then: done)
}

// MARK: - Permission prompts

struct Prompt: Equatable {
    /// What Claude wants to do, as shown to the user.
    var request: String
    /// The same part of the screen untouched, to recognise it again.
    var screen: String
}

/// Finds an open permission prompt on a Terminal screen. Only one where return means a plain, one-time "Yes",
/// and only when all of it fits in the window: nobody should approve what they cannot read.
func findPrompt(on screen: String) -> Prompt? {
    let lines = screen.components(separatedBy: "\n")
    // The prompt's own text is indented, so a rule from the first column can only be its top edge.
    guard let top = lines.lastIndex(where: { $0.hasPrefix("──────────") }),
          let yes = lines.lastIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "❯ 1. Yes" }), yes > top + 1,
          let end = lines.lastIndex(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("Esc to cancel") }), end > yes
    else { return nil }
    let request = lines[(top + 1)..<yes].map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { !$0.isEmpty && !$0.hasPrefix("╌╌╌") }.joined(separator: "\n")
    guard !request.isEmpty, request.count <= 600 else { return nil }
    return Prompt(request: request, screen: lines[top...end].joined(separator: "\n"))
}

func readScreen(tty: String) -> String? { run(readTab, tty) }

func approve(_ prompt: Prompt, tty: String, done: @escaping (Bool) -> Void) {
    inBackground({ run(pressReturn, tty, prompt.screen) != nil }, then: done)
}
