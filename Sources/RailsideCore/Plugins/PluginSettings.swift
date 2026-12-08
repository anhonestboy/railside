import Foundation

/// A setting a plugin declares in its manifest, edited in Settings → Plugins (no script editing):
///
///     "settings": [
///       { "key": "URLS", "title": "Websites", "type": "list", "placeholder": "https://example.com" },
///       { "key": "SLOW_SECONDS", "title": "Slow above (seconds)", "type": "number", "default": 3 }
///     ]
///
/// Values live in `settings.json` next to the script. Scripts read them with
/// `eval "$(railside settings <id>)"` (zsh/bash assignments), and commands started by Railside also
/// get them as environment variables (lists joined by newlines).
public struct PluginSetting: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case text, number, toggle, list, folder, folders
    }

    public var key: String
    public var title: String
    public var type: Kind
    /// One line under the title.
    public var help: String?
    public var placeholder: String?
    public var `default`: PluginSettingValue?

    public var id: String { key }

    public init(key: String, title: String, type: Kind, help: String? = nil, placeholder: String? = nil,
                default value: PluginSettingValue? = nil) {
        self.key = key
        self.title = title
        self.type = type
        self.help = help
        self.placeholder = placeholder
        self.default = value
    }

    /// Names a setting can't use: they'd clobber the environment a script relies on, or make the
    /// shell, the dynamic loader or an interpreter run other code (`ZDOTDIR=.` → `./.zshenv`).
    static let reservedKeys: Set<String> = [
        "PATH", "HOME", "USER", "LOGNAME", "SHELL", "IFS", "PWD", "OLDPWD", "TMPDIR", "LANG", "TERM", "ID", "RS",
        "RAILSIDE", "RAILSIDE_PLUGIN_ID", "RAILSIDE_PLUGIN_DIR", "RAILSIDE_PLUGINS_DIR",
        "ZDOTDIR", "ENV", "BASH_ENV", "CDPATH", "FPATH", "MODULE_PATH", "PROMPT_COMMAND", "PS4", "HISTFILE", "MAIL", "MAILPATH",
        "EDITOR", "VISUAL", "PAGER", "BROWSER", "SSH_ASKPASS", "SUDO_ASKPASS", "SSH_AUTH_SOCK", "DISPLAY", "WAYLAND_DISPLAY",
        "DBUS_SESSION_BUS_ADDRESS", "NODE_OPTIONS", "NODE_PATH", "PYTHONPATH", "PYTHONSTARTUP", "PYTHONHOME", "PYTHONUSERBASE",
        "PERL5LIB", "PERL5OPT", "PERLLIB", "RUBYOPT", "RUBYLIB", "GEM_HOME", "GEM_PATH", "JAVA_TOOL_OPTIONS", "_JAVA_OPTIONS",
        "CLASSPATH", "GOFLAGS", "CURL_HOME", "WGETRC", "GNUPGHOME", "MANPAGER", "LESSOPEN", "LESSCLOSE", "TZDIR",
    ]
    static let reservedPrefixes = ["LD_", "DYLD_", "GIT_", "LC_", "XDG_", "BASH_FUNC_", "NPM_CONFIG_", "PIP_", "HOMEBREW_", "RAILSIDE_"]

    /// Shell-safe names that can't clobber the environment a script relies on.
    public var hasValidKey: Bool {
        guard let first = key.first, first.isUppercase, first.isASCII, key.count <= 40, !Self.reservedKeys.contains(key),
              !Self.reservedPrefixes.contains(where: key.hasPrefix) else { return false }
        return key.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber || $0 == "_") }
    }

    /// The value to use when the user hasn't set one.
    public var fallback: PluginSettingValue {
        if let value = self.default { return value }
        switch type {
        case .text, .folder: return .string("")
        case .number: return .number(0)
        case .toggle: return .bool(false)
        case .list, .folders: return .list([])
        }
    }
}

public enum PluginSettingValue: Codable, Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case list([String])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else { self = .list(try container.decode([String].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .list(let value): try container.encode(value)
        }
    }

    public var strings: [String] {
        switch self {
        case .list(let values): values
        case .string(let value): value.isEmpty ? [] : [value]
        case .number, .bool: [text]
        }
    }

    /// One line: numbers without a trailing ".0", toggles as 1/0.
    public var text: String {
        switch self {
        case .string(let value): value
        case .number(let value): value.rounded() == value && abs(value) < 1e15 ? String(Int(value)) : String(value)
        case .bool(let value): value ? "1" : "0"
        case .list(let values): values.joined(separator: "\n")
        }
    }

    /// Coerced to what the setting expects (a hand-edited settings.json can't break a script).
    func normalized(for kind: PluginSetting.Kind) -> PluginSettingValue {
        switch kind {
        case .text, .folder: return .string(strings.first ?? "")
        case .number:
            if case .number = self { return self }
            return .number(Double(text) ?? 0)
        case .toggle:
            if case .bool = self { return self }
            return .bool(["1", "true", "yes"].contains(text.lowercased()))
        case .list, .folders: return .list(strings)
        }
    }
}

public extension PluginStorage {
    static func settingsURL(_ plugin: Plugin) -> URL { plugin.directory.appendingPathComponent("settings.json") }

    /// What the user saved, keyed by setting key.
    static func savedSettings(_ plugin: Plugin) -> [String: PluginSettingValue] {
        (try? Data(contentsOf: settingsURL(plugin)))
            .flatMap { try? JSONDecoder().decode([String: PluginSettingValue].self, from: $0) } ?? [:]
    }

    /// Every declared setting with its value: saved, else default. `~` expands in folders.
    static func resolvedSettings(_ plugin: Plugin) -> [(setting: PluginSetting, value: PluginSettingValue)] {
        let saved = savedSettings(plugin)
        return (plugin.manifest?.settings ?? []).filter(\.hasValidKey).map { setting in
            var value = (saved[setting.key] ?? setting.fallback).normalized(for: setting.type)
            if setting.type == .folder || setting.type == .folders {
                value = setting.type == .folder
                    ? .string(expandTilde(value.strings.first ?? ""))
                    : .list(value.strings.map(expandTilde))
            }
            return (setting, value)
        }
    }

    static func saveSettings(_ values: [String: PluginSettingValue], for plugin: Plugin) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(values).write(to: settingsURL(plugin), options: .atomic)
    }

    /// `KEY='value'` / `KEY=('a' 'b')` lines for `eval` in zsh or bash.
    static func shellAssignments(_ plugin: Plugin) -> String {
        resolvedSettings(plugin).map { setting, value in
            switch setting.type {
            case .list, .folders:
                "\(setting.key)=(" + value.strings.map(PluginActionSafety.shellQuoted).joined(separator: " ") + ")"
            default:
                "\(setting.key)=" + PluginActionSafety.shellQuoted(value.text)
            }
        }.joined(separator: "\n")
    }

    /// For commands started by Railside: one variable per setting, lists joined by newlines.
    static func environment(_ plugin: Plugin) -> [String: String] {
        Dictionary(resolvedSettings(plugin).map { ($0.setting.key, $0.value.text) }, uniquingKeysWith: { first, _ in first })
    }

    private static func expandTilde(_ path: String) -> String {
        path == "~" || path.hasPrefix("~/") ? NSHomeDirectory() + path.dropFirst(1) : path
    }
}
