import Foundation

/// Tiny localization layer.
///
/// - English is the source language: keys *are* the English strings, so a missing
///   translation always falls back to readable English.
/// - Translations live in `Resources/<lang>.lproj/Localizable.strings` and are copied into
///   the app bundle by `scripts/build-app.sh` (SwiftPM resource bundles can't live inside a
///   signed .app, so we deliberately don't use `Bundle.module`).
/// - The language is an app preference (default: English), not only the system language.
public enum Localization {
    public enum Language: String, CaseIterable, Sendable {
        case english = "en"
        case italian = "it"
        case system

        /// Each language is named in itself, as macOS does.
        public var nativeName: String {
            switch self {
            case .english: "English"
            case .italian: "Italiano"
            case .system: L("System language")
            }
        }
    }

    static let defaultsKey = "language"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cached: (language: Language, bundle: Bundle?)?

    public static var language: Language {
        get {
            #if os(Linux)
            // The Linux panel passes its own language setting to the CLI it launches.
            if let env = ProcessInfo.processInfo.environment["RAILSIDE_LANGUAGE"], let language = Language(rawValue: env) {
                return language
            }
            #endif
            return Language(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .english
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            lock.withLock { cached = nil }
        }
    }

    /// The `.lproj` bundle to read from, or nil for English.
    static func bundle() -> Bundle? {
        lock.withLock {
            let current = language
            if let cached, cached.language == current { return cached.bundle }
            let code: String? = switch current {
            case .english: nil
            case .italian: "it"
            case .system:
                systemLanguageCode()
            }
            let bundle = code
                .flatMap { lprojPath($0) }
                .flatMap(Bundle.init(path:))
            cached = (current, bundle)
            return bundle
        }
    }
}

extension Localization {
    static func systemLanguageCode() -> String? {
        #if os(Linux)
        // Foundation on Linux doesn't read LANG into preferredLanguages.
        let env = ProcessInfo.processInfo.environment
        let value = [env["LC_ALL"], env["LC_MESSAGES"], env["LANG"]].compactMap { $0 }.first { !$0.isEmpty } ?? ""
        return value.hasPrefix("it") ? "it" : nil
        #else
        return Bundle.preferredLocalizations(from: ["en", "it"], forPreferences: Locale.preferredLanguages)
            .first.flatMap { $0 == "en" ? nil : $0 }
        #endif
    }

    static func lprojPath(_ code: String) -> String? {
        #if os(Linux)
        // RAILSIDE_LOCALIZATIONS points at a folder holding `<code>.lproj` (the repo's Resources).
        if let dir = ProcessInfo.processInfo.environment["RAILSIDE_LOCALIZATIONS"] {
            let path = (dir as NSString).appendingPathComponent("\(code).lproj")
            if FileManager.default.fileExists(atPath: path) { return path }
        }
        #endif
        return Bundle.main.path(forResource: code, ofType: "lproj")
    }
}

/// Localized string for an English key.
public func L(_ key: String) -> String {
    guard let bundle = Localization.bundle() else { return key }
    return bundle.localizedString(forKey: key, value: key, table: nil)
}

/// Singular/plural: `Lp("1 note", "%ld notes", count)`. Both keys are translated separately.
public func Lp(_ one: String, _ other: String, _ count: Int) -> String {
    count == 1 ? L(one) : L(other, count)
}

/// Localized format string, e.g. `L("%ld processes", count)`.
public func L(_ key: String, _ arguments: CVarArg...) -> String {
    String(format: L(key), arguments: arguments)
}
