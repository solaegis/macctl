import Foundation

/// Every failure macctl reports maps to one of these categories, so scripts
/// can branch on the exit code instead of parsing a backing tool's stderr.
public enum MacCtlError: Error, Sendable, CustomStringConvertible, Equatable {
    case invalidArgument(String)
    case notFound(kind: String, name: String)
    case permissionDenied(String)
    case toolNotFound(String)
    case toolFailed(tool: String, status: Int32, message: String)
    case parse(tool: String, detail: String)
    case config(String)

    public var exitCode: Int32 {
        switch self {
        case .invalidArgument: return 2
        case .notFound: return 3
        case .permissionDenied: return 4
        case .toolNotFound, .toolFailed: return 5
        case .parse: return 6
        case .config: return 7
        }
    }

    public var category: String {
        switch self {
        case .invalidArgument: return "invalid-argument"
        case .notFound: return "not-found"
        case .permissionDenied: return "permission-denied"
        case .toolNotFound: return "tool-not-found"
        case .toolFailed: return "tool-failed"
        case .parse: return "parse-error"
        case .config: return "config-error"
        }
    }

    public var description: String {
        switch self {
        case .invalidArgument(let message):
            return message
        case .notFound(let kind, let name):
            return "\(kind) '\(name)' was not found"
        case .permissionDenied(let message):
            return message
        case .toolNotFound(let tool):
            return "required tool '\(tool)' was not found on this system"
        case .toolFailed(let tool, let status, let message):
            let detail = message.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(tool) exited with status \(status)" + (detail.isEmpty ? "" : ": \(detail)")
        case .parse(let tool, let detail):
            return "could not parse output of \(tool): \(detail)"
        case .config(let message):
            return message
        }
    }
}
