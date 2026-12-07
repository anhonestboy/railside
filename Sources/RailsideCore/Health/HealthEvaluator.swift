import Foundation

public enum HealthGrade: String, Sendable, Codable {
    case excellent, good, fair, poor

    public var label: String {
        switch self {
        case .excellent: L("Excellent")
        case .good: L("Good")
        case .fair: L("Fair")
        case .poor: L("Poor")
        }
    }

    init(score: Int) {
        switch score {
        case 90...: self = .excellent
        case 75..<90: self = .good
        case 55..<75: self = .fair
        default: self = .poor
        }
    }
}

public enum HealthSeverity: Int, Sendable, Codable, Comparable {
    case info, warning, critical
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// Where a suggestion should take the user. The UI maps these to module ids.
public enum HealthAction: String, Sendable, Codable {
    case devServers, processes, sensors, storage
}

public struct HealthIssue: Sendable, Identifiable, Hashable, Codable {
    public let id: String
    public let severity: HealthSeverity
    public let title: String
    public let detail: String
    public let action: HealthAction?
}

public struct HealthReport: Sendable, Hashable, Codable {
    public let score: Int
    public let grade: HealthGrade
    public let headline: String
    public let issues: [HealthIssue]
}

public struct HealthInputs: Sendable {
    public var cpu: CPUUsage
    public var memory: MemoryStats
    public var swap: SwapStats
    public var pressure: MemoryPressure
    public var cpuTemperature: Double?
    public var thermalLevel: ThermalLevel
    public var disk: DiskStats?
    public var battery: BatteryStats?
    public var devServers: [DevServer]
    public var topApp: AppGroup?
    public var now: Date

    public init(cpu: CPUUsage, memory: MemoryStats, swap: SwapStats, pressure: MemoryPressure,
                cpuTemperature: Double?, thermalLevel: ThermalLevel, disk: DiskStats?, battery: BatteryStats?,
                devServers: [DevServer], topApp: AppGroup?, now: Date = Date()) {
        self.cpu = cpu
        self.memory = memory
        self.swap = swap
        self.pressure = pressure
        self.cpuTemperature = cpuTemperature
        self.thermalLevel = thermalLevel
        self.disk = disk
        self.battery = battery
        self.devServers = devServers
        self.topApp = topApp
        self.now = now
    }
}

/// Simple, explainable scoring: start at 100, subtract capped penalties per signal.
public enum HealthEvaluator {
    public static func evaluate(_ input: HealthInputs) -> HealthReport {
        var score = 100.0
        var issues: [HealthIssue] = []
        let gib = 1_073_741_824.0

        // Memory pressure is the single best "is the Mac struggling" signal.
        switch input.pressure {
        case .warning:
            score -= 15
            issues.append(.init(id: "pressure", severity: .warning, title: L("Memory under pressure"),
                                detail: L("%@ used of %@", Format.bytes(input.memory.used), Format.bytes(input.memory.total)),
                                action: .processes))
        case .critical:
            score -= 35
            issues.append(.init(id: "pressure", severity: .critical, title: L("Critical memory pressure"),
                                detail: L("The system is compressing and swapping heavily"), action: .processes))
        case .normal:
            break
        }

        let swapGB = Double(input.swap.used) / gib
        if swapGB >= 1 {
            score -= min(20, swapGB * 2.5)
            issues.append(.init(id: "swap", severity: swapGB >= 6 ? .critical : .warning,
                                title: L("Swap at %@", Format.bytes(input.swap.used)),
                                detail: L("Not enough RAM: quit unused apps or servers"), action: .processes))
        }

        let idle = input.devServers.filter { $0.isIdle(at: input.now) }
        if !idle.isEmpty {
            let reclaimable = idle.reduce(UInt64(0)) { $0 + $1.memory }
            score -= min(10, Double(idle.count) * 2)
            issues.append(.init(id: "idle-dev", severity: .warning,
                                title: idle.count == 1 ? L("1 idle dev server") : L("%ld idle dev servers", idle.count),
                                detail: L("Stopping them frees ~%@", Format.bytes(reclaimable)), action: .devServers))
        }

        if let temp = input.cpuTemperature, temp > 80 {
            score -= min(20, (temp - 80) * 1.5)
            issues.append(.init(id: "temp", severity: temp > 95 ? .critical : .warning,
                                title: L("CPU at %@C", Format.temperature(temp)),
                                detail: L("High temperature, possible throttling"), action: .sensors))
        }
        switch input.thermalLevel {
        case .fair: score -= 5
        case .serious:
            score -= 20
            issues.append(.init(id: "thermal", severity: .warning, title: L("Thermal throttling"),
                                detail: L("macOS is limiting performance"), action: .sensors))
        case .critical:
            score -= 40
            issues.append(.init(id: "thermal", severity: .critical, title: L("Critical thermal state"),
                                detail: L("macOS is heavily limiting performance"), action: .sensors))
        case .nominal: break
        }

        if input.cpu.total > 0.85 {
            score -= 10
            let detail = input.topApp.map { L("Very high load · %@ on top", $0.name) } ?? L("Very high load")
            issues.append(.init(id: "cpu", severity: .warning, title: L("CPU at %@", Format.percent(input.cpu.total)),
                                detail: detail, action: .processes))
        }

        if let disk = input.disk {
            if disk.freeFraction < 0.08 {
                score -= 15
                issues.append(.init(id: "disk", severity: .critical, title: L("Disk almost full"),
                                    detail: L("%@ free", Format.bytes(disk.available)), action: .storage))
            } else if disk.freeFraction < 0.15 {
                score -= 5
                issues.append(.init(id: "disk", severity: .warning, title: L("Running low on disk space"),
                                    detail: L("%@ free", Format.bytes(disk.available)), action: .storage))
            }
        }

        if let health = input.battery?.healthPercent, health < 80 {
            score -= 3
            issues.append(.init(id: "battery", severity: .info, title: L("Battery at %ld%%", health),
                                detail: L("Of its original capacity · %ld cycles", input.battery?.cycleCount ?? 0), action: nil))
        }

        let final = Int(max(0, min(100, score)).rounded())
        let sorted = issues.sorted { $0.severity > $1.severity }
        return HealthReport(
            score: final,
            grade: HealthGrade(score: final),
            headline: sorted.first?.title ?? L("All good"),
            issues: sorted
        )
    }
}
