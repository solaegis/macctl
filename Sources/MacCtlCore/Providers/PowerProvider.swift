import Foundation

/// `macctl power ...`: pmset.
public enum PowerProvider {
    // MARK: settings

    public static func settings(_ runner: CommandRunner) throws -> Record {
        try parseSettings(runner.checked("pmset", ["-g"]).stdoutText)
    }

    static let noteRegex = Text.regex(#"^(.*?)\s*\((.*)\)\s*$"#)

    /// Parses the "Currently in use" block of `pmset -g`. Keys can contain
    /// spaces ("Sleep On Power Button 1"), so the value is the last token.
    public static func parseSettings(_ text: String) -> Record {
        var record = Record()
        var notes = Record()
        for line in Text.lines(text) {
            guard line.hasPrefix(" ") else { continue }
            var body = Text.trim(line)
            var note: String?
            if let groups = Text.match(noteRegex, body), let head = groups[1] {
                body = head
                note = groups[2]
            }
            guard let split = body.lastIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let key = Text.snakeCase(String(body[..<split]))
            let value = Text.trim(body[body.index(after: split)...])
            guard !key.isEmpty else { continue }
            record[key] = Text.number(value)
            if let note { notes[key] = .string(note) }
        }
        if !notes.isEmpty { record["notes"] = .object(notes) }
        return record
    }

    // MARK: schedule

    public static func schedule(_ runner: CommandRunner) throws -> [Record] {
        try parseSchedule(runner.checked("pmset", ["-g", "sched"]).stdoutText)
    }

    static let scheduledRegex = Text.regex(#"^\s*\[(\d+)\]\s+(\S+) at (\d{2}/\d{2}/\d{4} \d{2}:\d{2}:\d{2})(?: by '([^']*)')?(.*)$"#)
    static let repeatingRegex = Text.regex(#"^\s*(\S+) at (\d{1,2}:\d{2}(?:AM|PM)?) (.+)$"#)

    public static func parseSchedule(_ text: String) -> [Record] {
        var records: [Record] = []
        var section = ""
        let input = DateFormatter()
        input.locale = Locale(identifier: "en_US_POSIX")
        input.dateFormat = "MM/dd/yyyy HH:mm:ss"
        let output = DateFormatter()
        output.locale = Locale(identifier: "en_US_POSIX")
        output.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"

        for line in Text.lines(text) {
            let trimmed = Text.trim(line)
            if trimmed.hasSuffix(":") && !line.hasPrefix(" ") {
                section = trimmed.lowercased()
                continue
            }
            if let g = Text.match(scheduledRegex, line) {
                let raw = g[3] ?? ""
                let rest = g[5] ?? ""
                records.append([
                    "kind": "scheduled",
                    "index": g[1].flatMap { Int64($0) }.map(Value.int) ?? .null,
                    "event": Value(g[2]),
                    "time": .string(input.date(from: raw).map(output.string(from:)) ?? raw),
                    "owner": Value(g[4]),
                    "user_visible": .bool(rest.contains("User visible: true")),
                ])
            } else if section.hasPrefix("repeating"), let g = Text.match(repeatingRegex, line) {
                records.append([
                    "kind": "repeating",
                    "index": .null,
                    "event": Value(g[1]),
                    "time": Value(g[2]),
                    "owner": .null,
                    "user_visible": .null,
                    "days": Value(g[3].map(Text.trim)),
                ])
            }
        }
        return records
    }

    // MARK: assertions

    public static func assertions(_ runner: CommandRunner) throws -> [Record] {
        try parseAssertions(runner.checked("pmset", ["-g", "assertions"]).stdoutText)
    }

    static let assertionRegex = Text.regex(#"^\s*pid (\d+)\((.*?)\): \[(0x[0-9a-fA-F]+)\] (\d+:\d{2}:\d{2}) (\S+) named: "(.*)"\s*$"#)

    public static func parseAssertions(_ text: String) -> [Record] {
        var records: [Record] = []
        var inProcessSection = false
        var details: [String] = []

        func flushDetails() {
            guard !records.isEmpty, !details.isEmpty else { details = []; return }
            records[records.count - 1]["details"] = .array(details.map(Value.string))
            details = []
        }

        for line in Text.lines(text) {
            if line.hasPrefix("Listed by owning process") { inProcessSection = true; continue }
            if line.hasPrefix("Kernel Assertions") { flushDetails(); inProcessSection = false; continue }
            guard inProcessSection else { continue }
            if let g = Text.match(assertionRegex, line) {
                flushDetails()
                records.append([
                    "pid": g[1].flatMap { Int64($0) }.map(Value.int) ?? .null,
                    "process": Value(g[2]),
                    "id": Value(g[3]),
                    "age": Value(g[4]),
                    "type": Value(g[5]),
                    "name": Value(g[6]),
                    "details": [],
                ])
            } else if line.hasPrefix("\t") || line.hasPrefix("        ") {
                let detail = Text.trim(line)
                if !detail.isEmpty { details.append(detail) }
            }
        }
        flushDetails()
        return records
    }
}
