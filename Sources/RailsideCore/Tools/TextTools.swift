#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

// MARK: - Lorem ipsum

public enum LoremIpsum {
    public enum Unit: String, CaseIterable, Sendable { case words, sentences, paragraphs }

    static let words = """
    lorem ipsum dolor sit amet consectetur adipiscing elit sed do eiusmod tempor incididunt ut labore et dolore \
    magna aliqua enim ad minim veniam quis nostrud exercitation ullamco laboris nisi aliquip ex ea commodo \
    consequat duis aute irure in reprehenderit voluptate velit esse cillum fugiat nulla pariatur excepteur sint \
    occaecat cupidatat non proident sunt culpa qui officia deserunt mollit anim id est laborum curabitur pretium \
    tincidunt lacus nulla gravida orci a odio nullam varius turpis et commodo pharetra est eros bibendum elit nec \
    luctus magna felis sollicitudin mauris integer tellus
    """.split(separator: " ").map(String.init)

    /// Deterministic for a given seed, so the same request gives the same text.
    public static func generate(_ count: Int, _ unit: Unit, seed: UInt64 = 42) -> String {
        var rng = SeededGenerator(seed: seed)
        let count = max(1, min(count, 200))
        switch unit {
        case .words:
            return capitalized(Array(words.prefix(2)) + (0..<max(0, count - 2)).map { _ in words.randomElement(using: &rng)! })
                .prefix(count).joined(separator: " ")
        case .sentences:
            return (0..<count).map { sentence(first: $0 == 0, rng: &rng) }.joined(separator: " ")
        case .paragraphs:
            return (0..<count).map { index in
                (0..<Int.random(in: 4...6, using: &rng)).map { sentence(first: index == 0 && $0 == 0, rng: &rng) }
                    .joined(separator: " ")
            }.joined(separator: "\n\n")
        }
    }

    private static func sentence(first: Bool, rng: inout SeededGenerator) -> String {
        let length = Int.random(in: 8...16, using: &rng)
        var picked = (0..<length).map { _ in words.randomElement(using: &rng)! }
        if first { picked = ["lorem", "ipsum", "dolor", "sit", "amet"] + picked.dropFirst(5) }
        return capitalized(picked).joined(separator: " ") + "."
    }

    private static func capitalized(_ words: [String]) -> [String] {
        guard let first = words.first else { return [] }
        return [first.prefix(1).uppercased() + first.dropFirst()] + words.dropFirst()
    }
}

/// SplitMix64: tiny, fast, good enough for placeholder text.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Text transforms

public enum TextTransform: String, CaseIterable, Identifiable, Sendable {
    case camel, pascal, snake, kebab, constant, title, upper, lower
    case base64Encode, base64Decode, urlEncode, urlDecode, jsonPretty, jsonMinify, sha256, md5

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .camel: "camelCase"
        case .pascal: "PascalCase"
        case .snake: "snake_case"
        case .kebab: "kebab-case"
        case .constant: "CONSTANT_CASE"
        case .title: "Title Case"
        case .upper: "UPPERCASE"
        case .lower: "lowercase"
        case .base64Encode: "Base64 ↑"
        case .base64Decode: "Base64 ↓"
        case .urlEncode: "URL ↑"
        case .urlDecode: "URL ↓"
        case .jsonPretty: "JSON { }"
        case .jsonMinify: "JSON min"
        case .sha256: "SHA-256"
        case .md5: "MD5"
        }
    }

    /// nil when the input can't be transformed (invalid Base64/JSON...).
    public func apply(_ input: String) -> String? {
        switch self {
        case .camel: return Self.joinWords(input, separator: "", capitalizeFirst: false)
        case .pascal: return Self.joinWords(input, separator: "", capitalizeFirst: true)
        case .snake: return Self.words(input).map { $0.lowercased() }.joined(separator: "_")
        case .kebab: return Self.words(input).map { $0.lowercased() }.joined(separator: "-")
        case .constant: return Self.words(input).map { $0.uppercased() }.joined(separator: "_")
        case .title: return Self.words(input).map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }.joined(separator: " ")
        case .upper: return input.uppercased()
        case .lower: return input.lowercased()
        case .base64Encode: return Data(input.utf8).base64EncodedString()
        case .base64Decode:
            var padded = input.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while padded.count % 4 != 0 { padded += "=" }
            return Data(base64Encoded: padded).flatMap { String(data: $0, encoding: .utf8) }
        case .urlEncode: return input.addingPercentEncoding(withAllowedCharacters: .urlQueryValueAllowed)
        case .urlDecode: return input.removingPercentEncoding
        case .jsonPretty, .jsonMinify:
            guard let data = input.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return nil }
            let options: JSONSerialization.WritingOptions = self == .jsonPretty
                ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
                : [.withoutEscapingSlashes, .fragmentsAllowed]
            return (try? JSONSerialization.data(withJSONObject: object, options: options)).flatMap { String(data: $0, encoding: .utf8) }
        case .sha256: return SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        case .md5: return Insecure.MD5.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
        }
    }

    /// Splits "helloWorld", "hello_world", "Hello-World", "hello world" into ["hello", "World"...].
    static func words(_ input: String) -> [String] {
        var result: [String] = []
        var current = ""
        var previous: Character?
        for character in input {
            if !(character.isLetter || character.isNumber) {
                if !current.isEmpty { result.append(current); current = "" }
            } else if character.isUppercase, let previous, previous.isLowercase || previous.isNumber {
                result.append(current)
                current = String(character)
            } else {
                current.append(character)
            }
            previous = character
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    private static func joinWords(_ input: String, separator: String, capitalizeFirst: Bool) -> String {
        words(input).enumerated().map { index, word in
            index == 0 && !capitalizeFirst ? word.lowercased() : word.prefix(1).uppercased() + word.dropFirst().lowercased()
        }.joined(separator: separator)
    }
}

private extension CharacterSet {
    static let urlQueryValueAllowed: CharacterSet = {
        var set = CharacterSet.urlQueryAllowed
        set.remove(charactersIn: "&=+?#/")
        return set
    }()
}

// MARK: - Timestamps

public enum TimestampTool {
    public struct Result: Sendable, Equatable {
        public let date: Date
        public var unixSeconds: String { String(Int64(date.timeIntervalSince1970)) }
        public var unixMilliseconds: String { String(Int64((date.timeIntervalSince1970 * 1000).rounded())) }
        public var iso8601: String { date.formatted(.iso8601) }
        public var local: String { date.formatted(date: .complete, time: .standard) }
        public var relative: String { date.formatted(.relative(presentation: .named)) }
    }

    /// Understands "now", unix seconds, unix milliseconds and ISO 8601 dates.
    public static func parse(_ input: String, now: Date = Date()) -> Result? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text.lowercased() == "now" || text.lowercased() == "ora" { return Result(date: now) }
        if let number = Double(text) {
            guard number.isFinite, abs(number) <= 1e15 else { return nil }
            // > 10^11 can't be seconds (year 5138): treat as milliseconds.
            return Result(date: Date(timeIntervalSince1970: abs(number) > 1e11 ? number / 1000 : number))
        }
        let iso = ISO8601DateFormatter()
        for options: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime], [.withFullDate]] {
            iso.formatOptions = options
            if let date = iso.date(from: text) { return Result(date: date) }
        }
        return nil
    }
}
