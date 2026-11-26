import Foundation

/// A parsed `--format` value, for example `json`, `table(name,size_bytes)`,
/// or `value(identifier)`. The optional projection limits and orders the
/// fields that are printed.
public struct FormatSpec: Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case json, yaml, table, value
    }

    public var kind: Kind
    public var projection: [String]?

    public init(kind: Kind, projection: [String]? = nil) {
        self.kind = kind
        self.projection = projection
    }

    public static func parse(_ raw: String) throws -> FormatSpec {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        var name = trimmed
        var projection: [String]?
        if let open = trimmed.firstIndex(of: "(") {
            guard trimmed.hasSuffix(")") else {
                throw MacCtlError.invalidArgument("--format: missing closing parenthesis in '\(raw)'")
            }
            name = String(trimmed[..<open])
            let inner = trimmed[trimmed.index(after: open)..<trimmed.index(before: trimmed.endIndex)]
            let fields = inner.split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            projection = fields.isEmpty ? nil : fields
        }
        guard let kind = Kind(rawValue: name.lowercased()) else {
            let known = Kind.allCases.map(\.rawValue).joined(separator: ", ")
            throw MacCtlError.invalidArgument("--format: unknown format '\(name)' (expected one of: \(known))")
        }
        return FormatSpec(kind: kind, projection: projection)
    }
}

public struct OutputOptions: Sendable {
    public var format: FormatSpec
    public var filter: Filter?
    public var limit: Int?
    public var color: Bool

    public init(format: FormatSpec, filter: Filter? = nil, limit: Int? = nil, color: Bool = false) {
        self.format = format
        self.filter = filter
        self.limit = limit
        self.color = color
    }
}

/// Turns records into text according to `OutputOptions`.
public enum Renderer {
    /// Renders the result of a `list` verb: filter, then limit, then format.
    public static func renderList(_ records: [Record], options: OutputOptions) -> String {
        var rows = records
        if let filter = options.filter { rows = rows.filter(filter.matches) }
        if let limit = options.limit { rows = Array(rows.prefix(max(0, limit))) }
        rows = rows.map { project($0, options.format.projection) }

        switch options.format.kind {
        case .json:
            return JSONRenderer.pretty(.array(rows.map(Value.object)))
        case .yaml:
            return rows.map { YAMLRenderer.render(.object($0)) }.joined(separator: "---\n")
        case .table:
            return TableRenderer.render(rows, columns: options.format.projection, color: options.color)
        case .value:
            return ValueRenderer.render(rows, columns: options.format.projection)
        }
    }

    /// Renders the result of a `describe` verb. Filters and limits do not
    /// apply to a single resource.
    public static func renderDescribe(_ record: Record, options: OutputOptions) -> String {
        let row = project(record, options.format.projection)
        switch options.format.kind {
        case .json:
            return JSONRenderer.pretty(.object(row))
        case .yaml:
            return YAMLRenderer.render(.object(row))
        case .table:
            if options.format.projection != nil {
                return TableRenderer.render([row], columns: options.format.projection, color: options.color)
            }
            return TableRenderer.renderKeyValue(row, color: options.color)
        case .value:
            return ValueRenderer.render([row], columns: options.format.projection)
        }
    }

    static func project(_ record: Record, _ projection: [String]?) -> Record {
        guard let projection else { return record }
        var out = Record()
        for path in projection {
            out[path] = record.value(at: path) ?? .null
        }
        return out
    }
}

public enum JSONRenderer {
    public static func pretty(_ value: Value) -> String {
        var out = ""
        write(value, indent: 0, pretty: true, into: &out)
        return out + "\n"
    }

    public static func compact(_ value: Value) -> String {
        var out = ""
        write(value, indent: 0, pretty: false, into: &out)
        return out
    }

    static func write(_ value: Value, indent: Int, pretty: Bool, into out: inout String) {
        let pad = pretty ? String(repeating: "  ", count: indent + 1) : ""
        let closePad = pretty ? String(repeating: "  ", count: indent) : ""
        let newline = pretty ? "\n" : ""
        switch value {
        case .null: out += "null"
        case .bool(let b): out += b ? "true" : "false"
        case .int(let i): out += String(i)
        case .double(let d): out += d.isFinite ? Value.formatDouble(d) : "null"
        case .string(let s): out += quote(s)
        case .array(let items):
            if items.isEmpty { out += "[]"; return }
            out += "[" + newline
            for (index, item) in items.enumerated() {
                out += pad
                write(item, indent: indent + 1, pretty: pretty, into: &out)
                if index < items.count - 1 { out += "," }
                out += newline
            }
            out += closePad + "]"
        case .object(let record):
            if record.isEmpty { out += "{}"; return }
            out += "{" + newline
            for (index, field) in record.fields.enumerated() {
                out += pad + quote(field.key) + (pretty ? ": " : ":")
                write(field.value, indent: indent + 1, pretty: pretty, into: &out)
                if index < record.fields.count - 1 { out += "," }
                out += newline
            }
            out += closePad + "}"
        }
    }

    public static func quote(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case let c where c.value < 0x20:
                out += String(format: "\\u%04x", c.value)
            default:
                out.unicodeScalars.append(scalar)
            }
        }
        return out + "\""
    }
}

public enum YAMLRenderer {
    public static func render(_ value: Value) -> String {
        lines(value, indent: "").joined(separator: "\n") + "\n"
    }

    static func lines(_ value: Value, indent: String) -> [String] {
        switch value {
        case .object(let record):
            if record.isEmpty { return [indent + "{}"] }
            var out: [String] = []
            for field in record.fields {
                let key = indent + scalar(.string(field.key)) + ":"
                switch field.value {
                case .object(let inner) where !inner.isEmpty:
                    out.append(key)
                    out += lines(field.value, indent: indent + "  ")
                case .array(let items) where !items.isEmpty:
                    out.append(key)
                    out += lines(field.value, indent: indent)
                default:
                    out.append(key + " " + scalar(field.value))
                }
            }
            return out
        case .array(let items):
            if items.isEmpty { return [indent + "[]"] }
            var out: [String] = []
            for item in items {
                switch item {
                case .object(let r) where !r.isEmpty:
                    out += bullet(lines(item, indent: indent + "  "), indent: indent)
                case .array(let a) where !a.isEmpty:
                    out += bullet(lines(item, indent: indent + "  "), indent: indent)
                default:
                    out.append(indent + "- " + scalar(item))
                }
            }
            return out
        default:
            return [indent + scalar(value)]
        }
    }

    /// Replaces the leading indentation of the first nested line with "- ".
    static func bullet(_ nested: [String], indent: String) -> [String] {
        guard let first = nested.first else { return [] }
        let body = first.dropFirst(indent.count + 2)
        return [indent + "- " + body] + nested.dropFirst()
    }

    static func scalar(_ value: Value) -> String {
        switch value {
        case .null: return "null"
        case .object(let r) where r.isEmpty: return "{}"
        case .array(let a) where a.isEmpty: return "[]"
        case .string(let s): return needsQuoting(s) ? JSONRenderer.quote(s) : s
        default: return value.text
        }
    }

    static let reserved: Set<String> = ["true", "false", "yes", "no", "on", "off", "null", "~", "y", "n"]

    static func needsQuoting(_ s: String) -> Bool {
        if s.isEmpty { return true }
        if reserved.contains(s.lowercased()) { return true }
        if Double(s) != nil { return true }
        if s.first == " " || s.last == " " { return true }
        if let first = s.first, "-?:,[]{}#&*!|>'\"%@`".contains(first) { return true }
        if s.contains(": ") || s.contains(" #") || s.hasSuffix(":") { return true }
        if s.unicodeScalars.contains(where: { $0.value < 0x20 }) { return true }
        return false
    }
}

public enum TableRenderer {
    public static func render(_ rows: [Record], columns: [String]?, color: Bool) -> String {
        let cols = columns ?? defaultColumns(rows)
        if cols.isEmpty { return rows.isEmpty ? "" : "\n" }
        let header = cols.map { headerName($0) }
        let body = rows.map { row in cols.map { (row.value(at: $0) ?? .null).text.replacingOccurrences(of: "\n", with: " ") } }
        return layout(header: header, body: body, color: color)
    }

    public static func renderKeyValue(_ record: Record, color: Bool) -> String {
        let body = record.fields.map { [$0.key, $0.value.text.replacingOccurrences(of: "\n", with: " ")] }
        return layout(header: ["KEY", "VALUE"], body: body, color: color)
    }

    static func defaultColumns(_ rows: [Record]) -> [String] {
        var seen: [String] = []
        for row in rows {
            for field in row.fields where field.value.isScalar && !seen.contains(field.key) {
                seen.append(field.key)
            }
        }
        return seen
    }

    static func headerName(_ path: String) -> String {
        (path.split(separator: ".").last.map(String.init) ?? path).uppercased()
    }

    static func layout(header: [String], body: [[String]], color: Bool) -> String {
        var widths = header.map(\.count)
        for row in body {
            for (index, cell) in row.enumerated() { widths[index] = max(widths[index], cell.count) }
        }
        func line(_ cells: [String]) -> String {
            cells.enumerated().map { index, cell in
                index == cells.count - 1 ? cell : cell.padding(toLength: widths[index], withPad: " ", startingAt: 0)
            }.joined(separator: "  ").trimmingTrailingWhitespace()
        }
        var out = line(header)
        if color { out = "\u{1B}[1m" + out + "\u{1B}[0m" }
        var lines = [out]
        lines += body.map(line)
        return lines.joined(separator: "\n") + "\n"
    }
}

public enum ValueRenderer {
    public static func render(_ rows: [Record], columns: [String]?) -> String {
        if rows.isEmpty { return "" }
        let lines = rows.map { row -> String in
            let values: [Value]
            if let columns {
                values = columns.map { row.value(at: $0) ?? .null }
            } else {
                values = row.fields.map(\.value).filter(\.isScalar)
            }
            return values.map(\.text).joined(separator: "\t")
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

extension String {
    func trimmingTrailingWhitespace() -> String {
        var s = self
        while let last = s.last, last == " " { s.removeLast() }
        return s
    }
}
