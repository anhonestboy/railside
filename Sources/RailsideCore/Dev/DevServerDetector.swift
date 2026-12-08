#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

public struct DevServer: Sendable, Identifiable, Hashable, Codable {
    public var id: String { "\(rootPID)-\(startSeconds)" }
    public let rootPID: pid_t
    /// Root + every descendant (workers, esbuild, turbopack, postcss...).
    public let pids: [pid_t]
    public let framework: DevFramework
    public let mode: DevServerMode
    public let project: ProjectInfo
    public var gitBranch: String?
    public let ports: [UInt16]
    /// Sum of the physical footprint of the whole process tree.
    public let memory: UInt64
    public let cpuPercent: Double
    public let startSeconds: UInt64
    /// Short human command, e.g. "npm run dev" or "next dev".
    public let command: String
    /// Filled by the sampler: last time the tree used CPU above the activity threshold.
    public var lastActive: Date?
    public var firstSeen: Date?

    public var startDate: Date? { startSeconds > 0 ? Date(timeIntervalSince1970: TimeInterval(startSeconds)) : nil }

    public func idleDuration(at now: Date = Date()) -> TimeInterval {
        guard let reference = lastActive ?? firstSeen else { return 0 }
        return now.timeIntervalSince(reference)
    }

    public func isIdle(at now: Date = Date(), threshold: TimeInterval = DevDefaults.idleThreshold) -> Bool {
        idleDuration(at: now) >= threshold
    }
}

public enum DevDefaults {
    /// A server with no CPU activity for this long is considered idle.
    public static let idleThreshold: TimeInterval = 15 * 60
    /// Tree CPU% above which a server counts as "active" (HMR, requests, compiles).
    public static let activeCPUPercent: Double = 2.0
}

public struct ProcessDetails: Sendable, Hashable {
    public var arguments: [String]
    public var cwd: String?
    public init(arguments: [String], cwd: String?) {
        self.arguments = arguments
        self.cwd = cwd
    }
}

public struct PortListener: Sendable, Identifiable, Hashable, Codable {
    public var id: String { "\(pid):\(port)" }
    public let port: UInt16
    public let pid: pid_t
    public let processName: String
}

/// Turns the raw process table into "dev servers": one entry per project process tree.
///
/// Algorithm:
/// 1. Candidates = JS runtime processes (node/bun/deno) inside a project folder that either
///    look like a known framework (`next dev`, `vite`...) or listen on a TCP port.
/// 2. Each candidate climbs to its root: ancestors in the same project that are launchers
///    (npm/pnpm/yarn/...) or framework processes, passing through `sh -c` wrappers.
/// 3. Each root owns all its descendants (stopping at other roots); memory/CPU/ports are summed.
public enum DevServerDetector {
    static let runtimeNames: Set<String> = ["node", "bun", "deno"]
    static let shellNames: Set<String> = ["sh", "bash", "zsh", "dash", "fish"]
    static let launcherTokens: Set<String> = [
        "npm", "npm-cli.js", "npx", "npx-cli.js", "pnpm", "pnpm.cjs", "pnpm.js", "pnpx",
        "yarn", "yarn.js", "yarn.cjs", "bun", "bunx", "nodemon", "concurrently", "tsx",
        "ts-node", "turbo", "nx", "lerna", "run-p", "run-s", "npm-run-all",
    ]

    public static func isJSRuntime(name: String, path: String?) -> Bool {
        if runtimeNames.contains(name.lowercased()) { return true }
        if let path { return runtimeNames.contains((path as NSString).lastPathComponent.lowercased()) }
        return false
    }

    static func isLauncher(_ arguments: [String]) -> Bool {
        // npm/pnpm overwrite their argv via `process.title`, so argv[0] can be "npm run dev":
        // look at the first word of each leading argument too.
        arguments.prefix(3).contains { argument in
            let lower = argument.lowercased()
            let firstWord = lower.split(separator: " ").first.map(String.init) ?? lower
            return launcherTokens.contains((lower as NSString).lastPathComponent)
                || launcherTokens.contains((firstWord as NSString).lastPathComponent)
        }
    }

    public static func detect<R: ProjectResolving>(
        processes: [ProcessRecord],
        details: [pid_t: ProcessDetails],
        ports: [pid_t: [UInt16]],
        resolver: inout R
    ) -> [DevServer] {
        let byPID = Dictionary(processes.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        var children: [pid_t: [pid_t]] = [:]
        for process in processes where process.ppid != process.pid {
            children[process.ppid, default: []].append(process.pid)
        }

        var projectOf: [pid_t: ProjectInfo] = [:]
        var frameworkOf: [pid_t: DevFramework] = [:]
        for (pid, detail) in details {
            guard let cwd = detail.cwd, let project = resolver.project(forDirectory: cwd) else { continue }
            projectOf[pid] = project
            if let framework = DevFramework.detect(arguments: detail.arguments, processName: byPID[pid]?.name ?? "") {
                frameworkOf[pid] = framework
            }
        }

        func acceptsAsAncestor(_ pid: pid_t, project: ProjectInfo) -> Bool {
            guard projectOf[pid]?.path == project.path else { return false }
            return frameworkOf[pid] != nil || isLauncher(details[pid]?.arguments ?? [])
        }

        func root(of pid: pid_t) -> pid_t {
            guard let project = projectOf[pid] else { return pid }
            var root = pid
            var cursor = byPID[pid]?.ppid
            var hops = 0
            while let current = cursor, current > 1, hops < 24, let process = byPID[current] {
                hops += 1
                if acceptsAsAncestor(current, project: project) {
                    root = current
                    cursor = process.ppid
                } else if shellNames.contains(process.name.lowercased()),
                          acceptsAsAncestor(process.ppid, project: project) {
                    cursor = process.ppid // `npm run dev` -> sh -c "next dev" -> node next dev
                } else {
                    break
                }
            }
            return root
        }

        let candidates = projectOf.keys.filter { frameworkOf[$0] != nil || !(ports[$0] ?? []).isEmpty }
        let roots = Set(candidates.map(root(of:)))

        var servers: [DevServer] = []
        for rootPID in roots {
            guard let rootProcess = byPID[rootPID], let project = projectOf[rootPID] else { continue }

            var group: [pid_t] = []
            var stack = [rootPID]
            while let pid = stack.popLast() {
                group.append(pid)
                for child in children[pid] ?? [] where !roots.contains(child) { stack.append(child) }
            }

            let records = group.compactMap { byPID[$0] }
            let frameworks = group.compactMap { frameworkOf[$0] }
            let framework = frameworks.first { !$0.isGenericRuntime }
                ?? frameworks.first
                ?? DevFramework.runtime(forExecutable: rootProcess.name)
            let argumentLists = group.compactMap { details[$0]?.arguments }

            servers.append(DevServer(
                rootPID: rootPID,
                pids: group,
                framework: framework,
                mode: DevServerMode.detect(arguments: argumentLists),
                project: project,
                gitBranch: nil,
                ports: Array(Set(group.flatMap { ports[$0] ?? [] })).sorted(),
                memory: records.reduce(0) { $0 + $1.memory },
                cpuPercent: records.reduce(0) { $0 + $1.cpuPercent },
                startSeconds: rootProcess.startSeconds,
                command: summarizeCommand(details[rootPID]?.arguments ?? [rootProcess.name]),
                lastActive: nil,
                firstSeen: nil
            ))
        }
        return servers.sorted { $0.memory > $1.memory }
    }

    /// ["/opt/homebrew/bin/node", "/x/npm-cli.js", "run", "dev"] -> "npm run dev"
    static func summarizeCommand(_ arguments: [String]) -> String {
        var parts = arguments
        if let first = parts.first, runtimeNames.contains((first as NSString).lastPathComponent.lowercased()), parts.count > 1 {
            parts.removeFirst()
        }
        guard let head = parts.first else { return "" }
        var command = (head as NSString).lastPathComponent
        for suffix in ["-cli.js", ".cjs", ".mjs", ".js"] where command.hasSuffix(suffix) {
            command = String(command.dropLast(suffix.count))
            break
        }
        let rest = parts.dropFirst().prefix(4).map { $0.hasPrefix("/") ? ($0 as NSString).lastPathComponent : $0 }
        return ([command] + rest).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
}
