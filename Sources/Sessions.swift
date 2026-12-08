import Foundation

enum State: String, CaseIterable {
    case typing, thinking, waiting, stuck, failed, cutoff, stopped, done
}

/// One job inside a session, done by one member of the team.
struct TeamTask: Equatable {
    enum Kind { case asked, inLine, helper }
    var text: String
    var kind: Kind
    /// When it was given.
    var since: Date?
    /// What a helper is doing, because it works on its own.
    var doing: String?
}

struct Session {
    var id: String
    var project: String
    var task: String
    var state: State
    var detail: String
    var since: Date
    /// Set only when the Terminal is gone: the command that brings the session back.
    var resume: String?
    /// Set while it runs: the Terminal tab it lives in.
    var tty: String?
    /// How to get an interrupted session going again.
    var hint: String?
    /// Everything on the board.
    var tasks: [TeamTask] = []
    var isOver = false
    /// How many tools it used for this, and what came out of it once it is done.
    var steps = 0, summary: [String] = []
    /// On the second board, until the next task.
    var answers: [Answer] = []
    var items: [Keepsake] = []
    /// The name of the folder its transcript is in, and what the whole project used so far.
    var folder = ""
    var tokens: Tokens?
    /// Somebody for every task.
    var team: [TeamTask] { isOver ? [] : tasks }
    /// The permission prompt on its screen, when it can be answered from here.
    var prompt: Prompt?
    var question: Question?
}

let continueHint = "Cut off before it was done", resumeHint = "Closed before it was done"

/// One ~/.claude/sessions/<pid>.json file. Claude Code keeps these up to date itself.
struct Live: Decodable {
    var pid: Int32
    var sessionId: String
    var cwd: String
    var startedAt: Double
    var entrypoint: String?
    var status: String?
    var waitingFor: String?
    var statusUpdatedAt: Double?
}

let stuckAfter: TimeInterval = 5 * 60
let keepClosedFor: TimeInterval = 24 * 3600

// MARK: - Deciding the state

func toolPhrase(_ name: String) -> String {
    switch name {
    case "Bash": return "Running a command"
    case "Edit", "Write", "NotebookEdit": return "Writing code"
    case "Read": return "Reading files"
    case "Grep", "Glob", "ToolSearch": return "Searching files"
    case "Agent", "Task": return "Running agents"
    case "WebSearch", "WebFetch": return "Searching the web"
    default: return "Using " + (name.components(separatedBy: "__").last ?? name)
    }
}

func errorState(kind: String, text: String) -> (State, String) {
    let lower = text.lowercased()
    if kind == "rate_limit" {
        let reset = text.range(of: #"resets [^(·]+"#, options: .regularExpression).map { String(text[$0]).trimmingCharacters(in: .whitespaces) }
        return (.failed, reset.map { "Usage limit, " + $0 } ?? "Usage limit reached")
    }
    if lower.contains("went to sleep") || lower.contains("asleep") { return (.cutoff, "Cut off, Mac slept") }
    if ["connection", "reach the api", "internet", "timed out", "network", "econn", "enotfound"].contains(where: lower.contains) {
        return (.cutoff, "Cut off, no connection")
    }
    if kind == "server_error" || kind == "overloaded" || lower.contains("overloaded") { return (.cutoff, "Cut off, API error") }
    if kind.hasPrefix("oauth") || kind.hasPrefix("auth") { return (.failed, "Failed, account or login") }
    if kind.hasPrefix("billing") { return (.failed, "Failed, billing") }
    return (.failed, "Failed, see Terminal")
}

/// `quiet` is the time since anything was written. Returns nil for a closed session that finished properly.
func decide(_ event: Event, status: String?, waitingFor: String?, alive: Bool, quiet: TimeInterval) -> (State, String)? {
    if alive, status == "waiting" {
        if waitingFor == "dialog open" { return (.waiting, "Menu open in Terminal") }
        if waitingFor == "input needed" { return (.waiting, "Has a question") }
        if case .tool(let name) = event {
            if name == "AskUserQuestion" { return (.waiting, "Has a question") }
            if name == "ExitPlanMode" { return (.waiting, "Plan needs your OK") }
            return (.waiting, "Needs your OK: " + (name.components(separatedBy: "__").last ?? name))
        }
        return (.waiting, "Needs your OK")
    }
    switch event {
    case .error(let kind, let text) where status != "busy":
        return errorState(kind: kind, text: text)
    case .retrying(let n, let max, let serverError):
        let cause = serverError ? "API error" : "no connection"
        return (.cutoff, alive && status != "idle" ? "Retry \(n) of \(max), \(cause)" : "Cut off, \(cause)")
    case .interrupted where status != "busy":
        return (.stopped, alive ? "You stopped it" : "Stopped, Terminal closed")
    case .ended(let asks) where status != "busy":
        guard alive else { return nil }
        if asks { return (.waiting, "Asked you something") }
        return (.done, status == "shell" ? "Done, command still runs" : "Done")
    case .none where status != "busy":
        return alive ? (.done, "Ready for a task") : nil
    default:
        break
    }
    guard alive else { return (.stopped, "Terminal closed mid-task") }
    // The 5 seconds cover the moment between the transcript and the status file being written.
    if status == "idle" || status == "shell", quiet > 5 { return (.stopped, "Stopped mid-task") }
    if quiet > stuckAfter { return (.stuck, "Stuck? Nothing is moving") }
    if case .tool(let name) = event { return (.typing, toolPhrase(name)) }
    return (.thinking, "Thinking")
}

// MARK: - Finding sessions

func isRunning(_ live: Live) -> Bool {
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    guard proc_pidinfo(live.pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
    // A process younger than the file means the pid was reused after a crash or reboot.
    return Double(info.pbi_start_tvsec) <= live.startedAt / 1000 + 5
}

/// Literal, because a quote with an accent on it is another letter to Swift, but still a quote to the shell.
func shellQuote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: #"'\''"#, options: .literal) + "'" }

/// Nil when a name could type something else into Terminal: it is typed there, so a control character works like a key.
func openCommand(folder: String) -> String? {
    guard !folder.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else { return nil }
    return "cd \(shellQuote(folder)) && claude"
}

func resumeCommand(folder: String, id: String) -> String? {
    UUID(uuidString: id) == nil ? nil : openCommand(folder: folder).map { $0 + " --resume \(id)" }
}

/// What Claude Code calls a project's folder in ~/.claude/projects.
func storedName(_ path: String) -> String { path.replacingOccurrences(of: "[^A-Za-z0-9]", with: "-", options: .regularExpression) }

/// `claude --resume` only finds a session from its own project folder, and the folder name on disk is
/// that path with every symbol turned into "-". Claude may have moved into a subfolder since, so walk up.
func projectFolder(cwd: String, storedIn folder: String) -> String? {
    var url = URL(fileURLWithPath: cwd)
    while url.path != "/" {
        if storedName(url.path) == folder { return url.path }
        url.deleteLastPathComponent()
    }
    return nil
}

func projectName(_ path: String) -> String { path == NSHomeDirectory() ? "Home folder" : (path as NSString).lastPathComponent }

/// Where most projects are, for a new one.
func usualPlace(_ projects: [String]) -> String? {
    let places = projects.filter { $0 != NSHomeDirectory() }.map { ($0 as NSString).deletingLastPathComponent }
    return places.max { a, b in places.filter { $0 == a }.count < places.filter { $0 == b }.count }
}

final class Scanner {
    private let root: URL
    private let follower = Follower(), offices = Offices()
    private struct Asked { var since = Date.distantPast, tries = 0, read = Date.distantPast, prompt: Prompt?, question: Question? }
    private var asked: [String: Asked] = [:]

    init(root: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")) { self.root = root }

    private func contents(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey])) ?? []
    }

    private func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    /// Subagents still at work, by the description Claude gave them.
    private func helpers(_ files: [URL], now: Date) -> [TeamTask] {
        files.filter { $0.pathExtension == "jsonl" && now.timeIntervalSince(modified($0)) < stuckAfter }.compactMap { file in
            var doing: String?
            switch follower.transcript(file, isAgent: true).event {
            case .ended, .error, .interrupted: return nil
            case .tool(let name): doing = toolPhrase(name)
            default: break
            }
            let meta = (try? Data(contentsOf: file.deletingPathExtension().appendingPathExtension("meta.json")))
                .flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
            return TeamTask(text: meta?["description"] as? String ?? "Subagent", kind: .helper, since: try? file.resourceValues(forKeys: [.creationDateKey]).creationDate, doing: doing)
        }
    }

    /// The oldest transcript still around is the best guess at when a project began.
    private func began(_ folder: URL, now: Date) -> Date {
        contents(folder).filter { $0.pathExtension == "jsonl" }
            .compactMap { try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate }.min() ?? now
    }

    /// Looks at the Terminal once per permission prompt, with a few retries because the status can be ahead of the screen.
    /// A list of choices is looked at again now and then, because the user may be going through it there.
    private func asked(_ live: Live, since: Date, now: Date) -> Asked {
        guard live.status == "waiting", live.waitingFor == "permission prompt" || live.waitingFor == "input needed", let tab = tty(of: live.pid) else { return Asked() }
        var known = asked[live.sessionId] ?? Asked()
        if known.since != since { known = Asked(since: since) }
        let nothing = known.prompt == nil && known.question == nil
        if nothing && known.tries < 4 || live.waitingFor == "input needed" && now.timeIntervalSince(known.read) > 10 {
            let screen = readScreen(tty: tab) ?? ""
            known = Asked(since: since, tries: known.tries + 1, read: now, prompt: live.waitingFor == "permission prompt" ? findPrompt(on: screen) : nil,
                          question: live.waitingFor == "input needed" ? findQuestion(on: screen) : nil)
        }
        asked[live.sessionId] = known
        return known
    }

    /// Every folder Claude Code was used in, the latest first. A stored name cannot be turned back into a path, so that comes from a chat.
    func projects() -> [String] {
        contents(root.appendingPathComponent("projects")).compactMap { stored -> (folder: String, used: Date)? in
            let chats = contents(stored).filter { $0.pathExtension == "jsonl" }.map { (file: $0, used: modified($0)) }.sorted { $0.used > $1.used }
            guard let cwd = chats.lazy.compactMap({ self.cwd($0.file) }).first else { return nil }
            var isFolder: ObjCBool = false
            let folder = projectFolder(cwd: cwd, storedIn: stored.lastPathComponent) ?? cwd
            // Not the scratch folders and worktrees that tools make for themselves.
            guard FileManager.default.fileExists(atPath: folder, isDirectory: &isFolder), isFolder.boolValue,
                  !folder.hasPrefix("/private/"), !folder.contains("/Library/"), !folder.contains("/.") else { return nil }
            return (folder, chats[0].used)
        }.sorted { $0.used > $1.used }.map(\.folder)
    }

    /// Where a chat started. The first lines can be long, but a whole transcript can be hundreds of megabytes.
    private func cwd(_ chat: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: chat), let start = try? file.read(upToCount: 1 << 20) else { return nil }
        return start.split(separator: 10).lazy.filter { $0.range(of: Data("\"cwd\":".utf8)) != nil }
            .compactMap { (try? JSONSerialization.jsonObject(with: $0) as? [String: Any])?["cwd"] as? String }.first
    }

    func scan(now: Date = Date()) -> [Session] {
        let running = contents(root.appendingPathComponent("sessions"))
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Live.self, from: Data(contentsOf: $0)) }
            .filter(isRunning)
            .sorted { $0.startedAt < $1.startedAt }

        var files: [String: URL] = [:]
        for folder in contents(root.appendingPathComponent("projects")) {
            for file in contents(folder) where file.pathExtension == "jsonl" {
                files[file.deletingPathExtension().lastPathComponent] = file
            }
        }

        // Only sessions started in a terminal; background helpers (SDK, desktop app) have no desk here.
        var sessions = running.filter { $0.entrypoint == nil || $0.entrypoint == "cli" }.map { live -> Session in
            let file = files[live.sessionId]
            let t = file.map { follower.transcript($0) } ?? Transcript()
            let statusAt = Date(timeIntervalSince1970: (live.statusUpdatedAt ?? live.startedAt) / 1000)
            var last = max(t.at, statusAt)
            let agents = file.map { contents($0.deletingPathExtension().appendingPathComponent("subagents")) } ?? []
            last = max(last, agents.map(modified).max() ?? .distantPast)
            let (state, detail) = decide(t.event, status: live.status, waitingFor: live.waitingFor,
                                         alive: true, quiet: now.timeIntervalSince(last)) ?? (.done, "Done")
            let items = file.map { file -> [Keepsake] in
                let folder = file.deletingLastPathComponent()
                return offices.visit(folder.lastPathComponent, newestTask: t.newestTask, began: { began(folder, now: now) }, now: now)
            } ?? []
            let asked = asked(live, since: last, now: now), answers = state == .done || state == .waiting ? t.answers : []
            return Session(id: live.sessionId, project: projectName(live.cwd), task: t.title ?? "New session",
                           state: state, detail: detail, since: last, tty: tty(of: live.pid),
                           hint: live.status != "busy" && (state == .cutoff || state == .stopped) ? continueHint : nil,
                           tasks: (state == .done ? [] : t.jobs) + helpers(agents, now: now), isOver: t.event.isOver && live.status != "busy",
                           steps: t.steps, summary: state == .done ? t.summary.filter { line in !answers.contains { shortened($0.text, to: 130) == line } } : [], answers: answers, items: items, folder: file?.deletingLastPathComponent().lastPathComponent ?? storedName(live.cwd), prompt: asked.prompt,
                           question: asked.question ?? (state == .waiting && t.event == .ended(asksQuestion: true) && live.status != "waiting" ? t.question : nil))
        }

        let runningIDs = Set(running.map(\.sessionId))
        let closed = files.compactMap { id, file -> Session? in
            guard !runningIDs.contains(id), now.timeIntervalSince(modified(file)) < keepClosedFor else { return nil }
            let t = follower.transcript(file)
            guard t.entrypoint == "cli", now.timeIntervalSince(t.at) < keepClosedFor, let cwd = t.cwd,
                  let (state, detail) = decide(t.event, status: nil, waitingFor: nil, alive: false, quiet: 0) else { return nil }
            let folder = projectFolder(cwd: cwd, storedIn: file.deletingLastPathComponent().lastPathComponent) ?? cwd
            guard let command = resumeCommand(folder: folder, id: id) else { return nil }
            return Session(id: id, project: projectName(folder), task: t.title ?? "Untitled", state: state, detail: detail,
                           since: t.at, resume: command, hint: resumeHint,
                           tasks: t.jobs, items: offices.items(file.deletingLastPathComponent().lastPathComponent),
                           folder: file.deletingLastPathComponent().lastPathComponent)
        }
        sessions += closed.sorted { $0.since > $1.since }
        return sessions
    }
}
