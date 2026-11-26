import Foundation

/// A client-side `--filter` expression modelled on the gcloud filter syntax.
///
/// Supported terms, implicitly ANDed (the literal word `AND` is accepted):
///
///     key:value     case-insensitive substring ("has"); matches any array element
///     key=value     case-insensitive equality
///     key!=value    negated equality
///     key~regex     regular-expression match
///     key<n  key<=n  key>n  key>=n   numeric comparison
///     NOT term / -term                negation
///
/// Keys are dotted paths into the record (`ipv4.address`). Values may be
/// single- or double-quoted to include spaces.
public struct Filter: Sendable {
    public enum Op: String, Sendable, CaseIterable {
        case notEqual = "!="
        case lessOrEqual = "<="
        case greaterOrEqual = ">="
        case equal = "="
        case has = ":"
        case regex = "~"
        case less = "<"
        case greater = ">"
    }

    public struct Term: Sendable {
        public var key: String
        public var op: Op
        public var operand: String
        public var negated: Bool
    }

    public var terms: [Term]
    public let source: String

    public init(_ expression: String) throws {
        source = expression
        terms = []
        var negateNext = false
        for token in try Filter.tokenize(expression) {
            if token.uppercased() == "AND" { continue }
            if token.uppercased() == "NOT" { negateNext.toggle(); continue }
            if token.uppercased() == "OR" {
                throw MacCtlError.invalidArgument("--filter: OR is not supported yet; run separate commands")
            }
            var text = token
            var negated = negateNext
            negateNext = false
            if text.hasPrefix("-") { negated.toggle(); text.removeFirst() }
            terms.append(try Filter.parseTerm(text, negated: negated, source: expression))
        }
        if terms.isEmpty {
            throw MacCtlError.invalidArgument("--filter: expression is empty")
        }
    }

    public func matches(_ record: Record) -> Bool {
        terms.allSatisfy { term in
            let result = Filter.evaluate(term, record.value(at: term.key))
            return term.negated ? !result : result
        }
    }

    static func evaluate(_ term: Term, _ value: Value?) -> Bool {
        guard let value else { return false }
        if case .array(let items) = value, term.op != .notEqual {
            return items.contains { evaluate(term, $0) }
        }
        let text = value.text
        switch term.op {
        case .has:
            return term.operand == "*" ? !text.isEmpty : text.localizedCaseInsensitiveContains(term.operand)
        case .equal:
            return text.caseInsensitiveCompare(term.operand) == .orderedSame
        case .notEqual:
            return text.caseInsensitiveCompare(term.operand) != .orderedSame
        case .regex:
            return text.range(of: term.operand, options: .regularExpression) != nil
        case .less, .lessOrEqual, .greater, .greaterOrEqual:
            guard let lhs = Double(text), let rhs = Double(term.operand) else { return false }
            switch term.op {
            case .less: return lhs < rhs
            case .lessOrEqual: return lhs <= rhs
            case .greater: return lhs > rhs
            default: return lhs >= rhs
            }
        }
    }

    static func parseTerm(_ text: String, negated: Bool, source: String) throws -> Term {
        let keyChars = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_."))
        var keyEnd = text.startIndex
        while keyEnd < text.endIndex, text[keyEnd].unicodeScalars.allSatisfy(keyChars.contains) {
            keyEnd = text.index(after: keyEnd)
        }
        let key = String(text[..<keyEnd])
        let rest = text[keyEnd...]
        guard !key.isEmpty, let op = Op.allCases.first(where: { rest.hasPrefix($0.rawValue) }) else {
            throw MacCtlError.invalidArgument("--filter: cannot parse term '\(text)' in '\(source)'")
        }
        let operand = String(rest.dropFirst(op.rawValue.count))
        if op == .regex, (try? NSRegularExpression(pattern: operand)) == nil {
            throw MacCtlError.invalidArgument("--filter: invalid regular expression '\(operand)'")
        }
        return Term(key: key, op: op, operand: operand, negated: negated)
    }

    /// Splits on whitespace outside quotes and strips the quotes.
    static func tokenize(_ s: String) throws -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        var hasToken = false
        for ch in s {
            if let q = quote {
                if ch == q { quote = nil } else { current.append(ch) }
            } else if ch == "\"" || ch == "'" {
                quote = ch
                hasToken = true
            } else if ch.isWhitespace {
                if hasToken { tokens.append(current); current = ""; hasToken = false }
            } else {
                current.append(ch)
                hasToken = true
            }
        }
        if quote != nil { throw MacCtlError.invalidArgument("--filter: unterminated quote in '\(s)'") }
        if hasToken { tokens.append(current) }
        return tokens
    }
}
