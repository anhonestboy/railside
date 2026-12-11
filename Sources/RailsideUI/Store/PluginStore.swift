import AppKit
import Observation
import RailsideCore
@preconcurrency import UserNotifications

/// Status plugins found in ~/Library/Application Support/Railside/Plugins.
///
/// The folder is polled every 2 s (a few `stat` calls), so scripts only have to write their
/// `status.json`. Commands run detached: Railside starts them and the result comes back through
/// `status.json`, never through the process itself — a 30-minute backup is never killed by a timeout.
@MainActor
@Observable
public final class PluginStore {
    public static let shared = PluginStore()

    public private(set) var plugins: [Plugin]
    /// Clock for staleness, refreshed every minute and on every reload.
    public private(set) var now = Date()
    /// Actions whose process is still alive, as "pluginID/actionID".
    public private(set) var launched: Set<String> = []
    /// Last action failure per plugin id.
    public private(set) var actionErrors: [String: ActionFailure] = [:]
    public private(set) var permissions: Set<String>

    public struct ActionFailure: Equatable {
        public var message: String
        public var log: URL?
    }

    /// Opens the panel on a module (set by the app; used by notifications).
    @ObservationIgnored public var onOpenModule: ((String) -> Void)?

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var fingerprint = ""
    @ObservationIgnored private var lastClock = Date()
    @ObservationIgnored private var processes: [String: Process] = [:]
    @ObservationIgnored private var alerted: [String: String]
    /// Last time Railside started each plugin's schedule, in this session.
    @ObservationIgnored private var lastScheduledRun: [String: Date] = [:]
    @ObservationIgnored private let notifier = PluginNotifier()

    private static let permissionsKey = "pluginPermissions"
    private static let alertsKey = "pluginAlerts"

    private init() {
        let defaults = UserDefaults.standard
        permissions = Set(defaults.stringArray(forKey: Self.permissionsKey) ?? [])
        alerted = defaults.dictionary(forKey: Self.alertsKey) as? [String: String] ?? [:]
        fingerprint = PluginStorage.fingerprint()
        plugins = PluginStorage.loadAll()
    }

    public func start() {
        guard timer == nil else { return }
        notifier.onOpen = { [weak self] module in self?.onOpenModule?(module) }
        if Self.canNotify { UNUserNotificationCenter.current().delegate = notifier }
        checkAlerts()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public var modules: [any NotchModule] { plugins.map { PluginModule(pluginID: $0.id) } }

    public func plugin(_ id: String) -> Plugin? { plugins.first { $0.id == id } }

    public func reloadNow() {
        fingerprint = PluginStorage.fingerprint()
        apply(PluginStorage.loadAll())
    }

    private func tick() {
        let current = PluginStorage.fingerprint()
        if current != fingerprint {
            fingerprint = current
            apply(PluginStorage.loadAll())
        } else if Date().timeIntervalSince(lastClock) >= 60 {
            lastClock = Date()
            now = lastClock
            checkAlerts()
        }
        runDueSchedules()
    }

    // MARK: - Schedules

    /// A schedule runs only after the user allowed its command (the panel asks).
    public func needsSchedulePermission(_ plugin: Plugin) -> Bool {
        guard let action = plugin.scheduledAction else { return false }
        return !isAllowed(action, of: plugin)
    }

    public func allowSchedule(of plugin: Plugin) {
        guard let action = plugin.scheduledAction else { return }
        allow(action, of: plugin)
        runSchedule(of: plugin)
    }

    private func runDueSchedules() {
        let date = Date()
        for plugin in plugins where plugin.scheduleIsDue(now: date, lastScheduledRun: lastScheduledRun[plugin.id]) {
            guard !needsSchedulePermission(plugin), !launched.contains(where: { $0.hasPrefix(plugin.id + "/") }) else { continue }
            runSchedule(of: plugin)
        }
    }

    /// Runs the plugin's check now (after its settings changed), if it has an allowed schedule.
    public func refresh(_ plugin: Plugin) {
        guard plugin.scheduledAction != nil, !needsSchedulePermission(plugin),
              !launched.contains(where: { $0.hasPrefix(plugin.id + "/") }) else { return }
        runSchedule(of: plugin)
    }

    private func runSchedule(of plugin: Plugin) {
        guard let action = plugin.scheduledAction else { return }
        lastScheduledRun[plugin.id] = Date()
        perform(action, of: plugin)
    }

    private func apply(_ loaded: [Plugin]) {
        let idsChanged = loaded.map(\.id) != plugins.map(\.id)
        if loaded != plugins { plugins = loaded }
        lastClock = Date()
        now = lastClock
        if idsChanged { ModuleLayout.shared.pluginsChanged() }
        checkAlerts()
    }

    // MARK: - Actions

    public func isRunning(_ plugin: Plugin) -> Bool {
        plugin.status?.state == .running || launched.contains { $0.hasPrefix(plugin.id + "/") }
    }

    public func isAllowed(_ action: PluginAction, of plugin: Plugin) -> Bool {
        !action.requiresPermission(directory: plugin.directory.path)
            || permissions.contains(action.permissionKey(pluginID: plugin.id, codeHash: plugin.codeHash))
    }

    public func allow(_ action: PluginAction, of plugin: Plugin) {
        permissions.insert(action.permissionKey(pluginID: plugin.id, codeHash: plugin.codeHash))
        UserDefaults.standard.set(Array(permissions), forKey: Self.permissionsKey)
    }

    public func revokeAllPermissions() {
        permissions = []
        UserDefaults.standard.removeObject(forKey: Self.permissionsKey)
    }

    /// Runs an action the user is allowed to run (the panel asks for permission first).
    public func perform(_ action: PluginAction, of plugin: Plugin) {
        guard isAllowed(action, of: plugin) else { return }
        actionErrors[plugin.id] = nil
        switch action.target(directory: plugin.directory.path) {
        case .invalid(let reason):
            actionErrors[plugin.id] = ActionFailure(message: reason, log: nil)
        case .open(let url):
            if url.isFileURL, !FileManager.default.fileExists(atPath: url.path) {
                actionErrors[plugin.id] = ActionFailure(message: L("Not found: %@", Format.abbreviatingHome(url.path)), log: nil)
            } else if !NSWorkspace.shared.open(url) {
                actionErrors[plugin.id] = ActionFailure(message: L("Couldn't open %@", url.isFileURL ? Format.abbreviatingHome(url.path) : url.absoluteString), log: nil)
            }
        case .reveal(let url):
            if FileManager.default.fileExists(atPath: url.path) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                actionErrors[plugin.id] = ActionFailure(message: L("Not found: %@", Format.abbreviatingHome(url.path)), log: nil)
            }
        case .command(let executable, let arguments):
            launch(executable: executable, arguments: arguments, action: action, plugin: plugin)
        }
    }

    private func launch(executable: URL, arguments: [String], action: PluginAction, plugin: Plugin) {
        let key = "\(plugin.id)/\(action.id)"
        guard processes[key] == nil else { return }

        let logs = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Railside", isDirectory: true)
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let log = logs.appendingPathComponent("plugin-\(plugin.id)-\(action.id).log")
        FileManager.default.createFile(atPath: log.path, contents: nil)

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = plugin.directory
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        environment.merge(PluginStorage.environment(plugin)) { _, setting in setting }
        environment["RAILSIDE_PLUGIN_ID"] = plugin.id
        environment["RAILSIDE_PLUGIN_DIR"] = plugin.directory.path
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        if let handle = try? FileHandle(forWritingTo: log) {
            process.standardOutput = handle
            process.standardError = handle
        }
        let title = action.title
        process.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            let reason = finished.terminationReason
            Task { @MainActor in
                self?.finished(key: key, pluginID: plugin.id, title: title, status: status, reason: reason, log: log)
            }
        }
        do {
            try process.run()
            processes[key] = process
            launched.insert(key)
        } catch {
            actionErrors[plugin.id] = ActionFailure(message: L("Couldn't run “%@”: %@", title, error.localizedDescription), log: nil)
        }
    }

    private func finished(key: String, pluginID: String, title: String, status: Int32,
                          reason: Process.TerminationReason, log: URL) {
        processes[key] = nil
        launched.remove(key)
        if reason == .uncaughtSignal {
            actionErrors[pluginID] = ActionFailure(message: L("“%@” was stopped (signal %d).", title, Int(status)), log: log)
        } else if status != 0 {
            actionErrors[pluginID] = ActionFailure(message: L("“%@” exited with status %d.", title, Int(status)), log: log)
        }
    }

    // MARK: - Notifications

    /// Notifies once when a plugin turns red or goes stale (the rail may be auto-hidden).
    private func checkAlerts() {
        var changed = false
        for plugin in plugins {
            let evaluation = plugin.evaluate(now: now)
            guard let key = evaluation.alertKey else {
                if alerted.removeValue(forKey: plugin.id) != nil { changed = true }
                continue
            }
            guard alerted[plugin.id] != key else { continue }
            alerted[plugin.id] = key
            changed = true
            notify(plugin, evaluation)
        }
        // Forget removed plugins.
        let ids = Set(plugins.map(\.id))
        if alerted.keys.contains(where: { !ids.contains($0) }) {
            alerted = alerted.filter { ids.contains($0.key) }
            changed = true
        }
        if changed { UserDefaults.standard.set(alerted, forKey: Self.alertsKey) }
    }

    /// UserNotifications needs a real app bundle (not `swift run`). RAILSIDE_QUIET=1 turns them off
    /// (screenshots, demos).
    private static var canNotify: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && ProcessInfo.processInfo.environment["RAILSIDE_QUIET"] == nil
    }

    private func notify(_ plugin: Plugin, _ evaluation: PluginEvaluation) {
        guard Self.canNotify else { return }
        let content = UNMutableNotificationContent()
        content.title = plugin.name
        content.subtitle = PluginText.stateLabel(evaluation.state)
        content.body = PluginText.headline(plugin, evaluation)
        content.userInfo = ["module": plugin.moduleID]
        Self.post(UNNotificationRequest(identifier: "plugin-\(plugin.id)", content: content, trigger: nil))
    }

    /// Off the main actor on purpose: UserNotifications calls back on its own queue, and a closure
    /// written inside this @MainActor class would inherit that isolation and trap at runtime
    /// (Swift 6 checks it). Crashed Railside on the first plugin notification, 0.3.0–0.4.1.
    private nonisolated static func post(_ request: UNNotificationRequest) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            center.add(request)
        }
    }
}

/// Clicking a notification opens the plugin's panel.
private final class PluginNotifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    @MainActor var onOpen: ((String) -> Void)?

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let module = response.notification.request.content.userInfo["module"] as? String
        completionHandler()
        Task { @MainActor in
            if let module { self.onOpen?(module) }
        }
    }
}
