import Foundation

/// `macctl system ...`: sw_vers, system_profiler, sysctl, pmset (battery).
public enum SystemProvider {
    // MARK: os

    public static func os(_ runner: CommandRunner) throws -> Record {
        let result = try runner.checked("sw_vers", [])
        return parseSwVers(result.stdoutText)
    }

    public static func parseSwVers(_ text: String) -> Record {
        var record = Record()
        for line in Text.lines(text) {
            guard let (key, value) = Text.keyValue(line, separator: ":"), !key.isEmpty else { continue }
            record[Text.snakeCase(key)] = .string(value)
        }
        return record
    }

    // MARK: hardware

    static let hardwareOrder = [
        "machine_name", "machine_model", "model_number", "chip_type", "cpu_type", "current_processor_speed",
        "number_processors", "physical_memory", "boot_rom_version", "os_loader_version", "serial_number",
        "platform_uuid", "provisioning_udid", "activation_lock_status",
    ]

    public static func hardware(_ runner: CommandRunner) throws -> Record {
        let object = try runner.json("system_profiler", ["SPHardwareDataType", "-json"])
        return try parseHardware(object)
    }

    public static func parseHardware(_ object: Any) throws -> Record {
        guard let root = object as? [String: Any],
              let item = (root["SPHardwareDataType"] as? [[String: Any]])?.first
        else { throw MacCtlError.parse(tool: "system_profiler", detail: "missing SPHardwareDataType") }

        var normalized: [String: Value] = [:]
        for (key, value) in item where key != "_name" {
            normalized[key.lowercased()] = Value.from(any: value)
        }
        var record = Record()
        for key in hardwareOrder where normalized[key] != nil {
            record[key] = normalized.removeValue(forKey: key)
        }
        for key in normalized.keys.sorted() { record[key] = normalized[key] }
        return record
    }

    // MARK: kernel

    static let kernelKeys: [(sysctl: String, field: String)] = [
        ("kern.ostype", "os_type"),
        ("kern.osrelease", "os_release"),
        ("kern.version", "version"),
        ("hw.model", "model"),
        ("machdep.cpu.brand_string", "cpu_brand"),
        ("hw.ncpu", "cpu_count"),
        ("hw.memsize", "memory_bytes"),
        ("kern.boottime", "boot_time"),
    ]

    public static func kernel(_ runner: CommandRunner, now: Date = Date()) throws -> Record {
        // A missing OID (for example on older hardware) makes sysctl exit
        // non-zero but still print the rest, so parse whatever came back.
        let result = try runner.run("sysctl", kernelKeys.map(\.sysctl))
        let record = parseKernel(result.stdoutText, now: now)
        if record.isEmpty {
            throw MacCtlError.toolFailed(tool: "sysctl", status: result.status, message: result.stderrText)
        }
        return record
    }

    public static func parseKernel(_ text: String, now: Date = Date()) -> Record {
        let values = parseSysctl(text)
        var record = Record()
        for (sysctl, field) in kernelKeys {
            guard let raw = values[sysctl] else { continue }
            if sysctl == "kern.boottime" {
                if let seconds = bootSeconds(raw) {
                    let boot = Date(timeIntervalSince1970: TimeInterval(seconds))
                    record["boot_time"] = .string(ISO8601DateFormatter().string(from: boot))
                    record["uptime_seconds"] = .int(Int64(now.timeIntervalSince(boot)))
                }
            } else {
                record[field] = Text.number(raw)
            }
        }
        return record
    }

    public static func sysctlList(_ runner: CommandRunner) throws -> [Record] {
        let result = try runner.run("sysctl", ["-a"])
        let entries = parseSysctlLines(result.stdoutText)
        if entries.isEmpty {
            throw MacCtlError.toolFailed(tool: "sysctl", status: result.status, message: result.stderrText)
        }
        return entries.map { ["name": .string($0.0), "value": Text.number($0.1)] }
    }

    static func parseSysctl(_ text: String) -> [String: String] {
        Dictionary(parseSysctlLines(text), uniquingKeysWith: { first, _ in first })
    }

    static func parseSysctlLines(_ text: String) -> [(String, String)] {
        Text.lines(text).compactMap { line in
            guard let (key, value) = Text.keyValue(line, separator: ": "), !key.contains(" ") else { return nil }
            return (key, value)
        }
    }

    static let bootRegex = Text.regex(#"sec = (\d+)"#)

    static func bootSeconds(_ raw: String) -> Int64? {
        guard let groups = Text.match(bootRegex, raw), let s = groups[1] else { return nil }
        return Int64(s)
    }

    // MARK: battery

    public static func battery(_ runner: CommandRunner) throws -> Record {
        let result = try runner.checked("pmset", ["-g", "batt"])
        return parseBattery(result.stdoutText)
    }

    static let sourceRegex = Text.regex(#"drawing from '([^']+)'"#)
    static let batteryRegex = Text.regex(#"^\s*-(\S+)\s+\(id=(\d+)\)\s+(\d+)%;\s*([^;]+);\s*(.*?)\s*(?:present:\s*(true|false))?\s*$"#)

    public static func parseBattery(_ text: String) -> Record {
        var record = Record()
        record["power_source"] = .null
        record["battery_present"] = false
        for line in Text.lines(text) {
            if let groups = Text.match(sourceRegex, line), let source = groups[1] {
                record["power_source"] = .string(source)
            } else if let g = Text.match(batteryRegex, line) {
                record["battery_present"] = .bool(g[6].map { $0 == "true" } ?? true)
                record["battery"] = Value(g[1])
                record["percent"] = g[3].flatMap { Int64($0) }.map(Value.int) ?? .null
                record["state"] = Value(g[4].map(Text.trim))
                let remaining = g[5].map(Text.trim) ?? ""
                record["time_remaining"] = remaining.hasPrefix("(no estimate)") || remaining.isEmpty
                    ? .null : .string(remaining.replacingOccurrences(of: " remaining", with: ""))
            }
        }
        return record
    }
}
