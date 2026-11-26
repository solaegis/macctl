import Foundation

public struct CommandResult: Sendable {
    public var status: Int32
    public var stdout: Data
    public var stderr: Data

    public init(status: Int32, stdout: Data, stderr: Data = Data()) {
        self.status = status
        self.stdout = stdout
        self.stderr = stderr
    }

    public init(status: Int32 = 0, stdout: String, stderr: String = "") {
        self.init(status: status, stdout: Data(stdout.utf8), stderr: Data(stderr.utf8))
    }

    public var stdoutText: String { String(decoding: stdout, as: UTF8.self) }
    public var stderrText: String { String(decoding: stderr, as: UTF8.self) }
}

/// Executes backing tools. Providers depend on this protocol rather than on
/// `Process` so they can be tested against recorded fixtures.
public protocol CommandRunner: Sendable {
    func run(_ tool: String, _ arguments: [String]) throws -> CommandResult
}

extension CommandRunner {
    /// Runs a tool and throws `toolFailed` on a non-zero exit status.
    public func checked(_ tool: String, _ arguments: [String]) throws -> CommandResult {
        let result = try run(tool, arguments)
        guard result.status == 0 else {
            let message = result.stderrText.isEmpty ? result.stdoutText : result.stderrText
            if message.contains("Operation not permitted") || message.contains("must be run as root") {
                throw MacCtlError.permissionDenied("\(tool) needs elevated privileges: \(message.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
            throw MacCtlError.toolFailed(tool: tool, status: result.status, message: message)
        }
        return result
    }

    /// Runs a tool that emits a property list on stdout and decodes it.
    public func plist(_ tool: String, _ arguments: [String]) throws -> Any {
        let result = try checked(tool, arguments)
        do {
            return try PropertyListSerialization.propertyList(from: result.stdout, format: nil)
        } catch {
            throw MacCtlError.parse(tool: tool, detail: "invalid property list")
        }
    }

    /// Runs a tool that emits JSON on stdout and decodes it.
    public func json(_ tool: String, _ arguments: [String]) throws -> Any {
        let result = try checked(tool, arguments)
        do {
            return try JSONSerialization.jsonObject(with: result.stdout)
        } catch {
            throw MacCtlError.parse(tool: tool, detail: "invalid JSON")
        }
    }
}

/// Runs real processes. Tools are resolved from the standard macOS system
/// locations first so a shadowing binary earlier in `PATH` cannot change
/// behaviour.
public struct ProcessRunner: CommandRunner {
    public var trace: (@Sendable (String) -> Void)?

    public init(trace: (@Sendable (String) -> Void)? = nil) {
        self.trace = trace
    }

    static let systemDirectories = [
        "/usr/bin", "/usr/sbin", "/bin", "/sbin", "/usr/libexec",
        "/opt/homebrew/bin", "/usr/local/bin",
    ]

    public static func locate(_ tool: String) -> String? {
        let fm = FileManager.default
        if tool.hasPrefix("/") { return fm.isExecutableFile(atPath: tool) ? tool : nil }
        let pathDirs = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        for dir in systemDirectories + pathDirs {
            let candidate = (dir as NSString).appendingPathComponent(tool)
            if fm.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    public func run(_ tool: String, _ arguments: [String]) throws -> CommandResult {
        guard let path = ProcessRunner.locate(tool) else { throw MacCtlError.toolNotFound(tool) }
        trace?("running: \(([path] + arguments).map(shellQuote).joined(separator: " "))")

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "C"
        environment["LANG"] = "C"
        process.environment = environment
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw MacCtlError.toolFailed(tool: tool, status: -1, message: error.localizedDescription)
        }

        // Drain stderr on another thread so a chatty tool cannot fill one pipe
        // while we block reading the other.
        let errBox = DataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global().async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()

        trace?("exit status: \(process.terminationStatus)")
        return CommandResult(status: process.terminationStatus, stdout: outData, stderr: errBox.data)
    }
}

private final class DataBox: @unchecked Sendable {
    var data = Data()
}

func shellQuote(_ s: String) -> String {
    let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_./=:@%+,"))
    if !s.isEmpty, s.unicodeScalars.allSatisfy(safe.contains) { return s }
    return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

/// A runner backed by canned responses, keyed by the full command line.
/// Used by the parser tests.
public struct StubRunner: CommandRunner {
    public var responses: [String: CommandResult]

    public init(_ responses: [String: CommandResult]) {
        self.responses = responses
    }

    public func run(_ tool: String, _ arguments: [String]) throws -> CommandResult {
        let key = ([tool] + arguments).joined(separator: " ")
        guard let response = responses[key] else {
            throw MacCtlError.toolNotFound("stub has no response for: \(key)")
        }
        return response
    }
}
