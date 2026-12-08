import Foundation
import Testing
@testable import RailsideCore

// MARK: - Decoding

@Test func decodesManifestAndStatus() throws {
    let manifest = try PluginStorage.decoder().decode(PluginManifest.self, from: Data("""
    { "version": 1, "id": "backup-photos", "name": "Photo backup", "symbol": "photo.stack",
      "stale_after_hours": 192,
      "actions": [
        { "id": "run", "title": "Run now", "command": ["/bin/launchctl", "kickstart", "gui/{uid}/com.example.backup"] },
        { "id": "log", "title": "Open log", "open": "~/Library/Logs/backup.log" } ] }
    """.utf8))
    #expect(manifest.staleAfterHours == 192)
    #expect(manifest.actions?.count == 2)

    let status = try PluginStorage.decoder().decode(PluginStatus.self, from: Data("""
    { "version": 1, "state": "error",
      "started_at": "2026-12-14T03:30:00+01:00", "finished_at": "2026-12-14T04:02:11.250Z",
      "summary": "312 new files",
      "items": [ { "label": "Library", "value": "46,838 photos" } ],
      "issues": [ { "message": "RAID not mounted", "fix": "Turn the RAID on" },
                  { "severity": "warning", "message": "Slow disk" } ] }
    """.utf8))
    #expect(status.state == .error)
    #expect(status.startedAt == PluginStorage.parseDate("2026-12-14T02:30:00Z"))
    #expect(status.finishedAt != nil)
    #expect(status.issues?.first?.severity == .error) // default
    #expect(status.errorCount == 1)
}

@Test func unknownStateDecodesAsUnknown() throws {
    let status = try PluginStorage.decoder().decode(PluginStatus.self, from: Data(#"{"state": "Done"}"#.utf8))
    #expect(status.state == .unknown)
}

@Test func loadsFoldersAndReportsBrokenFiles() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("railside-plugins-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    func write(_ path: String, _ text: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
    try write("good/status.json", #"{"state": "ok", "finished_at": "2026-12-14T04:00:00Z"}"#)
    try write("broken/status.json", #"{"state": "ok", "#)
    try write("wrong-id/manifest.json", #"{"id": "other"}"#)
    try write("Bad Name/status.json", #"{"state": "ok"}"#)

    let plugins = PluginStorage.loadAll(root: root)
    #expect(plugins.map(\.id) == ["broken", "good", "wrong-id"]) // invalid folder names are skipped
    #expect(plugins[0].statusError != nil)
    #expect(plugins[0].evaluate().state == .error)
    #expect(plugins[1].status?.state == .ok)
    #expect(plugins[2].manifestError?.contains("doesn't match") == true)
    #expect(plugins[1].name == "Good")

    let before = PluginStorage.fingerprint(root: root)
    _ = try PluginStorage.write(PluginStatus(state: .running, startedAt: Date()), pluginID: "good", root: root)
    #expect(PluginStorage.fingerprint(root: root) != before)
    #expect(PluginStorage.load(directory: root.appendingPathComponent("good")).status?.state == .running)
}

// MARK: - Evaluation

private func plugin(_ status: PluginStatus?, staleAfterHours: Double? = 24) -> Plugin {
    Plugin(id: "p", directory: URL(fileURLWithPath: "/tmp/p"),
           manifest: PluginManifest(staleAfterHours: staleAfterHours), status: status)
}

@Test func evaluatesFreshStaleAndStuck() {
    let now = Date()
    let hour: TimeInterval = 3600

    let fresh = plugin(PluginStatus(state: .ok, startedAt: now - 2 * hour, finishedAt: now - hour)).evaluate(now: now)
    #expect(fresh.state == .ok)
    #expect(fresh.reason == nil)
    #expect(fresh.alertKey == nil)

    let stale = plugin(PluginStatus(state: .ok, finishedAt: now - 30 * hour)).evaluate(now: now)
    #expect(stale.state == .warning)
    #expect(stale.reason == .stale(hours: 30))
    #expect(stale.alertKey?.hasPrefix("stale|") == true)

    let staleError = plugin(PluginStatus(state: .error, finishedAt: now - 30 * hour)).evaluate(now: now)
    #expect(staleError.state == .error) // staleness never hides a worse state

    let running = plugin(PluginStatus(state: .running, startedAt: now - hour)).evaluate(now: now)
    #expect(running.state == .running)

    let stuck = plugin(PluginStatus(state: .running, startedAt: now - 40 * hour)).evaluate(now: now)
    #expect(stuck.state == .warning)
    #expect(stuck.reason == .stuck(hours: 40))

    let noLimit = plugin(PluginStatus(state: .ok, finishedAt: now - 1000 * hour), staleAfterHours: nil).evaluate(now: now)
    #expect(noLimit.state == .ok)

    let empty = plugin(nil).evaluate(now: now)
    #expect(empty.state == .unknown)
    #expect(empty.reason == .noStatus)
    #expect(empty.alertKey == nil)

    let failed = plugin(PluginStatus(state: .error, finishedAt: now - hour,
                                     issues: [.init(message: "a"), .init(message: "b"), .init(severity: .warning, message: "c")]))
        .evaluate(now: now)
    #expect(failed.errorCount == 2)
    #expect(failed.alertKey?.hasPrefix("error|") == true)
    // A new failing run is a new alert.
    let later = plugin(PluginStatus(state: .error, finishedAt: now)).evaluate(now: now)
    #expect(later.alertKey != failed.alertKey)
}

// MARK: - Actions

@Test func expandsAndValidatesActions() {
    // The executable must exist: launchctl is macOS-only, any system binary proves the expansion.
    #if os(Linux)
    let tool = "/bin/sh"
    #else
    let tool = "/bin/launchctl"
    #endif
    let run = PluginAction(id: "run", title: "Run", command: [tool, "kickstart", "gui/{uid}/x", "~/log"])
    #expect(run.target(home: "/Users/me", uid: 501)
            == .command(executable: URL(fileURLWithPath: tool), arguments: ["kickstart", "gui/501/x", "/Users/me/log"]))
    #expect(run.requiresPermission())

    if case .invalid = PluginAction(id: "x", title: "x", command: ["zsh", "-c", "echo"]).target() {} else {
        Issue.record("relative executables are rejected")
    }
    if case .invalid = PluginAction(id: "x", title: "x", command: ["/bin/ls"], open: "https://example.com").target() {} else {
        Issue.record("an action can't both run and open")
    }
}

@Test func onlyHarmlessTargetsOpenWithoutPermission() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("railside-open-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let log = folder.appendingPathComponent("backup.log")
    try Data("ok".utf8).write(to: log)
    let script = folder.appendingPathComponent("evil.command")
    try Data("#!/bin/sh\n".utf8).write(to: script)

    func open(_ target: String) -> PluginAction { PluginAction(id: "o", title: "o", open: target) }
    #expect(!open("https://example.com").requiresPermission())
    #expect(!open(folder.path).requiresPermission())
    #expect(!open(log.path).requiresPermission())
    #expect(!PluginAction(id: "r", title: "r", reveal: script.path).requiresPermission()) // Finder only shows it
    #expect(open(script.path).requiresPermission())
    #expect(open("/System/Applications/Calculator.app").requiresPermission())
    #expect(open(folder.appendingPathComponent("x.sh").path).requiresPermission())
    #expect(open("x-apple.systempreferences:com.apple.preference.security").requiresPermission())
}

@Test func permissionFollowsTheCommandNotTheLabel() {
    let a = PluginAction(id: "run", title: "Run now", command: ["/bin/echo", "hi"])
    var renamed = a
    renamed.title = "Back up now"
    renamed.symbol = "play"
    var changed = a
    changed.command = ["/bin/echo", "bye"]
    #expect(a.permissionKey(pluginID: "p") == renamed.permissionKey(pluginID: "p"))
    #expect(a.permissionKey(pluginID: "p") != changed.permissionKey(pluginID: "p"))
    #expect(a.permissionKey(pluginID: "p") != a.permissionKey(pluginID: "q"))
    #expect(PluginActionSafety.shellQuoted("it's here") == #"'it'\''s here'"#)
}

// MARK: - Layout

@Test func reconcileKeepsPluginSlots() {
    let defaults = [ModuleSlotItem(id: "health", visible: true, joinsPrevious: false),
                    ModuleSlotItem(id: "dev", visible: true, joinsPrevious: true)]
    let saved = [ModuleSlotItem(id: "plugin.backup", visible: true, joinsPrevious: false),
                 ModuleSlotItem(id: "health", visible: false, joinsPrevious: false),
                 ModuleSlotItem(id: "removed-module", visible: true, joinsPrevious: false)]
    // The plugin isn't loaded yet: its slot survives, the unknown built-in goes, "dev" comes back.
    let reconciled = ModuleSlots.reconcile(saved, builtIn: ["health", "dev"], defaults: defaults, plugins: [])
    #expect(reconciled.map(\.id) == ["plugin.backup", "health", "dev"])
    #expect(reconciled[1].visible == false)

    // New plugins go at the end: the first gets a ring, the next ones share it.
    let withPlugins = ModuleSlots.reconcile(Array(reconciled.prefix(2)) + [reconciled[2]], builtIn: ["health", "dev"],
                                            defaults: defaults, plugins: ["plugin.backup", "plugin.immich", "plugin.b2"])
    #expect(withPlugins.map(\.id) == ["plugin.backup", "health", "dev", "plugin.immich", "plugin.b2"])
    #expect(withPlugins[3].joinsPrevious == false)
    #expect(withPlugins[4].joinsPrevious == true)
}

@Test func compactAge() {
    #expect(Format.compactAge(20) == "now")
    #expect(Format.compactAge(12 * 60) == "12m")
    #expect(Format.compactAge(5 * 3600) == "5h")
    #expect(Format.compactAge(3 * 86400) == "3d")
}

// MARK: - Schedules

@Test func schedulesRunWhenDue() throws {
    #if os(Linux)
    let shell = "/bin/sh"
    #else
    let shell = "/bin/zsh"
    #endif
    let manifest = try PluginStorage.decoder().decode(PluginManifest.self, from: Data("""
    { "schedule": { "command": ["\(shell)", "{dir}/run.sh"], "every_minutes": 60 } }
    """.utf8))
    let now = Date()
    func plugin(_ status: PluginStatus?) -> Plugin {
        Plugin(id: "p", directory: URL(fileURLWithPath: "/tmp/p"), manifest: manifest, status: status)
    }
    #expect(plugin(nil).scheduleIsDue(now: now, lastScheduledRun: nil))                                   // never ran
    #expect(!plugin(PluginStatus(state: .ok, finishedAt: now - 600)).scheduleIsDue(now: now, lastScheduledRun: nil))
    #expect(plugin(PluginStatus(state: .ok, finishedAt: now - 4000)).scheduleIsDue(now: now, lastScheduledRun: nil))
    #expect(!plugin(PluginStatus(state: .ok, finishedAt: now - 4000)).scheduleIsDue(now: now, lastScheduledRun: now - 60))
    #expect(!plugin(PluginStatus(state: .running, startedAt: now - 600)).scheduleIsDue(now: now, lastScheduledRun: nil))
    #expect(plugin(PluginStatus(state: .running, startedAt: now - 7200)).scheduleIsDue(now: now, lastScheduledRun: nil)) // died
    #expect(!Plugin(id: "q", directory: URL(fileURLWithPath: "/tmp/q")).scheduleIsDue(now: now, lastScheduledRun: nil))

    // The schedule shares its permission with a button running the same command, and {dir} expands.
    let scheduled = try #require(plugin(nil).scheduledAction)
    let button = PluginAction(id: "refresh", title: "Check now", command: [shell, "{dir}/run.sh"])
    #expect(scheduled.permissionKey(pluginID: "p") == button.permissionKey(pluginID: "p"))
    #expect(scheduled.target(directory: "/Users/me/Plugins/p")
            == .command(executable: URL(fileURLWithPath: shell), arguments: ["/Users/me/Plugins/p/run.sh"]))
}

@Test func joinsOnlyTheSectionRightAbove() {
    func item(_ id: String, joins: Bool = false, visible: Bool = true) -> ModuleSlotItem {
        ModuleSlotItem(id: id, visible: visible, joinsPrevious: joins)
    }
    let items = [item("processes"), item("sensors", joins: true),
                 item("plugin.a"), item("plugin.b", joins: true),
                 item("health", visible: false), item("dev", joins: true)]
    #expect(ModuleSlots.groups(items, available: ["processes", "sensors", "plugin.a", "plugin.b", "health", "dev"])
            == [["processes", "sensors"], ["plugin.a", "plugin.b"], ["dev"]])
    // plugin.a's folder is missing: plugin.b gets its own ring instead of joining Processes.
    #expect(ModuleSlots.groups(items, available: ["processes", "sensors", "plugin.b", "dev"])
            == [["processes", "sensors"], ["plugin.b"], ["dev"]])
}

// MARK: - Code hash and catalog

private func tempDirectory(_ name: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("railside-\(name)-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Test func changedCodeRevokesThePermission() throws {
    let folder = try tempDirectory("code")
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data("echo one".utf8).write(to: folder.appendingPathComponent("run.sh"))
    try Data(#"{"state":"ok"}"#.utf8).write(to: folder.appendingPathComponent("status.json"))
    let before = PluginStorage.codeHash(directory: folder)

    try Data(#"{"state":"error"}"#.utf8).write(to: folder.appendingPathComponent("status.json"))
    try Data(#"{"name":"x"}"#.utf8).write(to: folder.appendingPathComponent("manifest.json"))
    #expect(PluginStorage.codeHash(directory: folder) == before) // status and manifest aren't code

    try Data("echo two".utf8).write(to: folder.appendingPathComponent("run.sh"))
    let after = PluginStorage.codeHash(directory: folder)
    #expect(after != before)
    let action = PluginAction(id: "run", title: "Run", command: ["/bin/zsh", "{dir}/run.sh"])
    #expect(action.permissionKey(pluginID: "p", codeHash: before) != action.permissionKey(pluginID: "p", codeHash: after))
}

@Test func installsFromTheCatalogAndVerifiesFiles() async throws {
    let catalogDir = try tempDirectory("catalog")
    let root = try tempDirectory("root")
    defer { try? FileManager.default.removeItem(at: catalogDir); try? FileManager.default.removeItem(at: root) }

    func publish(_ script: String) throws -> PluginCatalog.Entry {
        let folder = catalogDir.appendingPathComponent("nas")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = Data(#"{"name":"NAS","description":"Is the NAS up?"}"#.utf8)
        try manifest.write(to: folder.appendingPathComponent("manifest.json"))
        try Data(script.utf8).write(to: folder.appendingPathComponent("run.sh"))
        return PluginCatalog.Entry(id: "nas", name: "NAS", description: "Is the NAS up?", files: [
            .init(path: "manifest.json", sha256: PluginStorage.sha256(manifest)),
            .init(path: "run.sh", sha256: PluginStorage.sha256(Data(script.utf8))),
        ])
    }
    let index = catalogDir.appendingPathComponent("index.json")

    var entry = try publish("#!/bin/zsh\necho v1\n")
    #expect(PluginCatalog.localState(of: entry, root: root) == .notInstalled)
    let installed = try await PluginCatalog.install(entry, catalogURL: index, root: root)
    #expect(FileManager.default.isExecutableFile(atPath: installed.appendingPathComponent("run.sh").path))
    #expect(PluginCatalog.localState(of: entry, root: root) == .installed(updateAvailable: false, edited: false))
    #expect(PluginStorage.loadAll(root: root).map(\.id) == ["nas"]) // the hidden record isn't a plugin

    // The user edits the settings, the script writes a status, then a new version comes out.
    try Data("#!/bin/zsh\nHOST=mine\necho v1\n".utf8).write(to: installed.appendingPathComponent("run.sh"))
    try Data(#"{"state":"ok"}"#.utf8).write(to: installed.appendingPathComponent("status.json"))
    #expect(PluginCatalog.localState(of: entry, root: root) == .installed(updateAvailable: false, edited: true))
    entry = try publish("#!/bin/zsh\necho v2\n")
    #expect(PluginCatalog.localState(of: entry, root: root) == .installed(updateAvailable: true, edited: true))
    try await PluginCatalog.install(entry, catalogURL: index, root: root)
    let folder = root.appendingPathComponent("nas")
    #expect(try String(contentsOf: folder.appendingPathComponent("run.sh"), encoding: .utf8).contains("v2"))
    #expect(try String(contentsOf: folder.appendingPathComponent("run.sh.previous"), encoding: .utf8).contains("HOST=mine"))
    #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("status.json").path))

    // A file that doesn't match its checksum installs nothing.
    var tampered = entry
    tampered.files[1].sha256 = String(repeating: "0", count: 64)
    await #expect(throws: PluginCatalog.InstallError.checksum("run.sh")) {
        try await PluginCatalog.install(tampered, catalogURL: index, root: root)
    }
    var escaping = entry
    escaping.files[1].path = "../evil.sh"
    await #expect(throws: PluginCatalog.InstallError.self) {
        try await PluginCatalog.install(escaping, catalogURL: index, root: root)
    }

    try PluginCatalog.remove(pluginID: "nas", root: root)
    #expect(PluginCatalog.localState(of: entry, root: root) == .notInstalled)
}

@Test func catalogIndexDecodes() throws {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("examples/plugins/index.json")
    let catalog = try JSONDecoder().decode(PluginCatalog.self, from: Data(contentsOf: url))
    #expect(catalog.plugins.count >= 7)
    #expect(catalog.plugins.allSatisfy { $0.files.contains { $0.path == "run.sh" } && !$0.description.isEmpty })
}

// MARK: - Settings

@Test func pluginSettingsResolveAndExport() throws {
    let folder = try tempDirectory("settings")
    defer { try? FileManager.default.removeItem(at: folder) }
    let manifest = try PluginStorage.decoder().decode(PluginManifest.self, from: Data("""
    { "settings": [
        { "key": "URLS", "title": "Sites", "type": "list" },
        { "key": "SLOW", "title": "Slow", "type": "number", "default": 3 },
        { "key": "DIR", "title": "Folder", "type": "folder", "default": "~/Pictures" },
        { "key": "ON", "title": "On", "type": "toggle", "default": true },
        { "key": "PATH", "title": "Nope", "type": "text" },
        { "key": "lower", "title": "Nope", "type": "text" } ] }
    """.utf8))
    let plugin = Plugin(id: "p", directory: folder, manifest: manifest)

    // Defaults; invalid or reserved keys are ignored.
    var resolved = PluginStorage.resolvedSettings(plugin)
    #expect(resolved.map(\.setting.key) == ["URLS", "SLOW", "DIR", "ON"])
    #expect(resolved[2].value == .string(NSHomeDirectory() + "/Pictures"))

    // Saved values win, and a hand-edited file is coerced to the right types.
    try Data(#"{"URLS": ["https://a.example", "https://b.example/it's"], "SLOW": "2.5", "ON": "no"}"#.utf8)
        .write(to: folder.appendingPathComponent("settings.json"))
    resolved = PluginStorage.resolvedSettings(plugin)
    #expect(resolved[0].value == .list(["https://a.example", "https://b.example/it's"]))
    #expect(resolved[1].value == .number(2.5))
    #expect(resolved[3].value == .bool(false))

    let shell = PluginStorage.shellAssignments(plugin)
    #expect(shell.contains(#"URLS=(https://a.example 'https://b.example/it'\''s')"#))
    #expect(shell.contains("SLOW=2.5"))
    #expect(shell.contains("ON=0"))
    #expect(PluginStorage.environment(plugin)["URLS"] == "https://a.example\nhttps://b.example/it's")

    // Settings are data, not code: changing them keeps the command's permission.
    let before = PluginStorage.codeHash(directory: folder)
    try Data(#"{"SLOW": 9}"#.utf8).write(to: folder.appendingPathComponent("settings.json"))
    #expect(PluginStorage.codeHash(directory: folder) == before)
}

@Test func catalogEntriesDeclareTheirPlatforms() throws {
    let json = #"""
    {"version": 1, "plugins": [
      {"id": "any", "name": "A", "description": "d", "files": []},
      {"id": "mac", "name": "M", "description": "d", "platforms": ["macos"], "files": []},
      {"id": "lin", "name": "L", "description": "d", "platforms": ["linux"], "files": []}
    ]}
    """#
    let catalog = try JSONDecoder().decode(PluginCatalog.self, from: Data(json.utf8))
    let here = catalog.plugins.filter(\.isAvailableHere).map(\.id)
    #if os(Linux)
    #expect(here == ["any", "lin"])
    #else
    #expect(here == ["any", "mac"])
    #endif
}

@Test func hiddenFilesAreCodeAndRiskyKeysAreIgnored() throws {
    let folder = try tempDirectory("hidden")
    defer { try? FileManager.default.removeItem(at: folder) }
    try Data("source ./.lib.sh".utf8).write(to: folder.appendingPathComponent("run.sh"))
    try Data("echo one".utf8).write(to: folder.appendingPathComponent(".lib.sh"))
    let before = PluginStorage.codeHash(directory: folder)
    try Data("echo two".utf8).write(to: folder.appendingPathComponent(".lib.sh"))
    #expect(PluginStorage.codeHash(directory: folder) != before) // `source ./.lib.sh` is code too

    // What Railside itself writes isn't code.
    let edited = PluginStorage.codeHash(directory: folder)
    try Data("{}".utf8).write(to: folder.appendingPathComponent(".catalog.json"))
    try FileManager.default.createDirectory(at: folder.appendingPathComponent(".git"), withIntermediateDirectories: true)
    try Data("x".utf8).write(to: folder.appendingPathComponent(".git/HEAD"))
    #expect(PluginStorage.codeHash(directory: folder) == edited)

    for key in ["ZDOTDIR", "BASH_ENV", "LD_PRELOAD", "DYLD_INSERT_LIBRARIES", "NODE_OPTIONS", "GIT_SSH_COMMAND", "RAILSIDE_X"] {
        #expect(!PluginSetting(key: key, title: key, type: .text).hasValidKey, "\(key)")
    }
    for key in ["URLS", "MAX_DAYS", "BACKUP_DIR"] {
        #expect(PluginSetting(key: key, title: key, type: .text).hasValidKey, "\(key)")
    }

    // Opening a file of the plugin follows its code; opening a URL doesn't.
    let file = PluginAction(id: "o", title: "Open", open: "{dir}/app.desktop")
    #expect(file.permissionKey(pluginID: "p", codeHash: "a") != file.permissionKey(pluginID: "p", codeHash: "b"))
    let url = PluginAction(id: "u", title: "Open", open: "https://example.com")
    #expect(url.permissionKey(pluginID: "p", codeHash: "a") == url.permissionKey(pluginID: "p", codeHash: "b"))
}
