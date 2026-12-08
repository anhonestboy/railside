import Foundation

// Plugins as plain data for front ends that don't link SwiftUI (`railside plugins --json`, the
// Linux Quickshell panel): everything the macOS PluginStore/PluginModule compute — evaluation,
// resolved action targets, permission keys, schedule due-ness, settings — so a front end only draws.
// Texts are English (the macOS panel localizes its own copy of them).

/// `railside plugins --json`.
public struct PluginsReport: Encodable, Sendable {
    public var root: String
    public var now: String
    public var plugins: [PluginReport]

    /// - Parameters:
    ///   - lastScheduledRuns: when the front end last started each plugin's schedule (plugin id → date).
    ///   - permissions: permission keys the user allowed; nil when the front end doesn't track them
    ///     (then `allowed` is true only for actions that need no permission).
    public init(plugins: [Plugin], root: URL = PluginStorage.root, now: Date = Date(),
                lastScheduledRuns: [String: Date] = [:], permissions: Set<String>? = nil) {
        self.root = root.path
        self.now = PluginStorage.formatDate(now)
        self.plugins = plugins.map {
            PluginReport($0, now: now, lastScheduledRun: lastScheduledRuns[$0.id], permissions: permissions)
        }
    }

    /// Plugins whose schedule should start now (what PluginStore.runDueSchedules does, minus "already
    /// launched by this front end", which only the front end knows). With `requireAllowed`, only
    /// schedules whose command the user allowed (needs the `permissions` passed to `init`).
    public func due(requireAllowed: Bool) -> [String] {
        plugins.filter { plugin in
            guard let schedule = plugin.schedule, schedule.due else { return false }
            return !requireAllowed || schedule.action.allowed
        }.map(\.id)
    }
}

public struct PluginReport: Encodable, Sendable {
    public struct Status: Encodable, Sendable {
        public var state: String
        public var summary: String?
        /// 0…1, only while running.
        public var progress: Double?
        public var items: [PluginStatus.Item]
        public var issues: [PluginStatus.Issue]
        public var startedAt: String?
        public var finishedAt: String?
    }

    public struct Reason: Encodable, Sendable, Equatable {
        /// manifestUnreadable | statusUnreadable | noStatus | stale | stuck
        public var kind: String
        public var detail: String?
        public var hours: Int?
        public var text: String
    }

    public struct Evaluation: Encodable, Sendable {
        public var state: String
        public var stateLabel: String
        public var reason: Reason?
        public var errorCount: Int
        public var lastRun: String?
        public var alertKey: String?
        /// One line: the problem if there is one, otherwise the script's summary.
        public var headline: String
        /// "Last run 2 h ago · took 3 min", "Started 5 min ago".
        public var lastRunLine: String?
        /// Short age for a rail label: "now", "12m", "5h", "3d".
        public var compactAge: String?
    }

    public struct Target: Encodable, Sendable, Equatable {
        /// command | open | reveal | invalid
        public var kind: String
        /// command: executable followed by its arguments, run directly (no shell).
        public var argv: [String]?
        /// open: a URL (`https://…`, `file:///…`).
        public var url: String?
        /// open (files) and reveal: an absolute path.
        public var path: String?
        public var error: String?
    }

    public struct Action: Encodable, Sendable {
        public var id: String
        public var title: String
        public var symbol: String?
        /// The symbol the macOS panel falls back to when the manifest has none.
        public var defaultSymbol: String
        public var confirm: Bool
        /// command | open | reveal | invalid (as written in the manifest).
        public var kind: String
        public var target: Target
        public var displayCommand: String
        public var requiresPermission: Bool
        public var permissionKey: String
        /// No permission needed, or its key is among the allowed ones passed in.
        public var allowed: Bool
    }

    public struct Schedule: Encodable, Sendable {
        public var command: [String]
        public var everyMinutes: Double
        public var intervalSeconds: Double
        /// The schedule as an action (id "schedule"): same permission as a button with that command.
        public var action: Action
        public var due: Bool
        public var lastScheduledRun: String?
    }

    public struct Setting: Encodable, Sendable {
        public var key: String
        public var title: String
        public var type: String
        public var help: String?
        public var placeholder: String?
        public var `default`: PluginSettingValue?
        /// Saved value, else the default, coerced to the type (`~` expanded in folders).
        public var value: PluginSettingValue
    }

    public var id: String
    public var moduleID: String
    public var name: String
    public var symbol: String
    public var description: String?
    public var author: String?
    public var directory: String
    public var codeHash: String
    public var manifestError: String?
    public var statusError: String?
    public var status: Status?
    public var evaluation: Evaluation
    public var staleAfterHours: Double?
    public var actions: [Action]
    public var schedule: Schedule?
    public var settings: [Setting]
    /// The plugin has a schedule the user hasn't allowed yet (the panel asks first).
    public var needsSchedulePermission: Bool
    /// Extra environment for commands (merge into the inherited one; run with the plugin folder as
    /// working directory), as PluginStore does: one variable per setting plus RAILSIDE_PLUGIN_ID/DIR.
    public var environment: [String: String]

    public init(_ plugin: Plugin, now: Date = Date(), lastScheduledRun: Date? = nil, permissions: Set<String>? = nil) {
        let evaluation = plugin.evaluate(now: now)
        id = plugin.id
        moduleID = plugin.moduleID
        name = plugin.name
        symbol = plugin.symbol
        description = plugin.manifest?.description
        author = plugin.manifest?.author
        directory = plugin.directory.path
        codeHash = plugin.codeHash
        manifestError = plugin.manifestError
        statusError = plugin.statusError
        status = plugin.status.map { status in
            Status(state: status.state.rawValue, summary: status.summary,
                   progress: status.state == .running ? status.progress.map { max(0, min(1, $0)) } : nil,
                   items: status.items ?? [], issues: status.issues ?? [],
                   startedAt: status.startedAt.map(PluginStorage.formatDate),
                   finishedAt: status.finishedAt.map(PluginStorage.formatDate))
        }
        self.evaluation = Evaluation(
            state: evaluation.state.rawValue, stateLabel: Self.stateLabel(evaluation.state),
            reason: evaluation.reason.map(Self.reason), errorCount: evaluation.errorCount,
            lastRun: evaluation.lastRun.map(PluginStorage.formatDate), alertKey: evaluation.alertKey,
            headline: Self.headline(plugin, evaluation), lastRunLine: Self.lastRunLine(plugin, evaluation, now: now),
            compactAge: evaluation.state == .running || evaluation.state == .unknown
                ? nil : evaluation.lastRun.map { Format.compactAge(now.timeIntervalSince($0)) })
        staleAfterHours = plugin.manifest?.staleAfterHours
        actions = plugin.actions.map { Self.action($0, of: plugin, permissions: permissions) }
        if let manifestSchedule = plugin.manifest?.schedule, let scheduled = plugin.scheduledAction {
            let action = Self.action(scheduled, of: plugin, permissions: permissions)
            schedule = Schedule(command: manifestSchedule.command, everyMinutes: manifestSchedule.everyMinutes,
                                intervalSeconds: manifestSchedule.interval, action: action,
                                due: plugin.scheduleIsDue(now: now, lastScheduledRun: lastScheduledRun),
                                lastScheduledRun: lastScheduledRun.map(PluginStorage.formatDate))
            needsSchedulePermission = !action.allowed
        } else {
            schedule = nil
            needsSchedulePermission = false
        }
        var environment = PluginStorage.environment(plugin)
        environment["RAILSIDE_PLUGIN_ID"] = plugin.id
        environment["RAILSIDE_PLUGIN_DIR"] = plugin.directory.path
        self.environment = environment
        settings = PluginStorage.resolvedSettings(plugin).map { setting, value in
            Setting(key: setting.key, title: setting.title, type: setting.type.rawValue, help: setting.help,
                    placeholder: setting.placeholder, default: setting.default, value: value)
        }
    }

    // MARK: Pieces

    public static func action(_ action: PluginAction, of plugin: Plugin, permissions: Set<String>?) -> Action {
        let directory = plugin.directory.path
        let requires = action.requiresPermission(directory: directory)
        let key = action.permissionKey(pluginID: plugin.id, codeHash: plugin.codeHash)
        let kind = action.command != nil ? "command" : action.open != nil ? "open" : action.reveal != nil ? "reveal" : "invalid"
        return Action(id: action.id, title: action.title, symbol: action.symbol, defaultSymbol: defaultSymbol(action),
                      confirm: action.confirm == true, kind: kind, target: target(action.target(directory: directory)),
                      displayCommand: action.displayCommand(directory: directory), requiresPermission: requires,
                      permissionKey: key, allowed: !requires || (permissions?.contains(key) ?? false))
    }

    public static func target(_ target: PluginActionTarget) -> Target {
        switch target {
        case .command(let executable, let arguments):
            return Target(kind: "command", argv: [executable.path] + arguments)
        case .open(let url):
            return Target(kind: "open", url: url.absoluteString, path: url.isFileURL ? url.path : nil)
        case .reveal(let url):
            return Target(kind: "reveal", url: url.absoluteString, path: url.path)
        case .invalid(let reason):
            return Target(kind: "invalid", error: reason)
        }
    }

    public static func defaultSymbol(_ action: PluginAction) -> String {
        if action.command != nil { return "play.fill" }
        if action.reveal != nil { return "folder" }
        return "arrow.up.forward.square"
    }

    // MARK: Texts (English mirror of the macOS PluginText)

    public static func stateLabel(_ state: PluginState) -> String {
        switch state {
        case .ok: "OK"
        case .warning: "Warning"
        case .error: "Error"
        case .running: "In progress"
        case .unknown: "No status yet"
        }
    }

    public static func reason(_ reason: PluginEvaluation.Reason) -> Reason {
        switch reason {
        case .manifestUnreadable(let detail):
            Reason(kind: "manifestUnreadable", detail: detail, text: "manifest.json is unreadable: \(detail)")
        case .statusUnreadable(let detail):
            Reason(kind: "statusUnreadable", detail: detail, text: "status.json is unreadable: \(detail)")
        case .noStatus:
            Reason(kind: "noStatus", text: "Waiting for the first status.json.")
        case .stale(let hours):
            Reason(kind: "stale", hours: hours, text: "No run for \(Format.duration(TimeInterval(hours) * 3600)).")
        case .stuck(let hours):
            Reason(kind: "stuck", hours: hours,
                   text: "Running for \(Format.duration(TimeInterval(hours) * 3600)): the script may have stopped.")
        }
    }

    public static func headline(_ plugin: Plugin, _ evaluation: PluginEvaluation) -> String {
        if let reason = evaluation.reason { return Self.reason(reason).text }
        if let issue = plugin.status?.issues?.first(where: { $0.severity == .error }) ?? plugin.status?.issues?.first,
           evaluation.state == .error || evaluation.state == .warning {
            return issue.message
        }
        return plugin.status?.summary ?? stateLabel(evaluation.state)
    }

    public static func lastRunLine(_ plugin: Plugin, _ evaluation: PluginEvaluation, now: Date) -> String? {
        guard let status = plugin.status else { return nil }
        if status.state == .running, let started = status.startedAt {
            return "Started \(Format.duration(now.timeIntervalSince(started))) ago"
        }
        guard let lastRun = evaluation.lastRun else { return nil }
        var line = "Last run \(Format.duration(now.timeIntervalSince(lastRun))) ago"
        if let started = status.startedAt, let finished = status.finishedAt, finished >= started {
            line += " · took \(Format.duration(finished.timeIntervalSince(started)))"
        }
        return line
    }
}

// MARK: - Catalog

/// `railside plugins catalog --json`: the catalog with each entry's local state.
public struct PluginCatalogReport: Encodable, Sendable {
    public struct Entry: Encodable, Sendable {
        public var id: String
        public var name: String
        public var description: String
        public var author: String?
        public var symbol: String?
        public var tags: [String]
        public var screenshotURL: String?
        public var fileCount: Int
        /// notInstalled | installed | local (a folder with this id that wasn't installed from the catalog)
        public var state: String
        public var updateAvailable: Bool
        /// Installed files changed since the install (an update keeps them as `<name>.previous`).
        public var edited: Bool
        public var directory: String?
    }

    public var source: String
    public var root: String
    public var plugins: [Entry]

    public init(_ catalog: PluginCatalog, root: URL = PluginStorage.root) {
        let source = catalog.source ?? PluginCatalog.url
        self.source = source.absoluteString
        self.root = root.path
        plugins = catalog.plugins.map { entry in
            let local = PluginCatalog.localState(of: entry, root: root)
            let (state, update, edited): (String, Bool, Bool) = switch local {
            case .notInstalled: ("notInstalled", false, false)
            case .local: ("local", false, false)
            case .installed(let update, let edited): ("installed", update, edited)
            }
            return Entry(id: entry.id, name: entry.name, description: entry.description, author: entry.author,
                         symbol: entry.symbol, tags: entry.tags ?? [],
                         screenshotURL: PluginCatalog.screenshotURL(of: entry, catalogURL: source)?.absoluteString,
                         fileCount: entry.files.count, state: state, updateAvailable: update, edited: edited,
                         directory: local == .notInstalled ? nil : root.appendingPathComponent(entry.id).path)
        }
    }
}

public extension PluginsReport {
    /// `{"pluginID": "ISO-8601", …}` → dates; unreadable entries are skipped.
    static func parseLastRuns(_ data: Data) throws -> [String: Date] {
        let raw = try JSONDecoder().decode([String: String].self, from: data)
        var result: [String: Date] = [:]
        for (id, text) in raw {
            if let date = PluginStorage.parseDate(text) ?? Double(text).map(Date.init(timeIntervalSince1970:)) {
                result[id] = date
            }
        }
        return result
    }
}
