import Foundation
import RailsideCore

/// One line of `railside watch`: everything a panel (Quickshell, Waybar, eww…) needs to draw itself.
/// Sizes in bytes, CPU in percent of one core (apps, servers) or 0…1 (system), temperatures in °C.
struct WatchFrame: Encodable {
    struct Machine: Encodable {
        let chip: String
        let model: String
        let totalMemory: UInt64
        let performanceCores: Int
        let efficiencyCores: Int
    }
    struct Health: Encodable {
        let score: Int
        let grade: String
        let gradeLabel: String
        let headline: String
        let issues: [HealthIssue]
    }
    struct Memory: Encodable {
        let total: UInt64
        let used: UInt64
        let app: UInt64
        let wired: UInt64
        let compressed: UInt64
        let cached: UInt64
        let free: UInt64
        let usedFraction: Double
        let swapTotal: UInt64
        let swapUsed: UInt64
        let pressure: String
        let pressureLabel: String
    }
    struct Thermal: Encodable {
        let level: String
        let levelLabel: String
        let cpu: Double?
        let cpuMax: Double?
        let gpu: Double?
        let storage: Double?
        let battery: Double?
        let sensors: [Sensor]
        let fans: [FanReading]
    }
    struct Sensor: Encodable {
        let name: String
        let category: String
        let celsius: Double
    }
    struct Server: Encodable {
        let id: String
        let name: String
        let path: String
        let framework: String
        let frameworkLabel: String
        let mode: String
        let ports: [UInt16]
        let memory: UInt64
        let cpuPercent: Double
        let gitBranch: String?
        let command: String
        let rootPID: Int32
        let processCount: Int
        let startDate: Date?
        let idleSeconds: Double
        let isIdle: Bool
    }
    struct App: Encodable {
        let id: String
        let name: String
        let memory: UInt64
        let cpuPercent: Double
        let processCount: Int
        /// Outermost app bundle, when the processes live inside one (macOS `.app`; usually nil on Linux).
        let bundlePath: String?
        /// Executable of the group's largest process (for icon lookup).
        let path: String?
        /// Up to 12 processes of the group, by memory (largest first).
        let processes: [AppProcess]
    }
    struct AppProcess: Encodable {
        let name: String
        let pid: Int32
        let cpuPercent: Double
        let memory: UInt64
        let path: String?
    }

    let time: Date
    let machine: Machine
    let health: Health
    let cpu: CPUUsage
    let memory: Memory
    let thermal: Thermal
    let power: Double?
    let disk: DiskStats?
    let battery: BatteryStats?
    let devServers: [Server]
    let listeners: [PortListener]
    let apps: [App]
    let processCount: Int
    let sampleDuration: Double
    /// Seconds since boot.
    let uptime: Double

    init(_ s: SystemSnapshot, topApps: Int) {
        time = s.timestamp
        machine = Machine(chip: s.machine.chip, model: s.machine.model, totalMemory: s.machine.totalMemory,
                          performanceCores: s.machine.performanceCores, efficiencyCores: s.machine.efficiencyCores)
        health = Health(score: s.health.score, grade: s.health.grade.rawValue, gradeLabel: s.health.grade.label,
                        headline: s.health.headline, issues: s.health.issues)
        cpu = s.cpu
        memory = Memory(total: s.memory.total, used: s.memory.used, app: s.memory.app, wired: s.memory.wired,
                        compressed: s.memory.compressed, cached: s.memory.cached, free: s.memory.free, usedFraction: s.memory.usedFraction,
                        swapTotal: s.swap.total, swapUsed: s.swap.used,
                        pressure: "\(s.pressure)", pressureLabel: s.pressure.label)
        thermal = Thermal(level: "\(s.thermalLevel)", levelLabel: s.thermalLevel.label, cpu: s.thermal.cpu,
                          cpuMax: s.thermal.cpuMax, gpu: s.thermal.gpu, storage: s.thermal.storage, battery: s.thermal.battery,
                          sensors: s.sensors.map { Sensor(name: $0.name, category: $0.category.label, celsius: $0.celsius) },
                          fans: s.fans)
        power = s.systemPower
        disk = s.disk
        battery = s.battery
        let now = s.timestamp
        devServers = s.devServers.map { server in
            Server(id: server.id, name: server.project.displayName, path: server.project.path,
                   framework: server.framework.rawValue, frameworkLabel: server.framework.displayName,
                   mode: server.mode.label, ports: server.ports, memory: server.memory, cpuPercent: server.cpuPercent,
                   gitBranch: server.gitBranch, command: server.command, rootPID: server.rootPID,
                   processCount: server.pids.count, startDate: server.startDate,
                   idleSeconds: server.idleDuration(at: now), isIdle: server.isIdle(at: now))
        }
        listeners = s.listeners
        apps = s.appGroups.prefix(topApps).map { group in
            let processes = group.processes.sorted { $0.memory > $1.memory }
            return App(id: group.id, name: group.name, memory: group.memory, cpuPercent: group.cpuPercent,
                       processCount: group.processCount, bundlePath: group.bundlePath,
                       path: processes.first { $0.path != nil }?.path,
                       processes: processes.prefix(12).map {
                           AppProcess(name: $0.name, pid: $0.pid, cpuPercent: $0.cpuPercent, memory: $0.memory, path: $0.path)
                       })
        }
        processCount = s.processCount
        sampleDuration = s.sampleDuration
        uptime = ProcessInfo.processInfo.systemUptime
    }
}

/// `railside watch [--interval seconds] [--top n] [--once]`: one compact JSON object per line (NDJSON).
/// Lines are flushed immediately so a panel reading the pipe updates in real time.
func runWatch(_ arguments: [String]) async -> Never {
    func value(_ name: String) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
    let parsed = value("--interval").flatMap(Double.init) ?? 2
    let interval = min(86_400, max(0.5, parsed.isFinite ? parsed : 2))
    let top = max(0, value("--top").flatMap(Int.init) ?? 8)
    let once = arguments.contains("--once")

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")

    let sampler = SystemSampler()
    _ = await sampler.sample() // prime CPU deltas
    try? await Task.sleep(for: .milliseconds(800))
    while true {
        let snapshot = await sampler.sample()
        if let data = try? encoder.encode(WatchFrame(snapshot, topApps: top)) {
            FileHandle.standardOutput.write(data + Data("\n".utf8))
        }
        if once { exit(0) }
        try? await Task.sleep(for: .seconds(interval))
    }
}
