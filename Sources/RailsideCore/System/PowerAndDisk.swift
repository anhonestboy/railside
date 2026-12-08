import Foundation
#if canImport(IOKit)
import IOKit
#endif

public struct BatteryStats: Sendable, Hashable, Codable {
    public let chargePercent: Int
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let cycleCount: Int?
    /// Full charge capacity vs design capacity, 0...100.
    public let healthPercent: Int?
    public let temperature: Double?
}

public struct DiskStats: Sendable, Hashable, Codable {
    public let total: UInt64
    public let available: UInt64
    public var freeFraction: Double { total > 0 ? Double(available) / Double(total) : 1 }
}

public struct MachineInfo: Sendable, Hashable, Codable {
    public let chip: String
    public let model: String
    public let totalMemory: UInt64
    public let performanceCores: Int
    public let efficiencyCores: Int

    static func current() -> MachineInfo {
        MachineInfo(
            chip: Sysctl.text("machdep.cpu.brand_string") ?? "Mac",
            model: Sysctl.text("hw.model") ?? "",
            totalMemory: Sysctl.value("hw.memsize", as: UInt64.self) ?? 0,
            performanceCores: Int(Sysctl.value("hw.perflevel0.physicalcpu", as: Int32.self) ?? 0),
            efficiencyCores: Int(Sysctl.value("hw.perflevel1.physicalcpu", as: Int32.self) ?? 0)
        )
    }
}

enum BatteryReader {
#if !os(Linux)
    static func read() -> BatteryStats? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        func property(_ key: String) -> Any? {
            IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        }
        func int(_ key: String) -> Int? { (property(key) as? NSNumber)?.intValue }

        guard let current = int("CurrentCapacity"), let max = int("MaxCapacity"), max > 0 else { return nil }
        let design = int("DesignCapacity")
        let fullCharge = int("AppleRawMaxCapacity") ?? int("NominalChargeCapacity")
        var health: Int?
        if let design, let fullCharge, design > 0 {
            health = min(100, Int((Double(fullCharge) / Double(design) * 100).rounded()))
        }
        return BatteryStats(
            chargePercent: Int((Double(current) / Double(max) * 100).rounded()),
            isCharging: (property("IsCharging") as? Bool) ?? false,
            isPluggedIn: (property("ExternalConnected") as? Bool) ?? false,
            cycleCount: int("CycleCount"),
            healthPercent: health,
            temperature: int("Temperature").map { Double($0) / 100 }
        )
    }
#else
    // Linux: /sys/class/power_supply.
    static func read() -> BatteryStats? { ProcFS.battery() }
#endif
}

enum DiskReader {
#if !os(Linux)
    static func read() -> DiskStats? {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
              let total = values.volumeTotalCapacity,
              let available = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return DiskStats(total: UInt64(total), available: UInt64(max(0, available)))
    }
#else
    // Linux: statvfs of the root file system.
    static func read() -> DiskStats? { ProcFS.disk() }
#endif
}
