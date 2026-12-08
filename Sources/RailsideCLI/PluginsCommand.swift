#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation
import RailsideCore

// JSON side of `railside plugins`, for panels (Linux Quickshell…). Everything is computed by
// RailsideCore (PluginsReport / PluginCatalogReport); this file only reads the options and prints.

let pluginsJSONUsage = """
Usage: railside plugins --json [--last-runs FILE] [--last-run <id>=<ISO>]... [--permissions FILE] [--now ISO]
       railside plugins due [--last-runs FILE] [--last-run <id>=<ISO>]... [--permissions FILE] [--now ISO]
       railside plugins catalog --json | install <id> --json [--source URL] | remove <id> --json
  --last-runs FILE    {"<plugin id>": "<ISO 8601>"}: when the front end last started each schedule
  --permissions FILE  ["<permission key>", ...]: the action permissions the user allowed
"""

struct PluginsDue: Encodable {
    let now: String
    let due: [String]
}

struct PluginCommandResult: Encodable {
    let ok: Bool
    let id: String?
    let directory: String?
    let error: String?
}

/// `railside plugins --json` and `railside plugins due`.
func runPluginsReport(_ args: [String], dueOnly: Bool) -> Never {
    let options = CLIOptions(args, valued: ["--last-runs", "--last-run", "--permissions", "--now"],
                             flags: ["--json"], usage: pluginsJSONUsage)
    var now = Date()
    if let raw = options.value("--now") {
        guard let date = raw == "now" ? Date() : PluginStorage.parseDate(raw) else { usageError("--now: not an ISO 8601 date: \(raw)", pluginsJSONUsage) }
        now = date
    }
    var lastRuns: [String: Date] = [:]
    if let file = options.value("--last-runs") {
        // A missing file is "no runs yet" (first start of the panel); a malformed one is an error.
        if let data = FileManager.default.contents(atPath: (file as NSString).expandingTildeInPath) {
            do { lastRuns = try PluginsReport.parseLastRuns(data) } catch {
                usageError("--last-runs: expected {\"<plugin id>\": \"<ISO 8601>\"} in \(file)", pluginsJSONUsage)
            }
        }
    }
    for pair in options.all("--last-run") {
        guard let separator = pair.firstIndex(of: "="),
              let date = PluginStorage.parseDate(String(pair[pair.index(after: separator)...])) else {
            usageError("--last-run needs <id>=<ISO 8601>", pluginsJSONUsage)
        }
        lastRuns[String(pair[..<separator])] = date
    }
    var permissions: Set<String>?
    if let file = options.value("--permissions") {
        if let data = FileManager.default.contents(atPath: (file as NSString).expandingTildeInPath) {
            guard let keys = try? JSONDecoder().decode([String].self, from: data) else {
                usageError("--permissions: expected [\"<permission key>\", ...] in \(file)", pluginsJSONUsage)
            }
            permissions = Set(keys)
        } else {
            permissions = []
        }
    }

    let report = PluginsReport(plugins: PluginStorage.loadAll(), now: now, lastScheduledRuns: lastRuns, permissions: permissions)
    if dueOnly {
        printJSON(PluginsDue(now: report.now, due: report.due(requireAllowed: permissions != nil)))
    } else {
        printJSON(report)
    }
    exit(0)
}

/// `railside plugins catalog|install|remove … --json`: failures print `{"ok":false,"error":…}` and exit 1.
func runPluginsCatalogJSON(_ sub: String, target: String?) async -> Never {
    func failure(_ message: String) -> Never {
        printJSON(PluginCommandResult(ok: false, id: target, directory: nil, error: message))
        exit(1)
    }
    switch sub {
    case "catalog":
        do {
            printJSON(PluginCatalogReport(try await PluginCatalog.fetch()))
        } catch {
            failure("couldn't load the catalog: \(error.localizedDescription)")
        }
    case "install":
        guard let target else { usageError("usage: railside plugins install <id> --json", pluginsJSONUsage) }
        do {
            // --source: the (commit-pinned) catalog the front end showed, so the code the user read
            // is the code that gets installed. Only on the catalog's own host.
            var source = PluginCatalog.url
            let args = CommandLine.arguments
            if let i = args.firstIndex(of: "--source"), i + 1 < args.count {
                guard let url = URL(string: args[i + 1]), url.scheme == source.scheme, url.host == source.host else {
                    failure("--source must be on the catalog's host (\(source.host ?? source.scheme ?? "?"))")
                }
                source = url
            }
            let catalog = try await PluginCatalog.fetch(from: source)
            guard let entry = catalog.plugins.first(where: { $0.id == target }) else { failure("\(target) isn't in the catalog") }
            let folder = try await PluginCatalog.install(entry, catalogURL: catalog.source ?? PluginCatalog.url)
            printJSON(PluginCommandResult(ok: true, id: target, directory: folder.path, error: nil))
        } catch {
            failure(error.localizedDescription)
        }
    default:
        guard let target else { usageError("usage: railside plugins remove <id> --json", pluginsJSONUsage) }
        do {
            try PluginCatalog.remove(pluginID: target)
            printJSON(PluginCommandResult(ok: true, id: target, directory: nil, error: nil))
        } catch {
            failure(error.localizedDescription)
        }
    }
    exit(0)
}
