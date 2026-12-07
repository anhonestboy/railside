import Foundation

/// Safe arithmetic evaluator for the quick calculator.
///
/// `NSExpression` is not used on purpose: it raises Objective-C exceptions (= crashes) on
/// malformed input, and users type half-finished expressions all the time.
///
/// Grammar (recursive descent):
///     expr    := term (('+' | '-') term)*
///     term    := power (('*' | '/' | 'mod') power)*
///     power   := unary ('^' power)?            right associative
///     unary   := ('-' | '+') unary | postfix
///     postfix := primary '%'?                   "15%" = 0.15
///     primary := number | constant | function '(' expr ')' | '(' expr ')'
/// Accepts `×`, `x`, `·` for multiply, `÷` and `:` for divide, and `,` as decimal separator.
public enum Calculator {
    public static func evaluate(_ input: String) -> Double? {
        var parser = Parser(tokens: tokenize(input))
        guard !parser.tokens.isEmpty, let value = parser.expression(), parser.isAtEnd, value.isFinite else { return nil }
        return value
    }

    /// "1.234,5" style for the current locale, up to 10 significant digits, no trailing zeros.
    public static func format(_ value: Double, locale: Locale = .current) -> String {
        if value == value.rounded(), abs(value) < 1e15 {
            return Int64(value).formatted(.number.locale(locale))
        }
        return value.formatted(.number.precision(.significantDigits(1...10)).locale(locale))
    }

    // MARK: - Lexer

    enum Token: Equatable {
        case number(Double)
        case identifier(String)
        case op(Character)
        case open, close
    }

    static func tokenize(_ input: String) -> [Token] {
        var tokens: [Token] = []
        let chars = Array(input.lowercased())
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isWhitespace || c == "_" || c == "'" { i += 1; continue }
            if c.isNumber || ((c == "." || c == ",") && i + 1 < chars.count && chars[i + 1].isNumber) {
                var text = ""
                while i < chars.count, chars[i].isNumber || chars[i] == "." || chars[i] == "," {
                    text.append(chars[i] == "," ? "." : chars[i])
                    i += 1
                }
                guard let value = Double(text) else { return [] }
                tokens.append(.number(value))
                continue
            }
            if c.isLetter && c != "x" || (c == "x" && i + 1 < chars.count && chars[i + 1].isLetter) {
                var name = ""
                while i < chars.count, chars[i].isLetter || chars[i].isNumber { name.append(chars[i]); i += 1 }
                tokens.append(.identifier(name))
                continue
            }
            switch c {
            case "+", "-", "^", "%": tokens.append(.op(c))
            case "*", "×", "x", "·": tokens.append(.op("*"))
            case "/", "÷", ":": tokens.append(.op("/"))
            case "−": tokens.append(.op("-"))
            case "(": tokens.append(.open)
            case ")": tokens.append(.close)
            case "π": tokens.append(.identifier("pi"))
            default: return [] // unknown character: not an expression
            }
            i += 1
        }
        return tokens
    }

    // MARK: - Parser

    struct Parser {
        let tokens: [Token]
        var position = 0

        var isAtEnd: Bool { position >= tokens.count }
        private var current: Token? { isAtEnd ? nil : tokens[position] }

        mutating func expression() -> Double? {
            guard var value = term() else { return nil }
            while case .op(let op)? = current, op == "+" || op == "-" {
                position += 1
                guard let rhs = term() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        mutating func term() -> Double? {
            guard var value = power() else { return nil }
            while true {
                if case .op(let op)? = current, op == "*" || op == "/" {
                    position += 1
                    guard let rhs = power() else { return nil }
                    if op == "/" && rhs == 0 { return nil }
                    value = op == "*" ? value * rhs : value / rhs
                } else if case .identifier("mod")? = current {
                    position += 1
                    guard let rhs = power(), rhs != 0 else { return nil }
                    value = value.truncatingRemainder(dividingBy: rhs)
                } else {
                    return value
                }
            }
        }

        mutating func power() -> Double? {
            guard let base = unary() else { return nil }
            if case .op("^")? = current {
                position += 1
                guard let exponent = power() else { return nil }
                return pow(base, exponent)
            }
            return base
        }

        mutating func unary() -> Double? {
            if case .op(let op)? = current, op == "-" || op == "+" {
                position += 1
                guard let value = unary() else { return nil }
                return op == "-" ? -value : value
            }
            return postfix()
        }

        mutating func postfix() -> Double? {
            guard let value = primary() else { return nil }
            if case .op("%")? = current {
                position += 1
                return value / 100
            }
            return value
        }

        mutating func primary() -> Double? {
            switch current {
            case .number(let value)?:
                position += 1
                return value
            case .open?:
                position += 1
                guard let value = expression(), case .close? = current else { return nil }
                position += 1
                return value
            case .identifier(let name)?:
                position += 1
                switch name {
                case "pi": return .pi
                case "e": return M_E
                default: break
                }
                guard case .open? = current else { return nil }
                position += 1
                guard let argument = expression(), case .close? = current else { return nil }
                position += 1
                return Self.apply(name, argument)
            default:
                return nil
            }
        }

        static func apply(_ function: String, _ x: Double) -> Double? {
            switch function {
            case "sqrt": x >= 0 ? sqrt(x) : nil
            case "abs": abs(x)
            case "round": x.rounded()
            case "floor": floor(x)
            case "ceil": ceil(x)
            case "ln": x > 0 ? log(x) : nil
            case "log": x > 0 ? log10(x) : nil
            case "sin": sin(x)
            case "cos": cos(x)
            case "tan": tan(x)
            default: nil
            }
        }
    }
}
