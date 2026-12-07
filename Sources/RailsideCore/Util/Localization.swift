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
        get { Language(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .english }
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
                Bundle.preferredLocalizations(from: ["en", "it"], forPreferences: Locale.preferredLanguages)
                    .first.flatMap { $0 == "en" ? nil : $0 }
            }
            let bundle = code
                .flatMap { Bundle.main.path(forResource: $0, ofType: "lproj") }
                .flatMap(Bundle.init(path:))
            cached = (current, bundle)
            return bundle
        }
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
