import Foundation

/// A property macctl understands, addressed as `section/name` (gcloud style).
/// A bare name such as `format` means `core/format`.
public struct PropertyDefinition: Sendable {
    public var section: String
    public var name: String
    public var help: String
    public var allowed: [String]?

    public var path: String { "\(section)/\(name)" }

    /// `MACCTL_CORE_FORMAT` overrides `core/format`, and so on.
    public var environmentVariable: String {
        "MACCTL_\(section.uppercased())_\(name.uppercased())"
    }
}

public enum Properties {
    public static let all: [PropertyDefinition] = [
        .init(section: "core", name: "format", help: "Default output format for every command (json, yaml, table, value).",
              allowed: FormatSpec.Kind.allCases.map(\.rawValue)),
        .init(section: "core", name: "verbosity", help: "Default log level: debug, info, warning, error, none.",
              allowed: ["debug", "info", "warning", "error", "none"]),
        .init(section: "core", name: "disable_color", help: "Set to true to disable ANSI color in table output.",
              allowed: ["true", "false"]),
        .init(section: "network", name: "default_service", help: "Network service used when a network command omits SERVICE (for example Wi-Fi).",
              allowed: nil),
        .init(section: "privilege", name: "mode", help: "How privileged verbs elevate. Only sudo is available in this release.",
              allowed: ["sudo"]),
    ]

    /// Resolves `section/name`, or a bare `name` that is in `core` or is
    /// unique across sections.
    public static func lookup(_ raw: String) throws -> PropertyDefinition {
        var match = all.first(where: { $0.path == raw })
        if match == nil, !raw.contains("/") {
            let byName = all.filter { $0.name == raw }
            match = byName.first(where: { $0.section == "core" }) ?? (byName.count == 1 ? byName[0] : nil)
        }
        guard let definition = match else {
            let known = all.map(\.path).joined(separator: ", ")
            throw MacCtlError.invalidArgument("unknown property '\(raw)' (known properties: \(known))")
        }
        return definition
    }
}

/// Named configurations stored on disk, modelled on `~/.config/gcloud`:
///
///     ~/.config/macctl/active_config             name of the active configuration
///     ~/.config/macctl/configurations/config_NAME INI file of properties
///
/// The directory can be moved with `MACCTL_CONFIG_DIR` (or `XDG_CONFIG_HOME`).
public struct ConfigStore: Sendable {
    public let directory: URL
    let environment: [String: String]

    public init(directory: URL? = nil, environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.environment = environment
        if let directory {
            self.directory = directory
        } else if let custom = environment["MACCTL_CONFIG_DIR"], !custom.isEmpty {
            self.directory = URL(fileURLWithPath: custom)
        } else if let xdg = environment["XDG_CONFIG_HOME"], !xdg.isEmpty {
            self.directory = URL(fileURLWithPath: xdg).appendingPathComponent("macctl")
        } else {
            self.directory = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config/macctl")
        }
    }

    var configurationsDirectory: URL { directory.appendingPathComponent("configurations") }
    var activeFile: URL { directory.appendingPathComponent("active_config") }

    func file(for name: String) -> URL {
        configurationsDirectory.appendingPathComponent("config_\(name)")
    }

    public static func validateName(_ name: String) throws {
        let allowed = CharacterSet.lowercaseLetters.union(.decimalDigits).union(CharacterSet(charactersIn: "-"))
        guard !name.isEmpty, name.first!.isLetter, name.unicodeScalars.allSatisfy(allowed.contains) else {
            throw MacCtlError.invalidArgument("configuration names must start with a lowercase letter and contain only lowercase letters, digits, and hyphens: '\(name)'")
        }
    }

    /// The active configuration: `--configuration`, then
    /// `MACCTL_ACTIVE_CONFIG`, then the `active_config` file, then `default`.
    public func activeName(override: String? = nil) -> String {
        if let override, !override.isEmpty { return override }
        if let env = environment["MACCTL_ACTIVE_CONFIG"], !env.isEmpty { return env }
        if let text = try? String(contentsOf: activeFile, encoding: .utf8) {
            let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty { return name }
        }
        return "default"
    }

    public func list() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: configurationsDirectory.path)) ?? []
        var result = names.filter { $0.hasPrefix("config_") }.map { String($0.dropFirst("config_".count)) }
        if !result.contains("default") { result.append("default") }
        return result.sorted()
    }

    public func exists(_ name: String) -> Bool {
        name == "default" || FileManager.default.fileExists(atPath: file(for: name).path)
    }

    public func create(_ name: String) throws {
        try ConfigStore.validateName(name)
        guard !FileManager.default.fileExists(atPath: file(for: name).path) else {
            throw MacCtlError.config("configuration '\(name)' already exists")
        }
        try write([:], to: name)
    }

    public func activate(_ name: String) throws {
        guard exists(name) else { throw MacCtlError.notFound(kind: "configuration", name: name) }
        try ensureDirectory(directory)
        try Data((name + "\n").utf8).write(to: activeFile, options: .atomic)
    }

    public func delete(_ name: String) throws {
        guard name != "default" else { throw MacCtlError.config("the default configuration cannot be deleted") }
        guard exists(name) else { throw MacCtlError.notFound(kind: "configuration", name: name) }
        guard activeName() != name else {
            throw MacCtlError.config("configuration '\(name)' is active; activate another configuration first")
        }
        try FileManager.default.removeItem(at: file(for: name))
    }

    /// Properties stored in a configuration file, keyed by `section/name`.
    public func properties(of name: String) throws -> [String: String] {
        let url = file(for: name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            if name == "default" { return [:] }
            throw MacCtlError.notFound(kind: "configuration", name: name)
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        return try INI.parse(text, source: url.path)
    }

    public func set(_ property: PropertyDefinition, _ value: String, in name: String) throws {
        if let allowed = property.allowed, !allowed.contains(value) {
            throw MacCtlError.invalidArgument("invalid value '\(value)' for \(property.path) (allowed: \(allowed.joined(separator: ", ")))")
        }
        var props = try properties(of: name)
        props[property.path] = value
        try write(props, to: name)
    }

    public func unset(_ property: PropertyDefinition, in name: String) throws {
        var props = try properties(of: name)
        props[property.path] = nil
        try write(props, to: name)
    }

    /// Resolves a property value: environment variable, then the active
    /// configuration file. Returns nil when unset.
    public func resolve(_ property: PropertyDefinition, configuration: String) -> String? {
        if let env = environment[property.environmentVariable], !env.isEmpty { return env }
        return (try? properties(of: configuration))?[property.path]
    }

    func write(_ props: [String: String], to name: String) throws {
        try ensureDirectory(configurationsDirectory)
        try Data(INI.render(props).utf8).write(to: file(for: name), options: .atomic)
    }

    func ensureDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}

/// Minimal INI reader and writer for configuration files.
enum INI {
    static func parse(_ text: String, source: String) throws -> [String: String] {
        var section = "core"
        var result: [String: String] = [:]
        for (index, rawLine) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let eq = line.firstIndex(of: "=") else {
                throw MacCtlError.config("\(source):\(index + 1): expected 'key = value'")
            }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            result["\(section)/\(key)"] = value
        }
        return result
    }

    static func render(_ props: [String: String]) -> String {
        var sections: [String: [(String, String)]] = [:]
        for (path, value) in props {
            let parts = path.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            sections[parts[0], default: []].append((parts[1], value))
        }
        var out = ""
        for section in sections.keys.sorted() {
            out += "[\(section)]\n"
            for (key, value) in sections[section]!.sorted(by: { $0.0 < $1.0 }) {
                out += "\(key) = \(value)\n"
            }
            out += "\n"
        }
        return out
    }
}
