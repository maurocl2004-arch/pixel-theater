import Foundation

struct Tokens: Codable, Equatable {
    /// By Claude, new to Claude, and the conversation so far, which Claude Code sends again with every step.
    var written = 0, read = 0, reread = 0

    /// Without what is sent again: that would be nearly everything and say little.
    var used: Int { written + read }
    var short: String { Tokens.short(used) }
    var explained: String { "\(Tokens.short(written)) written by Claude, \(Tokens.short(read)) read, \(Tokens.short(reread)) read again from its memory" }

    static func short(_ n: Int) -> String {
        n.formatted(.number.notation(.compactName).precision(.significantDigits(1...3)).locale(Locale(identifier: "en_US")))
    }

    static func + (a: Tokens, b: Tokens) -> Tokens { Tokens(written: a.written + b.written, read: a.read + b.read, reread: a.reread + b.reread) }
    static func - (a: Tokens, b: Tokens) -> Tokens { Tokens(written: a.written - b.written, read: a.read - b.read, reread: a.reread - b.reread) }
}

/// Counts every message in every transcript once, also after Claude Code has thrown the transcript away.
struct TokenBook: Codable {
    var projects: [String: Tokens] = [:]
    var names: [String: String] = [:]
    /// How far each file was read.
    var offsets: [String: UInt64] = [:]
    /// Copied and resumed sessions repeat old messages.
    /// shortcut: kept forever, about 30 bytes a message. Drop the oldest if the file ever gets slow to save.
    private var counted: Set<String> = []
    /// The message a file is in the middle of: it comes in several entries, with a growing count.
    private var open: [String: OpenMessage] = [:]
    private struct OpenMessage: Codable { var id: String, tokens: Tokens }

    var total: Tokens { projects.values.reduce(Tokens(), +) }
    /// Biggest first.
    var list: [String] {
        projects.filter { $0.value.used > 0 }.sorted { $0.value.used > $1.value.used }.map { "\(names[$0.key] ?? $0.key): \($0.value.short) tokens" }
    }

    mutating func read(_ line: Data, file: String, project: String) {
        guard line.range(of: Data(#""usage""#.utf8)) != nil,
              let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any], entry["type"] as? String == "assistant",
              let message = entry["message"] as? [String: Any], let id = message["id"] as? String, let usage = message["usage"] as? [String: Any] else { return }
        let count = { (key: String) in usage[key] as? Int ?? 0 }
        let tokens = Tokens(written: count("output_tokens"), read: count("input_tokens") + count("cache_creation_input_tokens"), reread: count("cache_read_input_tokens"))
        let before: Tokens
        if let message = open[file], message.id == id { before = message.tokens } else {
            guard counted.insert(id).inserted else { return }
            before = Tokens()
        }
        open[file] = OpenMessage(id: id, tokens: tokens)
        projects[project] = (projects[project] ?? Tokens()) + tokens - before
        if names[project] == nil, let cwd = entry["cwd"] as? String {
            names[project] = projectFolder(cwd: cwd, storedIn: project).map(projectName)
        }
    }
}

final class TokenCounter {
    private let projects = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects").resolvingSymlinksInPath()
    private let store = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("PixelTheater/tokens.json")
    private var book: TokenBook, saved = Date.distantPast

    init() { book = (try? Data(contentsOf: store)).flatMap { try? JSONDecoder().decode(TokenBook.self, from: $0) } ?? TokenBook() }

    /// Reads what was added since the last time. The very first time that is everything, which takes a few seconds.
    func count() -> TokenBook {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .creationDateKey]
        let files = (FileManager.default.enumerator(at: projects, includingPropertiesForKeys: Array(keys))?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "jsonl" }
            .compactMap { url in (try? url.resourceValues(forKeys: keys)).map { (url: url, size: UInt64($0.fileSize ?? 0), born: $0.creationDate ?? .distantPast) } }
        var changed = false
        // Oldest first, so a copied message counts for the project it came from.
        for file in files.filter({ $0.size != book.offsets[$0.url.path] }).sorted(by: { $0.born < $1.born }) {
            changed = read(file.url, size: file.size) || changed
        }
        // The counts and how far was read are saved together, so a crash in between costs nothing.
        if changed, Date().timeIntervalSince(saved) > 60 {
            saved = Date()
            try? FileManager.default.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? JSONEncoder().encode(book).write(to: store, options: .atomic)
        }
        return book
    }

    private func read(_ url: URL, size: UInt64) -> Bool {
        let path = url.path, start = book.offsets[path].map { $0 > size ? 0 : $0 } ?? 0
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        let newline = UInt8(ascii: "\n"), project = url.pathComponents[projects.pathComponents.count]
        // A line still being written has no newline yet; it stays for the next time.
        guard (try? file.seek(toOffset: start)) != nil, let data = try? file.readToEnd(), let end = data.lastIndex(of: newline) else { return false }
        for line in data[...end].split(separator: newline) { autoreleasepool { book.read(line, file: path, project: project) } }
        book.offsets[path] = start + UInt64(end - data.startIndex) + 1
        return true
    }
}
