import Foundation
import Testing
@testable import RailsideCore

// QuickTools and PluginReport: the JSON data behind `railside tools` and `railside plugins --json`.

// MARK: - Quick tools

@Test func quickToolsCalculator() {
    let result = QuickTools.calculate("15% × 80")
    #expect(result.ok && result.value == 12 && result.text == "12")
    #expect(QuickTools.calculate("10 / 4").text == "2.5")
    #expect(QuickTools.calculate("10 / 4", locale: Locale(identifier: "it_IT")).text == "2,5")
    #expect(QuickTools.calculate("2 +").ok == false)
    #expect(QuickTools.calculate("2 +").error != nil)
    #expect(QuickTools.calculate("  ").error == "Empty expression")
}

@Test func quickToolsLoremMatchesThePanelSeed() {
    #expect(LoremIpsum.seed(count: 2, unit: .paragraphs) == UInt64(2 * 31 + "paragraphs".count))
    #expect(QuickTools.lorem(count: 2, unit: .paragraphs).text == LoremIpsum.generate(2, .paragraphs, seed: 72))
    #expect(QuickTools.lorem(count: 3, unit: .words).text?.split(separator: " ").count == 3)
}

@Test func quickToolsTransformAndList() {
    #expect(QuickTools.transform("hello world", with: .camel) == .init(ok: true, text: "helloWorld"))
    #expect(QuickTools.transform("", with: .jsonPretty) == .init(ok: true, text: ""))
    #expect(QuickTools.transform("{oops", with: .jsonPretty).ok == false)
    #expect(QuickTools.transforms.count == TextTransform.allCases.count)
    #expect(QuickTools.transforms.first == .init(id: "camel", label: "camelCase"))
}

@Test func quickToolsUUIDsAndTimestamps() {
    let uuids = QuickTools.uuids(count: 3, lowercase: true)
    #expect(uuids.values.count == 3 && Set(uuids.values).count == 3)
    #expect(uuids.values.allSatisfy { $0 == $0.lowercased() && UUID(uuidString: $0) != nil })
    let upper = QuickTools.uuids(count: 1, lowercase: false).values[0]
    #expect(upper == upper.uppercased())
    #expect(QuickTools.uuids(count: 0).values.count == 1)

    let stamp = QuickTools.timestamp("1700000000")
    #expect(stamp.ok && stamp.unixSeconds == 1_700_000_000 && stamp.unixMilliseconds == 1_700_000_000_000)
    #expect(stamp.iso8601 == "2023-11-14T22:13:20Z")
    #expect(QuickTools.timestamp("yesterday-ish").ok == false)
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    #expect(QuickTools.timestamp("now", now: now).unixSeconds == 1_800_000_000)
}

// MARK: - Plugin report

@Test func pluginReportResolvesActionsScheduleAndSettings() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("railside-report-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    let folder = root.appendingPathComponent("demo")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("""
    { "name": "Demo", "description": "A demo", "stale_after_hours": 1,
      "actions": [ { "id": "run", "title": "Run", "command": ["/bin/sh", "{dir}/run.sh"], "confirm": true },
                   { "id": "web", "title": "Site", "open": "https://example.com" },
                   { "id": "dir", "title": "Folder", "reveal": "{dir}" },
                   { "id": "bad", "title": "Bad", "command": ["relative"] } ],
      "schedule": { "command": ["/bin/sh", "{dir}/run.sh"], "every_minutes": 30 },
      "settings": [ { "key": "LIMIT", "title": "Limit", "type": "number", "default": 3 },
                    { "key": "path", "title": "Invalid key", "type": "text" } ] }
    """.utf8).write(to: folder.appendingPathComponent("manifest.json"))
    try Data(#"{"state": "error", "finished_at": "2026-12-01T10:00:00Z", "issues": [{"message": "Disk missing", "fix": "Plug it in"}]}"#.utf8)
        .write(to: folder.appendingPathComponent("status.json"))

    let plugin = PluginStorage.load(directory: folder)
    let now = try #require(PluginStorage.parseDate("2026-12-01T10:20:00Z"))
    let report = PluginReport(plugin, now: now)

    #expect(report.id == "demo" && report.moduleID == "plugin.demo" && report.name == "Demo")
    #expect(report.evaluation.state == "error" && report.evaluation.reason == nil)
    #expect(report.evaluation.headline == "Disk missing")
    #expect(report.evaluation.lastRunLine == "Last run 20 min ago")
    #expect(report.evaluation.alertKey == plugin.evaluate(now: now).alertKey)
    #expect(report.status?.issues.first?.fix == "Plug it in")

    let run = try #require(report.actions.first { $0.id == "run" })
    #expect(run.kind == "command" && run.confirm && run.requiresPermission && !run.allowed)
    #expect(run.target.argv == ["/bin/sh", folder.path + "/run.sh"])
    #expect(run.permissionKey == plugin.actions[0].permissionKey(pluginID: "demo", codeHash: plugin.codeHash))
    let web = try #require(report.actions.first { $0.id == "web" })
    #expect(web.kind == "open" && web.target.url == "https://example.com" && !web.requiresPermission && web.allowed)
    let dir = try #require(report.actions.first { $0.id == "dir" })
    #expect(dir.target.kind == "reveal" && dir.target.path == folder.path && dir.defaultSymbol == "folder")
    #expect(report.actions.first { $0.id == "bad" }?.target.kind == "invalid")

    // Schedule: last status 20 min old, every 30 min → not due; 40 min later → due.
    #expect(report.schedule?.due == false && report.schedule?.intervalSeconds == 1800)
    #expect(report.needsSchedulePermission)
    let later = now + 40 * 60
    #expect(PluginReport(plugin, now: later).schedule?.due == true)
    #expect(PluginReport(plugin, now: later, lastScheduledRun: later - 60).schedule?.due == false)
    // Stale after 1 h → reason with hours.
    #expect(PluginReport(plugin, now: now + 3 * 3600).evaluation.reason == .init(kind: "stale", hours: 3, text: "No run for 3 h."))

    // Permissions: allowed once the key is passed; `due` filters on it only when asked.
    let scheduleKey = try #require(report.schedule?.action.permissionKey)
    let all = PluginsReport(plugins: [plugin], root: root, now: later)
    #expect(all.due(requireAllowed: false) == ["demo"])
    #expect(all.due(requireAllowed: true).isEmpty)
    let allowed = PluginsReport(plugins: [plugin], root: root, now: later, permissions: [scheduleKey])
    #expect(allowed.due(requireAllowed: true) == ["demo"])
    #expect(allowed.plugins[0].needsSchedulePermission == false)

    // Settings: only valid keys, resolved values.
    #expect(report.settings.map(\.key) == ["LIMIT"])
    #expect(report.settings.first?.value == .number(3))
    #expect(report.environment == ["LIMIT": "3", "RAILSIDE_PLUGIN_ID": "demo", "RAILSIDE_PLUGIN_DIR": folder.path])

    // Encodes deterministically.
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    #expect(try encoder.encode(report) == encoder.encode(PluginReport(plugin, now: now)))
}

@Test func pluginReportParsesLastRuns() throws {
    let runs = try PluginsReport.parseLastRuns(Data(#"{"a": "2026-12-01T10:00:00Z", "b": "1700000000", "c": "nope"}"#.utf8))
    #expect(runs["a"] == PluginStorage.parseDate("2026-12-01T10:00:00Z"))
    #expect(runs["b"] == Date(timeIntervalSince1970: 1_700_000_000))
    #expect(runs["c"] == nil)
}

@Test func pluginReportNoStatusAndBrokenManifest() {
    let empty = PluginReport(Plugin(id: "x", directory: URL(fileURLWithPath: "/tmp/x")))
    #expect(empty.evaluation.state == "unknown" && empty.evaluation.reason?.kind == "noStatus")
    #expect(empty.evaluation.headline == "Waiting for the first status.json.")
    #expect(empty.schedule == nil && empty.actions.isEmpty && empty.status == nil)

    let broken = PluginReport(Plugin(id: "y", directory: URL(fileURLWithPath: "/tmp/y"), manifestError: "not valid JSON"))
    #expect(broken.evaluation.reason == .init(kind: "manifestUnreadable", detail: "not valid JSON",
                                              text: "manifest.json is unreadable: not valid JSON"))
    #expect(broken.evaluation.alertKey == "manifest")
}
