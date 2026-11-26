import ArgumentParser
import Foundation
import MacCtlCore

enum Verbosity: String, ExpressibleByArgument, CaseIterable {
    case debug, info, warning, error, none

    var rank: Int {
        switch self {
        case .debug: return 0
        case .info: return 1
        case .warning: return 2
        case .error: return 3
        case .none: return 4
        }
    }
}

/// Flags every leaf command accepts, mirroring gcloud's global flags.
struct GlobalOptions: ParsableArguments {
    @Option(help: ArgumentHelp(
        "Output format: json, yaml, table, or value. Add a projection to pick fields, for example 'table(name,size_bytes)'.",
        valueName: "format"))
    var format: String?

    @Option(help: ArgumentHelp(
        "Filter list results, for example 'kind=apfs-volume mounted=true' or 'name~^com\\.apple'. Terms are ANDed.",
        valueName: "expression"))
    var filter: String?

    @Option(help: "Return at most this many list results (applied after --filter).")
    var limit: Int?

    @Option(help: "Use this named configuration instead of the active one for this command.")
    var configuration: String?

    @Option(help: "Log level for messages on stderr: debug, info, warning, error, none.")
    var verbosity: Verbosity?

    @Flag(name: [.customShort("q"), .long], help: "Disable prompts and informational messages.")
    var quiet = false

    @Flag(name: .customLong("no-color"), help: "Disable ANSI color in table output.")
    var noColor = false
}

/// Per-invocation state: resolved configuration, runner, and output options.
struct Context {
    let globals: GlobalOptions
    let store: ConfigStore
    let configurationName: String
    let verbosity: Verbosity
    let runner: CommandRunner

    init(globals: GlobalOptions) throws {
        self.globals = globals
        store = ConfigStore()
        configurationName = store.activeName(override: globals.configuration)
        if globals.configuration != nil, !store.exists(configurationName) {
            throw MacCtlError.notFound(kind: "configuration", name: configurationName)
        }
        let configured = store.resolve(try Properties.lookup("core/verbosity"), configuration: configurationName)
            .flatMap(Verbosity.init(rawValue:))
        verbosity = globals.verbosity ?? configured ?? .info
        if verbosity == .debug {
            runner = ProcessRunner(trace: { message in Context.writeStderr("DEBUG: \(message)") })
        } else {
            runner = ProcessRunner()
        }
    }

    func property(_ path: String) -> String? {
        guard let definition = try? Properties.lookup(path) else { return nil }
        return store.resolve(definition, configuration: configurationName)
    }

    func outputOptions(defaultFormat: FormatSpec.Kind) throws -> OutputOptions {
        let raw = globals.format ?? property("core/format")
        let format = try raw.map(FormatSpec.parse) ?? FormatSpec(kind: defaultFormat)
        let filter = try globals.filter.map(Filter.init)
        if let limit = globals.limit, limit < 0 {
            throw MacCtlError.invalidArgument("--limit must be zero or greater")
        }
        let colorDisabled = globals.noColor
            || property("core/disable_color") == "true"
            || ProcessInfo.processInfo.environment["NO_COLOR"] != nil
            || isatty(STDOUT_FILENO) == 0
        return OutputOptions(format: format, filter: filter, limit: globals.limit, color: !colorDisabled)
    }

    func list(_ records: [Record]) throws {
        let options = try outputOptions(defaultFormat: .table)
        let text = Renderer.renderList(records, options: options)
        FileHandle.standardOutput.write(Data(text.utf8))
        if text.isEmpty { info("Listed 0 items.") }
    }

    func describe(_ record: Record) throws {
        let options = try outputOptions(defaultFormat: .yaml)
        FileHandle.standardOutput.write(Data(Renderer.renderDescribe(record, options: options).utf8))
    }

    func info(_ message: String) {
        guard !globals.quiet, verbosity.rank <= Verbosity.info.rank else { return }
        Context.writeStderr(message)
    }

    func warning(_ message: String) {
        guard verbosity.rank <= Verbosity.warning.rank else { return }
        Context.writeStderr("WARNING: \(message)")
    }

    static func writeStderr(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}

/// A leaf command. Conformers implement `execute`; `run` wires up the
/// context and maps `MacCtlError` to a gcloud-style message and exit code.
protocol MacCtlCommand: ParsableCommand {
    var globals: GlobalOptions { get }
    func execute(_ ctx: Context) throws
}

extension MacCtlCommand {
    mutating func run() throws {
        do {
            try execute(try Context(globals: globals))
        } catch let error as MacCtlError {
            Context.writeStderr("ERROR: (\(Self.commandPath)) [\(error.category)] \(error)")
            if case .permissionDenied(let message) = error {
                if message.localizedCaseInsensitiveContains("Full Disk Access") {
                    Context.writeStderr("Hint: grant Full Disk Access in System Settings > Privacy & Security.")
                } else {
                    Context.writeStderr("Hint: re-run the command with sudo.")
                }
            }
            throw ExitCode(error.exitCode)
        }
    }

    /// gcloud-style dotted path such as `macctl.disk.volume.describe`,
    /// derived from the nesting of the command types.
    static var commandPath: String {
        let parts = String(reflecting: Self.self).split(separator: ".").dropFirst().map { part -> String in
            var name = String(part)
            for suffix in ["Group", "Command"] where name.hasSuffix(suffix) && name != suffix {
                name.removeLast(suffix.count)
            }
            return name.lowercased()
        }
        return (["macctl"] + parts).joined(separator: ".")
    }
}

/// The real user behind a `sudo` invocation, so `gui/UID` targets the
/// person's own session rather than root's.
func sessionUID() -> UInt32 {
    if getuid() == 0, let sudoUID = ProcessInfo.processInfo.environment["SUDO_UID"], let uid = UInt32(sudoUID) {
        return uid
    }
    return getuid()
}

func requireRoot(_ what: String) throws {
    guard getuid() == 0 else {
        throw MacCtlError.permissionDenied("\(what) needs root privileges")
    }
}
