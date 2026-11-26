import Foundation

/// Disk-backed Focus restore stack. Entries are oldest-first; restore pops the last entry.
public struct FocusStackStore: Sendable {
    public let fileURL: URL

    public init(directory: URL? = nil, environment: [String: String] = ProcessInfo.processInfo.environment) {
        let root: URL
        if let directory {
            root = directory
        } else if let custom = environment["MACCTL_STATE_DIR"], !custom.isEmpty {
            root = URL(fileURLWithPath: custom)
        } else if let xdg = environment["XDG_DATA_HOME"], !xdg.isEmpty {
            root = URL(fileURLWithPath: xdg).appendingPathComponent("macctl")
        } else {
            root = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".local/share/macctl")
        }
        self.fileURL = root.appendingPathComponent("focus_stack.json")
    }

    /// Oldest-first list for `focus stack list`.
    public func list() throws -> [Record] {
        try load().enumerated().map { index, entry in
            return Record([
                ("index", .int(Int64(index))),
                ("mode_identifier", entry.modeIdentifier.map(Value.string) ?? .null),
                ("pushed_at", .string(entry.pushedAt)),
            ])
        }
    }

    public func push(modeIdentifier: String?, at date: Date = Date()) throws {
        var entries = try load()
        entries.append(Entry(modeIdentifier: modeIdentifier, pushedAt: Self.format(date)))
        try save(entries)
    }

    /// Pops the newest entry. Throws when the stack is empty.
    public func pop() throws -> String? {
        var entries = try load()
        guard let entry = entries.popLast() else {
            throw MacCtlError.notFound(kind: "focus stack entry", name: "top")
        }
        try save(entries)
        return entry.modeIdentifier
    }

    public var isEmpty: Bool {
        (try? load().isEmpty) ?? true
    }

    // MARK: persistence

    struct Entry: Equatable {
        var modeIdentifier: String?
        var pushedAt: String
    }

    func load() throws -> [Entry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw MacCtlError.config("cannot read focus stack at \(fileURL.path): \(error.localizedDescription)")
        }
        guard let root = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw MacCtlError.config("focus stack at \(fileURL.path) is not a JSON array")
        }
        return root.map { item in
            let mode: String?
            if item["mode_identifier"] is NSNull {
                mode = nil
            } else {
                mode = item["mode_identifier"] as? String
            }
            let pushed = (item["pushed_at"] as? String) ?? ""
            return Entry(modeIdentifier: mode, pushedAt: pushed)
        }
    }

    func save(_ entries: [Entry]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let payload: [[String: Any]] = entries.map { entry in
            [
                "mode_identifier": entry.modeIdentifier as Any? ?? NSNull(),
                "pushed_at": entry.pushedAt,
            ]
        }
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: fileURL, options: .atomic)
    }

    static func format(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }
}
