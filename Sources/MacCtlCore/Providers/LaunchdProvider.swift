import Foundation

/// `macctl service ...`: launchctl.
public enum LaunchdProvider {
    public enum Domain: Sendable {
        case gui(uid: UInt32)
        case system

        public var target: String {
            switch self {
            case .gui(let uid): return "gui/\(uid)"
            case .system: return "system"
            }
        }
    }

    // MARK: list

    /// `launchctl list` shows the caller's domain: the GUI session for a
    /// normal user and the system domain when run as root.
    public static func list(_ runner: CommandRunner) throws -> [Record] {
        try parseList(runner.checked("launchctl", ["list"]).stdoutText)
    }

    public static func parseList(_ text: String) -> [Record] {
        Text.lines(text).dropFirst().compactMap { line in
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 3 else { return nil }
            let pid = Int64(parts[0])
            return [
                "label": .string(parts[2...].joined(separator: "\t")),
                "pid": Value(pid),
                "running": .bool(pid != nil),
                "last_exit_status": Int64(parts[1]).map(Value.int) ?? .null,
            ]
        }
    }

    // MARK: describe

    public static func describe(_ runner: CommandRunner, domain: Domain, label: String) throws -> Record {
        let target = "\(domain.target)/\(label)"
        let result = try runner.run("launchctl", ["print", target])
        if result.status != 0 {
            let message = result.stderrText + result.stdoutText
            if message.contains("Could not find service") || result.status == 113 {
                throw MacCtlError.notFound(kind: "service", name: target)
            }
            throw MacCtlError.toolFailed(tool: "launchctl", status: result.status, message: message)
        }
        var record: Record = ["label": .string(label), "target": .string(target)]
        for field in parsePrint(result.stdoutText).fields { record[field.key] = field.value }
        return record
    }

    /// Parses the brace-delimited `launchctl print` format into nested
    /// records. Entries are `key = value` or `key => value`; blocks are
    /// `key = {` ... `}`; bare lines become `line: true`.
    public static func parsePrint(_ text: String) -> Record {
        var stack: [(key: String, record: Record)] = [("", Record())]
        var sawRoot = false

        for line in Text.lines(text) {
            let trimmed = Text.trim(line)
            if trimmed.isEmpty { continue }
            if trimmed == "}" {
                guard stack.count > 1 else { continue }
                let finished = stack.removeLast()
                stack[stack.count - 1].record[finished.key] = .object(finished.record)
                continue
            }
            if trimmed.hasSuffix("= {") || trimmed.hasSuffix("=> {") {
                let key = Text.trim(trimmed.dropLast(trimmed.hasSuffix("=> {") ? 4 : 3))
                if stack.count == 1 && !sawRoot && key.contains("/") {
                    // The outer "gui/501/label = {" wrapper: flatten it.
                    sawRoot = true
                    continue
                }
                stack.append((normalize(key, parent: stack[stack.count - 1].key), Record()))
                continue
            }
            let pair = Text.keyValue(trimmed, separator: " => ") ?? Text.keyValue(trimmed, separator: " = ")
            if let (key, value) = pair {
                let field = normalize(key, parent: stack[stack.count - 1].key)
                stack[stack.count - 1].record[field] = Text.number(value)
            } else {
                stack[stack.count - 1].record[trimmed] = .bool(true)
            }
        }
        while stack.count > 1 {
            let finished = stack.removeLast()
            stack[stack.count - 1].record[finished.key] = .object(finished.record)
        }
        return stack[0].record
    }

    /// launchd's own keys ("active count") become snake_case. Keys inside
    /// environment blocks, quoted names, and dotted names (Mach services,
    /// endpoints) are data, so they are kept verbatim.
    static func normalize(_ key: String, parent: String) -> String {
        if parent.contains("environment") || key.hasPrefix("\"") || key.contains(".") {
            return key.replacingOccurrences(of: "\"", with: "")
        }
        return Text.snakeCase(key)
    }
}
