#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation
import RailsideCore

// `railside tools <op> …`: the quick tools (calculator, lorem ipsum, text transforms, UUID,
// timestamps) as one JSON object on stdout, for panels. Results that are "not ok" (an invalid
// expression…) are data: exit 0. Usage errors: message on stderr, exit 2.

let toolsUsage = """
Usage: railside tools calc --input "15% × 80" [--locale en_US_POSIX]
       railside tools lorem [--count 2] [--unit words|sentences|paragraphs] [--seed n]
       railside tools transform --op <id> --input TEXT        (railside tools transform --list)
       railside tools uuid [--count 4] [--uppercase]
       railside tools timestamp [--input now|UNIX|UNIX_MS|ISO-8601]
       --input - reads the text from stdin.
"""

/// Compact, deterministic JSON (sorted keys) followed by a newline.
func printJSON<T: Encodable>(_ value: T) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
    guard let data = try? encoder.encode(value) else {
        FileHandle.standardError.write(Data("railside: couldn't encode the result\n".utf8))
        exit(1)
    }
    FileHandle.standardOutput.write(data + Data("\n".utf8))
}

func usageError(_ message: String, _ usage: String) -> Never {
    FileHandle.standardError.write(Data("railside: \(message)\n\(usage)\n".utf8))
    exit(2)
}

/// `--flag value` options plus bare flags, parsed once.
struct CLIOptions {
    private(set) var values: [String: [String]] = [:]
    private(set) var flags: Set<String> = []
    private(set) var positional: [String] = []

    init(_ args: [String], valued: Set<String>, flags known: Set<String>, usage: String) {
        var index = 0
        while index < args.count {
            let arg = args[index]
            if valued.contains(arg) {
                guard index + 1 < args.count else { usageError("\(arg) needs a value", usage) }
                values[arg, default: []].append(args[index + 1])
                index += 2
                continue
            }
            if known.contains(arg) {
                flags.insert(arg)
            } else if arg.hasPrefix("--") {
                usageError("unknown option \(arg)", usage)
            } else {
                positional.append(arg)
            }
            index += 1
        }
    }

    func value(_ name: String) -> String? { values[name]?.last }
    func all(_ name: String) -> [String] { values[name] ?? [] }
    func has(_ flag: String) -> Bool { flags.contains(flag) }
}

func runTools(_ args: [String]) -> Never {
    guard let op = args.first, !op.hasPrefix("-") else { usageError("missing tool", toolsUsage) }
    let options = CLIOptions(Array(args.dropFirst()),
                             valued: ["--input", "--locale", "--count", "--unit", "--seed", "--op"],
                             flags: ["--list", "--lowercase", "--uppercase", "--json"], usage: toolsUsage)

    func input(required: Bool) -> String? {
        guard let raw = options.value("--input") else {
            if required { usageError("\(op) needs --input", toolsUsage) }
            return nil
        }
        guard raw == "-" else { return raw }
        var text = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
        if text.hasSuffix("\n") { text.removeLast() } // `echo` adds one
        return text
    }

    func count(default fallback: Int) -> Int {
        guard let raw = options.value("--count") else { return fallback }
        guard let number = Int(raw), number > 0 else { usageError("--count needs a positive number", toolsUsage) }
        return number
    }

    switch op {
    case "calc", "calculator":
        let locale = options.value("--locale").map(Locale.init(identifier:)) ?? QuickTools.machineLocale
        printJSON(QuickTools.calculate(input(required: true) ?? "", locale: locale))

    case "lorem":
        let unitName = options.value("--unit") ?? "paragraphs"
        guard let unit = LoremIpsum.Unit(rawValue: unitName) else {
            usageError("--unit must be words, sentences or paragraphs", toolsUsage)
        }
        var seed: UInt64?
        if let raw = options.value("--seed") {
            guard let parsed = UInt64(raw) else { usageError("--seed needs a non-negative integer", toolsUsage) }
            seed = parsed
        }
        printJSON(QuickTools.lorem(count: count(default: 2), unit: unit, seed: seed))

    case "transform":
        if options.has("--list") {
            printJSON(QuickTools.transforms)
            break
        }
        guard let name = options.value("--op") ?? options.positional.first else {
            usageError("transform needs --op (see railside tools transform --list)", toolsUsage)
        }
        guard let transform = TextTransform(rawValue: name) else {
            usageError("unknown transform \(name): " + TextTransform.allCases.map(\.rawValue).joined(separator: ", "), toolsUsage)
        }
        printJSON(QuickTools.transform(input(required: true) ?? "", with: transform))

    case "uuid":
        printJSON(QuickTools.uuids(count: count(default: 4), lowercase: !options.has("--uppercase")))

    case "timestamp", "time":
        printJSON(QuickTools.timestamp(input(required: false) ?? "now"))

    default:
        usageError("unknown tool \(op)", toolsUsage)
    }
    exit(0)
}
