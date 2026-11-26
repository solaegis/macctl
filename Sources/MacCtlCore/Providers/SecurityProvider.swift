import Foundation

/// `macctl security ...`: spctl, codesign, fdesetup, csrutil, security.
public enum SecurityProvider {
    // MARK: gatekeeper

    public static func gatekeeper(_ runner: CommandRunner) throws -> Record {
        let result = try runner.run("spctl", ["--status"])
        return parseGatekeeper(result.stdoutText + result.stderrText)
    }

    public static func parseGatekeeper(_ text: String) -> Record {
        let status = Text.trim(text)
        return [
            "enabled": .bool(status.contains("enabled")),
            "status": .string(status),
        ]
    }

    public enum AssessmentType: String, Sendable, CaseIterable {
        case execute, install, open
    }

    public static func assess(_ runner: CommandRunner, path: String, type: AssessmentType) throws -> Record {
        guard FileManager.default.fileExists(atPath: path) else {
            throw MacCtlError.notFound(kind: "path", name: path)
        }
        var args = ["--assess", "--type", type.rawValue, "-vv"]
        if type == .open { args += ["--context", "context:primary-signature"] }
        let result = try runner.run("spctl", args + [path])
        return parseAssessment(result.stderrText + result.stdoutText, path: path, status: result.status)
    }

    public static func parseAssessment(_ text: String, path: String, status: Int32) -> Record {
        var record: Record = [
            "path": .string(path),
            "accepted": .bool(status == 0),
            "result": .null,
            "source": .null,
            "origin": .null,
        ]
        for line in Text.lines(text).map(Text.trim) where !line.isEmpty {
            if line.hasPrefix(path + ":") {
                record["result"] = .string(Text.trim(line.dropFirst(path.count + 1)))
            } else if let (key, value) = Text.keyValue(line, separator: "=") {
                record[Text.snakeCase(key)] = .string(value)
            }
        }
        return record
    }

    // MARK: signature

    public static func signature(_ runner: CommandRunner, path: String) throws -> Record {
        guard FileManager.default.fileExists(atPath: path) else {
            throw MacCtlError.notFound(kind: "path", name: path)
        }
        let display = try runner.run("codesign", ["-dvv", path])
        var record = parseSignature(display.stderrText + display.stdoutText, path: path, status: display.status)
        if record["signed"] == .bool(true) {
            let verify = try runner.run("codesign", ["--verify", "--strict", path])
            record["valid"] = .bool(verify.status == 0)
            let message = Text.trim(verify.stderrText)
            record["verify_message"] = message.isEmpty ? .null : .string(message)
        }
        return record
    }

    static let flagsRegex = Text.regex(#"flags=(0x[0-9a-fA-F]+)\(([^)]*)\)"#)

    public static func parseSignature(_ text: String, path: String, status: Int32) -> Record {
        if text.contains("is not signed at all") || status != 0 {
            return [
                "path": .string(path),
                "signed": false,
                "message": .string(Text.trim(text)),
            ]
        }
        var record: Record = [
            "path": .string(path),
            "signed": true,
            "identifier": .null,
            "format": .null,
            "team_identifier": .null,
            "authorities": [],
            "ad_hoc": false,
            "hardened_runtime": false,
            "flags": .null,
        ]
        var authorities: [Value] = []
        for line in Text.lines(text).map(Text.trim) {
            guard let (key, value) = Text.keyValue(line, separator: "=") else { continue }
            switch key {
            case "Executable": record["executable"] = .string(value)
            case "Identifier": record["identifier"] = .string(value)
            case "Format": record["format"] = .string(value)
            case "TeamIdentifier": record["team_identifier"] = value == "not set" ? .null : .string(value)
            case "Authority": if value != "(unavailable)" { authorities.append(.string(value)) }
            case "Signature": if value == "adhoc" { record["ad_hoc"] = true }
            case "Timestamp", "Signed Time": record["signed_at"] = .string(value)
            case "Runtime Version": record["runtime_version"] = .string(value)
            case "Platform identifier": record["platform_identifier"] = Text.number(value)
            case "CodeDirectory v":
                if let g = Text.match(flagsRegex, line), let flags = g[2] {
                    record["flags"] = .string(flags)
                    record["hardened_runtime"] = .bool(flags.contains("runtime"))
                    if flags.contains("adhoc") { record["ad_hoc"] = true }
                }
            default: break
            }
        }
        record["authorities"] = .array(authorities)
        return record
    }

    // MARK: filevault

    public static func fileVault(_ runner: CommandRunner) throws -> Record {
        let result = try runner.run("fdesetup", ["status"])
        let text = result.stdoutText + result.stderrText
        if result.status != 0 {
            throw MacCtlError.toolFailed(tool: "fdesetup", status: result.status, message: text)
        }
        return parseFileVault(text)
    }

    public static func parseFileVault(_ text: String) -> Record {
        let lines = Text.lines(text).map(Text.trim).filter { !$0.isEmpty }
        let joined = lines.joined(separator: " ")
        var state = "unknown"
        if joined.contains("FileVault is On") { state = "on" }
        if joined.contains("FileVault is Off") { state = "off" }
        if joined.contains("Encryption in progress") { state = "encrypting" }
        if joined.contains("Decryption in progress") { state = "decrypting" }
        var percent: Value = .null
        if let range = joined.range(of: #"Percent completed = (\d+)"#, options: .regularExpression) {
            percent = Text.number(String(joined[range].split(separator: "=").last.map(Text.trim) ?? ""))
        }
        return [
            "enabled": .bool(state == "on" || state == "encrypting"),
            "state": .string(state),
            "percent_complete": percent,
            "status": .array(lines.map(Value.string)),
        ]
    }

    // MARK: sip

    public static func sip(_ runner: CommandRunner) throws -> Record {
        try parseSIP(runner.checked("csrutil", ["status"]).stdoutText)
    }

    public static func parseSIP(_ text: String) -> Record {
        let lines = Text.lines(text).map(Text.trim).filter { !$0.isEmpty }
        let first = lines.first ?? ""
        let custom = first.contains("unknown") || lines.count > 1
        var record: Record = [
            "enabled": .bool(first.contains("status: enabled")),
            "custom_configuration": .bool(custom),
            "status": .string(first),
        ]
        var protections = Record()
        for line in lines.dropFirst() {
            if let (key, value) = Text.keyValue(line, separator: ":"), value == "enabled" || value == "disabled" {
                protections[Text.snakeCase(key)] = .bool(value == "enabled")
            }
        }
        if !protections.isEmpty { record["protections"] = .object(protections) }
        return record
    }

    // MARK: code-signing identities

    public static func identities(_ runner: CommandRunner) throws -> [Record] {
        try parseIdentities(runner.checked("security", ["find-identity", "-p", "codesigning", "-v"]).stdoutText)
    }

    static let identityRegex = Text.regex(#"^\s*(\d+)\)\s+([0-9A-F]{40})\s+"(.*)"\s*(\(.*\))?\s*$"#)

    public static func parseIdentities(_ text: String) -> [Record] {
        Text.lines(text).compactMap { line in
            guard let g = Text.match(identityRegex, line) else { return nil }
            return [
                "index": g[1].flatMap { Int64($0) }.map(Value.int) ?? .null,
                "sha1": Value(g[2]),
                "name": Value(g[3]),
                "valid": .bool(g[4] == nil),
                "problem": Value(g[4].map { String($0.dropFirst().dropLast()) }),
            ]
        }
    }
}
