import Foundation

/// `macctl focus ...`: read Focus modes from the private Do Not Disturb JSON DB.
/// Mutations go through Shortcuts elsewhere; this provider is read-only.
public enum FocusProvider {
    public static var defaultDatabaseDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB")
    }

    // MARK: load

    public static func modes(databaseDirectory: URL = defaultDatabaseDirectory) throws -> [Record] {
        let configurations = try loadJSON(at: databaseDirectory.appendingPathComponent("ModeConfigurations.json"))
        let assertions = try loadJSON(at: databaseDirectory.appendingPathComponent("Assertions.json"))
        return try parseModes(configurations: configurations, assertions: assertions)
    }

    public static func status(databaseDirectory: URL = defaultDatabaseDirectory) throws -> Record {
        let configurations = try loadJSON(at: databaseDirectory.appendingPathComponent("ModeConfigurations.json"))
        let assertions = try loadJSON(at: databaseDirectory.appendingPathComponent("Assertions.json"))
        return try parseStatus(configurations: configurations, assertions: assertions)
    }

    public static func mode(
        _ identifier: String,
        databaseDirectory: URL = defaultDatabaseDirectory
    ) throws -> Record {
        let records = try modes(databaseDirectory: databaseDirectory)
        return try resolveMode(identifier, in: records)
    }

    public static func loadJSON(at url: URL) throws -> Any {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain, ns.code == NSFileReadNoPermissionError
                || ns.domain == NSPOSIXErrorDomain && ns.code == EPERM
                || ns.domain == NSPOSIXErrorDomain && ns.code == EACCES
            {
                throw MacCtlError.permissionDenied(
                    "cannot read \(url.path); grant Full Disk Access to your terminal (or macctl) in System Settings > Privacy & Security")
            }
            if ns.domain == NSCocoaErrorDomain, ns.code == NSFileReadNoSuchFileError {
                throw MacCtlError.notFound(kind: "focus database file", name: url.lastPathComponent)
            }
            throw MacCtlError.permissionDenied(
                "cannot read \(url.path): \(error.localizedDescription). If the file exists, grant Full Disk Access to your terminal (or macctl)")
        }
        do {
            return try JSONSerialization.jsonObject(with: data)
        } catch {
            throw MacCtlError.parse(tool: "focus", detail: "invalid JSON in \(url.lastPathComponent)")
        }
    }

    // MARK: parse

    public static func parseModes(configurations: Any, assertions: Any) throws -> [Record] {
        let active = try activeModeIdentifier(from: assertions)
        let modes = try modeConfigurations(from: configurations)
        return modes.keys.sorted().compactMap { key in
            guard let entry = modes[key] else { return nil }
            return modeRecord(key: key, entry: entry, activeIdentifier: active)
        }
    }

    public static func parseStatus(configurations: Any, assertions: Any) throws -> Record {
        let active = try activeModeIdentifier(from: assertions)
        guard let active else {
            return [
                "active": .bool(false),
                "mode_identifier": .null,
                "name": .null,
            ]
        }
        let modes = try modeConfigurations(from: configurations)
        if let entry = modes[active] {
            var record = modeRecord(key: active, entry: entry, activeIdentifier: active)
            record["active"] = .bool(true)
            return record
        }
        return [
            "active": .bool(true),
            "mode_identifier": .string(active),
            "name": .null,
        ]
    }

    public static func parseMode(
        _ identifier: String,
        configurations: Any,
        assertions: Any
    ) throws -> Record {
        let records = try parseModes(configurations: configurations, assertions: assertions)
        return try resolveMode(identifier, in: records)
    }

    public static func resolveMode(_ identifier: String, in records: [Record]) throws -> Record {
        if let exact = records.first(where: {
            $0["mode_identifier"]?.text == identifier
        }) {
            return exact
        }
        let lowered = identifier.lowercased()
        let byName = records.filter { $0["name"]?.text.lowercased() == lowered }
        if byName.count == 1 { return byName[0] }
        if byName.count > 1 {
            throw MacCtlError.invalidArgument(
                "focus mode name '\(identifier)' matches more than one mode; use mode_identifier")
        }
        throw MacCtlError.notFound(kind: "focus mode", name: identifier)
    }

    public static func activeModeIdentifier(from assertions: Any) throws -> String? {
        guard let root = assertions as? [String: Any] else {
            throw MacCtlError.parse(tool: "focus", detail: "Assertions.json: expected object")
        }
        guard let data = root["data"] as? [[String: Any]], let store = data.first else {
            return nil
        }
        let records = store["storeAssertionRecords"] as? [[String: Any]] ?? []
        guard !records.isEmpty else { return nil }
        let best = records.max { a, b in
            let ta = (a["assertionStartDateTimestamp"] as? NSNumber)?.doubleValue
                ?? (a["assertionStartDateTimestamp"] as? Double) ?? -1
            let tb = (b["assertionStartDateTimestamp"] as? NSNumber)?.doubleValue
                ?? (b["assertionStartDateTimestamp"] as? Double) ?? -1
            return ta < tb
        }
        let details = best?["assertionDetails"] as? [String: Any]
        return details?["assertionDetailsModeIdentifier"] as? String
    }

    // MARK: internals

    static func modeConfigurations(from configurations: Any) throws -> [String: [String: Any]] {
        guard let root = configurations as? [String: Any] else {
            throw MacCtlError.parse(tool: "focus", detail: "ModeConfigurations.json: expected object")
        }
        guard let data = root["data"] as? [[String: Any]], let first = data.first else {
            return [:]
        }
        guard let modes = first["modeConfigurations"] as? [String: [String: Any]] else {
            throw MacCtlError.parse(tool: "focus", detail: "ModeConfigurations.json: missing modeConfigurations")
        }
        return modes
    }

    static func modeRecord(key: String, entry: [String: Any], activeIdentifier: String?) -> Record {
        let mode = entry["mode"] as? [String: Any] ?? [:]
        let modeIdentifier = (mode["modeIdentifier"] as? String) ?? key
        var record: Record = [
            "mode_identifier": .string(modeIdentifier),
            "name": Value(mode["name"] as? String),
            "active": .bool(modeIdentifier == activeIdentifier),
            "uuid": Value(mode["identifier"] as? String),
            "symbol": Value(mode["symbolImageName"] as? String),
            "tint": Value(mode["tintColorName"] as? String),
            "semantic_type": Value(intValue(mode["semanticType"])),
        ]
        if let schedule = scheduleRecord(from: entry) {
            record["schedule"] = .object(schedule)
        }
        return record
    }

    static func scheduleRecord(from entry: [String: Any]) -> Record? {
        let triggersRoot = entry["triggers"] as? [String: Any]
        let triggers = triggersRoot?["triggers"] as? [[String: Any]] ?? []
        guard let trigger = triggers.first(where: {
            ($0["class"] as? String) == "DNDModeConfigurationScheduleTrigger"
        }) else { return nil }

        var record = Record()
        record["enabled"] = .bool(intValue(trigger["enabledSetting"]).map { $0 != 0 } ?? false)
        if let startHour = intValue(trigger["timePeriodStartTimeHour"]),
           let startMinute = intValue(trigger["timePeriodStartTimeMinute"])
        {
            record["start"] = .string(String(format: "%02d:%02d", startHour, startMinute))
        }
        if let endHour = intValue(trigger["timePeriodEndTimeHour"]),
           let endMinute = intValue(trigger["timePeriodEndTimeMinute"])
        {
            record["end"] = .string(String(format: "%02d:%02d", endHour, endMinute))
        }
        if let weekdays = intValue(trigger["timePeriodWeekdays"]) {
            record["weekdays_mask"] = .int(weekdays)
        }
        return record.isEmpty ? nil : record
    }

    static func intValue(_ any: Any?) -> Int64? {
        switch any {
        case let n as NSNumber: return n.int64Value
        case let i as Int64: return i
        case let i as Int: return Int64(i)
        default: return nil
        }
    }
}
