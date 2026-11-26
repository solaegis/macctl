import Foundation

/// Helpers shared by the text parsers.
enum Text {
    /// `ProductName` -> `product_name`, `IP address` -> `ip_address`,
    /// `platform_UUID` -> `platform_uuid`.
    static func snakeCase(_ s: String) -> String {
        var out = ""
        var previous: Character?
        for ch in s {
            if ch.isLetter || ch.isNumber {
                if ch.isUppercase, let p = previous, p.isLowercase || p.isNumber {
                    out.append("_")
                }
                out.append(Character(ch.lowercased()))
            } else if out.last != "_" {
                out.append("_")
            }
            previous = ch
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    static func lines(_ s: String) -> [String] {
        s.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    static func trim(_ s: some StringProtocol) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits `key<sep>value` on the first separator.
    static func keyValue(_ line: String, separator: String) -> (String, String)? {
        guard let range = line.range(of: separator) else { return nil }
        return (trim(line[..<range.lowerBound]), trim(line[range.upperBound...]))
    }

    /// An integer when the text is a plain integer, otherwise a string.
    static func number(_ s: String) -> Value {
        if let i = Int64(s) { return .int(i) }
        return .string(s)
    }

    static func regex(_ pattern: String) -> NSRegularExpression {
        // Patterns are compile-time literals; a failure here is a programming error.
        try! NSRegularExpression(pattern: pattern)
    }

    /// Capture groups of the first match, with nil for groups that did not take part.
    static func match(_ regex: NSRegularExpression, _ s: String) -> [String?]? {
        let range = NSRange(s.startIndex..., in: s)
        guard let m = regex.firstMatch(in: s, range: range) else { return nil }
        return (0..<m.numberOfRanges).map { index in
            Range(m.range(at: index), in: s).map { String(s[$0]) }
        }
    }

    static func noneAsNull(_ s: String) -> Value {
        let lowered = s.lowercased()
        return (s.isEmpty || lowered == "none" || lowered == "(null)") ? .null : .string(s)
    }
}

extension Dictionary where Key == String, Value == Any {
    func string(_ key: String) -> String? { self[key] as? String }
    func int(_ key: String) -> Int64? { (self[key] as? NSNumber)?.int64Value }
    func bool(_ key: String) -> Bool? { (self[key] as? NSNumber)?.boolValue }
    func dicts(_ key: String) -> [[String: Any]] { self[key] as? [[String: Any]] ?? [] }
}
