import Foundation

/// The quick tools as plain data, for front ends that don't link SwiftUI (`railside tools …`, the
/// Linux Quickshell panel). Every result is `Codable` and carries `ok` plus either a value or an
/// `error`, so a front end can render it without knowing the tool.
public enum QuickTools {
    /// `en_US_POSIX`: "12.5", no grouping surprises — what the macOS copy button copies.
    public static let machineLocale = Locale(identifier: "en_US_POSIX")

    // MARK: Calculator

    public struct Calculation: Codable, Sendable, Equatable {
        public var ok: Bool
        public var value: Double?
        public var text: String?
        public var error: String?
    }

    public static func calculate(_ input: String, locale: Locale = machineLocale) -> Calculation {
        if input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return Calculation(ok: false, error: "Empty expression")
        }
        guard let value = Calculator.evaluate(input) else {
            return Calculation(ok: false, error: "Not a valid expression")
        }
        return Calculation(ok: true, value: value, text: Calculator.format(value, locale: locale))
    }

    // MARK: Text

    public struct TextOutput: Codable, Sendable, Equatable {
        public var ok: Bool
        public var text: String?
        public var error: String?
    }

    /// Same text as the macOS Lorem tool for the same count and unit (same seed).
    public static func lorem(count: Int, unit: LoremIpsum.Unit, seed: UInt64? = nil) -> TextOutput {
        TextOutput(ok: true, text: LoremIpsum.generate(count, unit, seed: seed ?? LoremIpsum.seed(count: count, unit: unit)))
    }

    /// Empty input gives empty output (as in the macOS panel), not an error.
    public static func transform(_ input: String, with transform: TextTransform) -> TextOutput {
        if input.isEmpty { return TextOutput(ok: true, text: "") }
        guard let output = transform.apply(input) else { return TextOutput(ok: false, error: "Can't convert this input") }
        return TextOutput(ok: true, text: output)
    }

    public struct TransformInfo: Codable, Sendable, Equatable {
        public var id: String
        public var label: String
    }

    public static var transforms: [TransformInfo] {
        TextTransform.allCases.map { TransformInfo(id: $0.rawValue, label: $0.label) }
    }

    // MARK: UUID

    public struct UUIDs: Codable, Sendable, Equatable {
        public var ok: Bool
        public var values: [String]
    }

    /// 1…100 random (v4) UUIDs; the macOS panel shows 4, lowercase by default.
    public static func uuids(count: Int = 4, lowercase: Bool = true) -> UUIDs {
        UUIDs(ok: true, values: (0..<max(1, min(count, 100))).map { _ in
            let value = UUID().uuidString
            return lowercase ? value.lowercased() : value
        })
    }

    // MARK: Timestamps

    public struct Timestamp: Codable, Sendable, Equatable {
        public var ok: Bool
        public var unixSeconds: Int64?
        public var unixMilliseconds: Int64?
        public var iso8601: String?
        public var local: String?
        public var relative: String?
        public var error: String?
    }

    /// "now"/empty, unix seconds, unix milliseconds or ISO 8601 (see `TimestampTool.parse`).
    public static func timestamp(_ input: String, now: Date = Date()) -> Timestamp {
        guard let result = TimestampTool.parse(input, now: now) else {
            return Timestamp(ok: false, error: "Not a date I understand")
        }
        return Timestamp(ok: true, unixSeconds: Int64(result.unixSeconds), unixMilliseconds: Int64(result.unixMilliseconds),
                         iso8601: result.iso8601, local: result.local, relative: result.relative)
    }
}

public extension LoremIpsum {
    /// The seed the macOS Lorem tool uses for a count and unit.
    static func seed(count: Int, unit: Unit) -> UInt64 {
        UInt64(max(0, min(count, 200) * 31 + unit.rawValue.count))
    }
}
