import Foundation

/// A structured value produced by a provider. Every backing tool's output is
/// normalized into `Value` / `Record` before it reaches a renderer, so
/// `--format`, `--filter`, and `--limit` behave the same for every command.
public indirect enum Value: Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([Value])
    case object(Record)

    public var isScalar: Bool {
        switch self {
        case .array, .object: return false
        default: return true
        }
    }

    /// Plain text used by `value` and `table` output and by filters.
    public var text: String {
        switch self {
        case .null: return ""
        case .bool(let b): return b ? "true" : "false"
        case .int(let i): return String(i)
        case .double(let d): return Value.formatDouble(d)
        case .string(let s): return s
        case .array, .object: return JSONRenderer.compact(self)
        }
    }

    static func formatDouble(_ d: Double) -> String {
        if d.isFinite, d == d.rounded(), abs(d) < 1e15 {
            return String(format: "%.1f", d)
        }
        return String(d)
    }
}

extension Value {
    public init(_ string: String?) {
        self = string.map { .string($0) } ?? .null
    }

    public init(_ int: Int?) {
        self = int.map { .int(Int64($0)) } ?? .null
    }

    public init(_ int: Int64?) {
        self = int.map { .int($0) } ?? .null
    }

    public init(_ bool: Bool?) {
        self = bool.map { .bool($0) } ?? .null
    }

    /// Converts the output of `PropertyListSerialization` or
    /// `JSONSerialization` into a `Value`. Dictionary keys are sorted so the
    /// output is deterministic.
    public static func from(any: Any?) -> Value {
        guard let any else { return .null }
        switch any {
        case let n as NSNumber:
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return .bool(n.boolValue) }
            if CFNumberIsFloatType(n) { return .double(n.doubleValue) }
            return .int(n.int64Value)
        case let s as String:
            return .string(s)
        case let d as Date:
            return .string(ISO8601DateFormatter().string(from: d))
        case let data as Data:
            return .string(data.base64EncodedString())
        case let array as [Any]:
            return .array(array.map { from(any: $0) })
        case let dict as [String: Any]:
            var record = Record()
            for key in dict.keys.sorted() {
                record[key] = from(any: dict[key])
            }
            return .object(record)
        case is NSNull:
            return .null
        default:
            return .string(String(describing: any))
        }
    }
}

extension Value: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByBooleanLiteral, ExpressibleByFloatLiteral, ExpressibleByArrayLiteral
{
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int64) { self = .int(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(floatLiteral value: Double) { self = .double(value) }
    public init(arrayLiteral elements: Value...) { self = .array(elements) }
}

/// An ordered set of key/value fields. Order is preserved so output reads in
/// the order a provider chose, not hash order.
public struct Record: Sendable, Equatable {
    public struct Field: Sendable, Equatable {
        public var key: String
        public var value: Value
    }

    public private(set) var fields: [Field] = []

    public init() {}

    public init(_ pairs: [(String, Value)]) {
        for (key, value) in pairs { self[key] = value }
    }

    public var keys: [String] { fields.map(\.key) }
    public var isEmpty: Bool { fields.isEmpty }

    public subscript(key: String) -> Value? {
        get { fields.first { $0.key == key }?.value }
        set {
            if let index = fields.firstIndex(where: { $0.key == key }) {
                if let newValue { fields[index].value = newValue } else { fields.remove(at: index) }
            } else if let newValue {
                fields.append(Field(key: key, value: newValue))
            }
        }
    }

    /// Resolves a dotted path such as `network.ipv4.address`. Numeric path
    /// components index into arrays.
    public func value(at path: String) -> Value? {
        // A projected record stores "a.b" as a literal key.
        if let direct = self[path] { return direct }
        var current: Value = .object(self)
        for component in path.split(separator: ".").map(String.init) {
            switch current {
            case .object(let record):
                guard let next = record[component] else { return nil }
                current = next
            case .array(let items):
                guard let index = Int(component), items.indices.contains(index) else { return nil }
                current = items[index]
            default:
                return nil
            }
        }
        return current
    }
}

extension Record: ExpressibleByDictionaryLiteral {
    public init(dictionaryLiteral elements: (String, Value)...) {
        self.init(elements)
    }
}
