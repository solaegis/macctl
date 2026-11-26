import Foundation

/// `macctl network ...`: networksetup, scutil, system_profiler.
public enum NetworkProvider {
    // MARK: services

    public static func services(_ runner: CommandRunner) throws -> [Record] {
        let result = try runner.checked("networksetup", ["-listnetworkserviceorder"])
        try checkAuthorization(result)
        return parseServiceOrder(result.stdoutText)
    }

    static let orderRegex = Text.regex(#"^\((\d+|\*)\)\s+(.+)$"#)
    static let portRegex = Text.regex(#"^\(Hardware Port: (.*), Device: (.*)\)$"#)

    public static func parseServiceOrder(_ text: String) -> [Record] {
        var records: [Record] = []
        for line in Text.lines(text).map(Text.trim) {
            if let g = Text.match(orderRegex, line), let marker = g[1], let name = g[2] {
                let enabled = marker != "*"
                records.append([
                    "order": enabled ? (Int64(marker).map(Value.int) ?? .null) : .null,
                    "name": .string(name),
                    "enabled": .bool(enabled),
                    "hardware_port": .null,
                    "device": .null,
                ])
            } else if let g = Text.match(portRegex, line), !records.isEmpty {
                records[records.count - 1]["hardware_port"] = Text.noneAsNull(g[1] ?? "")
                records[records.count - 1]["device"] = Text.noneAsNull(g[2] ?? "")
            }
        }
        return records
    }

    public static func service(_ runner: CommandRunner, name: String) throws -> Record {
        let info = try runner.run("networksetup", ["-getinfo", name])
        try checkAuthorization(info)
        let infoText = info.stdoutText + info.stderrText
        if infoText.contains("is not a recognized network service") || infoText.contains("parameters were not valid") {
            throw MacCtlError.notFound(kind: "network service", name: name)
        }
        guard info.status == 0 else {
            throw MacCtlError.toolFailed(tool: "networksetup", status: info.status, message: infoText)
        }
        var record = parseServiceInfo(info.stdoutText, name: name)
        let dns = try runner.run("networksetup", ["-getdnsservers", name])
        record["dns_servers"] = parseAddressList(dns.stdoutText)
        let search = try runner.run("networksetup", ["-getsearchdomains", name])
        record["search_domains"] = parseAddressList(search.stdoutText)
        return record
    }

    static let infoKeys: [String: String] = [
        "IP address": "ipv4_address",
        "Subnet mask": "ipv4_subnet_mask",
        "Router": "ipv4_router",
        "Client ID": "dhcp_client_id",
        "IPv6": "ipv6_mode",
        "IPv6 IP address": "ipv6_address",
        "IPv6 Router": "ipv6_router",
        "Wi-Fi ID": "hardware_address",
        "Ethernet Address": "hardware_address",
    ]

    public static func parseServiceInfo(_ text: String, name: String) -> Record {
        var record: Record = ["name": .string(name), "ipv4_mode": .null]
        for line in Text.lines(text) {
            let trimmed = Text.trim(line)
            if trimmed.isEmpty { continue }
            if trimmed.hasSuffix("Configuration"), !trimmed.contains(":") {
                let mode = trimmed.replacingOccurrences(of: " Configuration", with: "").lowercased()
                record["ipv4_mode"] = .string(mode)
                continue
            }
            guard let (key, value) = Text.keyValue(trimmed, separator: ":") else { continue }
            let field = infoKeys[key] ?? Text.snakeCase(key)
            let parsed = Text.noneAsNull(value)
            if field == "ipv6_mode", case .string(let s) = parsed {
                record[field] = .string(s.lowercased())
            } else {
                record[field] = parsed
            }
        }
        return record
    }

    /// `networksetup -getdnsservers` / `-getsearchdomains` print one entry
    /// per line, or a sentence when nothing is set.
    public static func parseAddressList(_ text: String) -> Value {
        let lines = Text.lines(text).map(Text.trim).filter { !$0.isEmpty }
        if lines.contains(where: { $0.contains(" ") }) { return .array([]) }
        return .array(lines.map(Value.string))
    }

    static func checkAuthorization(_ result: CommandResult) throws {
        if (result.stdoutText + result.stderrText).contains("AuthorizationCreate() failed") {
            throw MacCtlError.permissionDenied("networksetup could not create an authorization session (common inside sandboxes)")
        }
    }

    // MARK: dns

    public static func resolvers(_ runner: CommandRunner) throws -> [Record] {
        try parseResolvers(runner.checked("scutil", ["--dns"]).stdoutText)
    }

    static let resolverHeader = Text.regex(#"^resolver #(\d+)$"#)
    static let indexedKey = Text.regex(#"^(.*?)\[\d+\]$"#)

    public static func parseResolvers(_ text: String) -> [Record] {
        var records: [Record] = []
        var scope = "default"
        var current: Record?

        func flush() {
            if let current { records.append(current) }
            current = nil
        }

        for line in Text.lines(text) {
            let trimmed = Text.trim(line)
            if trimmed.hasPrefix("DNS configuration") {
                flush()
                scope = trimmed.contains("scoped") ? "scoped" : "default"
                continue
            }
            if let g = Text.match(resolverHeader, trimmed) {
                flush()
                current = [
                    "scope": .string(scope),
                    "resolver": g[1].flatMap { Int64($0) }.map(Value.int) ?? .null,
                    "domain": .null,
                    "nameservers": [],
                    "search_domains": [],
                    "interface": .null,
                    "reachable": .null,
                    "order": .null,
                ]
                continue
            }
            guard current != nil, let (rawKey, value) = Text.keyValue(trimmed, separator: " : ") else { continue }
            let key = Text.trim(rawKey)
            if let g = Text.match(indexedKey, key), let base = g[1] {
                let field = base == "nameserver" ? "nameservers" : (base == "search domain" ? "search_domains" : Text.snakeCase(base) + "s")
                if case .array(var items) = current![field] ?? .array([]) {
                    items.append(.string(value))
                    current![field] = .array(items)
                }
                continue
            }
            switch key {
            case "domain": current!["domain"] = .string(value)
            case "if_index":
                let device = value.split(separator: "(").last.map { $0.replacingOccurrences(of: ")", with: "") }
                current!["interface"] = Value(device.map(Text.trim))
            case "reach":
                current!["reachable"] = .bool(value.contains("Reachable") && !value.contains("Not Reachable"))
            case "order", "timeout": current![key] = Text.number(value)
            default: current![Text.snakeCase(key)] = .string(value)
            }
        }
        flush()
        return records
    }

    // MARK: reachability

    public static func reachability(_ runner: CommandRunner, target: String) throws -> Record {
        try parseReachability(runner.checked("scutil", ["-r", target]).stdoutText, target: target)
    }

    public static func parseReachability(_ text: String, target: String) -> Record {
        let line = Text.trim(Text.lines(text).first ?? "")
        let flags = line.split(separator: ",").map(Text.trim).filter { !$0.isEmpty }
        return [
            "target": .string(target),
            "reachable": .bool(flags.contains("Reachable")),
            "flags": .array(flags.map(Value.string)),
        ]
    }

    // MARK: wifi

    public static func wifi(_ runner: CommandRunner) throws -> Record {
        try parseWifi(runner.json("system_profiler", ["SPAirPortDataType", "-json"]))
    }

    public static func wifiNetworks(_ runner: CommandRunner) throws -> [Record] {
        try parseWifiNetworks(runner.json("system_profiler", ["SPAirPortDataType", "-json"]))
    }

    static func wifiInterface(_ object: Any) throws -> [String: Any]? {
        guard let root = object as? [String: Any],
              let item = (root["SPAirPortDataType"] as? [[String: Any]])?.first
        else { throw MacCtlError.parse(tool: "system_profiler", detail: "missing SPAirPortDataType") }
        return item.dicts("spairport_airport_interfaces").first { $0["spairport_wireless_card_type"] != nil }
            ?? item.dicts("spairport_airport_interfaces").first
    }

    public static func parseWifi(_ object: Any) throws -> Record {
        guard let iface = try wifiInterface(object) else {
            throw MacCtlError.notFound(kind: "hardware", name: "Wi-Fi interface")
        }
        var record: Record = [
            "interface": Value(iface.string("_name")),
            "status": Value(iface.string("spairport_status_information").map { strip($0, "spairport_status_") }),
            "mac_address": Value(iface.string("spairport_wireless_mac_address")),
            "country_code": Value(iface.string("spairport_wireless_country_code")),
            "supported_phy_modes": Value(iface.string("spairport_supported_phymodes")),
            "card_type": Value(iface.string("spairport_wireless_card_type").map { strip($0, "spairport_wireless_card_type_") }),
        ]
        if let network = iface["spairport_current_network_information"] as? [String: Any] {
            record["network"] = .object(networkRecord(network))
        } else {
            record["network"] = .null
        }
        return record
    }

    public static func parseWifiNetworks(_ object: Any) throws -> [Record] {
        guard let iface = try wifiInterface(object) else { return [] }
        return iface.dicts("spairport_airport_other_local_wireless_networks").map(networkRecord)
    }

    static func networkRecord(_ n: [String: Any]) -> Record {
        var signal: Value = .null
        var noise: Value = .null
        if let sn = n.string("spairport_signal_noise") {
            let numbers = sn.components(separatedBy: CharacterSet(charactersIn: "-0123456789").inverted)
                .filter { !$0.isEmpty && $0 != "-" }
                .compactMap { Int64($0) }
            if numbers.count >= 1 { signal = .int(numbers[0]) }
            if numbers.count >= 2 { noise = .int(numbers[1]) }
        }
        return [
            "ssid": Value(n.string("_name")),
            "channel": Value(n.string("spairport_network_channel") ?? (n["spairport_network_channel"] as? NSNumber)?.stringValue),
            "phy_mode": Value(n.string("spairport_network_phymode")),
            "security": Value(n.string("spairport_security_mode").map { strip($0, "spairport_security_mode_") }),
            "signal_dbm": signal,
            "noise_dbm": noise,
            "tx_rate_mbps": Value(n.int("spairport_network_rate")),
            "mcs": Value(n.int("spairport_network_mcs")),
        ]
    }

    static func strip(_ s: String, _ prefix: String) -> String {
        s.hasPrefix(prefix) ? String(s.dropFirst(prefix.count)) : s
    }
}
