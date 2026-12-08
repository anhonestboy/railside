#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation
import RailsideCore

// railside — terminal companion of Railside.
//   railside [ls]        dev servers (project, port, RAM, idle time)
//   railside ports       every listening TCP port of your processes
//   railside top [n]     apps by memory
//   railside health      health score, memory, swap, temperatures
//   railside sensors     raw temperature sensors, fans, power
//   railside kill <port> terminate the dev server listening on <port>
//   railside plugins     status plugins and their state
//   railside status <plugin> --state ok|warning|error|running [...]   write a plugin's status.json
//   railside watch       one JSON snapshot per line (NDJSON) for panels: Quickshell, Waybar, eww
//   railside tools <op>  quick tools (calc, lorem, transform, uuid, timestamp) as JSON
//   railside plugins --json / due / catalog --json   plugin state for panels
//   --json                machine readable output (ls only)

let arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.first { !$0.hasPrefix("-") } ?? "ls"
let wantsJSON = arguments.contains("--json")

func pad(_ text: String, _ width: Int) -> String {
    text.count >= width ? String(text.prefix(width)) : text + String(repeating: " ", count: width - text.count)
}

let usage = """
Usage: railside [ls|ports|top [n]|health|sensors|kill <port>|plugins] [--json]
       railside watch [--interval 2] [--top 8] [--once]   one JSON snapshot per line, for panels
       railside plugins catalog | install <id> | remove <id>    (--json: machine readable)
       railside plugins --json | due [--last-runs FILE] [--permissions FILE]   evaluated plugins, for panels
       railside tools calc|lorem|transform|uuid|timestamp [...]   quick tools as JSON (railside tools --help)
       railside settings <plugin> [--json]     a plugin's settings, for eval in its script
       railside status <plugin> --state ok|warning|error|running
                [--summary TEXT] [--progress 0..1] [--item "Label=Value"]...
                [--error TEXT [--fix TEXT]]... [--warning TEXT [--fix TEXT]]... [--info TEXT]...
                [--started now|ISO-8601] [--finished now|ISO-8601] [--quiet]
"""
if command == "tools", arguments.contains("--help") || arguments.contains("-h") {
    print(toolsUsage)
    exit(0)
}
if command == "help" || arguments.contains("--help") || arguments.contains("-h") {
    print(usage)
    exit(0)
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("railside: \(message)\n".utf8))
    exit(2)
}

/// The arguments after the command word.
let commandArguments: [String] = arguments.firstIndex(of: command).map { Array(arguments[($0 + 1)...]) } ?? []

if command == "tools" {
    runTools(commandArguments)
}

// Plugin commands don't need a system sample: handle them first.
if command == "settings" {
    // eval "$(railside settings <id>)" in a plugin script: its settings as shell variables.
    guard arguments.count >= 2, PluginStorage.isValidID(arguments[1]) else { fail("usage: railside settings <plugin> [--json]") }
    let plugin = PluginStorage.load(directory: PluginStorage.root.appendingPathComponent(arguments[1]))
    if arguments.contains("--json") {
        var values: [String: PluginSettingValue] = [:]
        for (setting, value) in PluginStorage.resolvedSettings(plugin) { values[setting.key] = value }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        print(String(decoding: try encoder.encode(values), as: UTF8.self))
    } else {
        let assignments = PluginStorage.shellAssignments(plugin)
        if !assignments.isEmpty { print(assignments) }
    }
    exit(0)
}
if command == "watch" {
    await runWatch(Array(arguments.dropFirst()))
}
if command == "status" {
    runStatus(Array(arguments.dropFirst()))
    exit(0)
}
if command == "plugins", let sub = commandArguments.first(where: { !$0.hasPrefix("-") }),
   ["install", "remove", "catalog"].contains(sub) {
    let target = commandArguments.drop { $0 != sub }.dropFirst().first { !$0.hasPrefix("-") }
    if wantsJSON { await runPluginsCatalogJSON(sub, target: target) }
    switch sub {
    case "catalog":
        do {
            let catalog = try await PluginCatalog.fetch()
            for entry in catalog.plugins {
                let mark: String = switch PluginCatalog.localState(of: entry) {
                case .notInstalled: " "
                case .installed(let update, _): update ? "↑" : "✓"
                case .local: "·"
                }
                print(mark, pad(entry.id, 22), entry.description)
            }
            print("\n✓ installed  ↑ update available    railside plugins install <id>")
        } catch {
            fail("couldn't load the catalog: \(error.localizedDescription)")
        }
    case "install":
        guard let target else { fail("usage: railside plugins install <id>") }
        do {
            let catalog = try await PluginCatalog.fetch()
            guard let entry = catalog.plugins.first(where: { $0.id == target }) else {
                fail("\(target) isn't in the catalog. See: railside plugins catalog")
            }
            let folder = try await PluginCatalog.install(entry, catalogURL: catalog.source ?? PluginCatalog.url)
            print("✓ Installed \(entry.name) in \(Format.abbreviatingHome(folder.path))")
            print("→ In Railside, open its ring on the rail and allow it to run.")
        } catch {
            fail(error.localizedDescription)
        }
    default:
        guard let target else { fail("usage: railside plugins remove <id>") }
        do {
            try PluginCatalog.remove(pluginID: target)
            print("✓ Removed \(target) (moved to the Trash)")
        } catch {
            fail(error.localizedDescription)
        }
    }
    exit(0)
}
if command == "plugins", commandArguments.first(where: { !$0.hasPrefix("-") }) == "due" {
    runPluginsReport(commandArguments.filter { $0 != "due" }, dueOnly: true)
}
if command == "plugins", wantsJSON {
    runPluginsReport(commandArguments, dueOnly: false)
}
if command == "plugins" {
    let plugins = PluginStorage.loadAll()
    if plugins.isEmpty {
        print("No plugins in \(Format.abbreviatingHome(PluginStorage.root.path))")
        exit(0)
    }
    print(pad("PLUGIN", 22), pad("STATE", 9), pad("LAST RUN", 14), "SUMMARY")
    let now = Date()
    for plugin in plugins {
        let evaluation = plugin.evaluate(now: now)
        let last = evaluation.lastRun.map { Format.duration(now.timeIntervalSince($0)) + " ago" } ?? "—"
        let note: String = switch evaluation.reason {
        case .manifestUnreadable(let detail): "manifest.json: \(detail)"
        case .statusUnreadable(let detail): "status.json: \(detail)"
        case .noStatus: "no status.json yet"
        case .stale(let hours): "stale: no run for \(hours) h"
        case .stuck(let hours): "stuck: running for \(hours) h"
        case nil: plugin.status?.summary ?? ""
        }
        print(pad(plugin.id, 22), pad(evaluation.state.rawValue, 9), pad(last, 14), note)
    }
    exit(0)
}

/// `railside status backup-foto --state running`, then `--state ok --summary "..."` at the end:
/// `started_at` is kept from the running status, `finished_at` defaults to now.
func runStatus(_ args: [String]) {
    guard let pluginID = args.first, !pluginID.hasPrefix("-") else { fail("missing plugin id. \(usage)") }
    guard PluginStorage.isValidID(pluginID) else { fail("plugin ids use lowercase letters, digits, - and _") }
    let previous = PluginStorage.load(directory: PluginStorage.root.appendingPathComponent(pluginID)).status

    if args.count == 1 {
        guard let previous, let data = try? PluginStorage.encoder().encode(previous) else { fail("\(pluginID) has no status yet") }
        print(String(decoding: data, as: UTF8.self))
        return
    }

    var state: PluginState?
    var summary: String?
    var progress: Double?
    var items: [PluginStatus.Item] = []
    var issues: [PluginStatus.Issue] = []
    var started: Date?
    var finished: Date?

    func date(_ text: String) -> Date {
        if text == "now" { return Date() }
        guard let date = PluginStorage.parseDate(text) else { fail("not an ISO 8601 date: \(text)") }
        return date
    }

    var index = 1
    func value(_ flag: String) -> String {
        index += 1
        guard index < args.count else { fail("\(flag) needs a value") }
        return args[index]
    }
    while index < args.count {
        let flag = args[index]
        switch flag {
        case "--state":
            let raw = value(flag)
            guard let parsed = PluginState(rawValue: raw), parsed != .unknown else { fail("--state must be ok, warning, error or running") }
            state = parsed
        case "--summary": summary = value(flag)
        case "--progress":
            guard let number = Double(value(flag)) else { fail("--progress needs a number between 0 and 1") }
            progress = max(0, min(1, number))
        case "--item":
            let pair = value(flag)
            guard let separator = pair.firstIndex(of: "=") else { fail("--item needs \"Label=Value\"") }
            items.append(.init(label: String(pair[..<separator]), value: String(pair[pair.index(after: separator)...])))
        case "--error": issues.append(.init(severity: .error, message: value(flag)))
        case "--warning": issues.append(.init(severity: .warning, message: value(flag)))
        case "--info": issues.append(.init(severity: .info, message: value(flag)))
        case "--fix":
            guard !issues.isEmpty else { fail("--fix goes after --error, --warning or --info") }
            issues[issues.count - 1].fix = value(flag)
        case "--started": started = date(value(flag))
        case "--finished": finished = date(value(flag))
        case "--quiet": break
        default: fail("unknown option \(flag)")
        }
        index += 1
    }
    guard let state else { fail("--state is required") }

    if state == .running {
        started = started ?? Date()
        finished = nil
    } else {
        started = started ?? (previous?.state == .running ? previous?.startedAt : nil)
        finished = finished ?? Date()
    }
    let status = PluginStatus(state: state, startedAt: started, finishedAt: finished, summary: summary,
                              progress: state == .running ? progress : nil,
                              items: items.isEmpty ? nil : items, issues: issues.isEmpty ? nil : issues)
    do {
        let url = try PluginStorage.write(status, pluginID: pluginID)
        if !arguments.contains("--quiet") { print("✓ \(Format.abbreviatingHome(url.path))") }
    } catch {
        fail("couldn't write the status: \(error.localizedDescription)")
    }
}

let sampler = SystemSampler()
_ = await sampler.sample()                         // prime CPU deltas
try? await Task.sleep(for: .milliseconds(800))
let snapshot = await sampler.sample()

switch command {
case "ls", "dev":
    if wantsJSON {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snapshot.devServers)
        print(String(decoding: data, as: UTF8.self))
        break
    }
    if snapshot.devServers.isEmpty {
        print("No dev servers running.")
        break
    }
    print(pad("PROJECT", 30), pad("FRAMEWORK", 12), pad("PORTS", 14), pad("RAM", 9), pad("CPU", 6), pad("PID", 7), "COMMAND")
    for server in snapshot.devServers {
        let ports = server.ports.map { ":\($0)" }.joined(separator: " ")
        let framework = server.framework.displayName + (server.mode == .unknown ? "" : " " + server.mode.label)
        print(pad(server.project.displayName, 30), pad(framework, 12), pad(ports.isEmpty ? "—" : ports, 14),
              pad(Format.bytes(server.memory), 9), pad(Format.cpu(server.cpuPercent), 6),
              pad("\(server.rootPID)", 7), server.command)
        print("  ", Format.abbreviatingHome(server.project.path), server.gitBranch.map { "⎇ \($0)" } ?? "",
              "· \(server.pids.count) processes")
    }
    let total = snapshot.devServers.reduce(UInt64(0)) { $0 + $1.memory }
    print("\nTotal: \(snapshot.devServers.count) servers · \(Format.bytes(total))")

case "ports":
    var rows: [(UInt16, String, pid_t)] = snapshot.listeners.map { ($0.port, $0.processName, $0.pid) }
    for server in snapshot.devServers {
        rows += server.ports.map { ($0, "\(server.framework.displayName) · \(server.project.displayName)", server.rootPID) }
    }
    print(pad("PORT", 8), pad("PID", 8), "PROCESS")
    for row in rows.sorted(by: { $0.0 < $1.0 }) { print(pad(":\(row.0)", 8), pad("\(row.2)", 8), row.1) }

case "top":
    let count = arguments.dropFirst().compactMap { Int($0) }.first ?? 15
    print(pad("APP", 34), pad("MEMORY", 10), pad("CPU", 7), "PROCESSES")
    for group in snapshot.appGroups.prefix(count) {
        print(pad(group.name, 34), pad(Format.bytes(group.memory), 10), pad(Format.cpu(group.cpuPercent), 7), group.processCount)
    }

case "health":
    let m = snapshot.memory
    print("Health: \(snapshot.health.score)/100 (\(snapshot.health.grade.label)) — \(snapshot.health.headline)")
    #if os(Linux)
    let machineLabel = "Machine"
    #else
    let machineLabel = "Mac"
    #endif
    print("\(machineLabel): \(snapshot.machine.chip) · \(Format.bytes(snapshot.machine.totalMemory)) · \(snapshot.processCount) processes")
    print("CPU: \(Format.percent(snapshot.cpu.total))   CPU temp: \(snapshot.thermal.cpu.map(Format.temperature) ?? "n/a")   Thermal state: \(snapshot.thermalLevel.label)")
    print("Memory: \(Format.bytes(m.used)) / \(Format.bytes(m.total))  (app \(Format.bytes(m.app)), wired \(Format.bytes(m.wired)), compressed \(Format.bytes(m.compressed)), cached \(Format.bytes(m.cached)))")
    print("Swap: \(Format.bytes(snapshot.swap.used)) / \(Format.bytes(snapshot.swap.total))   Pressure: \(snapshot.pressure.label)")
    if let disk = snapshot.disk { print("Disk: \(Format.bytes(disk.available)) free of \(Format.bytes(disk.total))") }
    if let b = snapshot.battery {
        print("Battery: \(b.chargePercent)% · health \(b.healthPercent.map { "\($0)%" } ?? "n/a") · \(b.cycleCount ?? 0) cycles")
    }
    if let watts = snapshot.systemPower { print(String(format: "Power: %.1f W", watts)) }
    for issue in snapshot.health.issues { print(" • \(issue.title) — \(issue.detail)") }
    print(String(format: "(sampled in %.0f ms)", snapshot.sampleDuration * 1000))

case "sensors":
    for sensor in snapshot.sensors {
        print(pad(sensor.name, 34), pad(sensor.category.label, 12), String(format: "%.1f °C", sensor.celsius))
    }
    if snapshot.sensors.isEmpty { print("No temperature sensors available.") }
    for fan in snapshot.fans {
        print(pad("Fan \(fan.id + 1)", 34), pad("SMC", 12),
              String(format: "%.0f rpm (min %.0f, max %.0f)", fan.rpm, fan.minRPM ?? 0, fan.maxRPM ?? 0))
    }
    if let watts = snapshot.systemPower { print(pad("System power", 34), pad("SMC", 12), String(format: "%.1f W", watts)) }

case "kill":
    guard let port = arguments.dropFirst().compactMap({ UInt16($0) }).first else {
        print("Usage: railside kill <port>")
        exit(2)
    }
    if let server = snapshot.devServers.first(where: { $0.ports.contains(port) }) {
        print("Stopping \(server.project.displayName) (\(server.pids.count) processes, \(Format.bytes(server.memory)))…")
        await ProcessKiller.terminate(pids: server.pids, root: server.rootPID)
    } else if let listener = snapshot.listeners.first(where: { $0.port == port }) {
        print("Stopping \(listener.processName) (pid \(listener.pid))…")
        await ProcessKiller.terminate(pids: [listener.pid], root: listener.pid)
    } else {
        print("None of your processes is listening on :\(port)")
        exit(1)
    }

default:
    print(usage)
    exit(2)
}
