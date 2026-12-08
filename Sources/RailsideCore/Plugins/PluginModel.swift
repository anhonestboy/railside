import Foundation

// Status plugins: an external script writes `status.json` into its own folder under
// ~/Library/Application Support/Railside/Plugins/<id>/, and Railside renders it with one generic
// section. Plugins are data only: no code is ever loaded into Railside. See docs/plugins.md.

/// Overall state reported by a plugin's script.
public enum PluginState: String, Codable, Sendable, CaseIterable, Comparable {
    case ok, warning, error, running, unknown

    /// Unknown values (typos, newer formats) decode as `.unknown` instead of failing the file.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PluginState(rawValue: raw.lowercased()) ?? .unknown
    }

    /// Severity order, used to combine the script's state with staleness.
    private var rank: Int {
        switch self {
        case .unknown: 0
        case .ok: 1
        case .running: 2
        case .warning: 3
        case .error: 4
        }
    }

    public static func < (lhs: PluginState, rhs: PluginState) -> Bool { lhs.rank < rhs.rank }
}

/// `manifest.json`: written once by hand. Optional — a folder with only `status.json` works too.
public struct PluginManifest: Codable, Sendable, Equatable {
    public var version: Int?
    /// Must match the folder name when present (the folder name is the plugin id).
    public var id: String?
    public var name: String?
    /// SF Symbol for the ring and the panel.
    public var symbol: String?
    /// One sentence, shown in Settings and in the catalog.
    public var description: String?
    public var author: String?
    /// No new status for this long → the plugin turns orange ("no run for N hours").
    public var staleAfterHours: Double?
    public var actions: [PluginAction]?
    /// A command Railside runs by itself every N minutes (after the user allowed it once).
    public var schedule: PluginSchedule?
    /// Options the user edits in Settings → Plugins, saved in settings.json.
    public var settings: [PluginSetting]?

    enum CodingKeys: String, CodingKey {
        case version, id, name, symbol, description, author, actions, schedule, settings
        case staleAfterHours = "stale_after_hours"
    }

    public init(version: Int? = 1, id: String? = nil, name: String? = nil, symbol: String? = nil,
                staleAfterHours: Double? = nil, actions: [PluginAction]? = nil, schedule: PluginSchedule? = nil) {
        self.version = version
        self.id = id
        self.name = name
        self.symbol = symbol
        self.staleAfterHours = staleAfterHours
        self.actions = actions
        self.schedule = schedule
    }
}

/// `"schedule": { "command": ["/bin/zsh", "{dir}/run.sh"], "every_minutes": 60 }`.
///
/// Railside runs it, not launchd, so macOS privacy permissions (external disks, Photos, Documents)
/// are asked once for Railside instead of failing silently in a background job.
public struct PluginSchedule: Codable, Sendable, Equatable {
    public var command: [String]
    public var everyMinutes: Double

    enum CodingKeys: String, CodingKey {
        case command
        case everyMinutes = "every_minutes"
    }

    public init(command: [String], everyMinutes: Double) {
        self.command = command
        self.everyMinutes = everyMinutes
    }

    /// Never more often than once a minute.
    public var interval: TimeInterval { max(1, everyMinutes) * 60 }
}

/// A button in the plugin's panel. Exactly one of `command`, `open`, `reveal`.
/// Actions live only in the manifest: `status.json` can never add or change them.
public struct PluginAction: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var title: String
    public var symbol: String?
    /// Executable + arguments, run without a shell. `~/` and `{uid}` are expanded.
    public var command: [String]?
    /// A URL or a path, opened with its default app.
    public var open: String?
    /// A path, shown in Finder.
    public var reveal: String?
    /// Ask for a second click every time (on top of the one-time permission for commands).
    public var confirm: Bool?

    public init(id: String, title: String, symbol: String? = nil, command: [String]? = nil,
                open: String? = nil, reveal: String? = nil, confirm: Bool? = nil) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.command = command
        self.open = open
        self.reveal = reveal
        self.confirm = confirm
    }
}

/// `status.json`: rewritten by the script on every run (atomically: temp file + rename).
public struct PluginStatus: Codable, Sendable, Equatable {
    public var version: Int?
    public var state: PluginState
    public var startedAt: Date?
    public var finishedAt: Date?
    public var summary: String?
    /// 0...1, while `state` is `running`.
    public var progress: Double?
    public var items: [Item]?
    public var issues: [Issue]?

    public struct Item: Codable, Sendable, Equatable {
        public var label: String
        public var value: String
        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }
    }

    public struct Issue: Codable, Sendable, Equatable {
        public enum Severity: String, Codable, Sendable {
            case error, warning, info
            public init(from decoder: Decoder) throws {
                let raw = try decoder.singleValueContainer().decode(String.self)
                self = Severity(rawValue: raw.lowercased()) ?? .error
            }
        }
        public var severity: Severity
        public var message: String
        /// How to solve it, in words.
        public var fix: String?

        public init(severity: Severity = .error, message: String, fix: String? = nil) {
            self.severity = severity
            self.message = message
            self.fix = fix
        }

        enum CodingKeys: String, CodingKey { case severity, message, fix }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            severity = try container.decodeIfPresent(Severity.self, forKey: .severity) ?? .error
            message = try container.decode(String.self, forKey: .message)
            fix = try container.decodeIfPresent(String.self, forKey: .fix)
        }
    }

    enum CodingKeys: String, CodingKey {
        case version, state, summary, progress, items, issues
        case startedAt = "started_at"
        case finishedAt = "finished_at"
    }

    public init(version: Int? = 1, state: PluginState, startedAt: Date? = nil, finishedAt: Date? = nil,
                summary: String? = nil, progress: Double? = nil, items: [Item]? = nil, issues: [Issue]? = nil) {
        self.version = version
        self.state = state
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.summary = summary
        self.progress = progress
        self.items = items
        self.issues = issues
    }

    public var errorCount: Int { (issues ?? []).filter { $0.severity == .error }.count }
}

/// One folder of the Plugins directory, as last read from disk.
public struct Plugin: Sendable, Equatable, Identifiable {
    /// The folder name.
    public let id: String
    public let directory: URL
    public var manifest: PluginManifest?
    public var manifestError: String?
    public var status: PluginStatus?
    public var statusError: String?
    /// Hash of the plugin's code (every file but status.json, manifest.json and logs): a command's
    /// permission is tied to it, so changed code asks again.
    public var codeHash: String

    public init(id: String, directory: URL, manifest: PluginManifest? = nil, manifestError: String? = nil,
                status: PluginStatus? = nil, statusError: String? = nil, codeHash: String = "") {
        self.codeHash = codeHash
        self.id = id
        self.directory = directory
        self.manifest = manifest
        self.manifestError = manifestError
        self.status = status
        self.statusError = statusError
    }

    /// Module id in Railside's layout, prefixed so it can't collide with built-in sections.
    public var moduleID: String { Plugin.moduleIDPrefix + id }
    public static let moduleIDPrefix = "plugin."

    public var name: String {
        if let name = manifest?.name, !name.isEmpty { return name }
        return id.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ").capitalized
    }

    public var symbol: String { manifest?.symbol ?? "puzzlepiece.extension" }
    public var actions: [PluginAction] { manifest?.actions ?? [] }

    /// The schedule as an action: same permission as a button running the same command.
    public var scheduledAction: PluginAction? {
        manifest?.schedule.map { PluginAction(id: "schedule", title: name, command: $0.command) }
    }

    /// Whether the schedule should run now: never ran in this session and the last status is older
    /// than the interval (or missing), or the interval has passed since the last scheduled run.
    public func scheduleIsDue(now: Date, lastScheduledRun: Date?) -> Bool {
        guard let schedule = manifest?.schedule else { return false }
        // Running (from the schedule or elsewhere): wait, unless it's been running for a whole interval.
        if status?.state == .running, let started = status?.startedAt, now.timeIntervalSince(started) < schedule.interval {
            return false
        }
        if let lastScheduledRun { return now.timeIntervalSince(lastScheduledRun) >= schedule.interval }
        guard let last = status?.finishedAt ?? status?.startedAt else { return true }
        return now.timeIntervalSince(last) >= schedule.interval
    }
    public var statusURL: URL { directory.appendingPathComponent("status.json") }
    public var manifestURL: URL { directory.appendingPathComponent("manifest.json") }
}

// MARK: - Evaluation

/// What Railside shows for a plugin right now: the script's state, adjusted for staleness and
/// unreadable files.
public struct PluginEvaluation: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        case manifestUnreadable(String)
        case statusUnreadable(String)
        case noStatus
        /// No finished run for this many hours (more than `stale_after_hours`).
        case stale(hours: Int)
        /// `running` for longer than `stale_after_hours`: the script probably died.
        case stuck(hours: Int)
    }

    public var state: PluginState
    /// Why the state differs from what the script wrote, if it does.
    public var reason: Reason?
    public var errorCount: Int
    /// When the last run finished (or started, while running).
    public var lastRun: Date?

    /// Stable key of a bad state, so the same failure is notified only once.
    /// `nil` when there's nothing to alert about (ok, running, warning without staleness, no status yet).
    public var alertKey: String? {
        let stamp = lastRun.map { String(Int($0.timeIntervalSince1970)) } ?? "-"
        switch reason {
        case .stale: return "stale|\(stamp)"
        case .stuck: return "stuck|\(stamp)"
        case .manifestUnreadable: return "manifest"
        case .statusUnreadable: return "status"
        case .noStatus, nil: return state == .error ? "error|\(stamp)" : nil
        }
    }
}

public extension Plugin {
    func evaluate(now: Date = Date()) -> PluginEvaluation {
        if let manifestError {
            return PluginEvaluation(state: .error, reason: .manifestUnreadable(manifestError), errorCount: 1, lastRun: nil)
        }
        if let statusError {
            return PluginEvaluation(state: .error, reason: .statusUnreadable(statusError), errorCount: 1, lastRun: nil)
        }
        guard let status else {
            return PluginEvaluation(state: .unknown, reason: .noStatus, errorCount: 0, lastRun: nil)
        }
        let staleAfter = manifest?.staleAfterHours.map { $0 * 3600 }
        let errors = status.errorCount

        if status.state == .running {
            let started = status.startedAt
            if let staleAfter, let started, now.timeIntervalSince(started) > staleAfter {
                return PluginEvaluation(state: .warning, reason: .stuck(hours: Int(now.timeIntervalSince(started) / 3600)),
                                        errorCount: errors, lastRun: started)
            }
            return PluginEvaluation(state: .running, reason: nil, errorCount: errors, lastRun: started)
        }

        let lastRun = status.finishedAt ?? status.startedAt
        if let staleAfter, let lastRun, now.timeIntervalSince(lastRun) > staleAfter {
            return PluginEvaluation(state: max(status.state, .warning),
                                    reason: .stale(hours: Int(now.timeIntervalSince(lastRun) / 3600)),
                                    errorCount: errors, lastRun: lastRun)
        }
        return PluginEvaluation(state: status.state, reason: nil, errorCount: errors, lastRun: lastRun)
    }
}
