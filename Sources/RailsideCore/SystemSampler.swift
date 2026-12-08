#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

/// Everything the UI needs, produced in one pass.
public struct SystemSnapshot: Sendable {
    public let timestamp: Date
    public let machine: MachineInfo
    public let cpu: CPUUsage
    public let memory: MemoryStats
    public let swap: SwapStats
    public let pressure: MemoryPressure
    public let thermalLevel: ThermalLevel
    public let sensors: [TemperatureReading]
    public let thermal: ThermalSummary
    public let fans: [FanReading]
    /// Whole-system power draw in watts, when the SMC exposes it.
    public let systemPower: Double?
    public let disk: DiskStats?
    public let battery: BatteryStats?
    public let appGroups: [AppGroup]
    public let devServers: [DevServer]
    /// Listening ports not owned by a dev server (postgres, redis, docker...).
    public let listeners: [PortListener]
    public let health: HealthReport
    public let processCount: Int
    /// How long this sample took, for self-monitoring.
    public let sampleDuration: TimeInterval
}

/// Single owner of all sampling state. One `sample()` call reads the whole system once,
/// and every module renders from the resulting snapshot.
public actor SystemSampler {
    private var processes = ProcessSampler()
    private var cpu = CPUSampler()
    private let memoryReader = MemoryReader()
    private var resolver = ProjectResolver()
    private let machine = MachineInfo.current()

    private var lastActive: [String: Date] = [:]
    private var firstSeen: [String: Date] = [:]
    private var slowCache: (date: Date, disk: DiskStats?, battery: BatteryStats?)?

    public init() {}

    public func sample() -> SystemSnapshot {
        let started = Date()
        let cpuUsage = cpu.sample()
        let memory = memoryReader.memory()
        let swap = memoryReader.swap()
        let pressure = memoryReader.pressure()
        var sensors = ThermalSensorReader.read()
        if sensors.isEmpty { sensors = SMCReader.intelCPUTemperatures() }
        let fans = SMCReader.fans()
        let power = SMCReader.systemPower()
        let thermal = ThermalSensorReader.summarize(sensors)
        let records = processes.sample()

        // Ports and argv are only readable for our own processes (no root needed).
        var ports: [pid_t: [UInt16]] = [:]
        var details: [pid_t: ProcessDetails] = [:]
        for record in records where record.isOwnedByCurrentUser {
            let listening = LibProc.listeningTCPPorts(record.pid)
            if !listening.isEmpty { ports[record.pid] = listening }
            if DevServerDetector.isJSRuntime(name: record.name, path: record.path) {
                details[record.pid] = ProcessDetails(
                    arguments: LibProc.arguments(record.pid) ?? [],
                    cwd: LibProc.currentDirectory(record.pid)
                )
            }
        }

        var servers = DevServerDetector.detect(processes: records, details: details, ports: ports, resolver: &resolver)
        trackActivity(&servers, now: started)

        let names = Dictionary(records.map { ($0.pid, $0.name) }, uniquingKeysWith: { first, _ in first })
        let devPIDs = Set(servers.flatMap(\.pids))
        let listeners = ports
            .filter { !devPIDs.contains($0.key) }
            .flatMap { pid, list in list.map { PortListener(port: $0, pid: pid, processName: names[pid] ?? "?") } }
            .sorted { $0.port < $1.port }

        let groups = AppGrouper.group(records)

        // Disk and battery change slowly: refresh every 30 s.
        if slowCache == nil || started.timeIntervalSince(slowCache!.date) > 30 {
            slowCache = (started, DiskReader.read(), BatteryReader.read())
        }

        let health = HealthEvaluator.evaluate(HealthInputs(
            cpu: cpuUsage, memory: memory, swap: swap, pressure: pressure,
            cpuTemperature: thermal.cpu, thermalLevel: .current,
            disk: slowCache?.disk, battery: slowCache?.battery,
            devServers: servers, topApp: groups.max { $0.cpuPercent < $1.cpuPercent }, now: started
        ))

        return SystemSnapshot(
            timestamp: started, machine: machine, cpu: cpuUsage, memory: memory, swap: swap,
            pressure: pressure, thermalLevel: .current, sensors: sensors, thermal: thermal,
            fans: fans, systemPower: power,
            disk: slowCache?.disk, battery: slowCache?.battery, appGroups: groups,
            devServers: servers, listeners: listeners, health: health,
            processCount: records.count, sampleDuration: Date().timeIntervalSince(started)
        )
    }

    private func trackActivity(_ servers: inout [DevServer], now: Date) {
        var alive = Set<String>()
        for index in servers.indices {
            let id = servers[index].id
            alive.insert(id)
            if firstSeen[id] == nil { firstSeen[id] = now }
            if servers[index].cpuPercent >= DevDefaults.activeCPUPercent { lastActive[id] = now }
            servers[index].firstSeen = firstSeen[id]
            servers[index].lastActive = lastActive[id]
            if let repo = servers[index].project.repoRoot ?? Optional(servers[index].project.path) {
                servers[index].gitBranch = GitInfo.branch(repoRoot: repo)
            }
        }
        firstSeen = firstSeen.filter { alive.contains($0.key) }
        lastActive = lastActive.filter { alive.contains($0.key) }
    }
}
