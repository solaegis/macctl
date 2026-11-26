import Foundation

/// Maps Focus `mode_identifier` values (and the reserved `clear` key) to
/// Shortcuts UUIDs for `shortcuts run`. Stored as a flat key=value file under
/// the macctl config directory.
public struct FocusShortcutStore: Sendable {
    public static let clearKey = "clear"

    public let fileURL: URL

    public init(directory: URL? = nil, environment: [String: String] = ProcessInfo.processInfo.environment) {
        let root: URL
        if let directory {
            root = directory
        } else if let custom = environment["MACCTL_CONFIG_DIR"], !custom.isEmpty {
            root = URL(fileURLWithPath: custom)
        } else if let xdg = environment["XDG_CONFIG_HOME"], !xdg.isEmpty {
            root = URL(fileURLWithPath: xdg).appendingPathComponent("macctl")
        } else {
            root = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config/macctl")
        }
        self.fileURL = root.appendingPathComponent("focus_shortcuts")
    }

    public func list() throws -> [Record] {
        let map = try load()
        return map.keys.sorted().map { key in
            Record([
                ("mode_identifier", .string(key)),
                ("shortcut_uuid", .string(map[key]!)),
            ])
        }
    }

    /// Returns the Shortcuts UUID for a mode identifier or `clear`.
    public func uuid(for modeIdentifier: String) throws -> String {
        let map = try load()
        guard let uuid = map[modeIdentifier], !uuid.isEmpty else {
            throw MacCtlError.config(
                "no shortcut mapped for '\(modeIdentifier)'; run 'macctl focus shortcut set \(modeIdentifier) <uuid>' (see 'shortcuts list --show-identifiers')")
        }
        return uuid
    }

    public func set(_ modeIdentifier: String, uuid: String) throws {
        let key = Text.trim(modeIdentifier)
        let value = Text.trim(uuid)
        guard !key.isEmpty else {
            throw MacCtlError.invalidArgument("mode identifier must not be empty")
        }
        guard Self.isPlausibleUUID(value) else {
            throw MacCtlError.invalidArgument(
                "shortcut uuid looks invalid: '\(value)' (use a UUID from 'shortcuts list --show-identifiers')")
        }
        var map = try load()
        map[key] = value
        try save(map)
    }

    public func unset(_ modeIdentifier: String) throws {
        var map = try load()
        guard map.removeValue(forKey: modeIdentifier) != nil else {
            throw MacCtlError.notFound(kind: "focus shortcut", name: modeIdentifier)
        }
        try save(map)
    }

    // MARK: persistence

    func load() throws -> [String: String] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [:] }
        let text = try String(contentsOf: fileURL, encoding: .utf8)
        var result: [String: String] = [:]
        for (index, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") { continue }
            guard let eq = line.firstIndex(of: "=") else {
                throw MacCtlError.config("\(fileURL.path):\(index + 1): expected 'key = value'")
            }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else {
                throw MacCtlError.config("\(fileURL.path):\(index + 1): empty key")
            }
            result[key] = value
        }
        return result
    }

    func save(_ map: [String: String]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        var lines = ["# mode_identifier = shortcuts-uuid", "# reserved key '\(Self.clearKey)' turns Focus off", ""]
        for key in map.keys.sorted() {
            lines.append("\(key) = \(map[key]!)")
        }
        lines.append("")
        try Data(lines.joined(separator: "\n").utf8).write(to: fileURL, options: .atomic)
    }

    static func isPlausibleUUID(_ value: String) -> Bool {
        let pattern = #"^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$"#
        return value.range(of: pattern, options: .regularExpression) != nil
    }
}
