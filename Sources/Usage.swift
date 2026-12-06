import Foundation

/// How much of the plan's limits is used, as Claude Code itself says it.
struct Usage: Equatable {
    struct Limit: Equatable { var percent: Int, resets: String }
    var session: Limit?, week: Limit?

    init(_ text: String) {
        func limit(_ name: String) -> Limit? {
            guard let match = try? Regex("Current \(name): (\\d+)% used(?: · resets ([^(\\n]*))?").firstMatch(in: text),
                  let percent = match.output[1].substring.flatMap({ Int($0) }) else { return nil }
            return Limit(percent: percent, resets: (match.output[2].substring.map(String.init) ?? "").trimmingCharacters(in: .whitespaces))
        }
        session = limit("session")
        week = limit("week \\(all models\\)")
    }

    /// Asks `claude` for its /usage page. That uses no tokens and leaves no session behind. Blocks for a few seconds.
    static func ask() -> Usage? {
        let places = [NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        guard let claude = places.first(where: FileManager.default.isExecutableFile) else { return nil }
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: claude)
        process.arguments = ["-p", "/usage", "--no-session-persistence", "--safe-mode"]
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        // Without a connection it could hang.
        DispatchQueue.global().asyncAfter(deadline: .now() + 40) { if process.isRunning { process.terminate() } }
        let usage = Usage(String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
        return usage.session == nil && usage.week == nil ? nil : usage
    }
}
